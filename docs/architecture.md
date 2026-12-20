# CakeEval 架构

CakeEval 使用一个 MoonBit Module `cyhan/cake-eval`，包含 CLI、评测库和内部 Runner 三个 Package。CLI 和评测器使用 Native 编译，当前被测目标使用 `wasm-gc`。运行命令见 [README](../README.md)。

## 依赖与职责

```mermaid
flowchart TD
  CLI["cmd/cake-eval"] --> Run["run.mbt · 输入、调度、发布"]
  Run --> Modules["modules.mbt + module_run.mbt · 名单与锁定"]
  Run --> Demo["community.mbt + registry.mbt · 固定演示与合成场景"]
  Modules --> Eval["evaluate.mbt · 编译与测试"]
  Demo --> Eval
  Modules --> Runner["internal/runner · 工作区、隔离与进程"]
  Demo --> Runner
  Eval --> Runner
  Eval --> Results["results.mbt · 证据判定与结果模型"]
  Run --> JSON["results.json"]
  JSON --> Report["report.mbt · 离线看板"]
```

- [CLI](../src/cmd/cake-eval/main.mbt) 解析 `prepare`、`run`、`report`，选择输入和缓存目录。公开库接口见 [pkg.generated.mbti](../src/pkg.generated.mbti)。
- [评测库](../src/run.mbt) 决定运行哪些目标、阶段顺序、失败后是否继续以及如何汇总结果。自定义名单与固定演示共用 [归档下载和校验](../src/community.mbt) 以及 [生成器准备脚本](../src/bootstrap.mbt)。
- [Runner](../src/internal/runner/pkg.generated.mbti) 负责执行一条命令，返回原始证据。它不解析 Mooncakes 元数据，也不判定测试是否通过。
- [报告](../src/report.mbt) 只消费序列化结果，样式和交互由 `styles.mbt`、`interactions.mbt` 提供。重建 HTML 无需再次调用 Runner。日志链接指向报告旁的 `logs/`。

## 一次评测

[自定义名单](../src/module_run.mbt) 按输入顺序逐项运行。单个目标内，归档按摘要去重，最多并发下载三个。每个真实 Module 对应一行，工作区内只选择该 Module 的 Package，依赖的测试不计入结果。仓库内的六个受控源码样例按 Package 评测，三个本地注册表场景按 Module 展示。结果模型中的 `Package.scope` 区分两种粒度，`synthetic` 独立标记来源。

| 阶段 | 评测库的工作 | Runner 的执行环境 |
| --- | --- | --- |
| resolve、dependencies | 解析指定或默认版本，在合成项目上解析依赖 | `registry` 允许联网，临时目录隔离，不挂载下载源码 |
| fetch | 复用或下载 ZIP，核对 SHA-256 | `downloader` 联网，宿主端用可信的 `sha256sum` 校验 |
| install | 必要时准备 lexer 工具，解压各成员并生成 `moon.work` | 离线，单次解压仅允许写入当前成员目录和沙盒临时空间 |
| workspace | 核对成员身份，选择目标 Package | 离线执行 `moon tree`，从 `/work/m0` 开始 |
| build、test | 运行冻结依赖的构建与测试，保存日志并判定 | 各启动独立离线沙盒，共享工作区，工具目录只读 |

准备阶段失败后，剩余阶段标为 `not_run`。构建失败时跳过测试。单项目标失败通常不影响后续目标。锁定名单保留精确版本、摘要及未解析条目的失败信息，重放时仍要验证归档。缓存缺失时可能需要联网。

固定 MVP 走另一条准备路径。`prepare` 先生成可复用的源码树、工具和 `ready.json`，`run` 校验工具链与归档信息后使用该目录。两条路径最终共用 [evaluate.mbt](../src/evaluate.mbt) 和 [results.mbt](../src/results.mbt)。

## Runner 的边界

| 文件 | 职责 |
| --- | --- |
| [command.mbt](../src/internal/runner/command.mbt) | `Command` 封装程序、参数、工作目录、环境和包装命令。逻辑命令用于展示，完整参数用于排查隔离问题。 |
| [workspace.mbt](../src/internal/runner/workspace.mbt) | `Workspace` 区分临时目录和借用的演示缓存，管理成员解压目的地、清单写入和清理。 |
| [bubblewrap.mbt](../src/internal/runner/bubblewrap.mbt) | 集中构造 Bubblewrap、prlimit、网络和挂载参数。定义沙盒内的工具链路径与工作目录。 |
| [limits.mbt](../src/internal/runner/limits.mbt) | `Budget` 使用单调时钟计算连续命令的剩余时间。 |
| [process.mbt](../src/internal/runner/process.mbt) | 通过 GNU timeout 启动进程，同时读取两个输出流。返回 `Capture`，包含退出码、原始字节和截断标记。 |

### 工作区所有权

- 自定义名单每个目标调用一次 `temporary()`。宿主临时目录跨阶段存在，沙盒内映射为 `/work`。目标源码为 `m0`，依赖为 `m1` 起的后续成员。返回或抛错时通过 `defer work.close()` 清理，清理操作受取消保护。批次共享的下载缓存和工具目录独立管理。
- 固定演示用 `prepared()` 借用缓存。Runner 不删除该目录，也不允许通过成员解压或写清单接口改建它。构建仍可写入缓存中的构建产物。
- 每条沙盒命令有独立的 `/tmp`。跨阶段文件必须写到共享工作区。联网命令没有可写宿主目录。真实模块执行前检查沙盒工具链，失败时停止，不回退到宿主直接执行。
- `host()` 仅供可信本地工具和受控样例使用。新增真实模块执行路径时，应在 Runner 中定义对应的离线命令入口，避免给上层暴露原始挂载参数。

### 已生效的资源限制

| 范围 | 当前行为 |
| --- | --- |
| 构建和测试 | 两阶段共享 15 秒。准备阶段各有命令超时，未计入这 15 秒。剩余时间为零时拒绝启动。 |
| 单条命令 | GNU timeout 超时后给出 1 秒强制终止宽限。超时识别依赖退出码和 timeout 的诊断文本。 |
| 输出 | stdout、stderr 默认各保留 1 MiB，超出后继续排空管道并标记截断。下载命令按归档上限保留 5,000,000 字节。 |
| 沙盒进程 | prlimit 限制每进程 CPU 时间 35 秒、单文件 64 MiB、文件描述符 512，禁用 core dump。 |
| 沙盒临时空间 | 每次调用的 `/tmp` 使用 512 MiB tmpfs。绑定的 `/work` 和宿主缓存不受该容量约束。 |

### 结果发布与尚未覆盖的限制

当前在输出目录下暂存本轮日志、可选的 `modules.lock.json`、`results.json` 和 `index.html`。全部生成后再发布，普通重命名失败时尝试回滚。尚无逐目标检查点，外部强制中断不能保证得到本轮部分报告。

以下是后续设计，当前 CLI 尚未提供这些能力。

1. 由批次调度器和目标编排器分别持有可选预算，每次命令采用各层剩余时间与命令超时的最小值。单目标超限继续下一项，整批超限停止调度并发布已有结果。
2. 优先让操作系统限制工作区容量。Linux 可在外层挂载命名空间中为每个临时工作区创建限容 tmpfs，供各阶段共享。它会消耗内存或交换空间，仍需单独约束下载缓存、工具和报告。写满时内核可能只拒绝写入，不能据此假定进程已终止。
3. 资源中止应记录作用范围、阶段、限值和实际证据，未启动目标单列。后续评估 Podman 时，先验证上述工作区、网络和证据语义，再考虑增加后端。现有执行路径依赖 Linux 系统工具。

## 回归验证

```sh
moon fmt --check
moon check --target native
moon test --target native
moon build --target native
moon run --target native tools/smoke.mbtx -- "$(command -v moon)"
```

已有仅含真实模块的报告及其默认缓存时，可运行 [tools/modules.mbtx](../tools/modules.mbtx) 重放锁定名单并追加九个受控场景。该检查需要可用的回环网络，核对锁文件、各阶段、日志和计数。

```sh
moon run --target native tools/modules.mbtx -- "$(command -v moon)" run-exploration
```

# CakeEval 架构

CakeEval 使用一个 MoonBit Module `cyhan/cake-eval`，运行时包含 CLI、评测库和内部 Runner 三个 Package。[示例包](../src/examples) 仅在测试时调用评测库的公开 API。CLI 和评测器使用 Native 编译，当前被测目标使用 `wasm-gc`。运行命令见 [CLI 使用指南](../src/cmd/cake-eval/README.md)。

## 依赖与职责

```mermaid
flowchart TD
  CLI["cmd/cake-eval"] -->|名单临时挂载| Runner
  CLI --> Run["run.mbt · 输入、调度、发布"]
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

[固定演示](../src/cmd/cake-eval/README.md#复现固定演示)（`--suite mvp`）使用预先准备的缓存。`prepare` 生成可复用的源码树、工具和 `ready.json`，`run` 校验工具链与归档信息后使用该目录。两条路径最终共用 [evaluate.mbt](../src/evaluate.mbt) 和 [results.mbt](../src/results.mbt)。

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
| 构建和测试 | 与解析、下载、解压和工作区检查共享单目标时限，默认 5 分钟。准备阶段还保留各自较短的命令超时。 |
| 单条命令 | GNU timeout 超时后给出 1 秒强制终止宽限。超时识别依赖退出码和 timeout 的诊断文本。 |
| 输出 | stdout、stderr 默认各保留 1 MiB，超出后保留首尾并标记截断，以便解析末尾完整的测试统计。 |
| 归档下载 | 每个压缩 ZIP 上限 32 MiB（33,554,432 字节）。curl 和下载命令的输出捕获共用 [`ARCHIVE_BYTES`](../src/community.mbt)。`--modules` 下载超限时记录为 `fetch_error`。 |
| 沙盒进程 | prlimit 限制每进程 CPU 时间 300 秒、单文件 100 MiB、文件描述符 512，禁用 core dump。 |
| 沙盒临时空间 | 每次调用的 `/tmp` 使用 512 MiB tmpfs。绑定的 `/work` 和宿主缓存不受该容量约束。 |

### 两级预算与中止

[resources.mbt](../src/resources.mbt) 在 `run` 中创建批次预算，用单调时钟计算剩余时间。整批默认 1 小时，CLI 的 `--run-timeout unlimited` 对应库参数 `unlimited=true`。每个目标取单目标时限与整批剩余时间的较小值。CLI 的 `--target-timeout`（秒）和 `--target-disk-mib`（MiB）统一覆盖本轮单目标预算，库调用使用 `target_limits`。命令超时、沙盒进程限制和整批预算仍然生效。任务组取消覆盖并行下载和正在等待的子进程。独立的 `prepare` 和 `report` 命令不使用批次预算。

- 单目标按工作区实际占用计费，默认限 100 MiB，包含解压的依赖和构建产物。工作区外的归档缓存、共享工具和评测日志只计入整批新增占用，冷、热缓存使用相同的单目标预算。CLI 的 `--modules` 利用外层挂载命名空间创建限容 tmpfs，串行目标各自创建并清理独立子目录。内层 Bubblewrap 继续隔离各阶段。挂载失败时 CLI 停止。直接调用库、固定演示及受控样例使用目录监测。
- 整批预算取 10 GiB 和启动时可用空间的 90% 中较小者。输出、缓存和受控样例跨文件系统时，采用这些路径中最小的可用值。批次计入这些目录相对启动基线的新增分配量和当前独立工作区，清理后释放额度。沙盒命令独有的内存临时目录单独限容。
- Runner 用 `stat` 读取文件系统可用块，用 `du` 统计目录实际分配量。目标开始、结束以及运行中约每 250 ms 检查。跨目录总量属于软限制，采样间的短时增长可能超限。终止后的清理、主日志和报告发布不受评测计时器取消。
- 输出根目录的 `run.log` 独立追加，记录毫秒时间戳、预算、目标结果及停止原因。单项 `target_timeout`、`target_disk_limit` 结束当前项后继续。整批 `run_timeout`、`run_disk_limit` 停止调度，并将原因保存到 `Run.termination`。指令自身超时可单独记录为 `command_timeout`。

### 结果发布

每个目标的 `limits` 记录启动时生效的 `timeout_ms` 和工作区 `disk_bytes` 上限（含 tmpfs 容量约束）。`disk_peak_bytes` 取监测和阶段快照中的最大值，可能遗漏短时峰值。各阶段 `disk_bytes` 是结束时工作区的累计占用，`disk_delta_bytes` 是相对上个阶段的净变化，第一阶段以目标启动时为基准，清理文件时可为负。`log_bytes` 是实际保存的日志文件长度，包含日志头，截断后按保存内容计算。未运行或无法取得的统计为 `null`，旧报告允许缺少这些字段。

输出目录下暂存本轮阶段日志、可选的 `modules.lock.json`、`results.json` 和 `index.html`。受控中止时只发布已记录的目标及对应锁条目，看板标明整批中止，CLI 返回非零状态。普通重命名失败时尝试回滚。外部强制杀进程或宿主磁盘实际写满时，无法保证发布报告。

## 回归验证

```sh
moon fmt --check
moon fmt --check tools/*.mbtx
moon check --target native
moon test --target native
moon test --target native tools/downloads.mbtx
moon build --target native
moon run --target native tools/smoke.mbtx -- "$(command -v moon)"
moon run --target native tools/registry.mbtx
```

已有仅含真实模块的报告及其默认缓存时，可运行 [tools/modules.mbtx](../tools/modules.mbtx) 重放锁定名单并追加九个受控场景。该检查需要可用的回环网络，核对锁文件、各阶段、日志和计数。

```sh
moon run --target native tools/modules.mbtx -- "$(command -v moon)" run/community
```

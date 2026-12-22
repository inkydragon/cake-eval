# CakeEval 架构

`cyhan/cake-eval`  是一个 MoonBit Module。CLI 和评测库编译为 Native，被测目标使用 `wasm-gc`。
评测库的[可执行文档](../src/README.mbt.md) 通过黑盒测试验证公开 API。

## 依赖与职责

[CLI](../src/cmd/cake-eval/main.mbt) 解析参数，调用[评测库](../src/run.mbt)协调批次。
内部包共享[模型](../src/internal/model/model.mbt)，按数据流划分职责。各包的假设、参数和证据来源见[包内索引](../src/README.mbt.md#包内假设索引)。

```mermaid
flowchart LR
  Plan["plan · 输入与锁"] --> Run["run · 串行调度"]
  Env["environment · 探测和解析"] --> Run
  Policy["policy · 参数快照"] --> Env
  Run --> Prepare["prepare · 真实模块与工具"]
  Run --> Fixtures["fixtures · 固定演示与探针"]
  Prepare --> Collect
  Fixtures --> Collect
  Run --> Collect["collect · 命令采集"]
  Collect --> Budget["budget · 采样与取消"]
  Budget --> Runner
  Collect --> Runner["runner · 隔离执行"]
  Collect --> Store["store · 文件封存"]
  Run --> Store
  Store --> Raw["raw/"]
  Raw --> Replay["materialize · 读取证据与生成日志"]
  Replay --> Analysis["analysis · 纯判定"]
  Analysis --> Results["results.json"]
  Results --> Report["report · 看板和网站"]
```

[规划](../src/internal/plan/plan.mbt)确定目标顺序和锁约束。运行前写出 `plan.json` 和
`environment.json`。环境原始探测与命令输出分开存储，判定不访问当前机器。
每个目标的[原始数据](../src/internal/model/raw.mbt)都有独立目录和完成标记。
硬中断后可对已封存的目标[离线重分析](../src/analyze.mbt)，保留顺序并标记不完整，不会自动续跑。

[分析](../src/internal/analysis/README.mbt.md)按[数据契约](../src/internal/model/README.mbt.md)将每个目标的观测归入安装、编译和测试三个阶段，生成
`analysis/<id>.json`。[报告包](../src/internal/report/README.mbt.md)只读取分析结果，发布时额外读取允许公开的日志。
原始数据、模块锁、分析结果和网站的格式版本独立演进。

## 评测流程与结果边界

[真实名单](../src/module_run.mbt) 按输入顺序逐项评测。[准备流程](../src/internal/prepare/README.mbt.md)先锁定源码和依赖，工作区检查后再锁定预构建工具的发布资产。重跑时复验摘要。
固定演示借用预先准备的源码树和工具。两种路径共用[构建与测试流程](../src/evaluate.mbt)。

| 目标 | 结果粒度 |
| --- | --- |
| 真实模块 | 每个输入 Module 一行，汇总其自身 Package 的测试，排除依赖的测试 |
| 本地源码样本 | 每个受控 Package 一行 |
| 模拟注册表故障 | 每个场景按 Module 记录一行 |

结果模型用 `Package.scope` 表示评测粒度，用 `synthetic` 独立标记合成来源。
前置阶段失败时，未执行的后续阶段标为 `not_run`。单个目标失败通常不影响后续目标。

## 隔离与工作区

[Runner](../src/internal/runner/bubblewrap.mbt) 按阶段授予网络和文件访问权限。真实模块的隔离环境建立失败时停止执行。
宿主直接执行仅用于可信本地工具和受控样本。

| 阶段 | 隔离边界 |
| --- | --- |
| 版本解析、依赖解析、下载 | 允许联网，不挂载被测源码或可写宿主目录。宿主工具校验归档摘要 |
| 安装与工作区检查 | 离线解压，每次只允许写入当前成员目录和沙盒临时空间。检查成员身份并选择目标 Package |
| 构建与测试 | 分别启动离线沙盒，冻结依赖，工具目录只读。通过工作区共享构建产物，各自使用独立的临时目录 |

[工作区](../src/internal/runner/workspace.mbt) 的所有权决定清理方式。真实名单为每个目标创建临时工作区，退出或取消时清理。
固定演示借用缓存，保留构建产物。真实名单按目标隔离工具目录与解析状态，仅复用校验过的归档缓存。限容挂载和批次主日志仍串行使用。

## 资源预算与结果发布

[评测库](../src/batch.mbt)建立批次，[预算包](../src/internal/budget/README.mbt.md)负责采样和取消。每个目标的可用时间受自身时限和整批剩余时间共同约束。
单目标磁盘预算覆盖工作区，整批预算还计入缓存、输出及日志的新增占用。

CLI 评测真实名单时借助限容挂载约束工作区，直接调用库、固定演示及本地样本采用目录监测。
整批磁盘用量跨目录采样，短时峰值可能超限。

单目标超限时记录结果并继续。整批超限时停止调度，将原因写入独立追加的 `run.log` 和 `Run.termination`。
清理与发布不受评测计时器取消。原始证据和模块锁逐目标落盘。派生日志、分析结果和页面先暂存再发布，受控中止时仅发布已记录的目标。

## 静态网站

本地报告与发布版共用全量统计。发布版另选出异常目标，对命令、诊断和日志执行脱敏与筛选。
网站共享版本化的样式和脚本。每份报告使用评测开始时间和任务名标识，独立保存页面、元信息、目标列表、详情分片及允许公开的日志。
浏览器从目标列表生成分类和分页表格，按需加载详情。分类、统计和发布筛选仍由 MoonBit 完成。
首页和 JSON 索引由各报告的 `metadata.json` 重建，无需原始评测目录。

导出先在网站根目录暂存产物，校验后替换报告并更新索引。普通写入失败时尝试回滚。
同一网站只支持单进程写入，跨文件更新不保证断电或强制终止时的原子性。

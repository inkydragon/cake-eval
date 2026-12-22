# CakeEval 架构

CakeEval 将评测分为执行、判定和报告三个环节。执行留下原始证据，判定从证据生成结果，报告消费结果。
因此，修改判定规则后可以离线重分析，修改展示方式后可以直接重建报告。

`inkydragon/cake-eval` 是一个 MoonBit Module。[CLI](../src/cmd/cake-eval/README.md) 和
[评测库](../src/README.mbt.md) 默认运行在 Native 上，也支持通过 `moonrun` 运行 Wasm，当前被测后端为 `wasm-gc`。
库的根包协调批次，CLI 负责参数和运行环境设置，网站命令直接调用报告包。

## 数据流

下图的箭头表示数据流。评测库按计划串行调度目标，每个目标封存后立即分析，批次结束时汇总结果。

```mermaid
flowchart TD
  Plan["评测计划与环境快照"] --> Run["准备目标、执行命令、采集观测"]
  Run --> Raw["原始证据 raw/ · 逐目标封存"]
  Raw --> Analyze["读取证据、生成日志、判定结果"]
  Analyze --> Results["批次结果 results.json"]
  Analyze --> Logs["本地日志"]
  Results --> Local["本地完整报告"]
  Logs -->|仅引用| Local
  Results --> Site["静态网站"]
  Logs -->|筛选与脱敏| Site
```

[数据模型](../src/model/README.mbt.md)定义公开的输入和结果类型，由根包重新导出。
[原始观测](../src/internal/records/raw.mbt)和文件编解码保留在内部包。
原始证据、模块锁、分析结果和网站格式各自独立演进。各包的参数和假设见[包内索引](#包内假设索引)。

## 目标与执行边界

[规划包](../src/internal/plan/README.mbt.md)确定目标顺序、身份和锁定要求。
批次内按输入位置区分目标，同名条目可以重复。评测粒度与是否为合成样例分别记录。

| 目标 | 结果粒度与范围 |
| --- | --- |
| 真实模块 | 每个输入 Module 一条结果，只汇总根模块自身 Package 的测试。依赖可参与编译。 |
| 本地受控样本 | 每个 Package 一条结果，仅接受可信源码。 |
| 模拟注册表故障 | 每个场景按 Module 记录，由[受控场景包](../src/internal/fixtures/README.mbt.md)提供固定源码与注册表探针。 |

[真实名单的安装流程](../src/internal/prepare/README.mbt.md)负责准备源码、依赖和工具。
[执行器](../src/internal/runner/README.mbt.md)将联网获取与离线构建、测试隔离。
隔离建立失败时停止执行，不能回退到宿主。固定演示中的真实模块同样在沙盒中运行。

[评测策略](../src/internal/policy/README.mbt.md)提供默认参数，[预算包](../src/internal/budget/README.mbt.md)监测目标和批次的资源使用。
单目标失败或超限后继续调度，整批超限时停止调度并保留已有结果。
框架异常写入批次主日志。工作区清理失败只记录告警，不改变目标结论。

## 证据与判定

[环境探测](../src/internal/environment/README.mbt.md)记录批次使用的工具链和宿主环境。
[命令采集](../src/internal/collect/README.mbt.md)记录每个目标的命令、输出、任务事件与资源观测。
[存储包](../src/internal/store/README.mbt.md)按目标封存证据。若批次意外中断，离线重分析可读取已封存目标，
跳过未封存目标并标记批次不完整，不会自动续跑。

运行时和离线重分析共用同一条处理路径。评测库读取已封存的证据，生成派生日志。
[分析包](../src/internal/analysis/README.mbt.md)只处理传入的观测和输出，
不读取文件、探测当前环境或执行命令。它将操作归入安装、编译、测试三个阶段，分别记录失败位置、原因和目标结论。

## 重跑、重分析与发布

| 操作 | 输入与职责 |
| --- | --- |
| [锁定重跑](../src/cmd/cake-eval/README.md#锁定重跑) | 使用模块锁校验源码、依赖与工具，重新执行评测，生成新证据。 |
| [离线重分析](../src/cmd/cake-eval/README.md#离线重分析) | 从原始证据重新判定，在独立目录生成结果、日志和本地报告。 |
| [重建页面](../src/cmd/cake-eval/README.md#仅重建页面) | 读取已有结果，生成引用原有日志的本地页面。 |
| [导出网站](../src/cmd/cake-eval/README.md#生成静态报告网站) | 从已有结果和选定日志生成独立网站，保留原始评测目录。首页可从各份报告的元信息重建。 |

[报告包](../src/internal/report/README.mbt.md)负责统计、展示和发布筛选，不重新判定目标。
本地报告可直接打开，包含全部目标详情。网站通过 HTTP 按需加载异常目标详情，保留全量汇总。
原始证据只留在本地，公开前仍需人工检查导出内容。

## 包内假设索引

| 包 | 约束与依据 |
| --- | --- |
| [policy](../src/internal/policy/README.mbt.md) | 跨包默认值与预算优先级 |
| [budget](../src/internal/budget/README.mbt.md) | 墙钟时限、采样与中止 |
| [fixtures](../src/internal/fixtures/README.mbt.md) | 受控场景和信任边界 |
| [prepare](../src/internal/prepare/README.mbt.md) | 真实模块解析、校验与工作区准备 |
| [downloads](../src/internal/downloads/README.mbt.md) | 下载统计口径与评测名单过滤 |
| [plan](../src/internal/plan/README.mbt.md) | 目标选择、版本和依赖范围 |
| [environment](../src/internal/environment/README.mbt.md) | 工具链、主机及可选探测 |
| [runner](../src/internal/runner/README.mbt.md) | 隔离、网络和工作区权限 |
| [collect](../src/internal/collect/README.mbt.md) | 输出保留、事件及截断 |
| [store](../src/internal/store/README.mbt.md) | 封存、路径和重放 |
| [model](../src/model/README.mbt.md) | 公开输入、结果类型和阶段关系 |
| [records](../src/internal/records/raw.mbt) | 内部观测记录与文件编解码 |
| [analysis](../src/internal/analysis/README.mbt.md) | 任务归因与证据可信度 |
| [report](../src/internal/report/README.mbt.md) | 统计、日志和发布边界 |

## 设计参考

CakeEval 受 Julia 生态的 [PkgEval.jl](https://github.com/JuliaCI/PkgEval.jl)
及其 [每日评测报告](https://pkgeval-reports.julialang.org/) 启发，使用 MoonBit 独立实现。

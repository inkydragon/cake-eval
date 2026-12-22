# 数据契约

`inkydragon/cake-eval/model` 定义[评测输入](input.mbt)、[结果](model.mbt)和[策略快照](snapshot.mbt)。
根包重新导出这些类型。调用 `run` 和读取结果时只需导入 `inkydragon/cake-eval`。

[原始观测](../internal/records/raw.mbt)保存执行时收集的证据。[分析结果](model.mbt)保存由证据推导出的阶段、原因和结论。
两者独立版本化。[内部解码器](../internal/records/codec.mbt) 只接受格式 2 的 `results.json`。网站导出的字段和格式见[报告包](../internal/report/README.mbt.md)。

## 阶段与子阶段

每个目标的 `stages` 固定按安装、编译、测试排列。未执行的阶段标记为 `not_run`。
`steps` 只列出有证据的操作。空数组不能证明所有步骤都已通过。

[StageKind::allows](kinds.mbt) 定义下列合法组合。路径由父阶段和子步骤各自的 `name` 组成。
`prebuild` 和 `compile` 在编译与测试中复用，读取时必须保留父阶段。表格顺序不表示任务执行顺序。

| 阶段路径 | 定位范围 |
| --- | --- |
| `install/resolve` | 根模块、请求版本、注册表元数据 |
| `install/dependencies` | 模块依赖图、版本选择、不可用来源 |
| `install/fetch` | 归档下载、缓存读写、完整性校验 |
| `install/extract` | 归档格式、文件写入、成员目录 |
| `install/workspace` | 成员清单、锁定身份、根模块选包 |
| `install/tools` | 发现工具请求、解析版本、获取并校验发布资产 |
| `build/plan` | 目标选择、后端约束、构建图生成 |
| `build/prebuild` | 生成规则、输入输出、工具调用 |
| `build/compile` | 源码、类型、外部代码编译 |
| `build/link` | 中间产物、符号、外部库、可执行文件 |
| `test/prebuild` | 测试编译触发的生成规则 |
| `test/compile` | 测试元数据、驱动、测试代码和链接 |
| `test/execute` | 运行器启动、进程异常、用例失败 |
| `test/collect` | 测试事件、摘要解析、计数一致性 |

## 如何读取一次失败

- `outcome` 是整个目标的结论。一个目标只统计一次，即使有多个任务失败。
- `status` 描述阶段、步骤或任务的状态。`passed`、`failed`、`skipped`、`not_run` 和 `unknown`
  分别表示通过、失败、明确跳过、未运行和证据不足。例如测试命令成功但没有用例时，阶段为 `passed`，目标为 `no_tests`。
- `reason.code` 表示原因，`source` 标明依据，`subject` 可指明工具、依赖或输入。
  能定位的原因保存在步骤上，否则保存在父阶段。未映射的 Moon 动作在阶段的 `actions` 中保留原名。
- 阶段之间触发的资源限制由 `termination` 记录，不增加阶段。具体归因见[判定规则](../internal/analysis/README.mbt.md)。

## 计量边界

`record` 保存命令、时间、诊断和资源观测。安装阶段汇总串行步骤耗时，编译和测试记录各自命令的墙钟时间。
父阶段耗时已包含子步骤，不能再累加并行任务的耗时。共享日志的路径与大小只记在持有日志的层级。

字节数使用 JSON 数字。未观测的可选字段省略，零表示实测为零。
`disk_bytes` 表示结束时工作区占用，`disk_delta_bytes` 表示净增量，清理文件时可能为负。
目标的 `disk_peak_bytes` 是采样峰值，可能遗漏短时峰值。

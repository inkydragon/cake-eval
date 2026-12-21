# Changelog

## [Unreleased]

- `site` 新增 `site export` 和 `site index`，支持导出异常详情、按阶段和大小筛选日志、脱敏并生成静态报告首页。
- `results` 按安装、编译、测试组织步骤、任务和原因。结果和网站元信息升级到格式 2。
- `prepare` 真实名单按清单准备 moonx 发布资产，支持同一工作区使用多个版本。模块锁升级到格式 3，旧锁需从原始名单重新生成。
- `cli` 逐目标封存原始证据，新增 `analyze` 离线重分析，保留原批次的环境与评测参数。每次评测需使用新的输出目录。

- `cli` 内置样本和本地名单从 `examples/` 移至 `fixtures/`，使用 `--package` 或 `--list` 时请更新路径。
- `cli` 新增 `--target-timeout`（秒）和 `--target-disk-mib`（MiB），统一设置每个目标的时限和工作区容量。
- `results` 记录实际生效的预算、磁盘占用观测峰值，以及各阶段的累计占用、净增量和日志大小。

## [0.2.0] - 2026-12-20

### Changed

- `report` 将资源超限、后端不支持和环境错误单独统计，从失败总数中排除。
- `runner` 单目标磁盘预算仅计算工作区占用，共享缓存、工具和日志的新增占用只计入整批预算。
- `download` 单个模块归档的下载上限从 5 MB 提高到 32 MiB。
- `tools` 下载统计的默认输出路径从 `downloads.csv` 改为 `run/downloads.csv`。

### Fixed

- `runner` 保留长日志末尾的测试摘要，避免将通过误判为执行错误。
- `results` 修正不支持的测试用例计数，并识别多个包均不支持目标后端的情况。
- `modules` 资源超限时保留已选版本、已解析的依赖和阶段记录。
- `modules` 解压时排除归档自带的 `moon.work`，避免干扰依赖解析。
- `package` 补齐发布包中缺失的内置样例。

## [0.1.0] - 2026-12-20

首个 MVP 版本。

- `eval` 使用指定的 MoonBit 工具链，在隔离环境中批量编译和测试 Mooncakes 模块。
- `modules` 支持指定模块版本、锁定依赖和按锁定名单重跑。
- `runner` 支持单目标和整批的时间与磁盘限制。
- `report` 生成离线 HTML 看板、结构化结果和阶段日志。
- `tools` 导出 Mooncakes 下载统计并生成评测名单。

[Unreleased]: https://github.com/inkydragon/cake-eval/compare/v0.2.0...dev
[0.2.0]: https://github.com/inkydragon/cake-eval/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/inkydragon/cake-eval/tree/v0.1.0

# Changelog

## [Unreleased]

## [0.5.0] - 2026-12-22

### Added

- `cli` 支持用 `moonx` 免安装运行 CakeEval，也可用 `moonrun` 启动 Wasm 构建。默认后端仍为 Native，被测模块仍使用 `wasm-gc`。
- `docs` 补充用 `moonx` 生成周榜 Top 10 名单并评测的完整示例。
- `ci` Linux 回归覆盖 Native 和 Wasm，并断网检查 `moonx` 启动与报告重建。

### Fixed

- `analysis` 修复命令退出与磁盘检查同时发生时，磁盘超限可能被误报为普通命令失败的问题。
- `download` 修复 `curl` 重试时残留的响应内容导致模块归档摘要校验或下载榜解析失败的问题。

候选版本变更见 [0.5.0-rc.1]。

## [0.4.0] - 2026-12-22

### 升级提示

- `module` 模块名由 `cyhan/cake-eval` 改为 `inkydragon/cake-eval`。请同步更新 `moon.mod` 依赖和 `moon.pkg` 导入路径。
- `site` 静态网站仅支持格式 3。请导出到新目录，连同共享资源和 JSON 分片一起部署。浏览网站需要 HTTP 和 JavaScript，本地完整报告仍可直接打开。

### Added

- `cli` 新增 `cake-eval downloads`，替代独立下载脚本。默认导出近七天下载榜 CSV，加 `--top 10 --modules run/top.json` 可从前 10 名生成固定版本评测名单。
- `cli` 新增 `cake-eval --version`，命令帮助提供生成名单、评测和锁定重跑的示例。
- `site` 异常目标每页显示 100 项，支持跨页搜索、筛选和从失败分类跳转到目标详情。
- `site` 新增 `site export --log-stages`，可按安装、编译、测试阶段筛选日志。报告元数据记录生效的筛选策略。
- `ci` Ubuntu 运行完整回归测试，macOS 和 Windows 检查 Native 构建、可移植模块和下游 API。完整评测仍需 Linux 或 WSL2。

### Changed

- `cli` `cake-eval run` 默认从 `PATH` 查找 `moon`，仍可用 `--toolchain` 指定被测工具链。
- `site` 按需加载详情，按阶段汇总成功任务。导出日志中的 Moon 构建任务事件仅保留失败项及其位置。
- `site` 单份日志默认上限从 1 MiB 提高到 2 MiB。清单不兼容和后端不支持默认只显示诊断，可用 `--include-incompatible` 附带日志。
- `docs` GitHub 和 Mooncakes 首页提供周榜 Top 10 快速开始。CLI 指南补充 Ubuntu 依赖安装、沙盒检查和评测成本估算。

### Fixed

- `api` 根包重新导出公开模型类型，修复下游模块无法构造评测输入或读取结果字段的问题。
- `plan` 按 POSIX 规则解析沙盒内的包路径，修复 Windows 路径分隔符导致的误判，并拒绝越出模块根目录的路径。
- `cli` 缺少 `fixtures/` 时，样例命令会提示切换到可信的仓库根目录，或改用 `--modules` 评测真实模块。
- `docs` 修复 Mooncakes 包文档中的失效链接，避免跳转到中文显示异常的原始 Markdown 文件。

候选版本变更见 [0.4.0-rc.1] 和 [0.4.0-rc.2]。

## [0.3.0] - 2026-12-22

### Added

- `cli` 新增 `analyze`，可用原始证据离线重分析。批次中断后仍可恢复已封存目标的结果。
- `cli` 新增 `--target-timeout`（秒）和 `--target-disk-mib`（MiB）。MoonBit API 可用 `target_limits()` 设置 `run` 的 `limits` 参数。
- `results` 记录工具链与环境快照、实际生效的预算、工作区占用峰值，以及各阶段的累计占用、净增量和日志大小。
- `site` 新增 `site export` 和 `site index`，生成静态报告和历史首页。发布版保留全量汇总和异常详情，默认仅附上脱敏前后均小于 1 MiB 的失败阶段日志。

### Changed

- `results` 评测结果和网站元数据升级到格式 2。安装、编译、测试下分列子步骤、Moon 任务和失败原因，编译和测试均可定位预构建失败。MoonBit API 的阶段、状态和结论改用枚举。
- `prepare` 真实名单自动识别清单中显式声明的 `moonx` 工具，锁定发布版 Wasm 的版本和摘要，支持同一工作区使用多个版本。模块锁升级到格式 3，旧锁需从原始名单重新生成。
- `cli` 每次评测需使用新的输出目录。保留 `raw/` 才能离线重分析。
- `cli` 内置样本和本地名单从 `examples/` 移至 `fixtures/`，使用 `--package` 或 `--list` 时请更新路径。
- `runner` 沙盒内单文件写入上限改为单目标工作区预算的 60%。

### Fixed

- `runner` 临时目录清理失败时记录告警并继续评测，保留原目标结论。框架告警和致命错误写入 `run.log`。
- `analysis` 识别依赖图和 `extern` 声明导致的后端不兼容，区分目标模块与依赖模块的清单错误。
- `analysis` 日志截断时为后续任务失败事件预留空间，资源超限时保留中断的安装步骤和终止原因。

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

[Unreleased]: https://github.com/inkydragon/cake-eval/compare/v0.5.0...main
[0.5.0]: https://github.com/inkydragon/cake-eval/compare/v0.4.0...v0.5.0
[0.5.0-rc.1]: https://github.com/inkydragon/cake-eval/compare/v0.4.0...v0.5.0-rc.1
[0.4.0]: https://github.com/inkydragon/cake-eval/compare/v0.3.0...v0.4.0
[0.4.0-rc.2]: https://github.com/inkydragon/cake-eval/compare/v0.4.0-rc.1...v0.4.0-rc.2
[0.4.0-rc.1]: https://github.com/inkydragon/cake-eval/compare/v0.3.0...v0.4.0-rc.1
[0.3.0]: https://github.com/inkydragon/cake-eval/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/inkydragon/cake-eval/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/inkydragon/cake-eval/tree/v0.1.0

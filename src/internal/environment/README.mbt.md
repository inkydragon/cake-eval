# 环境快照

批次开始时采集指定工具链的 `moon version --all` 输出、同一安装目录的
`lib/core/moon.mod`、`uname -srm` 和沙盒工具版本。仅探测白名单，保留原始响应。
解析时按组件名读取版本，不依赖输出顺序。core 来自清单声明，不代表源码树的内容摘要。
参见 [Moon 的版本命令](https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/moon/src/cli/version.rs)
及 [core 注入逻辑](https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/mooncake/src/pkg/prepare.rs#L39-L73)。

缺少必需的 Moon 组件时停止。可选探测失败时字段留空。每个命令的实际参数和生效预算以其执行记录为准。

[探测清单](environment.mbt)同时用于采集与解析，包含隔离、下载、校验、清单扫描和测量所用的系统命令。
主机信息单独保存，工具版本只取首行。报告中的版本用于追溯，不据此限制可运行的版本。

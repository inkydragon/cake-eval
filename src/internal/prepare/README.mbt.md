# 真实名单的安装

每个目标拥有独立的解析缓存和临时目录。跨目标仅复用按摘要命名、读取时复验的归档。
注册表选择版本，依赖图决定成员。解析中断时保留未完成标记，依赖解析完成后先落锁再下载。
解包忽略上游工作区清单，由评测器生成成员列表，随后用 moon tree 校验。
安装结束只返回编译和测试需要的参数，失败时保留已收集的命令和错误。

[工具发现](discovery.mbt)在隔离环境只读扫描两种 Package 清单。仅识别同一行内显式写出的
`command: "moonx owner/module[/package][@version] ..."`，按请求去重。
静态声明可能只属于未选中的 Package，不能据此断言工具已执行。本地脚本与动态命令由沙盒中的工具链处理。

[工具准备](tools.mbt)沿用 [Moon 的发布地址和 SHA-256 校验规则](https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/mooncake/src/registry/client.rs#L449-L498)。
省略版本时用指定工具链的 moon view 结果。首次获取信任同一注册表的摘要，锁定后按原摘要复验。
源 ZIP 与发布版 Wasm 各自受单次下载上限约束。已验证资产按
[moonx 缓存布局](https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/moonutil/src/moon_dir.rs#L100-L134)
只读挂载，实际执行交给指定工具链的 moonx。摘要地址返回 404 时，仅在调用该工具时报告不支持。
超时、传输失败或摘要不符在安装阶段报告。不会修改真实名单内的构建规则或回退到源码自举。

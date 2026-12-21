# 原始证据

[准备流程](../prepare/install.mbt)直接记录安装步骤和工作区成员。
[模块图][tree]和实际命令参数保留在各自命令的输出与元信息中。
每个目标使用独立的命令编号。并行获取归档时，按编号关联开始、结束或取消事件，
不能按日志相邻行或完成顺序配对。硬中断可能只留下开始事件。

- `raw/targets/<id>/commands/<n>.json` 记录逻辑参数、沙盒上下文、时限、耗时和退出码。
  `.stdout`、`.stderr` 分别最多采集 1 MiB，超出时保留首尾和截断标记。
  二进制归档仍限 32 MiB，单独校验和缓存，仅记录大小与摘要，不复制到输出流。
- [沙盒](../runner/bubblewrap.mbt)启用 n2 任务日志，过滤一般调试信息。
  [管道采集](../runner/process.mbt)在首尾截断前另存 `.tasks`，每条至多 64 KiB，
  每命令至多 1 MiB，其中最后 256 KiB 预留给失败与预构建事件。三种截断分别标记。
- `lock.json` 保存选择的源码、依赖和已校验的发布版工具 Wasm 版本及摘要。
  [moonx][moonx] 适配器、阶段脚本和固定演示的生成器 Wasm 在挂载前记录实际文件摘要到 `tools.json`。
  固定演示的归档清单在 `raw/environment/archives.json`。
- `complete.json` 最后写入，记录命令范围、磁盘采样、包源请求和资源终止信息。
  原始文件包含本机路径和未脱敏输出，只用于本地分析。

[tree]: https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/moon/src/cli/tree.rs#L141-L177
[moonx]: https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/docs/dev/reference/moonx.md

安装时 `unavailable_tools` 记录当前适配器无法提供的工具请求。工具未被使用时，这项观测不影响结论。

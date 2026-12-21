# CakeEval 工具

从仓库根目录运行。每个脚本都支持在 `--` 后传入 `--help`。

| 工具 | 用途 |
| --- | --- |
| [downloads.mbtx](downloads.mbtx) | 从 Mooncakes 导出下载统计 CSV，可同时生成固定版本的评测名单。 |
| [tests/cli.mbtx](tests/cli.mbtx) | 检查 CLI 参数、九个受控场景、回环包源和报告重建。用 `--mvp run/mvp` 额外核对固定演示。 |
| [tests/replay.mbtx](tests/replay.mbtx) | 默认离线重分析已有批次，逐字节比较结果和日志。 |
| [tests/report.mbtx](tests/report.mbtx) | 在临时目录验证站点导出、索引和日志。可追加 Chromium 路径，检查本地报告、发布页和首页的交互与布局。 |

```sh
moon run --target native tools/downloads.mbtx -- --help

moon build --target native
moon run --target native tools/tests/cli.mbtx -- "$(command -v moon)"
moon run --target native tools/tests/replay.mbtx -- run/top
moon run --target native tools/tests/report.mbtx -- run/top
```

`run/top` 指[已有的本地评测目录](../src/cmd/cake-eval/README.md#从下载榜生成名单)。
仅当需要实跑整份真实模块锁时，给重放脚本追加 `--rerun "$(command -v moon)"`。
该检查要求默认缓存完整。缺失资源可能触发下载，检测到联网命令后验证会失败。

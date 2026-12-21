# CakeEval 工具

评测、离线重分析和报告重建请使用 [CakeEval CLI](../src/cmd/cake-eval/README.md)。
要生成可保留的[静态报告网站](../src/cmd/cake-eval/README.md#生成静态报告网站)，用 `cake-eval site export` 导出报告，
用 `cake-eval site index` 重建已有网站的首页和索引。两条命令都只写本地文件。

以下脚本从仓库根目录运行，在 `--` 后传入 `--help` 查看参数。

## 下载统计

[downloads.mbtx](downloads.mbtx) 独立查询 Mooncakes，导出下载统计 CSV，可同时生成固定版本的评测名单。
参见[从下载榜生成名单](../src/cmd/cake-eval/README.md#从下载榜生成名单)。

```sh
moon run --target native tools/downloads.mbtx -- --help
```

## 开发验证

先构建 Native CLI。验证脚本使用临时目录，结束后清理，已有报告和网站保持不变。

| 工具 | 用途 |
| --- | --- |
| [tests/cli.mbtx](tests/cli.mbtx) | 检查 CLI 参数、九个受控场景、回环包源和报告重建。用 `--mvp run/mvp` 额外核对固定演示。 |
| [tests/replay.mbtx](tests/replay.mbtx) | 默认离线重分析已有批次，逐字节比较结果和日志。 |
| [tests/report.mbtx](tests/report.mbtx) | 在临时目录验证站点导出、索引和日志。可追加 Chromium 路径，检查本地报告、发布页和首页的交互与布局。 |

```sh
moon build --target native
moon run --target native tools/tests/cli.mbtx -- "$(command -v moon)"
moon run --target native tools/tests/replay.mbtx -- run/top
moon run --target native tools/tests/report.mbtx -- run/top
```

`run/top` 是上面下载榜示例生成的完整评测目录。离线比对需要保留原始证据、结果和日志。
仅当需要实跑整份真实模块锁时，给重放脚本追加 `--rerun "$(command -v moon)"`。
该检查要求默认缓存完整。缺失资源可能触发下载，检测到联网命令后验证会失败。

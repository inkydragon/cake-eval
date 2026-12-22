# CakeEval 工具

评测、离线重分析和报告重建请使用 [CakeEval CLI](../src/cmd/cake-eval/README.md)。
要生成可保留的[静态报告网站](../src/cmd/cake-eval/README.md#生成静态报告网站)，用 `cake-eval site export` 导出报告，
用 `cake-eval site index` 重建已有网站的首页和索引。两条命令都只写本地文件。

以下脚本从仓库根目录运行，在 `--` 后传入 `--help` 查看参数。

## 下载统计

[downloads.mbtx](downloads.mbtx) 独立查询 Mooncakes，导出下载统计 CSV，可同时生成固定版本的评测名单。
默认导出近七天的全部模块。以下示例取前十名，CSV 保留原排名。JSON 名单排除已撤回的版本、带 `mooncakes-test` 标签的模块和非 ASCII 模块名，不递补。

```sh
moon run --target native tools/downloads.mbtx -- --help
moon run --target native tools/downloads.mbtx -- \
  --top 10 --out run/top.csv --modules run/top.json
```

检查 `run/top.json` 后，按[真实模块评测](../src/cmd/cake-eval/README.md#评测真实模块)的环境要求运行评测。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --modules run/top.json --toolchain "$(command -v moon)" --out run/top
```

## 开发验证

[独立下游模块](tests/consumer/)通过局部 `moon.work` 引用当前仓库，只导入 CakeEval 根包。
它通过符号链接复用库的文档测试和受控样例，检查跨模块构造输入、读取结果和离线重分析。
从仓库根目录单独运行，不需要先发布。

```sh
moon -C tools/tests/consumer test --target native .
```

以下验证脚本需要先构建 Native CLI。脚本使用临时目录，结束后清理，已有报告和网站保持不变。

| 工具 | 用途 |
| --- | --- |
| [tests/cli.mbtx](tests/cli.mbtx) | 检查 CLI 参数、九个受控场景、回环包源和报告重建。需要本机回环网络。 |
| [tests/replay.mbtx](tests/replay.mbtx) | 默认离线重分析已有批次，逐字节比较结果和日志。 |
| [tests/report.mbtx](tests/report.mbtx) | 在临时目录验证站点导出、索引和日志。可追加 Chromium 路径，通过文件打开本地报告，通过临时回环 HTTP 服务检查网站分页、详情加载、重试及首页布局。 |

```sh
moon build --target native
moon run --target native tools/tests/cli.mbtx -- "$(command -v moon)"
moon run --target native tools/tests/replay.mbtx -- run/top
moon run --target native tools/tests/report.mbtx -- run/top
```

已有[固定演示](../src/cmd/cake-eval/README.md#固定演示)时，可在运行受控场景的同时核对演示版本、测试计数和合成场景。

```sh
moon run --target native tools/tests/cli.mbtx -- "$(command -v moon)" --mvp run/mvp
```

`run/top` 是上面下载榜示例生成的完整评测目录。离线比对需要保留原始证据、结果和日志。
仅当需要实跑整份真实模块锁时，给重放脚本追加 `--rerun "$(command -v moon)"`。
该检查要求默认缓存完整。缺失资源可能触发下载，检测到联网命令后验证会失败。

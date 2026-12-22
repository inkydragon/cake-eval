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

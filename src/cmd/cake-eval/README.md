# CakeEval CLI

在 Linux 或 WSL2 的项目根目录执行。需要 MoonBit 工具链（含 core 和 moonrun）、C 编译器和 GNU coreutils。
`--toolchain` 可换成另一套可信工具链的绝对路径。

```sh
moon version --all
moon run --target native src/cmd/cake-eval -- run --help
```

## 验证本地评测

用内置样本评测单个 Package，保留报告。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --package fixtures/ok --toolchain "$(command -v moon)" --out run/one
```

`--package` 和 `--list` 只接受仓库内预设的可信样本。[最小名单](../../../fixtures/demo.json) 有三个目标，
[扩展名单](../../../fixtures/extended.json) 还包含无测试、全部跳过和测试编译失败。
要加上获取、依赖解析和安装失败三个场景，运行受控套件。临时包源需要本机回环网络。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --suite controlled --toolchain "$(command -v moon)" --out run/controlled
```

要自动核对九个目标及包源请求，先执行 `moon build --target native`，再运行 [CLI 验证脚本](../../../tools/README.md)。

## 查看与重建报告

打开输出目录中的 `index.html`，按来源或结论筛选，展开目标查看日志。
单个目标失败仍可生成报告。整批中止会返回非零退出码，请检查 `run.log` 中的停止原因。
每次 `run` 使用新的目录，已有 `raw/` 时拒绝覆盖。

### 离线重分析

规则变化后，直接用原始证据重新判定。无需原工作区、被测工具链或网络。
`--out` 必须是输入目录外的新目录。目标执行中断时只分析已封存的目标，并在报告中标记不完整。

```sh
moon run --target native src/cmd/cake-eval -- analyze \
  --input run/one --out run/reanalyzed
```

`analyze` 生成新的 `analysis/`、`environment.json`、`results.json`、日志和页面。
重新评测请使用[锁定名单](#锁定重跑)。

### 仅重建页面

以下命令使用上面单包评测保存的结果，无需重新编译被测包。

```sh
moon run --target native src/cmd/cake-eval -- report \
  --input run/one/results.json --out run/rebuilt
```

重建页面的日志链接仍指向原目录。原始证据包含未脱敏输出，公开分享请使用下方的静态网站导出。

## 评测真实模块

真实模块还需要 Bubblewrap、util-linux（prlimit、unshare、mount、setpriv）、
Bash、curl、CA 证书、unzip、find 和 sed。内核须允许非特权用户命名空间。

下面的名单混合了两种写法。`owner/module` 由被测工具链的
`moon view --json` 选择版本，`owner/module@1.2.3` 固定版本。
名单按输入顺序执行，保留重复项，不接受版本范围、Git 地址或本地路径。

```sh
mkdir -p run
cat > run/modules.json <<'EOF'
[
  "moonbit-community/prettyprinter",
  "moonbitlang/lexer@0.4.5"
]
EOF

moon run --target native src/cmd/cake-eval -- run \
  --modules run/modules.json --toolchain "$(command -v moon)" --out run/community
```

首次解析需要联网，无需执行 `prepare`。CakeEval 解析常规注册表依赖，在断网沙盒中用
`wasm-gc` 构建和测试。依赖的测试不计入目标。打开 `run/community/index.html`，
从阶段日志排查缺少构建工具或后端不兼容等问题。

## 锁定重跑

上一步的 `modules.lock.json` 使用格式 3，记录模块与依赖的精确版本、源码 ZIP 摘要，以及
[可识别的 moonx 请求](../../internal/prepare/README.mbt.md)对应的版本与 Wasm 摘要。旧锁请从原始名单重新生成。
完成工具扫描且缓存完整时可以离线重跑。缺失的文件需联网下载，工具摘要不符时停止该目标。
未成功解析的目标请用原始名单重试。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --modules run/community/modules.lock.json --toolchain "$(command -v moon)" --out run/replay
```

复现原环境还需核对工具链和资源设置。例如排查磁盘超限时，可对本轮所有目标放宽工作区和时间预算。
`unlimited` 只取消整批时限，其他[资源限制](#资源限制与中止)仍生效。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --modules run/community/modules.lock.json --toolchain "$(command -v moon)" \
  --target-disk-mib 512 --target-timeout 600 --run-timeout unlimited --out run/retry
```

要在同一份报告中追加九个受控场景，可给 `--modules` 命令加上 `--include-synthetic`，需要回环网络。

## 资源限制与中止

单目标时限和工作区上限见 `run --help`。排查超限时还需注意以下约束。

- 单个压缩归档最多 32 MiB，下载超限记为 `fetch_error`。调高工作区上限不会改变下载限制。
- 整批磁盘预算取 10 GiB 和启动时可用空间的 90% 中较小者。涉及多个文件系统时按最小可用空间计算。
- `target_timeout` 或 `target_disk_limit` 只结束当前目标。`run_timeout` 或 `run_disk_limit` 停止整批评测，原因见 `run.log`。

查看 `results.json` 时，`disk_peak_bytes` 是观测到的工作区峰值。
各阶段和步骤的 `record.disk_bytes` 为结束时占用，`disk_delta_bytes` 为相对上一阶段的净变化（首阶段以目标启动时为基准），
`log_bytes` 为实际保存的日志大小。未取得的统计省略。

## 从下载榜生成名单

按近七天下载量取前十名。名单会过滤部分条目且不递补，先检查 `run/top.json` 再运行评测。CSV 留在本地。

```sh
moon run --target native tools/downloads.mbtx -- --help
moon run --target native tools/downloads.mbtx -- \
  --top 10 --out run/top.csv --modules run/top.json
```

```sh
moon run --target native src/cmd/cake-eval -- run \
  --modules run/top.json --toolchain "$(command -v moon)" --out run/top
```

## 复现固定演示

固定演示合并真实模块和九个受控场景，需要回环网络。使用 [CLI 验证脚本](../../../tools/tests/cli.mbtx) 核对固定版本、测试计数和合成场景。

```sh
moon run --target native src/cmd/cake-eval -- prepare \
  --suite mvp --toolchain "$(command -v moon)"
moon run --target native src/cmd/cake-eval -- run \
  --suite mvp --toolchain "$(command -v moon)" --out run/mvp
moon build --target native
moon run --target native tools/tests/cli.mbtx -- "$(command -v moon)" --mvp run/mvp
```

热缓存重跑只需执行 `run` 并换一个输出目录。更新工具链后重新执行 `prepare`。
使用自定义缓存时，两条命令需指定相同的 `--cache` 路径。
要清理本地样本的构建产物，可执行 `for dir in fixtures/*/; do moon -C "$dir" clean; done`。
清空项目根目录的 `_build` 还会移除默认归档缓存和 CLI。

## 生成静态报告网站

使用[快速开始](../../../README.md#快速开始)生成的报告，在本地预览发布效果。

```sh
moon run --target native src/cmd/cake-eval -- site export \
  --input run/demo --out run/preview --name demo
```

打开 `run/preview/index.html`。首页按评测开始时间倒序排列，真实模块通过率不计合成样例。
每份报告保留全部目标的汇总统计，详情仅展示异常目标。默认仅附上脱敏前后都小于 1 MiB 的失败阶段日志。
导出会移除原始命令、编译诊断中的源码片段及已知本机路径，无法安全处理的日志会省略。
第三方输出仍可能包含敏感信息，上传前请人工核对网站目录。

将 `--out` 换成独立的静态网站目录（例如指向报告仓库的 `site/`），可连续导出多次评测。
相同评测开始时间与任务名会生成相同 ID，确认替换时使用 `--overwrite`。同一网站请勿并发写入。
手动移除或迁入整份报告目录后，可从元信息重建首页与 `reports.json`。

```sh
moon run --target native src/cmd/cake-eval -- site export --help
moon run --target native src/cmd/cake-eval -- site index --out run/preview
```

两个命令仅写入本地文件。要验证已有报告的导出和浏览器交互，先执行 `moon build --target native`，
再运行 [报告验证脚本](../../../tools/tests/report.mbtx)，用 `--help` 查看参数。

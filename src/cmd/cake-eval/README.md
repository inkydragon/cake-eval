# CakeEval CLI

在 Linux 或 WSL2 的仓库根目录运行。需要 MoonBit 工具链（含 core 和 moonrun）、C 编译器和 GNU coreutils。
`run --toolchain` 指向被测工具链的 `moon` 可执行文件，可与构建 CakeEval 的工具链不同。

| 目的 | 命令 | 输入 |
| --- | --- | --- |
| 导出下载榜和固定版本名单 | [`downloads`](#下载统计) | Mooncakes 在线接口 |
| 运行评测 | [`run`](#评测本地样本) | 内置样本、[真实模块名单](#评测真实模块)或[模块锁](#锁定重跑) |
| 用新规则重新判定 | [`analyze`](#离线重分析) | 保留 `raw/` 的评测目录 |
| 仅重建离线看板 | [`report`](#仅重建页面) | `results.json` |
| 导出静态报告并更新首页 | [`site export`](#生成静态报告网站) | 包含结果和日志的评测目录 |
| 重建网站首页和索引 | [`site index`](#生成静态报告网站) | 已导出报告的网站目录 |
| 准备固定演示 | [`prepare`](#固定演示) | `--suite mvp` |

每次 `run` 请使用新的输出目录，已有 `raw/` 时会拒绝覆盖。打开输出目录的 `index.html` 查看结果和日志。
单个目标失败仍可生成报告。整批因超限中止时命令返回非零退出码，停止原因写入 `run.log`。

主日志中，`RESULT` 记录目标结论，`STOP` 记录资源限制或命令超时。
`FRAMEWORK WARN` 记录清理失败、补采磁盘占用失败等框架告警。清理告警不改变目标结论，也不中止后续调度。
`FRAMEWORK ERROR` 记录阻止批次完成的框架错误，例如无法写入证据或发布报告。

## 评测本地样本

```sh
moon run --target native src/cmd/cake-eval -- run \
  --package fixtures/ok --toolchain "$(command -v moon)" --out run/one

moon run --target native src/cmd/cake-eval -- run \
  --list fixtures/demo.json --toolchain "$(command -v moon)" --out run/demo
```

`--package` 和 `--list` 只接受仓库内预设的可信样本。名单中的路径相对名单文件所在目录解析。
[最小名单](../../../fixtures/demo.json) 有三个目标，[扩展名单](../../../fixtures/extended.json) 还覆盖无测试、全部跳过和测试编译失败。
运行以下命令可再覆盖获取、依赖解析和安装失败，共九个场景。临时包源需要本机回环网络。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --suite controlled --toolchain "$(command -v moon)" --out run/controlled
```

## 下载统计

`downloads` 通过 curl 查询 Mooncakes。默认将近七天榜单导出到 `run/downloads.csv`。
加 `--modules` 可同时生成供 `run --modules` 使用的固定版本名单。

```sh
moon run --target native src/cmd/cake-eval -- downloads \
  --top 10 --out run/top.csv --modules run/top.json
```

CSV 保留原始排名。JSON 按相同顺序排除已撤回、标记为 `mooncakes-test` 和名称或版本不合法的模块，不递补。
下载量按 Module 汇总，版本取查询时的展示版本。若注册表总数与完整榜单行数不同，命令会提示差异，只导出榜单记录。
累计下载量使用 `--metric total`，最多 100 名。

检查名单后可运行[真实模块评测](#评测真实模块)。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --modules run/top.json --toolchain "$(command -v moon)" --out run/top
```

## 评测真实模块

真实模块使用[断网构建沙盒](../../internal/runner/README.mbt.md)。需要 Bubblewrap、util-linux（prlimit、unshare、mount、setpriv）、
Bash、curl、CA 证书、unzip、find、sed 和 getconf。内核须允许非特权用户命名空间。
使用 `moonx` 的预构建规则还需要被测工具链提供该命令。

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

首次解析需要联网，无需执行 `prepare`。CakeEval 解析常规注册表依赖，用 `wasm-gc` 构建和测试。
每个 Module 汇总自身 Package 的测试，排除依赖的测试。加上 `--include-synthetic` 可在同一份报告中追加九个受控场景，需要回环网络。
也可以[从下载榜生成名单](#下载统计)。

## 锁定重跑

真实模块评测生成的 `modules.lock.json` 使用格式 3，记录模块与依赖的精确版本、源码 ZIP 摘要，以及
[可识别的 moonx 请求](../../internal/prepare/README.mbt.md)对应的版本与 Wasm 摘要。旧锁请从原始名单重新生成。
完成工具扫描且缓存完整时可以离线重跑。缺失的文件需联网下载，工具摘要不符时停止该目标。
未成功解析的目标请用原始名单重试。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --modules run/community/modules.lock.json --toolchain "$(command -v moon)" --out run/replay
```

复现时请对照 `environment.json` 中的工具链版本和 `policy` 策略快照。排查超限时，可统一放宽本批目标的工作区和时限。
`unlimited` 只取消整批时限，其他[资源限制](#资源限制与中止)仍生效。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --modules run/community/modules.lock.json --toolchain "$(command -v moon)" \
  --target-disk-mib 512 --target-timeout 600 --run-timeout unlimited --out run/retry
```

## 资源限制与中止

用以下命令查看当前默认值和可调参数。

```sh
moon run --target native src/cmd/cake-eval -- run --help
```

- 单份源码 ZIP 和工具 Wasm 的下载上限均为 32 MiB。源码获取超限查 `install/fetch`，工具下载超限查 `install/tools`。提高工作区预算不会放宽下载限制。
- 沙盒内的[单文件写入上限](../../README.mbt.md#真实模块的单文件限制)为单目标工作区预算的 60%。工作区未满时也可能触发。
- 整批磁盘上限取 10 GiB 与启动时可用空间的 90% 中较小者。涉及多个文件系统时按最小可用空间计算。
- `target_timeout` 或 `target_disk_limit` 只结束当前目标。`run_timeout` 或 `run_disk_limit` 停止整批评测，原因见 `run.log`。

`results.json` 中的 `disk_peak_bytes` 是观测峰值。各阶段和步骤的 `record` 记录结束占用 `disk_bytes`、净变化 `disk_delta_bytes` 和日志大小 `log_bytes`。
详见[预算与采样](../../internal/budget/README.mbt.md)及[评测策略](../../internal/policy/README.mbt.md)。

## 离线重分析

规则变化后，用原批次的 `raw/` 重新判定，无需原工作区、被测工具链或网络。仅有 `results.json` 时可[重建页面](#仅重建页面)。
`--out` 必须是输入目录外的新目录。批次中断时只分析已封存的目标，并在报告中标记不完整。

```sh
moon run --target native src/cmd/cake-eval -- analyze \
  --input run/one --out run/reanalyzed
```

`analyze` 生成新的 `analysis/`、`environment.json`、`results.json`、日志和页面。
新目录不包含原始证据，请保留原批次的 `raw/`。要再次执行被测模块，请使用[锁定名单](#锁定重跑)。

## 仅重建页面

```sh
moon run --target native src/cmd/cake-eval -- report \
  --input run/one/results.json --out run/rebuilt
```

重建页面的日志链接仍指向原目录。原始证据包含未脱敏输出，公开分享请使用下方的静态网站导出。

## 生成静态报告网站

用[最小名单](#评测本地样本)生成的报告，在本地预览发布效果。

```sh
moon run --target native src/cmd/cake-eval -- site export \
  --input run/demo --out run/preview --name demo
```

网站使用 JavaScript 按需读取 JSON，请通过 HTTP 预览。例如从项目根目录运行以下命令后访问 [本地网站](http://127.0.0.1:8080/)。

```sh
python3 -m http.server 8080 --bind 127.0.0.1 --directory run/preview
```

首页按评测开始时间倒序排列，真实模块通过率不计合成样例。搜索和筛选覆盖所有分页。
本地完整报告仍可直接打开。
导出只读取已有的本地报告，在独立目录生成网站。保留全部目标的汇总统计，详情仅展示异常目标。
默认仅附上脱敏前后都小于 2 MiB 的失败日志，模块清单不兼容和后端不支持仍显示诊断，省略独立日志。
加 `--include-incompatible` 可保留这两类失败日志。加 `--log-stages build,test` 可限定为编译、测试及其子步骤。
`--logs all` 包含所选阶段的成功和失败日志，`--logs none` 不附日志。
所有附带日志都将已识别的 Moon 构建任务事件精简为失败任务及其位置，保留其他程序输出。
导出会移除原始命令、编译诊断中的源码片段及已知本机路径，无法安全处理的日志会省略。
第三方输出仍可能包含敏感信息，上传前请人工核对网站目录。

首次导出请使用新目录。发布工具仅接受格式 3 网站，旧站单独保留。
后续可连续导出到同一目录。部署时复制整个网站，包括共享的 `assets/` 和各报告的数据分片。
相同评测开始时间与任务名会生成相同 ID，确认替换时使用 `--overwrite`。同一网站请勿并发写入。
手动移除或迁入整份报告目录后，可从元信息重建首页与 `reports.json`。

```sh
moon run --target native src/cmd/cake-eval -- site export --help
moon run --target native src/cmd/cake-eval -- site index --out run/preview
```

两个命令只写本地文件。上传或提交网站目录需另行操作。

## 固定演示

固定演示合并四个指定版本的真实模块和九个受控场景。首次准备需联网下载归档，运行时需要回环网络。

```sh
moon run --target native src/cmd/cake-eval -- prepare \
  --suite mvp --toolchain "$(command -v moon)"
moon run --target native src/cmd/cake-eval -- run \
  --suite mvp --toolchain "$(command -v moon)" --out run/mvp
```

热缓存重跑只需执行 `run` 并换一个输出目录。更新工具链后重新执行 `prepare`。
使用自定义缓存时，两条命令需指定相同的 `--cache` 路径。
清空项目根目录的 `_build` 还会移除默认归档缓存和 CLI。

有关受控场景、固定演示、离线重放和网站交互的自动检查，见[项目测试](https://github.com/inkydragon/cake-eval/tree/main/tests)。

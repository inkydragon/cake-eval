# CakeEval CLI

CakeEval 按名单安装、编译和测试 MoonBit 模块，生成离线报告，也可将多次评测导出为静态网站。

## 安装

在 Linux 或 WSL2 上评测真实模块需要 MoonBit 工具链（含 core 和 moonrun）。若模块的预构建规则使用 `moonx`，被测工具链还须提供该命令。

在 Ubuntu 上安装系统依赖（不含 MoonBit 工具链）。CakeEval 需要 Bubblewrap 0.8.0 或更高版本，Ubuntu 22.04 默认软件源中的 0.6.1 需要升级。

```sh
sudo apt-get update && sudo apt-get install -y \
  bubblewrap util-linux mount coreutils bash curl ca-certificates unzip findutils sed libc-bin
```

安装 CLI 并检查版本。

```sh
moon install inkydragon/cake-eval/cmd/cake-eval
cake-eval --version
```

也可以用 `moonx` 直接运行 CakeEval。首次使用会下载 Wasm 文件，后续复用缓存。
下面两条命令使用同一个版本，评测仍需上述系统依赖。

```sh
tool=inkydragon/cake-eval/cmd/cake-eval@0.5.0
moonx "$tool" downloads --top 10 --out run/top.csv --modules run/top.json &&
  moonx "$tool" run --modules run/top.json --target-disk-mib 512 --out run/top
```

**[快速开始](#评测真实模块)** — 评测周榜 Top 10 模块，生成第一份报告。

也可以[从源码安装](#从源码安装)。`run` 默认使用 `PATH` 中的 `moon`。
可用 `--toolchain /path/to/bin/moon` 指定另一套被测工具链。

### 检查运行环境

用运行评测的普通用户检查系统命令、CA 证书和沙盒。

```sh
(
  set -e
  for cmd in bwrap prlimit unshare mount setpriv bash curl unzip find sed getconf uname timeout sha256sum du stat; do
    command -v "$cmd" >/dev/null || { echo "缺少命令 $cmd" >&2; exit 1; }
  done
  test -s /etc/ssl/certs/ca-certificates.crt || { echo "缺少 CA 证书" >&2; exit 1; }
  unshare --user --map-current-user --keep-caps --mount /usr/bin/true
  bwrap --unshare-all --unshare-user --disable-userns --ro-bind /usr /usr \
    --symlink usr/lib /lib --symlink usr/lib64 /lib64 --size 1048576 --tmpfs /tmp /usr/bin/true
  echo "系统依赖检查通过"
)
```

若 `bwrap` 不认识 `--disable-userns`，请用 `bwrap --version` 检查版本并升级。
若出现 `Operation not permitted`，请检查内核和 AppArmor 是否允许非特权用户命名空间。

## 常用命令

| 目的 | 命令 | 输入 |
| --- | --- | --- |
| 导出下载榜和固定版本名单 | [`downloads`](#下载统计) | Mooncakes 在线接口 |
| 运行评测 | [`run`](#评测真实模块) | 真实模块名单、[模块锁](#锁定重跑)或[仓库样例](#评测本地样本) |
| 用新规则重新判定 | [`analyze`](#离线重分析) | 保留 `raw/` 的评测目录 |
| 仅重建离线看板 | [`report`](#仅重建页面) | `results.json` |
| 导出静态报告并更新首页 | [`site export`](#生成静态报告网站) | 包含结果和日志的评测目录 |
| 重建网站首页和索引 | [`site index`](#生成静态报告网站) | 已导出报告的网站目录 |
| 准备仓库固定演示 | [`prepare`](#固定演示) | `--suite mvp` |

使用 `cake-eval <命令> --help` 查看选项。每次 `run` 请使用新的输出目录，已有 `raw/` 时会拒绝覆盖。
单个目标失败仍可生成报告。整批超限时命令返回非零退出码，详见[执行日志](#执行日志)。

## 下载统计

`downloads` 通过 curl 查询 Mooncakes。默认导出完整周榜，加 `--modules` 可同时生成固定版本名单。

```sh
# 完整周榜，默认写入 run/downloads.csv
cake-eval downloads

# 累计下载量前 100 名
cake-eval downloads --metric total --out run/total.csv

# 周榜前 100 名及其评测名单
cake-eval downloads --top 100 --out run/top100.csv --modules run/top100.json
```

CSV 保留原始排名。JSON 按相同顺序排除已撤回、标记为 `mooncakes-test` 和名称或版本不合法的模块，不递补。
下载量按 Module 汇总，版本取查询时的展示版本。若注册表总数与完整榜单行数不同，命令会提示差异，只导出榜单记录。
累计下载量使用 `--metric total`，最多 100 名。

### 按下载榜估算评测成本

以下估算基于单机串行评测，每个目标使用 512 MiB 工作区。实际用时受机器、缓存和模块版本影响。
报告大小按[默认网站导出](#生成静态报告网站)估算，不含本地评测目录。

| 评测方案 | 周榜筛选条件 | 约需评测的模块数 | 串行用时 | 网站报告大小 |
| --- | --- | ---: | ---: | ---: |
| 验证流程 | Top 10 | 10 | 几分钟 | 约 10 KiB |
| 快速回归 | Top 100 | 100 | 10～30 分钟 | 几十 KiB |
| 日常评测 | 周下载量 ≥ 300 | 300 | 1～1.5 小时 | 几百 KiB |
| 扩大覆盖 | 周下载量 ≥ 100 | 500 | 1.5～2.5 小时 | 约 1 MiB |
| 全榜评测 | 完整周榜 | 4,000～5,000 | 8～12 小时 | 约 10 MiB |

按排名取前 N 名用 `--top N`，按下载量筛选用完整 CSV 的 `downloads_7d` 列。
预计超过 1 小时时，可用 `--run-timeout unlimited` 取消[整批时限](#资源限制与中止)。

## 评测真实模块

在可写的工作目录中生成周榜 Top 10 的固定版本名单并运行评测。

```sh
cake-eval downloads --top 10 --out run/top.csv --modules run/top.json &&
  cake-eval run --modules run/top.json --out run/top
```

打开 `run/top/index.html` 查看结果。后续锁定重跑、离线重分析和网站导出示例都复用 `run/top`。

首次解析需要联网，无需执行 `prepare`。CakeEval 解析常规注册表依赖后，在断网沙盒中用 `wasm-gc` 构建和测试。
每个 Module 汇总自身 Package 的测试，排除依赖的测试。仅在可信的 CakeEval 仓库根目录中可加 `--include-synthetic` 追加九个受控场景，需要回环网络。

### 自定义名单

将以下名单保存为 `modules.json`。`owner/module` 由被测工具链的
`moon view --json` 选择版本，`owner/module@1.2.3` 固定版本。
名单按输入顺序执行，保留重复项，不接受版本范围、Git 地址或本地路径。

```json
[
  "moonbit-community/prettyprinter",
  "moonbitlang/lexer@0.4.5"
]
```

```sh
cake-eval run --modules modules.json --out run/custom
```

## 锁定重跑

以下示例复用下载榜评测生成的 `run/top/modules.lock.json`。格式 3 的锁文件记录模块与依赖的精确版本和源码 ZIP 摘要。
对于识别出的 `moonx` 工具请求，还会记录工具版本和 Wasm 摘要。旧锁请从原始名单重新生成。
完成工具扫描且缓存完整时可以离线重跑。缺失的文件需联网下载，工具摘要不符时停止该目标。
未成功解析的目标请用原始名单重试。

```sh
cake-eval run --modules run/top/modules.lock.json --out run/replay
```

复现时请对照 `environment.json` 中的工具链版本和 `policy` 策略快照。排查超限时，可统一放宽本批目标的工作区和时限。
`unlimited` 只取消整批时限，其他[资源限制](#资源限制与中止)仍生效。

```sh
cake-eval run --modules run/top/modules.lock.json \
  --target-disk-mib 512 --target-timeout 600 --run-timeout unlimited --out run/retry
```

## 资源限制与中止

用以下命令查看当前默认值和可调参数。

```sh
cake-eval run --help
```

- 单份源码 ZIP 和工具 Wasm 的下载上限均为 32 MiB。源码获取超限查 `install/fetch`，工具下载超限查 `install/tools`。提高工作区预算不会放宽下载限制。
- 沙盒内单文件写入上限为实际单目标工作区预算的 60%，按字节向下取整。例如 100 MiB 对应 60 MiB。工作区未满时也可能触发。该限制不适用于宿主机上的内置样例。
- 整批磁盘上限取 10 GiB 与启动时可用空间的 90% 中较小者。涉及多个文件系统时按最小可用空间计算。
- `target_timeout` 或 `target_disk_limit` 只结束当前目标。`run_timeout` 或 `run_disk_limit` 停止整批评测，原因见 `run.log`。

`results.json` 中的 `disk_peak_bytes` 是观测峰值。各阶段和步骤的 `record` 记录结束占用 `disk_bytes`、净变化 `disk_delta_bytes` 和日志大小 `log_bytes`。
字段含义见[数据契约](https://mooncakes.io/docs/inkydragon/cake-eval/model#计量边界)。

### 执行日志

在输出目录的 `run.log` 中按以下标记排查问题。

| 标记 | 含义 |
| --- | --- |
| `RESULT` | 单个目标的评测结论 |
| `STOP` | 资源超限或命令超时，按原因区分单目标与整批中止 |
| `FRAMEWORK WARN` | 清理或补采磁盘占用等操作失败。清理失败不改变评测结论，也不中止后续调度 |
| `FRAMEWORK ERROR` | 阻止批次完成的框架错误，例如无法写入证据或发布报告 |

## 离线重分析

规则变化后，用原批次的 `raw/` 重新判定，无需原工作区、被测工具链或网络。仅有 `results.json` 时可[重建页面](#仅重建页面)。
`--out` 必须是输入目录外的新目录。批次中断时只分析已封存的目标，并在报告中标记不完整。

```sh
cake-eval analyze --input run/top --out run/reanalyzed
```

`analyze` 生成新的 `analysis/`、`environment.json`、`results.json`、日志和页面。
新目录不包含原始证据，请保留原批次的 `raw/`。要再次执行被测模块，请使用[锁定名单](#锁定重跑)。

## 仅重建页面

```sh
cake-eval report --input run/top/results.json --out run/rebuilt
```

重建页面的日志链接仍指向原目录。原始证据包含未脱敏输出，公开分享请使用下方的静态网站导出。

## 生成静态报告网站

将 `run/top` 的评测报告导出到独立目录 `run/preview`。网站保留全部目标的汇总统计，仅展示异常目标的详情。
导出只读取本地报告，不会上传文件或执行 Git 操作。

```sh
cake-eval site export --input run/top --out run/preview --name top
```

网站使用 JavaScript 按需读取 JSON，须通过 HTTP 浏览。以下预览示例需要 Python 3，启动后访问 `http://127.0.0.1:8080/`。

```sh
python3 -m http.server 8080 --bind 127.0.0.1 --directory run/preview
```

首页按评测开始时间倒序排列，真实模块通过率不计合成样例。搜索和筛选覆盖所有分页。
本地完整报告仍可直接打开。

### 日志筛选

`site export` 仅为异常目标附带日志。各选项可用 `cake-eval site export --help` 查看。

| 参数 | 行为 |
| --- | --- |
| `--logs failed` | 默认仅保留失败日志。模块清单不兼容和后端不支持仍显示诊断，省略独立日志 |
| `--include-incompatible` | 在 `failed` 模式下也保留上述两类失败日志 |
| `--logs all` | 保留所选阶段的成功和失败日志 |
| `--logs none` | 不附带日志 |
| `--log-stages build,test` | 仅选编译、测试及其子步骤，省略安装阶段 |
| `--max-log-mib 2` | 单份日志在脱敏前后均须小于指定大小，默认 2 MiB |

导出时，已识别的 Moon 构建任务事件只保留失败任务及其位置。导出器会移除原始命令、编译诊断中的源码片段及已知本机路径，省略无法安全处理的日志。
**公开前请人工检查网站目录**，第三方程序输出仍可能包含敏感信息。

### 更新与部署

首次导出请使用新目录。发布工具仅接受格式 3 网站，旧站单独保留。
后续可连续导出到同一目录。部署时复制整个网站，包括共享的 `assets/` 和各报告的数据分片。
相同评测开始时间与任务名会生成相同 ID，确认替换时使用 `--overwrite`。同一网站请勿并发写入。
手动移除或迁入整份报告目录后，可从元信息重建首页与 `reports.json`。

```sh
cake-eval site index --out run/preview
```

## 开发者示例

### 从源码安装

```sh
git clone https://github.com/inkydragon/cake-eval.git
cd cake-eval
moon install ./src/cmd/cake-eval
cake-eval --help
```

未安装 CLI 时，可将 `cake-eval` 替换为 `moon run --target native src/cmd/cake-eval --`。

### 本地试用 Wasm CLI

默认使用 Native。要验证 `moonx` 所需的 Wasm 构建，可直接运行本地文件。

```sh
moon build --target wasm
moonrun _build/wasm/debug/build/cmd/cake-eval/cake-eval.wasm -- --version
```

将 `--version` 换成其他子命令即可。真实评测仍需上述 Linux 系统依赖，被测模块后端仍为 `wasm-gc`。

### 评测本地样本

以下样本和固定演示需要在可信的 CakeEval 源码仓库根目录运行。
内置样本直接在宿主机执行，不能替换为第三方代码。

```sh
cake-eval run --package fixtures/ok --out run/one

cake-eval run --list fixtures/demo.json --out run/demo
```

`--package` 和 `--list` 只接受仓库内预设的可信样本。名单中的路径相对名单文件所在目录解析。
`fixtures/demo.json` 有三个目标，`fixtures/extended.json` 还覆盖无测试、全部跳过和测试编译失败。
运行以下命令可再覆盖获取、依赖解析和安装失败，共九个场景。临时包源需要本机回环网络。

```sh
cake-eval run --suite controlled --out run/controlled
```

### 固定演示

固定演示合并四个指定版本的真实模块和九个受控场景。首次准备需联网下载归档，运行时需要回环网络。

```sh
cake-eval prepare --suite mvp --toolchain "$(command -v moon)"
cake-eval run --suite mvp --out run/mvp
```

热缓存重跑只需执行 `run` 并换一个输出目录。更新工具链后重新执行 `prepare`。
使用自定义缓存时，两条命令需指定相同的 `--cache` 路径。
清空工作目录的 `_build` 会移除默认归档缓存，不影响通过 `moon install` 安装的 CLI。

有关受控场景、固定演示、离线重放和网站交互的自动检查，见[测试说明](https://github.com/inkydragon/cake-eval/blob/main/tests/README.md)。

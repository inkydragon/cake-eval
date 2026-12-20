# CakeEval

CakeEval 使用指定的 MoonBit 工具链评测模块和包。支持自定义真实模块名单，也提供 **4 个真实模块和 9 个合成样例** 的固定演示。一次运行生成一份离线报告。名称旁的「合成」标记表示该目标用于复现特定场景。所有结果都来自实际执行。

架构与维护说明见 [CakeEval 架构](docs/architecture.md)，包括 Runner 的执行边界、工作区生命周期和资源限制。

## 导出 Mooncakes 下载统计

在项目根目录使用 MoonBit Native 和 curl 运行 [下载统计工具](tools/downloads.mbtx)。默认将所有公开模块按近 7 天下载量降序写入 `downloads.csv`，无需指定数量。工具只查询公开元数据，不下载或执行被测源码。

```sh
moon run --target native tools/downloads.mbtx
```

每个 Module 一行，保留接口返回的同分顺序。可在本地按 `rank`、`module`、`downloads_7d`、`yanked` 和 `mooncakes_test` 筛选。另有版本、许可证、仓库、简介和发布时间。下载量按模块汇总，`version` 为查询时展示的版本。CSV 为 UTF-8，保留弃用和测试模块，已加入 Git 忽略规则。

默认参照 Mooncakes [首页查询](https://github.com/moonbitlang/mooncakes.io/blob/main/src/page/home/home_page.mbt)和[七天榜说明](https://github.com/moonbitlang/mooncakes.io/blob/main/src/page/home/trends_help.mbt)，先读取模块总数，再请求相应数量的 `popular` 记录。全量导出会核对行数、模块唯一性和下载量排序。获取或校验失败时保留已有 CSV。

```sh
# 可选，另存近七天 Top 100 和可供 --modules 使用的固定版本名单
moon run --target native tools/downloads.mbtx -- \
  --top 100 --out top100.csv --modules _build/top100.json

# 可选，按搜索接口的累计下载量导出前 100 名
moon run --target native tools/downloads.mbtx -- \
  --metric total --top 100 --out downloads-total.csv
```

`--modules` 只影响额外的 JSON 名单，会排除弃用、带 `mooncakes-test` 标签和当前评测器不接受的非 ASCII 模块名。过滤后不递补。累计榜使用[搜索页的 downloads 字段](https://github.com/moonbitlang/mooncakes.io/blob/main/src/page/search/server_search.mbt)，用模块名共有的分隔符 `/` 查询，实测最多返回 100 条。该模式的计数字段为 `downloads_total`。

## 运行资源限制

`run` 默认整批限时 **1 小时**。添加 `--run-timeout unlimited` 可取消整批时限，显式指定 `--run-timeout 1h` 使用默认值。两种模式都保留单目标和磁盘限制。

| 范围 | 时间 | 空间 | 达到任一限制 |
| --- | --- | --- | --- |
| 单个评测目标 | 5 分钟，含解析、下载、安装、编译和测试 | 100 MiB | 停止该项并继续下一项 |
| 整批 | 1 小时或不限时 | 10 GiB 与启动时可用空间 90% 的较小值 | 停止调度，发布部分报告，CLI 非零退出 |

主日志为输出目录的 `run.log`，按运行追加。查看最近的 `START`、`STOP`、`END` 可区分单目标和整批中止。整批中止原因也写入 `results.json` 的 `termination` 字段和看板。报告仅列出已记录的目标。

自定义名单 CLI 在 Linux/WSL2 使用 `unshare`、`mount`、`setpriv` 创建限容 tmpfs，要求允许非特权用户命名空间。该临时工作区有内核硬上限。跨目录的缓存、日志、固定演示及合成样例占用通过 `stat` 和 `du` 采样，可能短暂超限。具体口径见[资源限制](docs/architecture.md#已生效的资源限制)。

## 评测自定义真实模块

使用下方「运行完整演示」中的 Linux/WSL 环境和 Native 构建命令。自定义名单直接运行，无需先执行 `prepare`。在项目根目录将 Mooncakes 公开 Module 写入 JSON 字符串数组，例如 [examples/modules.json](examples/modules.json)。

```json
[
  "moonbit-community/prettyprinter",
  "Milky2018/xml",
  "moonbitlang/lexer@0.4.5",
  "moonbitlang/moon_config@0.4.6"
]
```

```sh
export PATH="$HOME/.moon/bin:$PATH"
moonbin="$(command -v moon)"
moon build --target native
cli="$PWD/_build/native/debug/build/cmd/cake-eval/cake-eval.exe"

# 默认仅跑真实模块
"$cli" run --modules examples/modules.json --toolchain "$moonbin" --out run-community

# 复用精确版本，可选追加九个合成样例，合并生成一份报告
"$cli" run --modules run-community/modules.lock.json --include-synthetic \
  --toolchain "$moonbin" --out run-mixed

# 八个指定版本的 Module，包含后端不兼容和无测试的案例
"$cli" run --modules examples/exploration.json --toolchain "$moonbin" --out run-exploration
```

打开输出目录中的 `index.html`。每个输入占一行，保留顺序和重复项。使用 `owner/module` 时选择指定工具链 `moon view --json` 默认返回的版本，使用 `owner/module@1.2.3` 时只接受该精确版本。名单不接受版本范围、本地路径或 Git 地址。CLI 的 `--modules` 与 `--package`、`--list`、`--suite` 互斥，只有 `--modules` 支持 `--include-synthetic`。

- **版本和依赖**　联网的隔离环境只查询公开元数据、用合成的导入声明运行 `moon tree --json` 并下载归档。常规注册表依赖由 MoonBit 选择版本。每个目标独立解压并核对工作区身份，多成员工作区通过包图限定目标的 Package，依赖的测试不计入目标。
- **缓存和锁定**　默认缓存为 `_build/modules`，可通过 `--cache DIR` 改写。按 SHA-256 复用归档，读取时重新校验。每次评测使用新的临时构建目录。首次从普通名单运行需要联网。使用同一缓存和 `modules.lock.json` 复跑时，若归档完整则无需访问外网。缓存缺失或损坏时尝试按锁定版本重新下载。追加合成样例需要本机回环网络。
- **证据**　`results.json` 的 `path` 保留原始请求，`version` 记录解析版本。锁定文件另存工具链标识、目标、依赖和专用工具的版本及摘要。复跑使用命令指定的工具链，需复现原环境时请核对版本。未解析成功的条目保留原失败原因，要重试解析请重新提供原始名单。锁定文件和缓存应来自可信来源。
- **执行边界**　只运行 wasm-gc。支持常规注册表依赖，保留 lexer 0.4.5 的离线 yacc 适配。未提供的外部工具、非注册表依赖或不兼容后端可能导致单项失败。不会为此开放构建网络或自动切换后端。元数据查询、归档获取、安装和工作区准备单独计时，与构建、测试共用单目标 5 分钟预算。单个 ZIP 限 5,000,000 字节，普通命令每个输出流最多保留 1 MiB，超限会标记截断并停止采用不完整结果。
- **失败处理**　格式错误、工具链或隔离环境不可用、报告写入失败会导致 CLI 返回非零。目标解析、依赖准备、构建或测试失败均记录在报告中，后续目标继续执行。新报告生成完毕后才替换旧文件，复用目录时避免多个进程同时写入。使用独立输出目录保留各次报告。

## 运行完整演示

在 Linux 或 WSL 的项目根目录运行。需要 MoonBit 工具链（含 core、moonrun）、C 编译器和 GNU coreutils。评测器使用 Native，被测目标使用 wasm-gc。完整演示还需要 Bubblewrap、util-linux 的 `prlimit`、Bash、curl、CA 证书、unzip、find 和 sed，并且内核要允许非特权用户命名空间。

已验证的环境为 moon 0.1.20261207、moonc v1.0.0-rc2+ca74ebe6d。默认安装在 `~/.moon` 时可以直接运行以下命令。

```sh
export PATH="$HOME/.moon/bin:$PATH"
moonbin="$(command -v moon)"
moon version --all
moon build --target native
cli="$PWD/_build/native/debug/build/cmd/cake-eval/cake-eval.exe"

"$cli" prepare --suite mvp --toolchain "$moonbin"
"$cli" run --suite mvp --toolchain "$moonbin" --out run-mvp
moon run --target native tools/verify.mbtx -- run-mvp
```

打开 [run-mvp/index.html](run-mvp/index.html)。页面默认使用夜间模式。按来源选择「真实模块」可单看四个社区目标。点击失败项可跳到对应明细，展开命令、耗时、退出码和日志。名称、来源与结论可以组合筛选，顶部统计始终覆盖全部目标。断网后可直接用浏览器打开，无需启动服务或安装 Node.js。

当前固定版本的验收基准如下。结果偏离时，先检查日志、工具链版本和缓存。

| 范围 | 预期 |
|---|---|
| 统一看板 | 13 项，5 通过、6 失败、1 无测试、1 全部跳过、0 未判定 |
| 真实模块 | 4 个模块覆盖 6 个 Package，1,927 条测试中 1,926 通过、1 跳过 |
| 合成样例 | 6 项预设失败，分别覆盖获取、依赖解析、安装、源码编译、断言和测试编译 |

CLI 成功写出报告时返回 0，评测目标失败也会出现在报告中。参数错误、准备失败、缺少隔离环境或结果读写出错会返回非零。回归脚本 `tools/verify.mbtx` 另外检查预期结果和日志，出现差异时返回非零。

## 准备、缓存与重跑

- `prepare` 首次从 Mooncakes 下载六个固定版本归档并核对 SHA-256。已有归档先重新校验，缺少的归档最多同时下载三个。默认缓存为 `_build/community`，自定义时对 `prepare` 和 `run` 使用相同的 `--cache` 路径。校验失败时移走报错的 ZIP 后重新准备。
- 每次 `prepare` 创建新的工作目录并更新 `ready.json`，保留旧工作目录。更新工具链后重新准备。清理整个 `_build` 会同时移除默认缓存和 CLI。
- 完成准备后，`run` 使用本地源码和冻结的依赖。四个模块串行运行，单模块限时 5 分钟。单目标超限后继续，整批超限后停止。预构建时间已包含在阶段耗时中。
- 计时使用单调时钟。报告根据评测前各模块构建目录是否存在标记冷、热或部分缓存，实际缓存命中情况以日志为准。超出建议预算时显示最慢阶段，耗时提示不影响测试结论。
- 使用新输出目录保留上次结果。复用同一目录会覆盖同名文件。复跑时比较结论、阶段状态和测试计数，时间戳、耗时和缓存相关日志允许变化。

```sh
# 热缓存复跑
"$cli" run --suite mvp --toolchain "$moonbin" --out run-hot

# 保留 ZIP，重置真实模块及本地样例的构建缓存
"$cli" prepare --suite mvp --toolchain "$moonbin"
for dir in examples/*/; do moon -C "$dir" clean; done
"$cli" run --suite mvp --toolchain "$moonbin" --out run-repeat
moon run --target native tools/verify.mbtx -- run-repeat
```

## 评测范围与隔离

真实模块的固定版本和测试基准见 [MVP 计划](CakeEval-MVP.md#21-首批真实模块)。`moonbitlang/lexer` 统计整个模块的三个 Package。`moonbitlang/moon_config` 在独立 Workspace 中通过本地 lexer 解析依赖，仅对自身运行测试。

元数据客户端和下载器在独立文件系统中联网。解压、工具构建、预构建和真实模块评测均在断网的 Bubblewrap 环境中执行，只挂载所需的工具、归档或目标工作目录。使用临时 HOME 和资源限制，不挂载用户的 Mooncakes 凭据。缺少隔离条件时停止完整演示。只使用可信的工具链、项目副本及专用缓存目录，隔离依赖本机 Linux 内核及挂载配置。

为复现 lexer 的代码生成步骤，准备阶段使用固定的 `moonbitlang/yacc@0.7.26` 和 `moonbitlang/async@0.22.4`。只在临时副本中移除 yacc 自身的开发期生成规则，使用归档内已有的生成源码引导构建。lexer 的生成规则通过离线 `moonx` 入口调用该版本的 yacc。

合成样例使用项目内可信源码或临时回环包源。三个包源场景使用独立的工作目录与缓存，结束后自动关闭服务。

| 包源场景 | 可核对的证据 |
|---|---|
| 获取失败 | `moon fetch demo/missing@0.1.0 --no-update` 收到 404。工具链无法仅凭该诊断区分不存在和访问受限 |
| 依赖解析失败 | 对照请求 `demo/lib@0.0.9` 元数据返回 200，工具链请求的 `0.1.0` 返回 404 |
| 安装失败 | 实际请求 ZIP 后收到校验值匹配的损坏归档，内层诊断包含 `Invalid zip header` |

## 单包、名单和离线重建

单包路径相对当前目录，JSON 字符串数组中的路径相对名单所在目录，仅接受项目内预设样例。以下评测不需要准备真实模块。

```sh
"$cli" run --toolchain "$moonbin" --package examples/ok --out run-one
"$cli" run --toolchain "$moonbin" --list examples/demo.json --out run-demo
"$cli" run --toolchain "$moonbin" --list examples/extended.json --out run-extended
"$cli" run --toolchain "$moonbin" --suite controlled --out run-controlled
```

`report` 只读取保存的结果，支持早期六包 JSON。重建到其他目录时，新页面使用相对路径引用原有日志。

```sh
"$cli" report --input run-mvp/results.json --out run-rebuilt
```

整体搬移时复制原始输出目录中的 `index.html`、`results.json` 和 `logs/`。结果及日志可能含本机路径，分享前请检查内容。

## 开发与检查

`src/` 是评测库，负责调度、隔离执行、结果判定和报告生成。`src/cmd/cake-eval/` 负责 CLI 参数、进度和退出码。评测器保存阶段证据，报告只消费结果。测试数未知时写入 `null`，无测试时计数为 0。

```sh
moon fmt --check
moon check --target native
moon test --target native
moon build --target native
moon run --target native tools/smoke.mbtx -- "$moonbin"
moon run --target native tools/registry.mbtx
moon run --target native tools/verify.mbtx -- run-mvp
```

使用同一工具链与默认缓存，可运行 `moon run --target native tools/modules.mbtx -- "$moonbin" run-community`。它读取仅包含真实模块的报告，按锁定名单复跑并追加九个样例，核对版本、计数、阶段状态、日志和 HTML。

可将 Chromium 或 Chrome Headless Shell 的可执行文件路径作为 `verify.mbtx` 的第二个参数，检查浅色系统偏好下的夜间模式、筛选、跳转、展开与窄屏布局。

## 许可证

可选择按 [MIT](LICENSE-MIT) 或 [Apache-2.0](LICENSE-APACHE) 许可证使用本项目。

SPDX-License-Identifier: MIT OR Apache-2.0

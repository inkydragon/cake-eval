# CakeEval

CakeEval 使用指定的 MoonBit 工具链评测模块和包。一次运行把 **4 个真实模块和 9 个合成样例** 放在同一份离线报告中。名称旁的「合成」标记表示该目标用于复现特定场景。所有结果都来自实际执行。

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
- 完成准备后，`run` 使用本地源码和冻结的依赖。四个模块串行运行，单模块构建与测试共享 15 秒预算。超时会记录 `timeout` 并继续。预构建时间已包含在阶段耗时中。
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

下载器在独立文件系统中联网。解压、工具构建、预构建和真实模块评测均在断网的 Bubblewrap 环境中执行，只挂载所需的工具、归档或目标工作目录。使用临时 HOME 和资源限制，不挂载用户的 Mooncakes 凭据。缺少隔离条件时停止完整演示。只使用可信的工具链、项目副本及专用缓存目录，勿将该流程用于任意第三方代码。

为复现 lexer 的代码生成步骤，准备阶段使用固定的 `moonbitlang/yacc@0.7.26` 和 `moonbitlang/async@0.22.4`。只在临时副本中移除 yacc 自身的开发期生成规则，使用归档内已有的生成源码引导构建。lexer 的生成规则通过离线 `moonx` 入口调用该版本的 yacc。

合成样例使用项目内可信源码或临时回环包源。三个包源场景使用独立的工作目录与缓存，结束后自动关闭服务。

| 包源场景 | 可核对的证据 |
|---|---|
| 获取失败 | `moon fetch demo/missing@0.1.0 --no-update` 收到 404。工具链无法仅凭该诊断区分不存在和访问受限 |
| 依赖解析失败 | 对照请求 `demo/lib@0.0.9` 元数据返回 200，工具链请求的 `0.1.0` 返回 404 |
| 安装失败 | 实际请求 ZIP 后收到校验值匹配的损坏归档，内层诊断包含 `Invalid zip header` |

## 单包、名单和离线重建

`--package`、`--list` 与 `--suite` 三选一。单包路径相对当前目录，JSON 字符串数组中的路径相对名单所在目录，仅接受项目内预设样例。以下评测不需要准备真实模块。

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

可将 Chromium 或 Chrome Headless Shell 的可执行文件路径作为 `verify.mbtx` 的第二个参数，检查浅色系统偏好下的夜间模式、筛选、跳转、展开与窄屏布局。

## 许可证

可选择按 [MIT](LICENSE-MIT) 或 [Apache-2.0](LICENSE-APACHE) 许可证使用本项目。

SPDX-License-Identifier: MIT OR Apache-2.0

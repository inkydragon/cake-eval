# CakeEval

用指定的 MoonBit 工具链逐包编译和测试受控样例，生成可以直接打开的离线 HTML 报告。评测器使用 MoonBit Native 和标准库，被测包使用 wasm-gc。

每个受控样例都是只含一个 Package 的独立 Module。构建和测试在模块根目录运行，结果对应唯一的包。当前不对多包模块拆分或推断包级结果。

## 运行演示

在 Linux 项目根目录运行。需要完整的 MoonBit 工具链（含配套 core 和 moonrun）及 C 编译器。已验证 moon 0.1.20261207、moonc v1.0.0-rc2+ca74ebe6d。无需安装 npm 包或启动服务。

```sh
export PATH="$HOME/.moon/bin:$PATH"
moon build --target native
cli="$PWD/_build/native/debug/build/cmd/cake-eval/cake-eval.exe"
"$cli" run --toolchain "$HOME/.moon/bin/moon" --list examples/demo.json --out run-demo
"$cli" run --toolchain "$HOME/.moon/bin/moon" --package examples/ok --out run-one
```

打开 [run-demo/index.html](run-demo/index.html)，展开诊断查看命令、退出码、耗时和日志。首包类型错误使测试未运行，第二包通过，第三包断言失败。包失败属于评测结果，整份报告生成成功时 CLI 返回 0。参数、工具链启动或文件读写失败时返回非零。

名单是 JSON 字符串数组，相对路径以名单所在目录为准。单包路径以当前目录为准。仅接受本项目 examples 中的指定样例。使用可信的工具链和未被改动的受控样例，路径检查不提供沙箱隔离。请勿运行陌生包或不可信构建脚本。

## 重新生成

```sh
"$cli" report --input run-demo/results.json --out run-rebuilt
```

此命令只读取保存的结果，不执行包。新页面通过相对路径引用原始 logs 目录。仅有 JSON 时仍可查看主要诊断。要整体搬移报告，请在结果所在目录重建并连同 logs 一起复制。报告和日志包含本机绝对路径，分享前请检查内容。

重新评测时使用新的输出目录以保留旧结果。重复使用同一目录会覆盖同名文件。

## 受控包源实验

```sh
moon run --target native tools/registry.mbtx
```

脚本使用本机回环地址上的临时 HTTP 服务，每例使用不同的工作目录、MOON_HOME、依赖缓存和元数据缓存。开启 MOON_REGISTRY_API=1，指定 MOONCAKES_REGISTRY，不需要真实账号。结束时关闭服务并清理实验目录。脚本检查 HTTP 请求和命令诊断，三例符合预期才成功。此实验独立于看板。

| 场景 | 工具链实测（moon 0.1.20261207） |
| --- | --- |
| 获取目标模块 | 不稳定命令 `moon fetch demo/missing@0.1.0 --no-update` 收到 404，报告模块不存在或拒绝访问，退出 255 |
| 解析依赖 | 本地 demo/app 依赖 demo/lib@0.1.0，元数据返回 404，`moon build` 报告无法读取该依赖，退出 255 |
| 安装归档 | 元数据包含匹配的校验值，实际请求 ZIP 后读到六字节的 broken，`moon build` 报告 When installing packages 和 Invalid zip header，退出 255 |

后续接入看板时保留外层命令与内层诊断。后两例的外层错误均为依赖图解析失败，只有后者有安装证据。404 无法区分模块不存在和权限不足，尚未验证模块存在但指定版本缺失的情况。诊断不足时合并获取和安装阶段。

## 六包演示与回归检查

在上面的构建步骤之后运行。

```sh
"$cli" run --toolchain "$HOME/.moon/bin/moon" --list examples/extended.json --out run-extended
moon test --target native
moon run --target native tools/smoke.mbtx -- "$HOME/.moon/bin/moon"
```

[六包报告](run-extended/index.html) 应有 1 包通过、3 包失败、1 包无测试、1 包全部跳过。测试编译失败计入失败包，不计作断言失败。表中的耗时是阶段命令的总耗时。工具链输出包含 JSON 诊断和文本摘要，计数不可用时为 null。退出码为零且无法解析摘要时显示未判定。

| 样例 | 预期结论 | 测试证据 |
| --- | --- | --- |
| compile-error | compile_error | 源码类型错误，测试未运行 |
| ok | passed | 1 条通过 |
| test-failure | test_failure | 1 条断言失败，4 与 5 不相等 |
| no-tests | no_tests | 总数 0 |
| skipped | skipped | 1 条跳过，实际运行 0 条 |
| test-compile-error | test_compile_error | 库编译成功，测试源码类型错误，测试数未知 |

重置项目自带样例的构建缓存后，可用原命令再次评测。样例不依赖第三方模块。

```sh
for dir in examples/*/; do moon -C "$dir" clean; done
"$cli" run --toolchain "$HOME/.moon/bin/moon" --list examples/extended.json --out run-repeat
```

对照两次报告的包级结论、阶段状态和测试计数。时间戳、耗时及日志里的构建任务数可能不同。当前 run 仅评测本地编译与测试，获取、依赖解析与安装仍由独立实验验证。后续目标见 [MVP 计划](CakeEval-MVP.md)。

## 项目结构

- `src/` 是 `cyhan/cake-eval` 库。`run.mbt` 按名单顺序调度样例，`runner.mbt` 调用工具链并保存日志，`results.mbt` 解析证据并判定结果。
- `src/report.mbt` 和 `src/styles.mbt` 从已保存的结果生成离线页面。
- `src/cmd/cake-eval/` 是 Native CLI，负责参数、进度和退出码。
- `examples/` 存放受控样例和名单，`tools/` 存放独立的回归和包源实验脚本。

## 许可证

可选择按 [MIT](LICENSE-MIT) 或 [Apache-2.0](LICENSE-APACHE) 许可证使用本项目。

SPDX-License-Identifier: MIT OR Apache-2.0

# CakeEval 示例

在 Linux 或 WSL2 的项目根目录执行。需要 MoonBit 工具链（含 core 和 moonrun）、C 编译器和 GNU coreutils。

| 任务 | 示例 |
| --- | --- |
| 第一次生成离线看板 | [快速开始](../README.md#快速开始) |
| 用开发中的 MoonBit API 设置预算、检查结论、重建报告 | [可执行示例](../src/examples/local.mbt.md) |
| 评测真实模块、锁定重跑 | [CLI 与名单](cli.md#评测真实模块) |
| 选取热门模块 | [从下载榜生成名单](cli.md#从下载榜生成名单) |
| 合并真实模块和受控场景并校验报告 | [复现固定演示](cli.md#复现固定演示) |

## 验证本地评测

运行可执行示例，或用 CLI 保留单个 Package 的报告。

```sh
moon test --target native src/examples
moon run --target native src/cmd/cake-eval -- run \
  --package fixtures/ok --toolchain "$(command -v moon)" --out run/one
```

`--package` 和 `--list` 只接受仓库内预设的可信样本。[最小名单](../fixtures/demo.json) 有三个目标，
[扩展名单](../fixtures/extended.json) 还包含无测试、全部跳过和测试编译失败。
要加上获取、依赖解析和安装失败三个场景，运行受控套件。临时包源需要本机回环网络。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --suite controlled --toolchain "$(command -v moon)" --out run/controlled
```

要自动核对九个目标及包源请求，见[回归验证](../docs/architecture.md#回归验证)中的 `tools/registry.mbtx`。

## 查看与重建报告

打开输出目录中的 `index.html`，按来源或结论筛选，展开目标查看日志。
单个目标失败仍可生成报告。整批中止会返回非零退出码，请检查 `run.log` 中的停止原因。
同一目录请勿并发写入。

以下命令使用上面单包评测保存的结果，无需重新编译被测包。

```sh
moon run --target native src/cmd/cake-eval -- report \
  --input run/one/results.json --out run/rebuilt
```

重建页面的日志链接仍指向原目录。分享时建议复制原始输出目录，先检查日志中的本机路径。

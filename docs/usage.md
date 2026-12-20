# CakeEval 使用指南

以下命令在 Linux 或 WSL2 的项目根目录执行。只想试跑一个本地样例，可从 [快速开始](../README.md#快速开始) 开始。

## 准备环境

评测器需要 MoonBit 工具链（含 core、moonrun）、C 编译器和 GNU coreutils。真实模块使用 Bubblewrap 隔离，需要内核允许非特权用户命名空间，以及 util-linux（prlimit、unshare、mount、setpriv）、Bash、curl、CA 证书、unzip、find 和 sed。合成包源需要本机回环网络。

```sh
moon version --all
moonbin="$(command -v moon)"
moon build --target native
cli="$PWD/_build/native/debug/build/cmd/cake-eval/cake-eval.exe"
"$cli" --help
"$cli" run --help
```

后续示例沿用当前终端的 `cli` 和 `moonbin`。可将 `moonbin` 改成另一套可信工具链的绝对路径。各子命令和辅助工具都支持 `-h` 和 `--help`。使用 `moon run` 时，把工具参数写在 `--` 后。

## 运行内置样例

```sh
"$cli" run --package examples/ok --toolchain "$moonbin" --out run-one
"$cli" run --list examples/demo.json --toolchain "$moonbin" --out run-demo
"$cli" run --suite controlled --toolchain "$moonbin" --out run-controlled
```

[最小名单](../examples/demo.json) 展示成功、编译失败和测试失败。[扩展名单](../examples/extended.json) 还包含无测试、全部跳过和测试编译失败。受控套件额外启动临时包源，验证获取、依赖解析和安装失败。只允许直接运行仓库内预设的可信样例。

## 评测真实模块

参考 [混合版本名单](../examples/modules.json) 或 [固定版本名单](../examples/exploration.json)。使用 `owner/module` 时，由指定工具链的 `moon view --json` 选择版本。使用 `owner/module@1.2.3` 时只接受指定版本。名单按输入顺序执行，保留重复项，不接受版本范围、Git 地址或本地路径。

```sh
"$cli" run --modules examples/modules.json --toolchain "$moonbin" --out run-community
```

普通名单首次解析需要联网，无需执行 `prepare`。CakeEval 支持常规注册表依赖，构建和测试使用断网的 wasm-gc 环境。依赖的测试不计入目标。缺少特殊构建工具或后端不兼容时，查看该目标的阶段日志。

### 锁定重跑

```sh
"$cli" run --modules run-community/modules.lock.json --include-synthetic \
  --toolchain "$moonbin" --out run-mixed
```

锁文件记录版本、依赖、工具和归档摘要。使用相同缓存且归档完整时可以离线重跑。缺失或损坏的归档会触发重新下载。需要复现原环境时请核对工具链版本。重试未成功解析的条目时使用原始名单。上面的命令将合成样例追加到同一份报告中。

### 从下载榜生成名单

```sh
moon run --target native tools/downloads.mbtx -- --help
moon run --target native tools/downloads.mbtx -- \
  --top 10 --out top.csv --modules _build/top.json
"$cli" run --modules _build/top.json --toolchain "$moonbin" --out run-top
```

可先检查生成的 `_build/top.json` 再执行评测。CSV 留在本地。查看[下载工具源码](../tools/downloads.mbtx)了解数据来源及校验规则。

## 复现固定演示

```sh
"$cli" prepare --help
"$cli" prepare --suite mvp --toolchain "$moonbin"
"$cli" run --suite mvp --toolchain "$moonbin" --out run-mvp
moon run --target native tools/verify.mbtx -- run-mvp
```

固定演示合并真实模块与预设失败场景。用 [verify.mbtx](../tools/verify.mbtx) 核对目标、测试计数和日志。需要检查筛选、跳转和窄屏布局时，按 `verify.mbtx` 的帮助传入浏览器路径。

- **热缓存**　再次执行 `run`，换一个输出目录以便比较。
- **重新准备**　更新工具链或希望重新构建真实模块时，重新执行 `prepare`。它会校验已有归档并生成新的工作目录。若使用自定义缓存，两个命令需指定同一路径。
- **重置内置样例**　在项目根目录运行 `for dir in examples/*/; do moon -C "$dir" clean; done`。清空整个项目的 `_build` 也会移除默认归档缓存和 CLI。

## 查看与重建报告

打开输出目录中的 `index.html`，按来源或结论筛选，展开目标查看阶段日志。目标失败时 CLI 仍可正常生成报告。参数、运行环境或读写错误会让 CLI 返回非零。整批中止时先查看 `run.log` 和[资源限制与中止](architecture.md#已生效的资源限制)。

```sh
"$cli" report --help
"$cli" report --input run-mvp/results.json --out run-rebuilt
```

重建只读取结果，日志链接仍指向原目录。分享时建议复制原始输出目录，并先检查日志中的本机路径。避免多个进程同时写入同一输出目录。

开发检查见[回归验证](architecture.md#回归验证)。

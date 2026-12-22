# CakeEval

CakeEval 用 Mooncakes 上已发布的模块及其测试用例，为 MoonBit 工具链补充回归测试。
在合并修改或发布新版本前，维护者可以用它检查编译器、核心库和构建工具的变化对下游项目的影响。

CakeEval 使用指定的工具链，在隔离环境中批量编译和测试真实模块，生成离线 HTML 报告。
展开目标即可查看各阶段的命令、耗时和日志，区分编译或测试失败、资源超限和后端不支持等情况。

[浏览在线报告](https://inkydragon.github.io/cake-eval-reports/) · 查看 AllCakes 全量评测与历次下载榜评测结果。

## 功能

- **批量评测**　按名单测试 Mooncakes 模块，可混用指定版本和自动选择的版本。
- **锁定重跑**　保存模块版本、依赖和归档摘要，便于用不同工具链比较同一批目标。
- **资源控制**　限制单目标和整批的时间、磁盘占用。单目标超限后继续评测下一项。
- **结果分析**　在离线看板查看失败阶段，从 JSON 读取测试计数、阶段磁盘占用和日志大小。
- **离线重分析**　用[已保存的原始证据](src/cmd/cake-eval/README.md#离线重分析)重新判定，无需再跑被测模块。
- **静态网站**　[发布精简报告](src/cmd/cake-eval/README.md#生成静态报告网站)，保留全量统计、异常目标详情和筛选后的脱敏日志。

## 安装 CLI

在 Linux 或 WSL2 上准备 MoonBit 工具链、C 编译器和 GNU coreutils。将 MoonBit 的可执行文件目录（默认 `~/.moon/bin`）加入 `PATH`，然后从源码安装：

```sh
git clone https://github.com/inkydragon/cake-eval.git
cd cake-eval
moon install ./src/cmd/cake-eval
cake-eval --version
cake-eval --help
```

## 快速开始

安装后可离开源码仓库。在一个可写的工作目录里，按 Mooncakes 近七天下载量取前 10 名，生成固定版本的评测名单。
下载需要 `curl` 和网络。评测还需要 Bubblewrap、util-linux 等[沙盒依赖](src/cmd/cake-eval/README.md#评测真实模块)，并允许创建非特权用户命名空间。

```sh
cake-eval downloads --top 10 --modules run/top.json
cat run/top.json
cake-eval run --modules run/top.json --out run/top
```

`run/downloads.csv` 保留原始排名，`run/top.json` 会过滤撤回、测试和格式无效的模块，不递补。
用浏览器打开 `run/top/index.html` 查看结果。单个模块失败后会继续评测，整批停止原因见 `run/top/run.log`。

默认评测 `PATH` 中的 `moon`，可用 `--toolchain` 指定其他版本。再次运行请更换输出目录。要复用本次解析的版本和依赖，参见[锁定重跑](src/cmd/cake-eval/README.md#锁定重跑)。
使用 `cake-eval run --help` 查看资源限制和其他参数。

## 相关文档

- [CLI 使用指南](src/cmd/cake-eval/README.md) · 下载榜、真实模块、锁定重跑和报告重建
- [MoonBit 可执行示例](src/README.mbt.md) · 开发者使用库 API 评测仓库样例
- [资源限制与中止](src/cmd/cake-eval/README.md#资源限制与中止) · 时间、磁盘和停止原因
- [项目架构](docs/architecture.md) · 评测流程、隔离边界与结果发布
- [版本记录](CHANGELOG.md) · 已发布和开发中的变更
- [开发计划](https://github.com/inkydragon/cake-eval/blob/dev/TODO.md) · 版本目标、改进项与功能范围

## 设计参考

CakeEval 受 Julia 生态的 [PkgEval.jl](https://github.com/JuliaCI/PkgEval.jl)
及其 [每日评测报告](https://pkgeval-reports.julialang.org/) 启发，使用 MoonBit 独立实现。

## 许可证

可选择按 [MIT](LICENSE-MIT) 或 [Apache-2.0](LICENSE-APACHE) 许可证使用本项目。

SPDX-License-Identifier: MIT OR Apache-2.0

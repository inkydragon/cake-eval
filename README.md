# CakeEval

CakeEval 用 Mooncakes 上已发布的模块及其测试用例，为 MoonBit 工具链补充回归测试。
在合并修改或发布新版本前，维护者可以用它检查编译器、核心库和构建工具的变化对下游项目的影响。

CakeEval 使用指定的工具链，在隔离环境中批量编译和测试真实模块，生成离线 HTML 报告。
展开目标即可查看各阶段的命令、耗时和日志，区分编译或测试失败、资源超限和后端不支持等情况。

## 使用场景

- **工具链开发**：用开发版工具链运行依赖相关语言特性或 API 的模块（包），检查修改是否影响这些用法。
- **版本发布**：用候选工具链评测一批真实模块（包），排查影响多个下游项目的兼容性问题。
- **问题复现**：用锁定名单固定模块和依赖版本，在相同工具链下重跑，结合阶段日志定位失败原因。

## 快速开始

在 Linux 或 WSL2 的项目根目录，用内置样例跑一次评测。
需要 MoonBit 工具链、C 编译器和 GNU coreutils。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --package examples/ok --toolchain "$(command -v moon)" --out run/one
```

用浏览器打开 `run/one/index.html`。

运行 `moon run --target native src/cmd/cake-eval -- --help` 查看可用命令。

## 相关文档

- [使用指南](docs/usage.md) · 真实模块、固定演示、锁定重跑和报告重建
- [资源限制与中止](docs/architecture.md#已生效的资源限制) · 时间、磁盘和停止原因
- [项目架构](docs/architecture.md) · 执行隔离、结果判定和回归验证
- [开发计划](https://github.com/inkydragon/cake-eval/blob/dev/TODO.md) · 版本目标、功能范围与待评估事项

## 设计参考

CakeEval 受 Julia 生态的 [PkgEval.jl](https://github.com/JuliaCI/PkgEval.jl)
及其 [每日评测报告](https://pkgeval-reports.julialang.org/) 启发，使用 MoonBit 独立实现。

## 许可证

可选择按 [MIT](LICENSE-MIT) 或 [Apache-2.0](LICENSE-APACHE) 许可证使用本项目。

SPDX-License-Identifier: MIT OR Apache-2.0

# CakeEval

CakeEval 用指定的 MoonBit 工具链编译和测试模块或包，生成可离线查看的 HTML 报告。
展开目标即可查看各阶段的命令、耗时和日志。


## 快速开始

在 Linux 或 WSL2 的项目根目录，用内置样例跑一次评测。
需要 MoonBit 工具链、C 编译器和 GNU coreutils。

```sh
moon run --target native src/cmd/cake-eval -- run \
  --package examples/ok --toolchain "$(command -v moon)" --out run/one
```

用浏览器打开 `run/one/index.html`。

运行 `moon run --target native src/cmd/cake-eval -- --help` 查看可用命令。

- [使用指南](docs/usage.md) · 真实模块、固定演示、锁定重跑和报告重建
- [资源限制与中止](docs/architecture.md#已生效的资源限制) · 时间、磁盘和停止原因
- [项目架构](docs/architecture.md) · 执行隔离、结果判定和回归验证
- [开发计划](https://github.com/inkydragon/cake-eval/blob/dev/TODO.md) · 版本目标、功能范围与待评估事项

## 许可证

可选择按 [MIT](LICENSE-MIT) 或 [Apache-2.0](LICENSE-APACHE) 许可证使用本项目。

SPDX-License-Identifier: MIT OR Apache-2.0

# CakeEval

[![CI](https://github.com/inkydragon/cake-eval/actions/workflows/ci.yml/badge.svg)](https://github.com/inkydragon/cake-eval/actions/workflows/ci.yml)
[![mooncakes.io](https://img.shields.io/badge/MoonCakes.io-inkydragon%2Fcake--eval-D08A1E)](https://mooncakes.io/docs/inkydragon/cake-eval)

[![CakeEval Reports](https://img.shields.io/badge/CakeEval-Reports-63E2C0?logo=githubpages&logoColor=white)](https://inkydragon.github.io/cake-eval-reports/)

CakeEval 用 Mooncakes 上已发布的模块及其测试用例，为 MoonBit 工具链做回归测试。
在合并修改或发布新版本前，维护者可以用它检查编译器、核心库和构建工具的变化对下游项目的影响。

CakeEval 使用指定的工具链，在断网沙盒中批量编译和测试真实模块，当前评测后端为 `wasm-gc`。
在离线 HTML 报告中展开模块，即可查看安装、编译和测试各阶段的命令、耗时和日志。

[浏览在线报告 (CakeEval Reports)](https://inkydragon.github.io/cake-eval-reports/) · 查看 AllCakes 全量评测与历次下载榜评测结果。

[查看已向上游报告的问题](bugs/README.md#问题报告) · 查阅 CakeEval 发现的问题、复现步骤和对应的 GitHub Issue。

## 快速开始

### 安装 CLI

需要 Linux 或 WSL2、MoonBit 工具链、C 编译器和 Bubblewrap。[安装依赖](src/cmd/cake-eval/README.md#安装) · [从源码安装](src/cmd/cake-eval/README.md#从源码安装)

```sh
moon install inkydragon/cake-eval/cmd/cake-eval
cake-eval --version
```

也可以用 `moonx` 免安装运行 CakeEval，将 `--version` 换成下文的子命令即可。

```sh
moonx inkydragon/cake-eval/cmd/cake-eval@0.5.0 --version
```

### 评测周榜 Top 10

```sh
cake-eval downloads --top 10 --out run/top.csv --modules run/top.json &&
  cake-eval run --modules run/top.json --out run/top
```

用浏览器打开 `run/top/index.html` 查看报告。


## 功能

- **名单生成**　查询 [Mooncakes 下载榜](src/cmd/cake-eval/README.md#下载统计)，导出 CSV 和固定版本的评测名单
- **资源控制**　限制单目标和整批的时间、磁盘占用。单目标超限后继续评测下一项
- **批量评测**　按名单测试 Mooncakes 模块，可混用指定版本和自动选择的版本
- **锁定重跑**　[保存模块、依赖及已识别工具的版本和摘要](src/cmd/cake-eval/README.md#锁定重跑)，便于跨工具链复测
- **结果分析**　在离线看板查看失败阶段和原因，从 JSON 读取测试计数、阶段磁盘占用和日志大小
- **离线重分析**　用[已保存的原始证据](src/cmd/cake-eval/README.md#离线重分析)重新判定，无需再跑被测模块
- **静态网站**　[导出精简报告](src/cmd/cake-eval/README.md#生成静态报告网站)，保留全量统计、异常目标详情和筛选后的脱敏日志


## 相关文档

- [项目架构](docs/architecture.md) · 评测流程、隔离边界与结果发布
- [开发计划](TODO.md) · 版本目标、改进项与功能范围
- [版本记录](CHANGELOG.md) · 已发布和开发中的变更

CLI 使用：

- [CLI 使用指南](src/cmd/cake-eval/README.md) · 下载榜、真实模块、锁定重跑和报告重建
- [资源限制与中止](src/cmd/cake-eval/README.md#资源限制与中止) · 超时、空间不足和停止原因

API 使用：

> CakeEval 的 MoonBit API 仍在快速迭代，**1.0 发布前不保证向后兼容**。

- [MoonBit API 示例](src/README.mbt.md#moonbit-api) · 开发者使用库 API 评测仓库样例
- [数据契约](src/model/README.mbt.md) · 评测输入、结果字段和资源计量


## 许可证

可选择按 [MIT](LICENSE-MIT) 或 [Apache-2.0](LICENSE-APACHE) 许可证使用本项目。

```text
SPDX-License-Identifier: MIT OR Apache-2.0
```

# CakeEval 开发计划

## 开发中 · v0.5.0

- [ ] site: 改进评测报告的链接和导航
    - 给包名链接指定版本，例如 `oboard/moonbit-eval@0.8.26`
    - 失败与受限目标 这个子分类，每一类需要允许用锚点引用
    - 评测报告顶部引用 CakeEval 项目和报告存放项目
- [ ] planner: 根据[模块维护状态与迁移信息](bugs/fr/module-lifecycle.md)筛选评测目标
    - 永久排除已归档、废弃的模块，如 [mizchi/zlib](https://github.com/mizchi/zlib.mbt)
    - 跳过已迁移的旧模块，如 [Milky2018/html](https://mooncakes.io/docs/Milky2018/html)，保留 [moonbit-community/html](https://mooncakes.io/docs/moonbit-community/html)
- [ ] report: 更多统计信息子看板：
    - 单目标资源限制和实际占用，支持排序
    - 包下载量统计：直方图、累计分布图

## 版本目标 · v1.0

- [x] ci: 配置 GitHub Actions
- [ ] test: 完善测试，补充执行隔离、异常中止和结果完整性的回归用例
- [ ] release: 发布到 mooncakes.io
- [x] site: 审阅发布产物并在 GitHub Pages 上线 `cake-eval-reports`
- [ ] report: 支持离线比较两份基线报告

## 改进项

> Better to have.

- results: 从评测结果生成超限目标的复测名单，保留锁定的版本和依赖
- results: 分析包实际的空间占用和改进建议
- report: 允许合并多份结果，生成一份报告（用例：调整资源约束后重跑；二次确认问题）
- eval: 断点续跑
- docs: 向 Mooncakes 反馈包文档的相对目录链接问题。
    `src/README.mbt.md` 中的 `model/` 和 `cmd/cake-eval/` 在 GitHub 可打开目录 README，在 Mooncakes 会被改写为静态资源地址并返回 404。
    - 公开包之间暂用 `https://mooncakes.io/docs/inkydragon/cake-eval/…` 绝对链接。待上游支持后，在两个站点验证目录跳转和章节锚点，再恢复相对链接。
- skill: 打包 cli 能力为 Skill, https://mooncakes.io/skills

### 待评估特性

- 统计包的代码覆盖率：`moon test --enable-coverage`
- 包编译产物分析（WASM）

## 现阶段不做

- 跨平台支持：目前仅 Linux，包含 WSL2
- 多后端支持：当前限定 wasm-gc
- 完整的环境复现：保留环境快照和模块锁，暂不重建宿主环境
- 虚拟机级隔离：现在使用轻量级的隔离环境，便于快速迭代
- 并行或分布式：目前仅考虑单机串行执行
- 指定工具链 commit 自动编译工具链

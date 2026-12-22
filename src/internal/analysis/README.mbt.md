# 从命令证据判定结果

`analyze` 只接收封存的目标观测和按操作排序的输出。文件读取、工具探测和进程执行均在包外。

## 从证据定位失败

按触发操作的命令确定[父阶段与子步骤](../../model/README.mbt.md)。安装时准备工具失败归入 `install/tools`。
同一个工具由生成规则调用时，依据调用命令归入 `build/prebuild` 或 `test/prebuild`。
没有可靠证据时只标父阶段，例如无法细分的测试规划错误。

以[预构建失败用例](analysis_wbtest.mbt) 中的 `/bin/sh: 1: node: not found` 为例。
若 `moon test` 非零退出且失败任务指向预构建，`stages[2].steps` 中的 `prebuild` 步骤保存任务证据。
[日志匹配](reason.mbt)给出 `reason.code = missing_tool`、`source = log_pattern` 和 `subject = node`。
单凭这行输出无法确认预构建失败，也无法推断测试用例已经执行。

任务中的 Package 可能属于依赖。它能帮助定位失败位置，但不能据此判定责任归属或认定依赖的测试已运行。

## Moon 任务如何映射

以下标识核对自 `moon 0.1.20261207` 的[源码提交 454d7df][moon]。同一个任务在不同命令中可以对应不同的展示步骤。

| 原生任务 | `moon build` 下 | `moon test` 下 |
| --- | --- | --- |
| `RunPrebuild_N` | `prebuild` | `prebuild` |
| `BuildCore`、`BuildCStub_N`、`CompileGeneratedC` | `compile` | `compile` |
| `LinkCore`、`LinkWasmObjects`、`MakeExecutable` | `link` | `compile` |
| `GenerateTestInfo`、`GenerateTestDriver` | 通常不涉及 | `compile` |

`N` 是任务序号。保留原始标识，例如 `demo/observe@BlackboxTest@BuildCore`。需要关联起止事件时，在同一命令内按任务 ID 配对。并行输出中相邻的两行可能来自不同任务。规划失败可能早于任何任务事件。

[任务名称][actions]和[预构建编号][prebuild]是 Moon 内部实现。n2 日志不保证跨版本稳定。
仅有开始事件时状态为 `unknown`。保留未知动作及目标种类的原名。
多个失败动作指向不同步骤时，原因归父阶段，各动作仍保留在相应层级。

## 诊断与测试

- [编译器诊断][diagnostic]需要错误级别、消息、文件和位置。保存同一诊断中的错误码。
  [任务失败][failure]可以定位动作，但子任务退出码不能从父命令复制。
- [测试事件][events]提供用例名称和失败消息。[最终摘要][counts]需完整且计数守恒，
  参见[测试协议][tests]。退出码与计数冲突时保留计数并判命令失败。
  成功退出但摘要无效时标记 `test/collect` 未判定。超时和编译失败不采用部分计数。
- [日志模式](reason.mbt)只在对应操作失败后解释。缺少工具、输入或依赖等消息
  只能辅助归因，目标程序也能打印相似文本。清单路径按当次工作区成员索引精确匹配。
  [包源探针](registry.mbt)结合实际请求与诊断，不按样本名称推断。
- 预构建失败时，只有适配器拒绝的请求与安装阶段记录的不可用工具完全匹配，才归入环境异常。
  单独的日志标记只能作为原因线索。
- 计时仅汇总有效的工具事件。累计值超出毫秒字段范围时省略，不能用任意耗时阈值丢弃较慢的任务。
- 预算监测优先于命令判定。阶段之间触发限制时单独保留终止记录。

[moon]: https://github.com/moonbitlang/moon/tree/454d7df791339b2ef343aaca29903cce401f665c
[actions]: https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/moonbuild-rupes-recta/src/model.rs#L536-L607
[prebuild]: https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/moonbuild-rupes-recta/src/build_lower/context.rs#L282-L299
[diagnostic]: https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/moonbuild/src/execution/diagnostics.rs#L63-L74
[failure]: https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/moonbuild/src/execution/mod.rs#L282-L355
[tests]: https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/docs/dev/reference/tests.md
[events]: https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/moon/src/run/runtest.rs#L868-L985
[counts]: https://github.com/moonbitlang/moon/blob/454d7df791339b2ef343aaca29903cce401f665c/crates/moon/src/cli/test.rs#L203-L243

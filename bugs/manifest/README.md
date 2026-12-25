# Module 清单兼容性跟踪

2026-12-22 AllCakes 评测了 4,461 个模块。1,129 个目标因清单问题中止，其中 759 个指向自身，370 个指向依赖。

下表按依赖模块名合并版本，收录至少阻塞两个目标的 24 个模块，共涉及 44 个版本、347 个下游目标。下游数只统计当次评测首先报错的依赖，包含间接依赖，排除模块自身。

2026-12-25 复核了 Mooncakes 发布状态和归档，用 Moon 0.1.20261207 的 `moon tree --json` 检查模块自身的清单。未重新编译或测试下游。

## 评测所用 Moon 版本仍会拒绝的清单

CakeEval 将依赖作为工作区成员加载。[moon#2590](https://github.com/moonbitlang/moon/pull/2590) 拒绝项目和工作区成员中的 `include`、`exclude`，但允许普通注册表依赖保留这些字段。[moon#2818](https://github.com/moonbitlang/moon/pull/2818) 后来将它们视为未知选项。打包过滤仍需迁移到 [`.moonignore` 或 `.gitignore`](https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html)。

| 模块 | 受阻下游数 | 复核版本 | 待处理 |
| --- | ---: | --- | --- |
| [kawaz/grapheme](grapheme.md) | 9 | 0.10.4 | 移除 `exclude` |
| [bikallem/blit](blit.md) | 5 | 0.2.2 | 迁移 `moon.mod.json` |
| [Kaida-Amethyst/path](https://mooncakes.io/docs/Kaida-Amethyst/path) | 3 | 0.1.1 | [默认分支](https://github.com/moonbit-community/path.mbt/blob/master/moon.mod) 已迁移，待发布 |

## 已迁移模块

| 原模块 | 受阻下游数 | 新模块 | 受影响的下游 |
| --- | ---: | --- | --- |
| [Milky2018/html@0.1.2](https://mooncakes.io/docs/Milky2018/html) | 2 | [moonbit-community/html@0.2.5](https://mooncakes.io/docs/moonbit-community/html) | `kokic/tinymark@0.3.9`、`kokic/tim@0.3.1` |

旧模块仍可查询，未标记撤回。后续评测选用新模块，历史统计保留原模块名。

## 已有兼容清单的发布版

以下 18 个模块的旧版本共阻塞 324 个下游目标。优先检查下游锁定的版本。清单可读取不代表依赖图、后端和 API 均兼容。例如 `Milky2018/moonchor@0.19.2` 仍依赖使用 `exclude` 的 `moonbitlang/async@0.21.2`。

| 模块 | 受阻下游数 | 旧版报错 | 复核版本 |
| --- | ---: | --- | --- |
| [moonbitlang/async](https://mooncakes.io/docs/moonbitlang/async@0.22.11) | 152 | `exclude` / `moon.mod.json` | 0.22.11 |
| [moonbitlang/regexp](https://mooncakes.io/docs/moonbitlang/regexp@0.3.7) | 47 | `exclude` / `moon.mod.json` | 0.3.7 |
| [mizchi/simd](https://mooncakes.io/docs/mizchi/simd@0.6.2) | 35 | `exclude` | 0.6.2 |
| [moonbit-community/treesitter](https://mooncakes.io/docs/moonbit-community/treesitter@0.1.2) | 29 | `exclude` | 0.1.2 |
| [moonbit-community/rabbita](https://mooncakes.io/docs/moonbit-community/rabbita@0.20.0) | 13 | `moon.mod.json` | 0.20.0 |
| [moonbitlang/x](https://mooncakes.io/docs/moonbitlang/x@0.5.10) | 13 | `moon.mod.json` | 0.5.10 |
| [moonbitlang/quickcheck](https://mooncakes.io/docs/moonbitlang/quickcheck@0.15.2) | 7 | `moon.mod.json` | 0.15.2 |
| [moonbit-community/harfbuzz](https://mooncakes.io/docs/moonbit-community/harfbuzz@0.2.0) | 4 | `moon.mod.json` | 0.2.0 |
| [Milky2018/moonchor](https://mooncakes.io/docs/Milky2018/moonchor@0.19.2) | 3 | `moon.mod.json` | 0.19.2 |
| [Ridge-Lab/moonwavkit](https://mooncakes.io/docs/Ridge-Lab/moonwavkit@0.2.0) | 3 | `exclude` | 0.2.0 |
| [TheWaWaR/clap](https://mooncakes.io/docs/TheWaWaR/clap@0.3.0) | 3 | `moon.mod.json` | 0.3.0 |
| [moonbit-community/prettyprinter](https://mooncakes.io/docs/moonbit-community/prettyprinter@0.4.12) | 3 | `moon.mod.json` | 0.4.12 |
| [hustcer/fzip](https://mooncakes.io/docs/hustcer/fzip@0.10.0) | 2 | `moon.mod.json` | 0.10.0 |
| [mizchi/crater-core](https://mooncakes.io/docs/mizchi/crater-core@0.19.3) | 2 | `moon.mod.json` | 0.19.3 |
| [mizchi/llm](https://mooncakes.io/docs/mizchi/llm@0.3.3) | 2 | `moon.mod.json` | 0.3.3 |
| [moonbit-community/cmark](https://mooncakes.io/docs/moonbit-community/cmark@0.4.20) | 2 | `moon.mod.json` | 0.4.20 |
| [moonbit-community/opentelemetry](https://mooncakes.io/docs/moonbit-community/opentelemetry@0.2.0) | 2 | `exclude` | 0.2.0 |
| [moonbitlang/parser](https://mooncakes.io/docs/moonbitlang/parser@0.4.11) | 2 | `exclude` | 0.4.11 |

## 注册表已标记撤回的版本

| 复核版本 | 受阻下游数 | 注册表迁移建议 |
| --- | ---: | --- |
| `moonbit-community/miniio@0.2.1` | 2 | use moonbitlang/async or peter-jerry-ye/wasi instead. |
| `tonyfettes/unicode@0.4.0` | 2 | Use moonbit-community/unicode instead |

## 其他清单错误

- [nodex/ssmp@0.1.1](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-1910) 同时发布了 `moon.mod` 和 `moon.mod.json`。Moon 读取 `moon.mod` 时在首行 `[module]` 的 `[` 处报错。该文件声明的版本为 `0.1.0`，与 JSON 清单和发布版本 `0.1.1` 不一致。建议统一为一份语法正确、版本一致的 `moon.mod`。

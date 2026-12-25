# CakeEval 上游问题索引

## 功能请求（FR）

1. [Mooncakes 模块维护状态与迁移信息](fr/module-lifecycle.md)（草稿）

## 问题报告

1. 依赖版本缺失
   - moonbitlang/moon · [HTTP 注册表错误未准确指出缺失版本](dependency/moon.md)（草稿）
   - moonbitlang/mooncakes.io · [已发布的 parser 和 cmark 引用不可用的依赖版本](dependency/mooncakes.md)（草稿）
1. [Module 清单兼容性](manifest/README.md) · [已迁移模块](manifest/README.md#已迁移模块)
   - bikallem/blit#1 · [blit](manifest/blit.md)
   - kawaz/grapheme.mbt#1 · [grapheme](manifest/grapheme.md)
1. `panic` 测试不再将 `raise` 视为通过 · [moonbitlang/moon#2707](https://github.com/moonbitlang/moon/pull/2707)
   - marianoguerra/tailwindcss-moonbit#1 · [tailwindcss](panic-raise/tailwindcss.md)
   - moonbit-community/pandas#21 · [pandas](panic-raise/pandas.md)
   - myc1234567/moon_metric_lab#1 · [moon_metric_lab](panic-raise/moon-metric-lab.md)
   - 001-Elsa/moonlimit#1 · [moonlimit](panic-raise/moonlimit.md)
1. moonbitlang/core#5373 · [`@json.parse` 接受超过显式嵌套深度限制的输入](json-depth/bug.md)
1. `Byte` 显示格式变更导致快照测试失败 · [moonbitlang/core#4795](https://github.com/moonbitlang/core/pull/4795)
   - horideicom/jww_parser.mbt#7 · [jww_parser](byte-display/jww-parser.md)
   - cghyyrrt/moonbit-pcap#1 · [moonbit-pcap](byte-display/moonbit-pcap.md)
   - geniuszby/pagelens#1 · [pagelens](byte-display/pagelens.md)
   - mizchi/zlib.mbt · [zlib](byte-display/zlib.md)（仓库已归档，未上报）
1. moonbitlang/mooncakes.io#214 · [版本号含 `+` 时 Download zip 返回 404](mooncakes.io/download-zip.md)
1. moonbitlang/moonbit-docs#1449 · [JS 后端错误编译枚举构造器中的连续随机数调用](eval-order/bug.md)
1. superbigcup325/moonlake#58 · [QuickCheck 种子 37 触发向量与标量求值一致性测试失败](moonlake/bug.md)
1. moonbitlang/moonbit-docs#1448 · [扩展枚举使用 `%unsafe_obj_block_tag` 触发编译器内部错误](command/ice.md)

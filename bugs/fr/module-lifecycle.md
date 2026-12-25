# FR：在 Mooncakes 提供结构化的模块维护状态和迁移信息

希望维护者可以在 Mooncakes 标记模块已停止维护或已迁移，并在迁移时指定新模块名。用户访问旧模块页面时可以直接找到去向，生态工具也能避免将新旧模块重复计入活跃项目。

## 实际案例

- [Milky2018/html](https://mooncakes.io/docs/Milky2018/html) 已迁移到 [moonbit-community/html](https://mooncakes.io/docs/moonbit-community/html)。两个模块名都能查到，旧模块页面缺少指向新模块的结构化信息。
- [mizchi/zlib](https://github.com/mizchi/zlib.mbt#readme) 已归档，维护者说明 0.4.12 是最后一个版本，并建议使用标准库中的 `compress/flate`、`compress/zlib` 和 `compress/gzip`。这种情况没有唯一的替代模块。

查询 `Milky2018/html@0.1.2` 和 `mizchi/zlib@0.4.12` 时，`moon view --json` 均返回 `yanked: false` 和 `yanked_reason: null`。现有 [`moon deprecate --reason`](https://github.com/moonbitlang/moon/blob/main/docs/manual/src/commands.md#moon-deprecate) 可以填写弃用原因，但工具很难从自由文本中可靠提取迁移关系。

## 建议

在模块级别增加可选的维护状态和替代模块名，由维护者声明并可撤销。例如，旧模块的注册表 API 和 `moon view --json` 可以返回以下信息。

```json
{
  "module": "Milky2018/html",
  "lifecycle": "moved",
  "replaced_by": "moonbit-community/html"
}
```

- 已迁移时，在旧模块页面展示新模块链接。停止维护时可声明 `unmaintained`，省略 `replaced_by`，用说明文字提供迁移建议。
- 未声明状态时保留未知状态，避免仅凭 GitHub 仓库归档或转移自动推断。
- 保持现有版本选择和依赖解析行为。迁移提示不自动改写下游依赖，也不承诺 API 兼容。

如果希望先支持最常见的迁移场景，可以先在现有弃用信息中增加可选的 `replaced_by` 字段。

> Found by [CakeEval](https://github.com/inkydragon/cake-eval)

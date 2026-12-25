# The unclosed CSS block test fails when the parser raises InvalidCss in marianoguerra/tailwindcss@0.5.0

In `css_parser_wbtest.mbt:61`, the test `panic CSS parser rejects unclosed blocks` calls `parse_css(".foo { color: red;")`. The parser rejects the input with `InvalidCss(Unclosed block at offset 18)`, but the test still fails.

[moonbitlang/moon#2707](https://github.com/moonbitlang/moon/pull/2707) changed how Moon evaluates synchronous `panic` tests. On wasm-gc with MoonBit 1.0.0-rc2, only a runtime panic satisfies the test. An uncaught `raise` used to count as a panic and now fails the test.

### Reproduction

Run in an empty directory with MoonBit installed. Run `moon update` first if the registry index is missing or outdated.

```sh
moon fetch marianoguerra/tailwindcss@0.5.0 --no-update
cd .repos/marianoguerra/tailwindcss/0.5.0
moon test . --target wasm-gc
```

I changed only the affected test, removing the `panic` prefix and checking that the call raised an error. The root package went from **60 passed, 1 failed** to **61 passed, 0 failed**. The same 96 tests were unsupported in both runs.

Check that the unclosed block raises `InvalidCss` so an unrelated parser error cannot satisfy the test. [Core’s migration](https://github.com/moonbitlang/core/commit/6705f94e45ada51d3a7185a46134c819068f3754) shows how to match a specific error with `catch` and fail on `noraise`, or use `@test.assert_raise` when any error is acceptable.

Tested with [marianoguerra/tailwindcss@0.5.0](https://github.com/marianoguerra/tailwindcss-moonbit) on Linux x86_64, moon 0.1.20261207 (454d7df), moonc and core 1.0.0-rc2+ca74ebe6d. Dependencies used were `moonbitlang/async@0.22.5`, `moonbitlang/x@0.5.5`.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval) · [AllCakes report](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-983)

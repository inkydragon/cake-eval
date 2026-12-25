# 3 panic tests fail on catchable errors in smallbearrr/pandas@0.8.0

In `src/lib/pandas/series_test.mbt:89`, calling `variance()` on a string series raises `InvalidType(unsupported type)`. The other two failures cover an empty series and an invalid `keep` argument to `unique`.

[moonbitlang/moon#2707](https://github.com/moonbitlang/moon/pull/2707) changed how Moon evaluates synchronous `panic` tests. On wasm-gc with MoonBit 1.0.0-rc2, only a runtime panic satisfies the test. An uncaught `raise` used to count as a panic and now fails the test.

### Reproduction

Run in an empty directory with MoonBit installed. Run `moon update` first if the registry index is missing or outdated.

```sh
moon fetch smallbearrr/pandas@0.8.0 --no-update
cd .repos/smallbearrr/pandas/0.8.0
moon test src/lib/pandas --target wasm-gc
```

I changed only the affected tests, removing the `panic` prefix and checking that each call raised an error. The pandas package went from **76 passed, 3 failed** to **79 passed, 0 failed**.

Check for `InvalidType` in the string series and invalid `keep` cases, and `EmptyArrayError` in the empty series case. [Core’s migration](https://github.com/moonbitlang/core/commit/6705f94e45ada51d3a7185a46134c819068f3754) shows how to match a specific error with `catch` and fail on `noraise`, or use `@test.assert_raise` when any error is acceptable.

Tested with [smallbearrr/pandas@0.8.0](https://github.com/moonbit-community/pandas) on Linux x86_64, moon 0.1.20261207 (454d7df), moonc and core 1.0.0-rc2+ca74ebe6d. Dependencies used were `moonbit-community/NyaCSV@0.3.4`, `moonbitlang/x@0.5.8`.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval) · [AllCakes report](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-682)

# 8 panic tests fail on catchable errors in myc1234567/moon_metric_lab@0.1.3

In `clustering/clustering_test.mbt:44`, `silhouette_score([[1.0], [2.0], [3.0]], [0, 0, 0])` raises `MetricError.InvalidInput` for a single cluster. The same test pattern occurs in the core, ranking, regression and report packages.

[moonbitlang/moon#2707](https://github.com/moonbitlang/moon/pull/2707) changed how Moon evaluates synchronous `panic` tests. On wasm-gc with MoonBit 1.0.0-rc2, only a runtime panic satisfies the test. An uncaught `raise` used to count as a panic and now fails the test.

### Reproduction

Run in an empty directory with MoonBit installed. Run `moon update` first if the registry index is missing or outdated.

```sh
moon fetch myc1234567/moon_metric_lab@0.1.3 --no-update
cd .repos/myc1234567/moon_metric_lab/0.1.3
moon test clustering core ranking regression report --target wasm-gc
```

I changed only the affected tests, removing the `panic` prefix and checking that each call raised an error. The selected packages went from **18 passed, 8 failed** to **26 passed, 0 failed**.

For the single-cluster case, check for `MetricError.InvalidInput` so a dimension mismatch cannot satisfy the test. [Core’s migration](https://github.com/moonbitlang/core/commit/6705f94e45ada51d3a7185a46134c819068f3754) shows how to match a specific error with `catch` and fail on `noraise`, or use `@test.assert_raise` when any error is acceptable.

Tested with [myc1234567/moon_metric_lab@0.1.3](https://github.com/myc1234567/moon_metric_lab) on Linux x86_64, moon 0.1.20261207 (454d7df), moonc and core 1.0.0-rc2+ca74ebe6d.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval) · [AllCakes report](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-1216)

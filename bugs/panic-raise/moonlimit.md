# 27 panic tests fail on catchable errors in 001-Elsa/moonlimit@0.2.3

In `internal/moon_floating/libmp/gammazeta/gammazeta_test.mbt:325`, `mpf_factorial(-1, 80, @mpf.round_nearest)` raises `ValueError("mpf_factorial: n must be non-negative")`. The same test pattern occurs across six packages.

[moonbitlang/moon#2707](https://github.com/moonbitlang/moon/pull/2707) changed how Moon evaluates synchronous `panic` tests. On wasm-gc with MoonBit 1.0.0-rc2, only a runtime panic satisfies the test. An uncaught `raise` used to count as a panic and now fails the test.

### Reproduction

Run in an empty directory with MoonBit installed. Run `moon update` first if the registry index is missing or outdated.

```sh
moon fetch 001-Elsa/moonlimit@0.2.3 --no-update
cd .repos/001-Elsa/moonlimit/0.2.3
lib=internal/moon_floating/libmp
moon test "$lib/gammazeta" "$lib/libelefun" "$lib/libhyper" "$lib/libmpi" "$lib/mpc" "$lib/mpf" --target wasm-gc
```

I changed only the affected tests, removing the `panic` prefix and checking that each call raised an error. The selected packages went from **244 passed, 27 failed** to **271 passed, 0 failed**.

For the negative factorial case, check for `ValueError` so an unrelated arithmetic error cannot satisfy the test. [Core’s migration](https://github.com/moonbitlang/core/commit/6705f94e45ada51d3a7185a46134c819068f3754) shows how to match a specific error with `catch` and fail on `noraise`, or use `@test.assert_raise` when any error is acceptable.

Tested with [001-Elsa/moonlimit@0.2.3](https://github.com/001-Elsa/moonlimit) on Linux x86_64, moon 0.1.20261207 (454d7df), moonc and core 1.0.0-rc2+ca74ebe6d.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval) · [AllCakes report](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-525)

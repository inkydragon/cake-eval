# 5 tests fail on geniuszby/pagelens 0.1.0 after the Byte display change

In [geniuszby/pagelens@0.1.0](https://github.com/geniuszby/pagelens), `snapshot_test.mbt:35` expects `b'\x50'` but `inspect` prints `80`. Two failures are in `snapshot_test.mbt` and three in `binary_test.mbt`.

[moonbitlang/core#4795](https://github.com/moonbitlang/core/pull/4795) changed the default `Show` output for a single `Byte` to decimal. Every reported difference preserves the numeric byte value.

### Reproduction

Run in an empty directory with MoonBit installed. Run `moon update` first if the registry index is missing or outdated.

```sh
moon fetch geniuszby/pagelens@0.1.0 --no-update
cd .repos/geniuszby/pagelens/0.1.0
moon test . --target wasm-gc
```

Observed **50/55 passing**. Updating only the expected byte text in test snapshots gave **55/55 passing** for the same target and packages. For tests that check byte values, direct equality assertions would avoid depending on display formatting.

Tested with moon 0.1.20261207 (454d7df), moonc and core 1.0.0-rc2+ca74ebe6d on Linux x86_64. Dependency used: `moonbitlang/x@0.4.49`.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval)

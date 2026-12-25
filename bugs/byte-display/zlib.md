> # This repo was archived by the owner on Nov 13, 2026. It is now read-only.
> https://github.com/mizchi/zlib.mbt

# 9 tests fail on mizchi/zlib 0.4.12 after the Byte display change

In [mizchi/zlib@0.4.12](https://github.com/mizchi/zlib.mbt), `src/zlib_test.mbt:33` expects `b'\x68'` but `inspect` prints `104`. The failures are in `src/zlib_test.mbt` and cover zlib, deflate, gzip and the fixture loader.

[moonbitlang/core#4795](https://github.com/moonbitlang/core/pull/4795) changed the default `Show` output for a single `Byte` to decimal. Every reported difference preserves the numeric byte value.

### Reproduction

Run in an empty directory with MoonBit installed. Run `moon update` first if the registry index is missing or outdated.

```sh
moon fetch mizchi/zlib@0.4.12 --no-update
cd .repos/mizchi/zlib/0.4.12
moon test src --target wasm-gc
```

Observed **27/36 passing**. Updating only the expected byte text in test snapshots gave **36/36 passing** for the same target and packages. For tests that check byte values, direct equality assertions would avoid depending on display formatting.

Tested with moon 0.1.20261207 (454d7df), moonc and core 1.0.0-rc2+ca74ebe6d on Linux x86_64. Dependency used: `moonbitlang/x@0.5.7`.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval)

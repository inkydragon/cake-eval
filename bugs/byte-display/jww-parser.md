# 2 tests fail on f4ah6o/jww_parser 0.202609.1 after the Byte display change

In [f4ah6o/jww_parser@0.202609.1](https://github.com/f4ah6o/jww_parser.mbt), `core/core_test.mbt:45` expects `b'\x4A'` but `inspect` prints `74`. The RGB snapshot in `core/core_test.mbt:141` also changes to `{r: 0, g: 192, b: 192}`.

[moonbitlang/core#4795](https://github.com/moonbitlang/core/pull/4795) changed the default `Show` output for a single `Byte` to decimal. Every reported difference preserves the numeric byte value.

### Reproduction

Run in an empty directory with MoonBit installed. Run `moon update` first if the registry index is missing or outdated.

```sh
moon fetch f4ah6o/jww_parser@0.202609.1 --no-update
cd .repos/f4ah6o/jww_parser/0.202609.1
moon test core --target wasm-gc
```

Observed **12/14 passing**. Updating only the expected byte text in test snapshots gave **14/14 passing** for the same target and packages. For tests that check byte values, direct equality assertions would avoid depending on display formatting.

Tested with moon 0.1.20261207 (454d7df), moonc and core 1.0.0-rc2+ca74ebe6d on Linux x86_64. Dependency used: `f4ah6o/encoding_sjis@0.1.1`.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval)

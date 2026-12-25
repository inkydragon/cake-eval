# 11 tests fail on cghyyrrt/moonbit-pcap 0.1.2 after the Byte display change

In [cghyyrrt/moonbit-pcap@0.1.2](https://github.com/cghyyrrt/moonbit-pcap), `src/binary/byte_queue_test.mbt:7` expects `b'\x61'` but `inspect` prints `97`. Four tests fail in `src/binary` and seven in `src/layers`, including the DNP3 and L4/L7 fixtures.

[moonbitlang/core#4795](https://github.com/moonbitlang/core/pull/4795) changed the default `Show` output for a single `Byte` to decimal. Every reported difference preserves the numeric byte value.

### Reproduction

Run in an empty directory with MoonBit installed. Run `moon update` first if the registry index is missing or outdated.

```sh
moon fetch cghyyrrt/moonbit-pcap@0.1.2 --no-update
cd .repos/cghyyrrt/moonbit-pcap/0.1.2
moon test src/binary src/layers --target wasm-gc
```

Observed **30/41 passing**. Updating only the expected byte text in test snapshots gave **41/41 passing** for the same target and packages. For tests that check byte values, direct equality assertions would avoid depending on display formatting.

Tested with moon 0.1.20261207 (454d7df), moonc and core 1.0.0-rc2+ca74ebe6d on Linux x86_64.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval)

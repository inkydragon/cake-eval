# Moonlake 0.6.4: eval_vec / eval_scalar property fails with QuickCheck seed 37

### Reproduction

No Git clone or CakeEval checkout is needed. Use a fresh directory outside any MoonBit workspace. With MoonBit installed, run `moon update` once if your local registry index is missing or outdated.

#### 1. Run the published test unchanged

Copy this block into a shell. The first `moon test` resolves the dependencies declared in `moon.mod`. The test exits with code 2.

```sh
mkdir moonlake-repro
cd moonlake-repro
moon fetch superbigcup325/moonlake@0.6.4 --no-update
cd .repos/superbigcup325/moonlake/0.6.4
moon test engine/property_test.mbt --target wasm-gc \
  --filter 'property: eval_vec agrees with eval_scalar on random expressions'
```

Output excerpt from `engine/property_test.mbt:648`:

```text
*** [9/0/60] Failed! Falsified.
77083
Total tests: 1, passed: 0, failed: 1.
```

#### 2. Replay the failing input directly

QuickCheck 0.15.0 uses seed `37` by default. The reported value `77083` is the input to `vprop_case`.

Stay in the fetched module directory. Run this block once to append a diagnostic test to the temporary copy and display the exception:

```sh
cat >> engine/property_test.mbt <<'MBT'

///|
test "fixed 77083" {
  assert_true(vprop_case(77083))
}
MBT
moon test engine/property_test.mbt --target wasm-gc --filter 'fixed 77083'
```

Output excerpt (exit 2):

```text
sql error (execute): integer overflow: int64 * left the int64 range (cast an operand to float64 to keep going)
Total tests: 1, passed: 0, failed: 1.
```

### Environment

- Ubuntu 22.04.5 LTS, WSL2, x86_64
- Target: wasm-gc
- moon and moonrun 0.1.20261207 (454d7df)
- moonc and core 1.0.0-rc2+ca74ebe6d
- superbigcup325/moonlake 0.6.4
- moonbitlang/quickcheck 0.15.0, moonbitlang/x 0.5.6, superbigcup325/colenc 0.1.3

> Found by [CakeEval](https://github.com/inkydragon/cake-eval)

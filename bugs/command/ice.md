# ICE: %unsafe_obj_block_tag on an extensible enum crashes link-core on wasm-gc, JS and native

I encountered this while testing Yoorkin/command@0.4.0. The example below needs no third-party dependencies. The compiler reports an internal error in `moonc link-core` before the test runs. On wasm, both calls print 0. A separate ordinary enum control ran successfully on native but still triggered internal errors on wasm-gc and JS.

If this internal primitive is unsupported here, could the compiler issue a diagnostic at the call or declaration site?

### Code

- Target: wasm-gc, js, native

Save this as `ice.mbt` in an empty directory.

```moonbit
pub(all) extenum Value {}

pub extenum Value += {
  A(Int)
  B(Int)
}

fn tag(x : Value) -> Int = "%unsafe_obj_block_tag"

test "extension tags" {
  println(tag(A(0)))
  println(tag(B(1)))
}
```

Run each test command separately in that directory.

```sh
echo 'name = "repro/ice"' > moon.mod
touch moon.pkg
moon test --target wasm-gc --frozen
moon test --target js --frozen
moon test --target native --frozen
```

### Environment

- OS: Linux (WSL2)
- OS distribution and/or version: Ubuntu 22.04.5 LTS, kernel 6.6.87.2-microsoft-standard-WSL2
- CPU Architecture: x86_64

`moon version --all`

```text
moon 0.1.20261207 (454d7df 2026-12-07) ~/.moon/bin/moon
moonc v1.0.0-rc2+ca74ebe6d (2026-12-04) ~/.moon/bin/moonc
moonrun 0.1.20261207 (454d7df 2026-12-07) ~/.moon/bin/moonrun
```

### Error output

wasm-gc (exit 1, excerpt)

```text
This is a bug in the compiler.
...
Error: Unsupported primitive @unsafe_obj_block_tag
```

js (exit 1, excerpt)

```text
This is a bug in the compiler.
...
Error: File "moonc.ml", line 436971, characters 40-46: Assertion failed
```

native (exit 1, excerpt)

```text
This is a bug in the compiler.
...
Error: Machine_error(kind=unsupported; who="Machine_of_clam_lower.lower_runtime_get_constructor_tag"; message="large enum constructor tags are not lowered"; function="@_M0FP25repro3ice27____test__6963652e6d6274__0")
```

> Found by [CakeEval](https://github.com/inkydragon/cake-eval)

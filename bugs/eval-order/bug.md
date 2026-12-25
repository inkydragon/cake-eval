# JS miscompiles consecutive RNG draws in enum constructor arguments

Two draws from the same mutable generator return 1 and 6. When both calls appear in an enum constructor, JS release builds put 6 in both fields. In debug builds, making the second draw fallible reverses the values even though it succeeds.

### Reproduction

In an empty directory, save the following as `order.mbt`. No dependencies are needed.

```moonbit
priv struct Rng {
  mut state : Int
}

fn Rng::next(self : Rng) -> Int {
  self.state = (self.state * 5 + 1) % 16
  self.state
}

fn draw(r : Rng) -> Int raise {
  if r.state < 0 { fail("invalid seed") }
  r.next()
}

priv enum Sample {
  Two(Int, Int)
  Named(a~ : Int, b~ : Int)
}

fn pair(a~ : Int, b~ : Int) -> Sample {
  Two(a, b)
}

fn show(s : Sample) -> String {
  match s {
    Two(a, b) | Named(a~, b~) => "\{a},\{b}"
  }
}

test "draw order" {
  let r : Rng = { state: 0 }
  let a = r.next()
  let b = draw(r)
  let expected = show(Two(a, b))
  r.state = 0
  let plain = show(Two(r.next(), r.next()))
  r.state = 0
  let both = show(Two(draw(r), draw(r)))
  r.state = 0
  let function_call = show(pair(a=r.next(), b=draw(r)))
  r.state = 0
  let named = show(Named(a=r.next(), b=draw(r)))
  r.state = 0
  let mixed = show(Two(r.next(), draw(r)))
  println("explicit=\{expected} plain=\{plain} both=\{both} function=\{function_call} named=\{named} mixed=\{mixed} state=\{r.state}")
  assert_eq(expected, "1,6")
  assert_eq(plain, expected)
  assert_eq(both, expected)
  assert_eq(function_call, expected)
  assert_eq(mixed, expected)
  assert_eq(named, expected)
}
```

Run the test commands separately. Both JS runs exit with code 2.

```sh
echo 'name = "repro/order"' > moon.mod
touch moon.pkg
moon test --target js --frozen
moon test --target js --frozen --release
moon test --target wasm-gc --frozen
```

### Expected and observed results

Every case starts at state 0 and performs two successful draws. The expected pair is `1,6`. The final state is 6.

| Case | JS debug | JS release | wasm-gc, wasm, native (both modes) |
| --- | --- | --- | --- |
| Explicit bindings | 1,6 | 1,6 | 1,6 |
| Two ordinary draws | 1,6 | **6,6** | 1,6 |
| Two fallible draws | 1,6 | 1,6 | 1,6 |
| Function, second draw fallible | 1,6 | 1,6 | 1,6 |
| Labelled constructor, second draw fallible | **6,1** | **6,6** | 1,6 |
| Positional constructor, second draw fallible | **6,1** | **6,6** | 1,6 |

### Generated JavaScript

For `Two(r.next(), r.next())`, the release build emits the following sequence (generated names shortened):

```js
r.state = ((Math.imul(r.state, 5) | 0) + 1 | 0) % 16 | 0;
r.state = ((Math.imul(r.state, 5) | 0) + 1 | 0) % 16 | 0;
const plain = show(new Two(r.state, r.state));
```

Both reads see the final state. Neither possible sequential ordering of the two calls would produce this pair.

In debug mode the generated code for `Two(r.next(), draw(r))` calls `draw(r)` and checks its result before evaluating `r.next()` inside the constructor. The ordinary function call saves the first draw before calling `draw`.

### Environment

- Ubuntu 22.04.5 LTS (WSL2), x86_64, Node.js v24.22.2
- moon and moonrun 0.1.20261207 (454d7df)
- moonc and core 1.0.0-rc2+ca74ebe6d

Related references: [labelled arguments](https://docs.moonbitlang.com/en/latest/language/fundamentals.html#labelled-arguments), [discussion of left-to-right evaluation](https://github.com/moonbitlang/moonbit-docs/issues/361#issuecomment-2547433383).

> Found by [CakeEval](https://github.com/inkydragon/cake-eval)

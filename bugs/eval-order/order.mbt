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

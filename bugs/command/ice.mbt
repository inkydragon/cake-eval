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

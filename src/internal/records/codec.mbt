///|
/// MoonBit's default Int64 codec uses strings. Keep bounded byte fields numeric.
pub fn[T : @json.ToJson] encode(value : T) -> String {
  @json.ToJson::to_json(value).stringify(
    indent=2,
    replacer=Replacer((key, j) => {
      if key.has_suffix("_bytes") && j is String(s) {
        let n = @string.parse_int64(s) catch { _ => return Some(j) }
        return Some(Json::number(n.to_double()))
      }
      Some(j)
    }),
  )
}

///|
pub fn[T : @json.FromJson] decode(text : String) -> T raise {
  @json.from_json(
    @json.parse(text).transform(
      Replacer((key, j) => {
        if key.has_suffix("_bytes") &&
          j is Number(n, ..) &&
          n == n.to_int64().to_double() {
          return Some(Json::string(n.to_int64().to_string()))
        }
        Some(j)
      }),
    ),
  )
}

///|
pub fn read_run(text : String) -> @model.Run raise {
  guard @json.parse(text) is { "format": 2, .. } else {
    fail("Expected CakeEval results format 2")
  }
  let run : @model.Run = decode(text)
  for p in run.packages {
    guard p.stages
      is [{ name: Install, .. }, { name: Build, .. }, { name: Test, .. }] else {
      fail("Invalid stage order")
    }
    for s in p.stages {
      guard s.steps.all(t => s.name.allows(t.name)) else {
        fail("Invalid step for " + s.name.key())
      }
    }
  }
  run
}

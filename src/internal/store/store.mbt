///|
/// One writer per logical file. Rename in the same directory so readers
/// never see a partial JSON object.
pub async fn[T : @json.ToJson] put(path : String, value : T) -> Unit {
  let tmp = path + ".tmp"
  @fs.write_text(tmp, @records.encode(value) + "\n", create_mode=CreateNew)
  defer @fs.remove(tmp, allow_missing=true)
  @fs.rename(tmp, path, replace=true)
}

///|
pub async fn require_dir(path : String) -> Unit {
  guard @fs.kind(path, follow_symlink=false) == Directory else {
    fail("Expected directory: " + path)
  }
}

///|
pub async fn bytes(
  path : String,
  limit~ : Int32 = @policy.MAX_STREAM_BYTES,
  truncated~ : Bool = false,
) -> Bytes {
  guard @fs.kind(path, follow_symlink=false) == Regular else {
    fail("Expected regular file: " + path)
  }
  // Raw format 1 allows the separator in addition to the retained bytes.
  let extra = if truncated {
    @policy.truncation_marker.length().to_int64()
  } else {
    0L
  }
  guard limit > 0 &&
    limit <= MAX_REPLAY_STREAM_BYTES &&
    @fs.file_size(path) <= limit.to_int64() + extra else {
    fail("Oversized captured stream: " + path)
  }
  @fs.read_binary(path)
}

///|
pub async fn[T : @json.FromJson] read(path : String) -> T {
  guard @fs.kind(path, follow_symlink=false) == Regular else {
    fail("Expected regular file: " + path)
  }
  @records.decode(@fs.read_text(path))
}

///|
pub async fn initialize(out : String) -> Unit {
  @fs.mkdir(out + "/raw", allow_existing=false)
  @fs.mkdir(out + "/raw/targets")
  @fs.mkdir(out + "/raw/environment")
}

///|
pub fn target(out : String, id : Int32) -> String {
  out + "/raw/targets/\{id}"
}

///|
pub async fn[T : @json.ToJson] begin(
  out : String,
  id : Int32,
  input : T,
) -> String {
  let dir = target(out, id)
  @fs.mkdir(dir, allow_existing=false)
  @fs.mkdir(dir + "/commands")
  put(dir + "/input.json", input)
  @fs.write_text(dir + "/events.jsonl", "", create_mode=CreateNew)
  dir
}

///|
pub async fn completed(out : String, id : Int32) -> @records.RawTarget? {
  let dir = target(out, id)
  if !@fs.exists(dir) {
    return None
  }
  require_dir(dir)
  if !@fs.exists(dir + "/complete.json") {
    return None
  }
  require_dir(dir + "/commands")
  let t : @records.RawTarget = read(dir + "/complete.json")
  guard t.id == id else { fail("Target ID mismatch") }
  let mut next = 0
  for o in t.observations {
    guard o.first == next &&
      o.end >= next &&
      (o.step is None || o.stage.allows(o.step.unwrap())) else {
      fail("Invalid command span")
    }
    next = o.end
  }
  Some(t)
}

///|
/// Independent defensive ceiling on a historical or edited capture policy.
const MAX_REPLAY_STREAM_BYTES = 33_554_432

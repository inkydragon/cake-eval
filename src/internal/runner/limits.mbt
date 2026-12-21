///|
/// Durations and remaining budgets must survive host wall-clock adjustments.
/// The core benchmark clock returns microseconds.
pub fn elapsed_ms(start : @bench.Timestamp) -> Int32 {
  (@bench.monotonic_clock_end(start) / 1000.0).to_int()
}

///|
/// A shared wall-clock budget for sequential commands, including stage overhead.
pub struct Budget {
  priv started : @bench.Timestamp
  priv ms : Int32
}

///|
pub fn budget(ms : Int32) -> Budget {
  { started: @bench.monotonic_clock_start(), ms, }
}

///|
pub fn Budget::remaining(self : Budget) -> Int32 {
  (self.ms - elapsed_ms(self.started)).max(0)
}

///|
pub const TARGET_MS : Int32 = 300000

///|
pub const TARGET_BYTES : Int64 = 104857600L

///|
pub const MAX_TARGET_MIB : Int32 = 10240

///|
pub const RUN_MS : Int32 = 3600000

///|
pub fn disk_limit(available : Int64) -> Int64 {
  // Cap before multiplying, even for very large volumes.
  let cap = MAX_TARGET_MIB.to_int64() * 1048576L
  (available.min(cap * 2L) * 9L / 10L).min(cap)
}

///|
pub async fn available(path : String) -> Int64 {
  let stat = host(["/usr/bin/stat", "-f", "-c", "%a %S", "--", path]).run(5000)
  guard stat.exit_code == 0 &&
    stat.stdout_text().trim().split_once(" ") is Some((count, size)) else {
    fail("Cannot read free space: " + stat.stderr_text())
  }
  @string.parse_int64(count) * @string.parse_int64(size)
}

///|
/// GNU du counts allocated blocks and does not follow symlinks. Files may
/// disappear during a build. Retry the snapshot on transient traversal errors.
pub async fn usage(paths : Array[String]) -> Int64 {
  let cmd = host(["/usr/bin/du", "-sc", "-B1", "--", ..paths])
  for i in 0..<3 {
    let result = cmd.run(10000)
    if result.exit_code == 0 && !result.truncated {
      let lines = result.stdout_text().trim().split("\n").collect()
      guard lines[lines.length() - 1].split_once("\t") is Some((size, _)) else {
        fail("Invalid disk usage")
      }
      return @string.parse_int64(size)
    }
    if i == 2 {
      fail("Cannot measure disk usage: " + result.stderr_text())
    }
  }
  fail("Cannot measure disk usage")
}

///|
/// Inspect the dedicated mount, including unlinked files still held open.
pub async fn scratch_usage(path : String, max_bytes~ : Int64) -> (Int64, Int64) {
  let stat = host(["/usr/bin/stat", "-f", "-c", "%T %b %a %S", "--", path]).run(
    5000,
  )
  guard stat.exit_code == 0 &&
    stat.stdout_text().trim().split(" ").collect()
    is ["tmpfs", total, free, block] else {
    fail("Missing limited scratch filesystem")
  }
  let size = @string.parse_int64(block)
  let cap = @string.parse_int64(total) * size
  guard cap > 0L && cap <= max_bytes else { fail("Invalid scratch capacity") }
  (cap - @string.parse_int64(free) * size, cap)
}

///|
pub async fn version(moon : String) -> String {
  let result = timed(
    [moon, "version", "--all"],
    ".",
    @policy.TOOLCHAIN_PROBE_MS,
    env=moon_env(moon),
  )
  guard result.exit_code == 0 else { fail(result.stderr_text()) }
  let text = result.stdout_text().trim().to_owned()
  guard text.has_prefix("moon ") &&
    text.contains("\nmoonc ") &&
    text.contains("\nmoonrun ") else {
    fail("Incomplete MoonBit toolchain: " + moon)
  }
  text
}

///|
pub fn moon_env(moon : String) -> Map[String, String] {
  let bin = @path.Path(moon).dirname().to_string()
  {
    "PATH": bin + ":" + @env.get_env_var("PATH").unwrap_or(""),
    "NO_COLOR": "1",
    "LC_ALL": "C",
  }
}

///|
pub struct Capture {
  exit_code : Int32
  stdout : Bytes
  stderr : Bytes
  truncated : Bool
  stdout_truncated : Bool
  stderr_truncated : Bool
  tasks : Bytes
  tasks_truncated : Bool
}

///|
pub fn Capture::stdout_text(self : Capture) -> String {
  @utf8.decode_lossy(self.stdout)
}

///|
pub fn Capture::stderr_text(self : Capture) -> String {
  @utf8.decode_lossy(self.stderr)
}

///|
/// Continue draining the pipe after reaching the cap, so a verbose child
/// cannot block its sibling streams. Never judge a truncated summary.
async fn drain(
  reader : @process.ReadFromProcess,
  limit : Int32,
  tasks? : Tasks,
) -> (Bytes, Bool) {
  guard limit > 0 else { fail("Invalid capture limit") }
  let buf = Buffer()
  let mut tail = Buffer()
  let size = (limit / 2).max(1).min(limit).min(@policy.STREAM_TAIL_BYTES)
  while reader.read() is Some(chunk) {
    if tasks is Some(t) {
      t.accept(chunk)
    }
    let keep = (limit - buf.length()).min(chunk.length())
    buf.write_bytesview(chunk[:keep])
    if keep < chunk.length() {
      if tail.length() == 0 {
        tail.write_bytesview(buf.to_bytes()[limit - size:])
      }
      tail.write_bytesview(chunk[keep:])
      if tail.length() > size * 2 {
        let bytes = tail.to_bytes()
        tail = Buffer()
        tail.write_bytesview(bytes[bytes.length() - size:])
      }
    }
  }
  if tail.length() > 0 {
    // Keep the final summary and timeout diagnostics. Never manufacture a
    // line boundary at the start of a potentially incomplete suffix.
    let head = buf.to_bytes()
    let end = tail.to_bytes()
    let n = end.length().min(size)
    let result = Buffer()
    let marker = @policy.truncation_marker
    if limit - size < marker.length() {
      return (head, true)
    }
    result.write_bytesview(head[:limit - size - marker.length()])
    result.write_bytesview(marker)
    result.write_bytesview(end[end.length() - n:])
    return (result.to_bytes(), true)
  }
  (buf.to_bytes(), false)
}

///|
async fn timed(
  command : Array[String],
  cwd : String,
  ms : Int32,
  env~ : Map[String, String] = {},
  limit~ : Int32 = @policy.MAX_STREAM_BYTES,
) -> Capture {
  guard ms > 0 else { fail("Command time budget exhausted") }
  let duration = (ms.to_double() / 1000.0).to_string() + "s"
  let (r1, w1) = @process.read_from_process()
  defer r1.close()
  defer w1.close()
  let (r2, w2) = @process.read_from_process()
  defer r2.close()
  defer w2.close()
  let tasks : Tasks = {
    line: Buffer(),
    discard: false,
    truncated: false,
    data: Buffer(),
  }
  let mut stdout = (b"", false)
  let mut stderr = (b"", false)
  let mut exit_code = -1
  @async.with_task_group() <| group => {
    let child = @process.spawn(
      group,
      "/usr/bin/timeout",
      [
        "--verbose",
        "--kill-after=" + @policy.KILL_GRACE_SECONDS.to_string() + "s",
        duration,
        ..command,
      ],
      cwd~,
      stdin=Empty,
      inherit_env=false,
      extra_env=env,
      stdout=Shared(w1),
      stderr=Shared(w2),
      accepted_exit_code=_ => true,
    )
    w1.close()
    w2.close()
    group.spawn_bg() <| () => { stdout = drain(r1, limit) }
    group.spawn_bg() <| () => {
      stderr = drain(r2, limit.min(@policy.MAX_STREAM_BYTES), tasks~)
    }
    exit_code = child.wait()
  }
  {
    exit_code,
    stdout: stdout.0,
    stderr: stderr.0,
    stdout_truncated: stdout.1,
    stderr_truncated: stderr.1,
    tasks: tasks.data.to_bytes(),
    tasks_truncated: tasks.truncated,
    truncated: stdout.1 || stderr.1,
  }
}

///|
pub fn Capture::expired(result : Capture) -> Bool {
  (result.exit_code == 124 || result.exit_code == 137 || result.exit_code < 0) &&
  @utf8.decode_lossy(result.stderr).contains("timeout: sending signal")
}

///|
/// Capture task events independently of the head/tail stream window.
/// A very long non-event line must not consume unbounded memory.
priv struct Tasks {
  mut line : Buffer
  mut discard : Bool
  mut truncated : Bool
  data : Buffer
}

///|
fn Tasks::accept(self : Tasks, chunk : BytesView) -> Unit {
  for c in chunk {
    if c == 10 {
      if !self.discard && self.line.length() > 0 {
        let bytes = self.line.to_bytes()
        let s = @utf8.decode_lossy(bytes)
        if s.contains("n2::work:") && s.contains("buildid=") {
          // Leave room for late failures and generator events even when
          // thousands of successful compilations precede them.
          let critical = s.contains("build failed buildid=") ||
            s.contains("@RunPrebuild_")
          let cap = if critical {
            @policy.MAX_TASK_EVENTS_BYTES
          } else {
            @policy.MAX_TASK_EVENTS_BYTES - @policy.TASK_FAILURE_RESERVE_BYTES
          }
          if self.data.length() + bytes.length() + 1 > cap {
            self.truncated = true
          } else {
            self.data.write_bytesview(bytes)
            self.data.write_byte(10)
          }
        }
      }
      self.line = Buffer()
      self.discard = false
    } else if self.line.length() < @policy.MAX_TASK_LINE_BYTES {
      self.line.write_byte(c)
    } else {
      self.discard = true
      self.truncated = true
    }
  }
}

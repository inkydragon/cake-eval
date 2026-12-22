///|
/// A target-local sequence. Allocate synchronously before the first await
/// so overlapping fetches cannot reuse a command file.
pub struct Session {
  priv dir : String
  priv log : String
  priv mut next : Int32
}

///|
pub fn session(dir : String, log~ : String = "") -> Session {
  { dir, log, next: 0, }
}

///|
pub async fn Session::discard_partial(
  self : Session,
  path : String,
) -> Unit nocancel {
  @runner.cleanup(path, self.log, "kind=download evidence=" + self.dir)
}

///|
pub fn Session::position(self : Session) -> Int32 {
  self.next
}

///|
async fn Session::event(self : Session, id : Int32, kind : String) -> Unit {
  let j : Json = {
    "command": id,
    "event": kind,
    "time_ms": @env.now().to_string(),
  }
  @fs.write_text(
    self.dir + "/events.jsonl",
    j.stringify() + "\n",
    append=true,
    create_mode=OpenExisting,
  )
}

///|
pub async fn Session::run(
  self : Session,
  cmd : @runner.Command,
  ms : Int32,
  archive_limit? : Int32,
) -> @runner.Capture {
  let id = self.next
  self.next += 1
  let path = self.dir + "/commands/\{id}"
  let info : @records.CommandInfo = {
    id,
    argv: cmd.logical(),
    context: cmd.context(),
    timeout_ms: ms,
    elapsed_ms: None,
    exit_code: None,
    stdout_truncated: false,
    stderr_truncated: false,
    tasks_truncated: false,
    archive_bytes: None,
  }
  @store.put(path + ".json", info)
  self.event(id, "start")
  let start = @bench.monotonic_clock_start()
  let mut done = false
  defer (if !done { @async.protect_from_cancel(() => self.event(id, "abort")) })
  let r = cmd.run(ms, limit=archive_limit.unwrap_or(@policy.MAX_STREAM_BYTES))
  let elapsed = @runner.elapsed_ms(start)
  @async.protect_from_cancel(() => {
    if archive_limit is None {
      @fs.write_binary(path + ".stdout", r.stdout, create_mode=CreateNew)
    }
    @fs.write_binary(path + ".stderr", r.stderr, create_mode=CreateNew)
    @fs.write_binary(path + ".tasks", r.tasks, create_mode=CreateNew)
    @store.put(path + ".json", {
      ..info,
      elapsed_ms: Some(elapsed),
      exit_code: Some(r.exit_code),
      stdout_truncated: r.stdout_truncated,
      stderr_truncated: r.stderr_truncated,
      tasks_truncated: r.tasks_truncated,
      archive_bytes: archive_limit.map(_ => r.stdout.length().to_int64()),
    })
    self.event(id, "end")
    done = true
  })
  r
}

///|
/// Snapshot fixed adapter identities before the read-only bind mount.
pub async fn Session::save_tools(
  self : Session,
  tools : Map[String, String],
) -> Unit {
  @store.put(self.dir + "/tools.json", tools)
}

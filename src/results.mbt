///|
pub using @model {
  type Counts,
  type Stage,
  type Package,
  type Run,
  type TargetLimits,
  type Outcome,
  type Status,
  type StageKind,
  type StepKind,
  type FailureReason,
  type Step,
  type Action,
  type ExecutionRecord,
  type Environment,
  type Termination,
  type FailureCode,
  type EvidenceSource,
  type MoonActionKind,
  type MoonTargetKind,
}

///|
/// Read only numbered files in the sealed target directory. Rebuild logs
/// from streams, never from paths or shell commands contained in evidence.
async fn materialize(
  input : String,
  out : String,
  id : Int32,
  backend~ : String = @policy.BACKEND,
  capture~ : @policy.Capture? = None,
) -> Package? {
  guard @store.completed(input, id) is Some(t) else { return None }
  let dir = @store.target(input, id) + "/commands/"
  let stream_limit = capture
    .map(c => c.max_stream_bytes.to_int())
    .unwrap_or(@policy.MAX_STREAM_BYTES)
  let task_limit = capture
    .map(c => c.max_task_events_bytes.to_int())
    .unwrap_or(@policy.MAX_TASK_EVENTS_BYTES)
  let evidence : Array[@analysis.Evidence] = []
  for o in t.observations {
    let buf = Buffer()
    let mut stdout = ""
    let mut stderr = ""
    let mut tasks = ""
    let mut truncated = false
    if o.requests is Some(requests) {
      buf.write_bytesview(
        @utf8.encode(
          o.control.unwrap_or("") + "[requests]\n" + requests.join("\n") + "\n",
        ),
      )
    }
    for n in o.first..<o.end {
      let prefix = dir + n.to_string()
      if t.termination is Some(_) && !@fs.exists(prefix + ".json") {
        continue
      }
      let info : @model.CommandInfo = @store.read(prefix + ".json")
      guard info.id == n else { fail("Invalid command ID") }
      if info.exit_code is None {
        continue
      }
      let a = if info.archive_bytes is Some(size) {
        @utf8.encode("archive: \{size} bytes")
      } else {
        @store.bytes(
          prefix + ".stdout",
          limit=stream_limit,
          truncated=info.stdout_truncated,
        )
      }
      let b = @store.bytes(
        prefix + ".stderr",
        limit=stream_limit,
        truncated=info.stderr_truncated,
      )
      if o.stage != Install || o.requests is Some(_) {
        stdout = @utf8.decode_lossy(a)
        stderr = @utf8.decode_lossy(b)
        tasks = @utf8.decode_lossy(
          @store.bytes(prefix + ".tasks", limit=task_limit),
        )
      }
      truncated = truncated ||
        info.stdout_truncated ||
        info.stderr_truncated ||
        info.tasks_truncated
      buf.write_bytesview(
        @utf8.encode(info.context + "$ " + info.argv.join(" ") + "\n[stdout]\n"),
      )
      buf.write_bytesview(a)
      buf.write_bytesview(b"\n[stderr]\n")
      buf.write_bytesview(b)
      buf.write_bytesview(b"\n")
    }
    buf.write_bytesview(@utf8.encode(o.notes + o.error.unwrap_or("")))
    let name = o.step.map(s => s.key()).unwrap_or(o.stage.key())
    let log = if buf.length() > 0 {
      let path = "logs/\{id}-\{name}.log"
      @fs.write_binary(out + "/" + path, buf.to_bytes(), create_mode=CreateNew)
      Some(path)
    } else {
      None
    }
    evidence.push({
      stdout,
      stderr,
      tasks,
      truncated,
      log,
      log_bytes: log.map(_ => buf.length().to_int64()),
    })
  }
  let pkg = @analysis.analyze(t, evidence, backend~)
  @store.put(out + "/analysis/\{id}.json", pkg)
  Some(pkg)
}

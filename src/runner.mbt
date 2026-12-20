///|
/// Durations and remaining budgets must survive host wall-clock adjustments.
/// The core benchmark clock returns microseconds.
fn elapsed_ms(start : @bench.Timestamp) -> Int32 {
  (@bench.monotonic_clock_end(start) / 1000.0).to_int()
}

///|
async fn version(moon : String) -> String {
  let result = timed([moon, "version", "--all"], ".", 5000, env=moon_env(moon))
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
priv enum Execution {
  Bundled
  Sandboxed(Array[String])
}

///|
priv struct Target {
  name : String
  path : String
  cwd : String
  version : String?
  execution : Execution
  options : Array[String]
}

///|
fn local_target(path : String) -> Target {
  {
    name: @path.Path(path).basename().to_owned(),
    path,
    cwd: path,
    version: None,
    execution: Bundled,
    options: [],
  }
}

///|
fn not_run(name : String) -> Stage {
  {
    name,
    status: "not_run",
    command: [],
    elapsed_ms: None,
    exit_code: None,
    prebuild_ms: None,
    diagnosis: "",
    log: None,
  }
}

///|
fn moon_env(moon : String) -> Map[String, String] {
  let bin = @path.Path(moon).dirname().to_string()
  {
    "PATH": bin + ":" + @env.get_env_var("PATH").unwrap_or(""),
    "NO_COLOR": "1",
    "LC_ALL": "C",
  }
}

///|
priv struct Capture {
  exit_code : Int32
  stdout : Bytes
  stderr : Bytes
  truncated : Bool
}

///|
fn Capture::stdout_text(self : Capture) -> String {
  @utf8.decode_lossy(self.stdout)
}

///|
fn Capture::stderr_text(self : Capture) -> String {
  @utf8.decode_lossy(self.stderr)
}

///|
/// Continue draining the pipe after reaching the cap, so a verbose child
/// cannot block its sibling streams. Never judge a truncated summary.
async fn drain(
  reader : @process.ReadFromProcess,
  limit : Int32,
) -> (Bytes, Bool) {
  let buf = Buffer()
  let mut truncated = false
  while reader.read() is Some(chunk) {
    let keep = (limit - buf.length()).min(chunk.length())
    buf.write_bytesview(chunk[:keep])
    if keep < chunk.length() {
      truncated = true
    }
  }
  if truncated {
    buf.write_bytesview(b"\n[CakeEval: output truncated]\n")
  }
  (buf.to_bytes(), truncated)
}

///|
async fn timed(
  command : Array[String],
  cwd : String,
  ms : Int32,
  env~ : Map[String, String] = {},
  limit~ : Int32 = 1048576,
) -> Capture {
  let duration = (ms.to_double() / 1000.0).to_string() + "s"
  let (r1, w1) = @process.read_from_process()
  defer r1.close()
  defer w1.close()
  let (r2, w2) = @process.read_from_process()
  defer r2.close()
  defer w2.close()
  let mut stdout = (b"", false)
  let mut stderr = (b"", false)
  let mut exit_code = -1
  @async.with_task_group() <| group => {
    let child = @process.spawn(
      group,
      "/usr/bin/timeout",
      ["--verbose", "--kill-after=1s", duration, ..command],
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
    group.spawn_bg() <| () => { stderr = drain(r2, limit) }
    exit_code = child.wait()
  }
  {
    exit_code,
    stdout: stdout.0,
    stderr: stderr.0,
    truncated: stdout.1 || stderr.1,
  }
}

///|
fn expired(result : Capture) -> Bool {
  (result.exit_code == 124 || result.exit_code == 137 || result.exit_code < 0) &&
  @utf8.decode_lossy(result.stderr).contains("timeout: sending signal")
}

///|
priv struct Evidence {
  log : String
  stdout : String
  stderr : String
}

///|
/// Save the original bytes even when a child prints invalid UTF-8.
async fn save_evidence(
  out : String,
  index : Int32,
  name : String,
  result : Capture,
  context : String,
) -> Evidence {
  let log = "logs/\{index}-\{name}.log"
  let stdout = result.stdout
  let stderr = result.stderr
  let buf = Buffer()
  buf.write_bytesview(@utf8.encode(context + "[stdout]\n"))
  buf.write_bytesview(stdout)
  buf.write_bytesview(b"\n[stderr]\n")
  buf.write_bytesview(stderr)
  @fs.write_binary(out + "/" + log, buf.to_bytes())
  {
    log,
    stdout: @utf8.decode_lossy(stdout),
    stderr: @utf8.decode_lossy(stderr),
  }
}

///|
async fn evaluate(
  moon : String,
  target : Target,
  out : String,
  index : Int32,
  budget_ms~ : Int32 = 15000,
) -> Package {
  let stages = []
  let mut outcome = "unknown"
  let mut tests = None
  let began = @bench.monotonic_clock_start()
  let (program, prefix, env, synthetic) = match target.execution {
    Bundled => (moon, [], moon_env(moon), true)
    Sandboxed(args) => ("/moon/bin/moon", args, { "LC_ALL": "C" }, false)
  }
  for name in ["build", "test"] {
    if name == "test" && outcome != "built" {
      stages.push(not_run(name))
      break
    }
    let args = [name, ..target.options, "--target", "wasm-gc", "--output-json"]
    if name == "test" {
      args.push("--test-failure-json")
    }
    let command = [program, ..args]
    let start = @bench.monotonic_clock_start()
    let remaining = budget_ms - elapsed_ms(began)
    if remaining <= 0 {
      outcome = "timeout"
      stages.push({
        ..not_run(name),
        status: "failed",
        diagnosis: "Time budget exhausted before " + name,
      })
      break
    }
    let result = timed([..prefix, ..command], target.cwd, remaining, env~)
    let elapsed = elapsed_ms(start)
    let wrapper = if synthetic {
      ""
    } else {
      "[sandbox]\n" + prefix.join(" ") + "\n"
    }
    let evidence = save_evidence(out, index, name, result, wrapper)
    let assessment : Assessment = if result.truncated && !expired(result) {
      {
        outcome: "execution_error",
        diagnosis: "Output exceeds 1 MiB per stream. Log truncated.",
        tests: None,
      }
    } else {
      assess(
        name,
        result.exit_code,
        evidence.stdout,
        evidence.stderr,
        expired(result),
        budget_ms,
      )
    }
    tests = assessment.tests
    outcome = assessment.outcome
    stages.push({
      name,
      status: if outcome == "built" {
        "passed"
      } else {
        category(outcome)
      },
      command,
      elapsed_ms: Some(elapsed),
      exit_code: Some(result.exit_code),
      prebuild_ms: if synthetic {
        None
      } else {
        generator_time(evidence.stderr)
      },
      diagnosis: assessment.diagnosis,
      log: Some(evidence.log),
    })
  }
  {
    name: target.name,
    path: target.path,
    version: target.version,
    synthetic: Some(synthetic),
    scope: Some(if synthetic { "package" } else { "module" }),
    outcome,
    stages,
    tests,
  }
}

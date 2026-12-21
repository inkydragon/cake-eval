///|
priv enum Execution {
  Bundled
  Sandboxed(@runner.Workspace, String?)
}

///|
priv struct Target {
  name : String
  path : String
  version : String?
  execution : Execution
  options : Array[String]
}

///|
fn local_target(path : String) -> Target {
  {
    name: @path.Path(path).basename().to_owned(),
    path,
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
    reason: None,
    prebuild: None,
    prebuild_ms: None,
    diagnosis: "",
    log: None,
    disk_bytes: None,
    disk_delta_bytes: None,
    log_bytes: None,
  }
}

///|
priv struct Evidence {
  log : String
  log_bytes : Int64
  stdout : String
  stderr : String
}

///|
/// Save the original bytes even when a child prints invalid UTF-8.
async fn save_evidence(
  out : String,
  index : Int32,
  name : String,
  result : @runner.Capture,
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
    log_bytes: buf.length().to_int64(),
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
  meter~ : Meter = meter_for(target.path, false),
  budget_ms~ : Int32 = meter.limits.timeout_ms,
) -> Package {
  let stages = meter.stages
  let mut outcome = "unknown"
  let mut tests = None
  let budget = @runner.budget(budget_ms)
  let synthetic = target.execution is Bundled
  for name in ["build", "test"] {
    if name == "test" && outcome != "built" {
      stages.push(not_run(name))
      break
    }
    let args = [name, ..target.options, "--target", "wasm-gc", "--output-json"]
    if name == "test" {
      args.push("--test-failure-json")
    }
    let cmd = match target.execution {
      Bundled =>
        @runner.host(
          [moon, ..args],
          cwd=target.path,
          env=@runner.moon_env(moon),
        )
      Sandboxed(work, tools) =>
        work.moon(moon, args, tools?, disk_bytes=meter.limits.disk_bytes)
    }
    let command = cmd.logical()
    let start = @bench.monotonic_clock_start()
    let remaining = budget.remaining()
    if remaining <= 0 {
      outcome = "timeout"
      stages.push({
        ..not_run(name),
        status: "failed",
        reason: Some(cause("timeout")),
        diagnosis: "Time budget exhausted before " + name,
      })
      break
    }
    stages.push({ ..not_run(name), status: "running", command, })
    let result = cmd.run(remaining)
    let elapsed = @runner.elapsed_ms(start)
    let evidence = save_evidence(out, index, name, result, cmd.context())
    let assessment = assess(
      name,
      result.exit_code,
      evidence.stdout,
      evidence.stderr,
      result.expired(),
      budget_ms,
    )
    let prebuild_ms = if synthetic {
      None
    } else {
      generator_time(evidence.stderr)
    }
    let prebuild = prebuild_observation(
      evidence.stderr,
      result.exit_code,
      prebuild_ms is Some(_),
    )
    tests = assessment.tests
    outcome = assessment.outcome
    stages[stages.length() - 1] = {
      name,
      status: if outcome == "built" {
        "passed"
      } else {
        category(outcome)
      },
      command,
      elapsed_ms: Some(elapsed),
      exit_code: Some(result.exit_code),
      prebuild,
      reason: command_reason(outcome, prebuild, evidence.stderr),
      prebuild_ms,
      diagnosis: if result.truncated {
        assessment.diagnosis + " [日志已截断，保留首尾]"
      } else {
        assessment.diagnosis
      },
      log: Some(evidence.log),
      log_bytes: Some(evidence.log_bytes),
      disk_bytes: None,
      disk_delta_bytes: None,
    }
    meter.snapshot()
  }
  {
    name: target.name,
    path: target.path,
    version: target.version,
    synthetic: Some(synthetic),
    scope: Some(if synthetic { "package" } else { "module" }),
    outcome,
    stages,
    limits: None,
    disk_peak_bytes: None,
    tests,
  }
}

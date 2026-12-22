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
async fn evaluate(
  moon : String,
  target : Target,
  meter~ : @collect.Trial,
  budget_ms~ : Int32 = meter.budget.limits.timeout_ms,
) -> Unit {
  let stages = meter.stages
  meter.name = target.name
  meter.version = target.version
  meter.path = target.path
  if target.execution is Sandboxed(_, Some(bin)) {
    meter.session.save_tools(@environment.tool_digests(bin))
  }
  let budget = @runner.budget(budget_ms)
  let phases : Array[StageKind] = [Build, Test]
  for stage in phases {
    let name = stage.key()
    let args = [
      name,
      ..target.options,
      "--target",
      @policy.BACKEND,
      "--output-json",
    ]
    if stage == Test {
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
        work.moon(moon, args, tools?, disk_bytes=meter.budget.limits.disk_bytes)
    }
    let command = cmd.logical()
    let start = @bench.monotonic_clock_start()
    let remaining = budget.remaining()

    let o = {
      ..@records.observation(stage, meter.session.position()),
      command,
    }
    stages.push(o)
    if remaining <= 0 {
      stages[stages.length() - 1] = {
        ..o,
        timed_out: true,
        elapsed_ms: Some(0),
      }
      break
    }
    let result = meter.session.run(cmd, remaining)
    stages[stages.length() - 1] = {
      ..o,
      end: meter.session.position(),
      elapsed_ms: Some(@runner.elapsed_ms(start)),
      exit_code: Some(result.exit_code),
      timed_out: result.expired(),
    }
    meter.snapshot()
    if result.exit_code != 0 || result.expired() {
      break
    }
  }
}

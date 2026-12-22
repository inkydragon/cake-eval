///|
/// Evaluate targets in order and publish one offline report in `out`.
/// `on_package` receives each recorded result. Check `Run.termination` for
/// batch interruption and each target's outcome for evaluation failures.
/// `unlimited` only removes the batch deadline. Use `target_limits`
/// to override the workspace and time budgets for every target.
pub async fn run(
  toolchain~ : String,
  input~ : Input,
  out~ : String,
  unlimited~ : Bool = false,
  limits~ : TargetLimits = default_limits(),
  on_package~ : (Package) -> Unit = _ => (),
) -> Run {
  guard !out.trim().is_empty() else { fail("Empty output path") }
  @fs.mkdir(out, recursive=true, allow_existing=true)
  // A rejected rerun must not append diagnostics to a previous batch.
  guard !@fs.exists(out + "/raw") else {
    fail("Already exists: " + out + "/raw")
  }
  let log = out + "/run.log"
  let mut operation = "initialize"
  let mut active : Batch? = None
  let completed = try {
    let stage = out + "/.cake-eval-\{@env.now()}"
    @fs.mkdir(stage)
    defer @runner.cleanup(stage, log, "kind=stage", recursive=true)
    let deadline = if unlimited {
      None
    } else {
      Some(@runner.budget(@policy.DEFAULT_RUN_TIMEOUT_MS))
    }
    let paths = @plan.inputs(input)
    let batch = start_batch(input, stage, out, paths, deadline, limits~)
    active = Some(batch)
    operation = "execute"
    let result = execute(
      toolchain~,
      input~,
      out=stage,
      on_package~,
      batch~,
      paths~,
    )
    operation = "report"
    report(stage + "/results.json", out=stage)
    operation = "publish"
    publish(stage, out)
    Ok((batch, result))
  } catch {
    e => Err(e)
  }
  match completed {
    Err(e) => {
      let context = if active is Some({ current: Some(t), .. }) {
        " id=\{t.id} target=\{t.request}"
      } else {
        ""
      }
      @runner.framework(
        log,
        "ERROR operation=\{operation}\{context} error=\{e}",
      )
      raise e
    }
    Ok((batch, result)) => {
      batch.write("END recorded=\{result.packages.length()}")
      result
    }
  }
}

///|
async fn execute(
  toolchain~ : String,
  input~ : Input,
  out~ : String,
  on_package~ : (Package) -> Unit,
  batch~ : Batch,
  paths~ : Array[String],
) -> Run {
  let moon = @fs.realpath(toolchain)
  let probes = @environment.probe(moon)
  let environment = @environment.parse(
    probes,
    batch.limits,
    batch.limit,
    batch.deadline.map(_ => @policy.DEFAULT_RUN_TIMEOUT_MS),
    workspaces=match input {
      Mvp(_) => ["prepared", "loopback", "bundled"]
      Modules(_, _, true) => ["reconstructed", "loopback", "bundled"]
      Modules(_, _, false) => ["reconstructed"]
      Controlled => ["loopback", "bundled"]
      _ => ["bundled"]
    },
  )
  let toolchain = environment.toolchain
  let rows = if input is Modules(file, _, _) {
    @plan.read_modules(@fs.read_text(file))
  } else {
    []
  }
  let modules = if input is Mvp(_) {
    @fixtures.community.map(a => a.spec())
  } else {
    rows.map(r => r.requested)
  }
  let plan = @plan.schedule(
    modules,
    input is (Modules(_, _, true) | Mvp(_) | Controlled),
    paths,
  )
  @store.put(batch.out + "/plan.json", plan)
  @store.put(batch.out + "/environment.json", environment)
  @store.put(batch.out + "/raw/environment/probes.json", probes)
  if input is Mvp(_) {
    @store.put(
      batch.out + "/raw/environment/archives.json",
      [..@fixtures.community, ..@fixtures.bootstrap],
    )
  }

  @fs.mkdir(out + "/logs", recursive=true, allow_existing=true)
  let started_ms = @env.now().to_string()
  let start = @bench.monotonic_clock_start()
  let header : Run = {
    format: 2,
    environment: Some(environment),
    analyzer_version: Some(@report.VERSION),
    cake_eval_version: Some(@report.VERSION),
    termination: batch.stop,
    source: if input is Modules(_, _, false) {
      "community"
    } else if input is Mvp(_) || input is Modules(_, _, true) {
      "mixed"
    } else {
      "controlled"
    },
    toolchain,
    backend: environment.backend,
    started_ms,
    elapsed_ms: None,
    preparation_ms: None,
    archive_ms: None,
    unpack_ms: None,
    bootstrap_ms: None,
    community_ms: None,
    cache_state: None,
    packages: [],
  }
  let manifest : @records.Manifest = {
    format: 1,
    header,
    expected: plan.targets.length(),
    finished: false,
  }
  @store.put(batch.out + "/raw/manifest.json", manifest)
  let packages = []
  fn record(pkg : Package) {
    packages.push(pkg)
    on_package(pkg)
  }
  let mut prepared : @fixtures.Prepared? = None
  let mut community_ms = None
  let mut cache_state = None
  if input is Modules(_, cache, _) {
    let begin = @bench.monotonic_clock_start()
    run_modules(moon, toolchain, plan, rows, cache, out, record, batch)
    community_ms = Some(@runner.elapsed_ms(begin))
  }
  if input is Mvp(cache) {
    let (state, targets, cache_kind) = @fixtures.community_targets(
      moon, toolchain, cache,
    )
    prepared = Some(state)
    cache_state = Some(cache_kind)
    let begin = @bench.monotonic_clock_start()
    for i, demo in targets {
      if batch.stop is Some(_) {
        break
      }
      let work = demo.work
      let target : Target = {
        name: demo.name,
        path: demo.path,
        version: demo.version,
        execution: Sandboxed(work, Some(demo.tools)),
        options: demo.options,
      }
      record(
        batch.target(plan.targets[i], work.directory(), meter => {
          meter.stages.push({
            ..@records.observation(Install, 0),
            elapsed_ms: Some(0),
          })
          evaluate(moon, target, meter~)
        }),
      )
    }
    community_ms = Some(@runner.elapsed_ms(begin))
  }
  for scheduled in plan.targets[modules.length():] {
    if batch.stop is Some(_) {
      break
    }
    if scheduled.probe is Some(scenario) {
      let dir = @fs.realpath(out) + "/probe-\{scheduled.id}"
      @fs.mkdir(dir, allow_existing=false)
      defer @runner.cleanup(
        dir,
        batch.log,
        "kind=probe id=\{scheduled.id} target=\{scheduled.request}",
        recursive=true,
      )
      record(
        batch.target(scheduled, dir, meter => {
          @fixtures.registry_probe(moon, scenario, dir, meter)
        }),
      )
    } else {
      let target = local_target(scheduled.request)
      record(
        batch.target(scheduled, target.path, meter => {
          evaluate(moon, target, meter~)
        }),
      )
    }
  }
  let final_header : Run = {
    ..header,
    termination: batch.stop,
    elapsed_ms: Some(@runner.elapsed_ms(start)),
    preparation_ms: prepared.map(s => s.preparation_ms),
    archive_ms: prepared.map(s => s.archive_ms),
    unpack_ms: prepared.map(s => s.unpack_ms),
    bootstrap_ms: prepared.map(s => s.bootstrap_ms),
    community_ms,
    cache_state,
    packages: [],
  }

  @store.put(batch.out + "/raw/manifest.json", {
    ..manifest,
    header: final_header,
    finished: true,
  })
  let run = { ..final_header, packages, }
  @store.put(out + "/results.json", run)
  run
}

///|
/// Restrict replacement to generated files. The output can also contain
/// user files, including the input list. Preflight all destinations before
/// moving the first log and roll back ordinary rename failures.
async fn publish(stage : String, out : String) -> Unit {
  let logs = out + "/logs"
  @fs.mkdir(logs, allow_existing=true)
  guard @fs.kind(logs, follow_symlink=false) == Directory else {
    fail("Invalid log directory")
  }
  let files = @fs.readdir(stage + "/logs").map(name => "logs/" + name)
  @fs.mkdir(out + "/analysis", allow_existing=true)
  @store.require_dir(out + "/analysis")
  for file in @fs.readdir(stage + "/analysis") {
    files.push("analysis/" + file)
  }
  files.push("results.json")
  files.push("index.html")
  for name in files {
    let dest = out + "/" + name
    if @fs.exists(dest) && @fs.kind(dest, follow_symlink=false) != Regular {
      fail("Cannot replace non-file: " + dest)
    }
  }
  let backup = stage + "/backup/"
  @fs.mkdir(backup + "logs", recursive=true)
  @fs.mkdir(backup + "analysis")
  let saved = []
  let published = []
  try {
    for name in files {
      let dest = out + "/" + name
      if @fs.exists(dest) {
        @fs.rename(dest, backup + name, replace=false)
        saved.push(name)
      }
      @fs.rename(stage + "/" + name, dest, replace=false)
      published.push(name)
    }
  } catch {
    e => {
      for name in published {
        @fs.remove(out + "/" + name)
      }
      for name in saved {
        @fs.rename(backup + name, out + "/" + name, replace=false)
      }
      fail("Report publication rolled back: " + e.to_string())
    }
  }
}

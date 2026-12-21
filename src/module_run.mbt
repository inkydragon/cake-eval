///|
/// The digest distinguishes changed archives and same-named modules from
/// different owners. Only a validated digest is used as a local file name.
fn Resolution::file(self : Resolution, a : Archive) -> String {
  self.cache + "/" + a.checksum + ".zip"
}

///|
async fn Resolution::ensure(
  self : Resolution,
  a : Archive,
  trace : Trace,
) -> String {
  let path = self.file(a)
  let replace = @fs.exists(path)
  if replace {
    let valid = try {
      verify(a, path, trace~)
      true
    } catch {
      _ => false
    }
    if valid {
      return "verified cache " + a.spec()
    }
  }
  let data = download(a, trace~)
  let tmp = path + ".part-\{@env.now()}"
  @fs.write_binary(tmp, data, create_mode=CreateNew)
  defer @fs.remove(tmp, allow_missing=true)
  verify(a, tmp, trace~)
  @fs.rename(tmp, path, replace~)
  "downloaded and verified " + a.spec()
}

///|
async fn Resolution::fetch(
  self : Resolution,
  archives : Array[Archive],
  trace : Trace,
) -> Unit {
  let unique : Map[String, Archive] = Map([])
  for a in archives {
    trace.log.write_string(a.spec() + " sha256 " + a.checksum + "\n")
    unique[a.checksum] = a
  }
  let tasks : Array[async () -> String] = []
  for _, a in unique {
    tasks.push(() => self.ensure(a, trace))
  }
  let messages = @async.all(tasks, max_concurrency=3)
  for line in messages {
    trace.log.write_string(line + "\n")
  }
}

///|
async fn Resolution::install(
  self : Resolution,
  archives : Array[Archive],
  tools : Array[Archive],
  work : @runner.Workspace,
  trace : Trace,
  disk_bytes~ : Int64,
) -> Unit {
  if !tools.is_empty() && !@fs.exists(self.bin + "/.ready") {
    let files = tools.map(a => (self.file(a), a.short() + ".zip"))
    ignore(
      trace.exec(
        @runner.prepare_tools(
          self.moon,
          files,
          self.bin,
          build_generator,
          disk_bytes~,
        ),
        60000,
      ),
    )
    @fs.write_text(self.bin + "/.ready", "ok")
  }
  let members = []
  for i, a in archives {
    let dir = "m\{i}"
    members.push("\"" + dir + "\"")
    ignore(trace.exec(work.extract_member(i, self.file(a), disk_bytes~), 15000))
  }
  work.write_manifest("members = [" + members.join(",") + "]\n")
}

///|
async fn attempt(
  stages : Array[Stage],
  out : String,
  index : Int32,
  name : String,
  action : async (Trace) -> Unit,
) -> Bool {
  let start = @bench.monotonic_clock_start()
  let trace : Trace = {
    stage: name,
    command: [],
    exit: None,
    log: StringBuilder(),
  }
  stages.push({ ..not_run(name), status: "running", })
  let error = try {
    action(trace)
    None
  } catch {
    e => Some(e.to_string())
  }
  let log = "logs/\{index}-\{name}.log"
  let diagnosis = clean_error(error.unwrap_or(""))
  let content = @utf8.encode(trace.log.to_string() + diagnosis)
  @fs.write_binary(out + "/" + log, content)
  stages[stages.length() - 1] = {
    name,
    status: if error is None {
      "passed"
    } else {
      "failed"
    },
    command: trace.command,
    exit_code: trace.exit,
    elapsed_ms: Some(@runner.elapsed_ms(start)),
    reason: None,
    prebuild: None,
    prebuild_ms: None,
    diagnosis,
    log: Some(log),
    log_bytes: Some(content.length().to_int64()),
    disk_bytes: None,
    disk_delta_bytes: None,
  }
  error is None
}

///|
async fn Resolution::evaluate_entry(
  self : Resolution,
  row : LockedModule,
  out : String,
  index : Int32,
  work : @runner.Workspace,
  save_lock : (LockedModule) -> Unit raise,
  meter~ : Meter = meter_for(work.directory(), true),
) -> Package {
  let stages = meter.stages
  let (name, _) = module_spec(row.requested)
  let mut item = row
  let mut meta : Metadata? = None
  let mut paths : Array[String] = []
  let mut outcome = ""
  for phase in ["resolve", "dependencies", "fetch", "install", "workspace"] {
    if outcome != "" {
      stages.push(not_run(phase))
      continue
    }
    let ok = attempt(stages, out, index, phase, trace => {
      if row.failure == Some(phase) {
        fail(row.error.unwrap_or("Unresolved lock entry"))
      }
      match phase {
        "resolve" =>
          if row.selected is Some(a) {
            trace.log.write_string("Locked " + a.spec() + "\n")
          } else {
            let m = self.view(row.requested, trace)
            meta = Some(m)
            item = {
              ..item,
              selected: Some(m.archive),
              source_dir: m.source_dir,
              tools: generator_for([m.archive]),
            }
          }
        "dependencies" => {
          if meta is Some(m) {
            let deps = self.dependencies(m, trace)
            item = {
              ..item,
              dependencies: deps,
              tools: generator_for([m.archive, ..deps]),
            }
          }
          trace.log.write_string(
            "Dependencies: " +
            item.dependencies.map(a => a.spec()).join(", ") +
            "\n",
          )
        }
        "fetch" =>
          self.fetch(
            [item.selected.unwrap(), ..item.dependencies, ..item.tools],
            trace,
          )
        "install" =>
          self.install(
            [item.selected.unwrap(), ..item.dependencies],
            item.tools,
            work,
            trace,
            disk_bytes=meter.limits.disk_bytes,
          )
        _ => {
          let tree = ["tree", "--json"]
          verify_workspace(
            trace.exec(
              work.moon(self.moon, tree, disk_bytes=meter.limits.disk_bytes),
              15000,
            ),
            [item.selected.unwrap(), ..item.dependencies],
          )
          if !item.dependencies.is_empty() {
            let graph = trace.exec(
              work.moon(
                self.moon,
                [..tree, "--package", "--target", "wasm-gc"],
                disk_bytes=meter.limits.disk_bytes,
              ),
              15000,
            )
            paths = root_packages(
              graph,
              item.selected.unwrap(),
              item.source_dir,
            )
          }
        }
      }
    })
    meter.snapshot()
    if !ok {
      let last = stages.length() - 1
      if phase == "workspace" && item.selected is Some(root) {
        let (diagnosis, reason) = workspace_diagnosis(
          stages[last].diagnosis,
          [root, ..item.dependencies],
        )
        stages[last] = { ..stages[last], diagnosis, reason, }
      }
      let msg = stages[last].diagnosis
      outcome = match phase {
        "resolve" => "resolution_error"
        "dependencies" => "dependency_error"
        "fetch" => "fetch_error"
        "install" => "install_error"
        _ => "workspace_error"
      }
      if msg.has_prefix("Timeout during ") {
        outcome = "timeout"
      }
      if stages[last].reason is None {
        stages[last] = { ..stages[last], reason: Some(cause(outcome)), }
      }
      if (phase == "resolve" || phase == "dependencies") && row.error is None {
        item = { ..item, error: Some(msg), failure: Some(phase), }
      }
    }
    // A selected archive alone is not a complete dependency graph.
    if phase == "resolve" && ok && row.selected is None {
      save_lock({
        ..item,
        failure: Some("dependencies"),
        error: Some("Dependency resolution interrupted"),
      })
    }
    // A budget cancellation during fetch, build or test never returns a Package
    // from this function. Persist the resolved graph before starting those stages.
    if phase == "dependencies" || (phase == "resolve" && !ok) {
      save_lock(item)
    }
  }
  if outcome != "" {
    stages.push(not_run("build"))
    stages.push(not_run("test"))
    return {
      name,
      path: row.requested,
      synthetic: Some(false),
      scope: Some("module"),
      version: item.selected.map(a => a.version),
      outcome,
      stages,
      limits: None,
      disk_peak_bytes: None,
      tests: None,
    }
  }
  let tools = if item.tools.is_empty() { None } else { Some(self.bin) }
  let target : Target = {
    name,
    path: row.requested,
    version: item.selected.map(a => a.version),
    execution: Sandboxed(work, tools),
    options: [..paths, "--frozen"],
  }
  evaluate(self.moon, target, out, index, meter~)
}

///|
async fn run_modules(
  moon : String,
  toolchain : String,
  file : String,
  cache : String,
  out : String,
  record : (Package) -> Unit,
  batch : Batch,
) -> Unit {
  let rows = read_modules(@fs.read_text(file))
  guard @path.Path(moon).basename() == "moon" else {
    fail("Expected the toolchain bin/moon executable")
  }
  guard !cache.trim().is_empty() else { fail("Empty cache path") }
  check_success(@runner.probe(moon).run(5000), "Sandbox toolchain unavailable")
  @fs.mkdir(cache, recursive=true, allow_existing=true)
  let bin = @fs.realpath(out) + "/tools"
  @fs.mkdir(bin)
  defer @fs.remove(bin, recursive=true)
  let resolver : Resolution = {
    moon,
    bin,
    cache: @fs.realpath(cache),
    metadata: {},
    graphs: {},
  }
  let modules = []
  for i, row in rows {
    if batch.stop is Some(_) {
      break
    }
    let work = @runner.temporary()
    defer work.close()
    let mut entry = row
    let pkg = batch.target(
      row.requested,
      work.directory(),
      meter => {
        resolver.evaluate_entry(
          row,
          out,
          i,
          work,
          resolved => entry = resolved,
          meter~,
        )
      },
      external=true,
    )
    if entry.selected is None && entry.failure is None {
      entry = { ..entry, failure: Some("resolve"), error: Some(pkg.outcome), }
    }
    modules.push(entry)
    if pkg.version is None && entry.selected is Some(a) {
      record({ ..pkg, version: Some(a.version), })
    } else {
      record(pkg)
    }
  }
  let lock : ModuleLock = { format: 2, toolchain, modules, }
  @fs.write_text(
    out + "/modules.lock.json",
    @json.ToJson::to_json(lock).stringify(indent=2) + "\n",
  )
}

///|
fn clean_error(text : String) -> String {
  if text.has_prefix("Failure: ") &&
    text.split_once(" FAILED: ") is Some((_, msg)) {
    msg.to_owned()
  } else {
    text
  }
}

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
  work : String,
  trace : Trace,
) -> Unit {
  if !tools.is_empty() && !@fs.exists(self.bin + "/.ready") {
    let args = sandbox(self.moon)
    for a in tools {
      args.push("--ro-bind")
      args.push(self.file(a))
      args.push("/input/" + a.short() + ".zip")
    }
    ignore(
      trace.exec(
        [
          ..args,
          "--bind",
          self.bin,
          "/output",
          "--",
          "/bin/bash",
          "-ec",
          build_generator,
        ],
        60000,
      ),
    )
    @fs.write_text(self.bin + "/.ready", "ok")
  }
  let members = []
  for i, a in archives {
    let dir = "m\{i}"
    members.push("\"" + dir + "\"")
    @fs.mkdir(work + "/" + dir)
    // Only this archive's subdirectory is writable during extraction.
    ignore(
      trace.exec(
        [
          ..isolation(),
          "--ro-bind",
          self.file(a),
          "/input.zip",
          "--bind",
          work + "/" + dir,
          "/module",
          "--chdir",
          "/module",
          "--",
          "/usr/bin/unzip",
          "-qq",
          "-o",
          "/input.zip",
        ],
        15000,
      ),
    )
  }
  @fs.write_text(
    work + "/moon.work",
    "members = [" + members.join(",") + "]\n",
    create_mode=CreateNew,
  )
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
  let error = try {
    action(trace)
    None
  } catch {
    e => Some(e.to_string())
  }
  let log = "logs/\{index}-\{name}.log"
  let diagnosis = clean_error(error.unwrap_or(""))
  @fs.write_text(out + "/" + log, trace.log.to_string() + diagnosis)
  stages.push({
    name,
    status: if error is None {
      "passed"
    } else {
      "failed"
    },
    command: trace.command,
    exit_code: trace.exit,
    elapsed_ms: Some(elapsed_ms(start)),
    prebuild_ms: None,
    diagnosis,
    log: Some(log),
  })
  error is None
}

///|
async fn Resolution::evaluate_entry(
  self : Resolution,
  row : LockedModule,
  out : String,
  index : Int32,
) -> (Package, LockedModule) {
  let stages = []
  let (name, _) = module_spec(row.requested)
  let mut item = row
  let mut meta : Metadata? = None
  let mut paths : Array[String] = []
  let work = @fs.tmpdir(prefix="cake-eval-work")
  defer @fs.remove(work, recursive=true)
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
          )
        _ => {
          let tree = [
            ..sandbox(self.moon),
            "--bind",
            work,
            "/work",
            "--chdir",
            "/work/m0",
            "--",
            "/moon/bin/moon",
            "tree",
            "--json",
          ]
          verify_workspace(
            trace.exec(tree, 15000),
            [item.selected.unwrap(), ..item.dependencies],
          )
          if !item.dependencies.is_empty() {
            let graph = trace.exec(
              [..tree, "--package", "--target", "wasm-gc"],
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
    if !ok {
      let msg = stages[stages.length() - 1].diagnosis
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
      if (phase == "resolve" || phase == "dependencies") && row.error is None {
        item = { ..item, error: Some(msg), failure: Some(phase), }
      }
    }
  }
  if outcome != "" {
    stages.push(not_run("build"))
    stages.push(not_run("test"))
    return (
      {
        name,
        path: row.requested,
        synthetic: Some(false),
        scope: Some("module"),
        version: item.selected.map(a => a.version),
        outcome,
        stages,
        tests: None,
      },
      item,
    )
  }
  let prefix = sandbox(self.moon)
  if !item.tools.is_empty() {
    prefix.push("--ro-bind")
    prefix.push(self.bin)
    prefix.push("/tools")
  }
  let command = [..prefix, "--bind", work, "/work", "--chdir", "/work/m0", "--"]
  if !item.tools.is_empty() {
    command.push("/tools/stage")
  }
  let target : Target = {
    name,
    path: row.requested,
    version: item.selected.map(a => a.version),
    cwd: ".",
    execution: Sandboxed(command),
    options: [..paths, "--frozen"],
  }
  let result = evaluate(self.moon, target, out, index)
  ({ ..result, stages: [..stages, ..result.stages], }, item)
}

///|
async fn run_modules(
  moon : String,
  toolchain : String,
  file : String,
  cache : String,
  out : String,
  record : (Package) -> Unit,
) -> Unit {
  let rows = read_modules(@fs.read_text(file))
  guard @path.Path(moon).basename() == "moon" else {
    fail("Expected the toolchain bin/moon executable")
  }
  guard !cache.trim().is_empty() else { fail("Empty cache path") }
  check_success(
    timed([..sandbox(moon), "--", "/moon/bin/moon", "version"], ".", 5000),
    "Sandbox toolchain unavailable",
  )
  @fs.mkdir(cache, recursive=true, allow_existing=true)
  let bin = @fs.tmpdir(prefix="cake-eval-tools")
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
    let (pkg, entry) = resolver.evaluate_entry(row, out, i)
    modules.push(entry)
    record(pkg)
  }
  let lock : ModuleLock = { format: 1, toolchain, modules, }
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

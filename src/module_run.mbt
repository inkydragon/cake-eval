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
  let messages = @async.all(tasks, max_concurrency=@policy.DOWNLOAD_CONCURRENCY)
  for line in messages {
    trace.log.write_string(line + "\n")
  }
}

///|
async fn Resolution::install(
  self : Resolution,
  tools : Array[Archive],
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
        @policy.TOOL_BUILD_TIMEOUT_MS,
      ),
    )
    @fs.write_text(self.bin + "/.ready", "ok")
  }
}

///|
async fn Resolution::extract(
  self : Resolution,
  archives : Array[Archive],
  work : @runner.Workspace,
  trace : Trace,
  disk_bytes~ : Int64,
) -> Unit {
  let members = []
  for i, a in archives {
    let dir = "m\{i}"
    members.push("\"" + dir + "\"")
    ignore(
      trace.exec(
        work.extract_member(i, self.file(a), disk_bytes~),
        @policy.EXTRACT_TIMEOUT_MS,
      ),
    )
  }
  work.write_manifest("members = [" + members.join(",") + "]\n")
}

///|
async fn attempt(
  meter : Trial,
  step : StepKind,
  action : async (Trace) -> Unit,
) -> Bool {
  let stages = meter.stages
  let session = meter.session
  let start = @bench.monotonic_clock_start()
  let trace : Trace = {
    stage: step,
    session,
    command: [],
    exit: None,
    log: StringBuilder(),
    expired: false,
  }
  let o = @model.observation(Install, session.position(), step~)
  stages.push(o)
  let error = try {
    action(trace)
    None
  } catch {
    e => Some(clean_error(e.to_string()))
  }
  stages[stages.length() - 1] = {
    ..o,
    end: session.position(),
    command: trace.command,
    exit_code: trace.exit,
    elapsed_ms: Some(@runner.elapsed_ms(start)),
    error,
    timed_out: trace.expired,
    notes: trace.log.to_string(),
  }
  error is None
}

///|
async fn Resolution::evaluate_entry(
  self : Resolution,
  row : LockedModule,
  work : @runner.Workspace,
  save_lock : async (LockedModule) -> Unit,
  meter~ : Trial,
) -> Unit {
  let stages = meter.stages
  let (name, _) = module_spec(row.requested)
  let mut item = row
  let mut meta : Metadata? = None
  let mut paths : Array[String] = []

  meter.name = name
  meter.path = row.requested
  let phases : Array[StepKind] = [
    Resolve,
    Dependencies,
    Fetch,
    Tools,
    Extract,
    Workspace,
  ]
  for step in phases {
    if step == Tools && item.tools.is_empty() {
      continue
    }
    let ok = attempt(meter, step, trace => {
      if row.failure == Some(step) {
        fail(row.error.unwrap_or("Unresolved lock entry"))
      }
      match step {
        Resolve =>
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
        Dependencies => {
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
        Fetch =>
          self.fetch(
            [item.selected.unwrap(), ..item.dependencies, ..item.tools],
            trace,
          )
        Tools =>
          self.install(
            item.tools,
            trace,
            disk_bytes=meter.budget.limits.disk_bytes,
          )
        Extract =>
          self.extract(
            [item.selected.unwrap(), ..item.dependencies],
            work,
            trace,
            disk_bytes=meter.budget.limits.disk_bytes,
          )
        _ => {
          let tree = ["tree", "--json"]
          verify_workspace(
            trace.exec(
              work.moon(
                self.moon,
                tree,
                disk_bytes=meter.budget.limits.disk_bytes,
              ),
              @policy.WORKSPACE_CHECK_MS,
            ),
            [item.selected.unwrap(), ..item.dependencies],
          )
          if !item.dependencies.is_empty() {
            let graph = trace.exec(
              work.moon(
                self.moon,
                [..tree, "--package", "--target", @policy.BACKEND],
                disk_bytes=meter.budget.limits.disk_bytes,
              ),
              @policy.WORKSPACE_CHECK_MS,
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

    if item.selected is Some(root) {
      meter.members = [root, ..item.dependencies].map(a => a.spec())
      meter.version = Some(root.version)
    }
    if !ok {
      let msg = stages.last().unwrap().error.unwrap_or("")
      if (step == Resolve || step == Dependencies) && row.error is None {
        item = { ..item, error: Some(msg), failure: Some(step), }
      }
    }
    // A selected archive alone is not a complete dependency graph.
    if step == Resolve && ok && row.selected is None {
      save_lock({
        ..item,
        failure: Some(Dependencies),
        error: Some("Dependency resolution interrupted"),
      })
    }
    // A budget cancellation during fetch, build or test never returns a Package
    // from this function. Persist the resolved graph before starting those stages.
    if step == Dependencies || (step == Resolve && !ok) {
      save_lock(item)
    }
    if !ok {
      return
    }
  }
  let tools = if item.tools.is_empty() { None } else { Some(self.bin) }
  let target : Target = {
    name,
    path: row.requested,
    version: item.selected.map(a => a.version),
    execution: Sandboxed(work, tools),
    options: [..paths, @policy.FROZEN_FLAG],
  }
  evaluate(self.moon, target, meter~)
}

///|
async fn run_modules(
  moon : String,
  toolchain : String,
  plan : @plan.Plan,
  rows : Array[LockedModule],
  cache : String,
  out : String,
  record : (Package) -> Unit,
  batch : Batch,
) -> Unit {
  guard @path.Path(moon).basename() == "moon" else {
    fail("Expected the toolchain bin/moon executable")
  }
  guard !cache.trim().is_empty() else { fail("Empty cache path") }
  check_success(
    @runner.probe(moon).run(@policy.TOOLCHAIN_PROBE_MS),
    "Sandbox toolchain unavailable",
  )
  @fs.mkdir(cache, recursive=true, allow_existing=true)
  let modules = []
  for i, row in rows {
    if batch.stop is Some(_) {
      break
    }
    let scheduled = plan.targets[i]
    let bin = @fs.realpath(out) + "/tools-\{scheduled.id}"
    @fs.mkdir(bin)
    defer @fs.remove(bin, recursive=true)
    let resolver : Resolution = {
      moon,
      bin,
      cache: @fs.realpath(cache),
      metadata: {},
      graphs: {},
    }
    let work = @runner.temporary()
    defer work.close()
    let mut entry = row
    let pkg = batch.target(
      scheduled,
      work.directory(),
      meter => {
        resolver.evaluate_entry(
          row,
          work,
          resolved => {
            @store.put(
              @store.target(batch.out, scheduled.id) + "/lock.json",
              resolved,
            )
            entry = resolved
          },
          meter~,
        )
      },
      external=true,
    )
    if entry.selected is None && entry.failure is None {
      entry = {
        ..entry,
        failure: Some(Resolve),
        error: Some(pkg.outcome.key()),
      }
    }
    modules.push(entry)
    let lock : ModuleLock = { format: 2, toolchain, modules, }
    @store.put(batch.out + "/modules.lock.json", lock)
    record(pkg)
  }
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

///|
async fn run_modules(
  moon : String,
  toolchain : String,
  plan : @plan.Plan,
  rows : Array[@plan.LockedModule],
  cache : String,
  out : String,
  record : (Package) -> Unit,
  batch : Batch,
) -> Unit {
  guard @path.Path(moon).basename() == "moon" else {
    fail("Expected the toolchain bin/moon executable")
  }
  guard !cache.trim().is_empty() else { fail("Empty cache path") }
  @prepare.check_success(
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
    let context = "id=\{scheduled.id} target=\{scheduled.request}"
    defer @runner.cleanup(
      bin,
      batch.log,
      "kind=tools " + context,
      recursive=true,
    )
    let work = @runner.temporary(id=scheduled.id)
    defer work.close(log=batch.log, context~)
    let mut entry = row
    let pkg = batch.target(
      scheduled,
      work.directory(),
      meter => {
        let ready = @prepare.prepare_entry(
          moon,
          @fs.realpath(cache),
          bin,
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
        if ready is Some(r) {
          evaluate(
            moon,
            {
              name: meter.name,
              path: meter.path,
              version: meter.version,
              execution: Sandboxed(work, r.tools),
              options: r.options,
            },
            meter~,
          )
        }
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
    let lock : @plan.ModuleLock = {
      format: @plan.LOCK_FORMAT,
      toolchain,
      modules,
    }
    @store.put(batch.out + "/modules.lock.json", lock)
    record(pkg)
  }
}

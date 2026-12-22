///|
/// Only workspaces created by temporary() may be removed or populated.
pub struct Workspace {
  priv root : String
  priv cwd : String
  priv owned : Bool
}

///|
pub async fn temporary(id~ : Int32 = 0) -> Workspace {
  let root = match @env.get_env_var("CAKE_EVAL_SCRATCH") {
    None => @fs.tmpdir(prefix="cake-eval-work")
    Some(base) => {
      let path = base + "/target-\{id}"
      @fs.mkdir(path, allow_existing=false)
      path
    }
  }
  { root, cwd: "/work/m0", owned: true, }
}

///|
pub fn prepared(root : String, app~ : Bool) -> Workspace {
  { root, cwd: if app { "/work/app" } else { "/work" }, owned: false, }
}

///|
pub async fn Workspace::close(
  self : Workspace,
  log~ : String = "",
  context~ : String = "",
) -> Unit nocancel {
  if self.owned {
    cleanup(self.root, log, "kind=workspace " + context, recursive=true)
  }
}

///|
/// Expose just the new member to unzip, never the other archives or moon.work.
pub async fn Workspace::extract_member(
  self : Workspace,
  index : Int32,
  file : String,
  disk_bytes~ : Int64 = @policy.DEFAULT_TARGET_DISK_BYTES,
) -> Command {
  guard self.owned && index >= 0 else { fail("Invalid workspace member") }
  let dest = self.root + "/m\{index}"
  @fs.mkdir(dest)
  extract(file, dest, disk_bytes)
}

///|
pub async fn Workspace::write_manifest(self : Workspace, text : String) -> Unit {
  guard self.owned else { fail("Cannot replace prepared workspace") }
  @fs.write_text(self.root + "/moon.work", text, create_mode=CreateNew)
}

///|
pub fn Workspace::directory(self : Workspace) -> String {
  self.root
}

///|
/// tmpfs rounds up, and zero disables the limit. Reject a budget smaller
/// than one real host page instead of silently exceeding it.
fn mount_bytes(cap : Int64, page : Int64) -> Int64 raise {
  guard page > 0L && cap >= page else {
    fail("Insufficient scratch capacity for one host page")
  }
  cap / page * page
}

///|
async fn page_bytes() -> Int64 {
  let r = host(["/usr/bin/getconf", "PAGESIZE"]).run(@policy.STAT_TIMEOUT_MS)
  guard r.exit_code == 0 && !r.truncated else {
    fail("Cannot read host page size")
  }
  @string.parse_int64(r.stdout_text().trim())
}

///|
/// Keep the mount namespace alive across the serial targets. Only one fresh
/// member tree exists at a time. Cache, tools and reports stay outside.
pub async fn mount_for_modules(
  out : String,
  cache : String,
  target_bytes~ : Int64,
) -> Int32? {
  guard !out.trim().is_empty() && !cache.trim().is_empty() else {
    fail("Empty output or cache path")
  }
  @fs.mkdir(out, recursive=true, allow_existing=true)
  guard !@fs.exists(out + "/raw") else {
    fail("Already exists: " + out + "/raw")
  }
  let result = Ok(mount_scratch(out, cache, target_bytes)) catch { e => Err(e) }
  match result {
    Ok(status) => status
    Err(e) => {
      framework(out + "/run.log", "ERROR operation=mount error=\{e}")
      raise e
    }
  }
}

///|
// /proc/self/exe is the CLI on Native and the moonrun host on Wasm.
#cfg(target="native")
async fn restart_command(args : Array[String]) -> Array[String] {
  [@fs.realpath("/proc/self/exe"), ..args[1:]]
}

///|
#cfg(target="wasm")
async fn restart_command(args : Array[String]) -> Array[String] {
  guard args is [module_path, ..] && !module_path.is_empty() else {
    fail("Missing Wasm module path for sandbox restart")
  }
  [@fs.realpath("/proc/self/exe"), @fs.realpath(module_path), "--", ..args[1:]]
}

///|
async fn mount_scratch(
  out : String,
  cache : String,
  target_bytes : Int64,
) -> Int32? {
  if @env.get_env_var("CAKE_EVAL_SCRATCH") is Some(path) {
    ignore(scratch_usage(path, max_bytes=target_bytes))
    return None
  }
  @fs.mkdir(cache, recursive=true, allow_existing=true)
  let cap = disk_limit(available(out).min(available(cache))).min(target_bytes)
  let bytes = mount_bytes(cap, page_bytes())
  let root = @fs.tmpdir(prefix="cake-eval-scratch")
  defer cleanup(root, out + "/run.log", "kind=mount")
  let script =
    #|set -eu
    #|/usr/bin/mount -t tmpfs -o "mode=0700,nosuid,nodev,size=$1" tmpfs "$2"
    #|export CAKE_EVAL_SCRATCH="$2"
    #|shift 2
    #|exec /usr/bin/setpriv --ambient-caps=-all --inh-caps=-all "$@"
  let command = restart_command(@env.args())
  let result = @process.run(
    "/usr/bin/unshare",
    [
      "--user",
      "--map-current-user",
      "--keep-caps",
      "--mount",
      "/bin/sh",
      "-ec",
      script,
      "cake-eval",
      bytes.to_string(),
      root,
      ..command,
    ],
    accepted_exit_code=_ => true,
  )
  // unshare or mount can fail before the child initializes the batch.
  if result.exit_code != 0 && !@fs.exists(out + "/run.log") {
    framework(
      out + "/run.log",
      "ERROR operation=sandbox_start exit=\{result.exit_code}",
    )
  }
  Some(result.exit_code)
}

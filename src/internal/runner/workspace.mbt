///|
/// Only workspaces created by temporary() may be removed or populated.
pub struct Workspace {
  priv root : String
  priv cwd : String
  priv owned : Bool
}

///|
pub async fn temporary() -> Workspace {
  let root = match @env.get_env_var("CAKE_EVAL_SCRATCH") {
    None => @fs.tmpdir(prefix="cake-eval-work")
    Some(base) => {
      let path = base + "/target"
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
pub async fn Workspace::close(self : Workspace) -> Unit nocancel {
  if self.owned {
    @async.protect_from_cancel(() => {
      @fs.remove(self.root, recursive=true, allow_missing=true)
    })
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
  if @env.get_env_var("CAKE_EVAL_SCRATCH") is Some(path) {
    ignore(scratch_usage(path, max_bytes=target_bytes))
    return None
  }
  guard !out.trim().is_empty() && !cache.trim().is_empty() else {
    fail("Empty output or cache path")
  }
  @fs.mkdir(out, recursive=true, allow_existing=true)
  @fs.mkdir(cache, recursive=true, allow_existing=true)
  let cap = disk_limit(available(out).min(available(cache))).min(target_bytes)
  let bytes = mount_bytes(cap, page_bytes())
  let root = @fs.tmpdir(prefix="cake-eval-scratch")
  defer @fs.remove(root)
  let script =
    #|set -eu
    #|/usr/bin/mount -t tmpfs -o "mode=0700,nosuid,nodev,size=$1" tmpfs "$2"
    #|export CAKE_EVAL_SCRATCH="$2"
    #|shift 2
    #|exec /usr/bin/setpriv --ambient-caps=-all --inh-caps=-all "$@"
  let args = @env.args()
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
      @fs.realpath("/proc/self/exe"),
      ..args[1:],
    ],
    accepted_exit_code=_ => true,
  )
  Some(result.exit_code)
}

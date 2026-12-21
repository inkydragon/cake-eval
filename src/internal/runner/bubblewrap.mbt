///|
/// Isolate PID, network and filesystem views. Never bind the user's entire
/// Moon home: it can contain registry credentials.
fn isolation(disk_bytes~ : Int64 = TARGET_BYTES) -> Array[String] {
  [
    "/usr/bin/prlimit",
    "--cpu=300",
    "--fsize=" + (disk_bytes * 3L / 5L).to_string(),
    "--nofile=512",
    "--core=0",
    "--",
    "/usr/bin/bwrap",
    "--unshare-all",
    "--unshare-user",
    "--disable-userns",
    "--die-with-parent",
    "--new-session",
    "--clearenv",
    "--ro-bind",
    "/usr",
    "/usr",
    "--symlink",
    "usr/bin",
    "/bin",
    "--symlink",
    "usr/lib",
    "/lib",
    "--symlink",
    "usr/lib64",
    "/lib64",
    "--proc",
    "/proc",
    "--dev",
    "/dev",
    "--size",
    "536870912",
    "--tmpfs",
    "/tmp",
    "--setenv",
    "HOME",
    "/tmp",
    "--setenv",
    "LANG",
    "C.UTF-8",
    "--setenv",
    "NO_COLOR",
    "1",
  ]
}

///|
fn sandbox(moon : String, disk_bytes~ : Int64 = TARGET_BYTES) -> Array[String] {
  let home = @path.Path(moon).dirname().dirname().to_string()
  [
    ..isolation(disk_bytes~),
    "--ro-bind",
    home + "/bin",
    "/moon/bin",
    "--ro-bind",
    home + "/lib",
    "/moon/lib",
    "--setenv",
    "PATH",
    "/tools:/moon/bin:/usr/bin",
    "--setenv",
    "MOON_HOME",
    "/moon",
  ]
}

///|
/// Only the metadata client and downloader may use this network view.
fn network_args() -> Array[String] {
  [
    "--share-net", "--ro-bind", "/etc/ssl/certs", "/etc/ssl/certs", "--ro-bind",
    "/etc/resolv.conf", "/etc/resolv.conf", "--ro-bind", "/etc/hosts", "/etc/hosts",
  ]
}

///|
fn isolated(prefix : Array[String], args : Array[String]) -> Command {
  { prefix: [..prefix, "--"], args, cwd: ".", env: { "LC_ALL": "C" }, }
}

///|
/// Network-enabled commands never accept writable host mounts.
pub fn downloader(args : Array[String]) -> Command {
  isolated([..isolation(), ..network_args()], args)
}

///|
pub fn registry(moon : String, args : Array[String]) -> Command {
  isolated(
    [
      ..sandbox(moon),
      ..network_args(),
      "--chdir",
      "/tmp",
      "--setenv",
      "MOON_REGISTRY_API",
      "1",
      "--setenv",
      "MOON_REGISTRY_CACHE",
      "/tmp/reg",
      "--setenv",
      "MOON_DEP_CACHE",
      "/tmp/dep",
    ],
    args,
  )
}

///|
pub fn probe(moon : String) -> Command {
  isolated(sandbox(moon), ["/moon/bin/moon", "version"])
}

///|
/// Archive tuples contain the host file and the trusted sandbox basename.
fn inputs(files : Array[(String, String)]) -> Array[String] {
  let args = []
  for file in files {
    let (path, name) = file
    args.push("--ro-bind")
    args.push(path)
    args.push("/input/" + name)
  }
  args
}

///|
pub fn prepare_tree(
  files : Array[(String, String)],
  root : String,
  script : String,
) -> Command {
  isolated(
    [
      ..isolation(),
      ..inputs(files),
      "--bind",
      root,
      "/work",
      "--chdir",
      "/work",
      "--setenv",
      "PATH",
      "/usr/bin",
    ],
    ["/bin/bash", "-ec", script],
  )
}

///|
pub fn prepare_tools(
  moon : String,
  files : Array[(String, String)],
  output : String,
  script : String,
  disk_bytes~ : Int64 = TARGET_BYTES,
) -> Command {
  isolated(
    [..sandbox(moon, disk_bytes~), ..inputs(files), "--bind", output, "/output"],
    ["/bin/bash", "-ec", script],
  )
}

///|
fn extract(file : String, dest : String, disk_bytes : Int64) -> Command {
  isolated(
    [
      ..isolation(disk_bytes~),
      "--ro-bind",
      file,
      "/input.zip",
      "--bind",
      dest,
      "/module",
      "--chdir",
      "/module",
    ],
    // A published workspace can shadow our locked members or reference unpublished siblings.
    [
      "/usr/bin/unzip", "-qq", "-o", "/input.zip", "-x", "moon.work", "./moon.work",
    ],
  )
}

///|
pub fn Workspace::moon(
  self : Workspace,
  moon : String,
  args : Array[String],
  tools? : String,
  disk_bytes~ : Int64 = TARGET_BYTES,
) -> Command {
  let prefix = sandbox(moon, disk_bytes~)
  if tools is Some(path) {
    prefix.push("--ro-bind")
    prefix.push(path)
    prefix.push("/tools")
  }
  let observe = args is ["build" | "test", ..]
  let prefix = [
    ..prefix,
    "--bind",
    self.root,
    "/work",
    "--chdir",
    self.cwd,
    "--",
  ]
  if tools is Some(_) {
    prefix.push("/tools/stage")
  }
  if observe {
    // Keep normal stdout intact. Drop verbose n2 bookkeeping before the
    // capture limit, retaining prebuild events and all ordinary diagnostics.
    let script =
      #|exec 3>&1
      #|RUST_LOG=n2::work=info "$@" 2>&1 >&3 | /usr/bin/sed '/^[0-9-]*T[^ ]*  INFO .*n2::work:/ { /@RunPrebuild_/!d; }' >&2
      #|exit "${PIPESTATUS[0]}"
    prefix.push("/bin/bash")
    prefix.push("-c")
    prefix.push(script)
    prefix.push("observe-prebuild")
  }
  {
    prefix,
    args: ["/moon/bin/moon", ..args],
    cwd: ".",
    env: { "LC_ALL": "C" },
  }
}

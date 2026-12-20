///|
/// A fixed Mooncakes release and its verified ZIP digest.
#derive(@json.ToJson, @json.FromJson, Eq)
priv struct Archive {
  name : String
  version : String
  checksum : String
}

///|
let community : Array[Archive] = [
  {
    name: "moonbit-community/prettyprinter",
    version: "0.4.12",
    checksum: "5308dcb3a7a456096fa0939e57d88f2fcb58650b663e4245c78798beb4e51d1f",
  },
  {
    name: "Milky2018/xml",
    version: "0.6.1",
    checksum: "6427139625e62bdf1cd2e30ef9f6806c0503cecc1b2bfd6c9653ee9dc52f1b7b",
  },
  {
    name: "moonbitlang/lexer",
    version: "0.4.5",
    checksum: "40dc8d18fdbea9fc0915014b40acb045df05d482deda3a496b5dfdbe30fbd71d",
  },
  {
    name: "moonbitlang/moon_config",
    version: "0.4.6",
    checksum: "071475d523b5575dab65da3be87eadb92d3556f923ef9a5ffcd0df7aa32b8228",
  },
]

///|
let bootstrap : Array[Archive] = [
  {
    name: "moonbitlang/yacc",
    version: "0.7.26",
    checksum: "1834eeb7a6a2ab9cbbe1cbfdb2bc3df43fe296b5dfe89ec53cd2802a747657a7",
  },
  {
    name: "moonbitlang/async",
    version: "0.22.4",
    checksum: "2ffdb85cb229cfe9219161a7f2b959215a79a0d75b7e642cb346713f168a1457",
  },
]

///|
fn Archive::short(self : Archive) -> String {
  @path.Path(self.name).basename().to_owned()
}

///|
fn Archive::file(self : Archive) -> String {
  self.short() + "-" + self.version + ".zip"
}

///|
fn check_success(result : Capture, action : String) -> Unit raise {
  guard !result.truncated && result.exit_code == 0 else {
    fail("\{action} · exit \{result.exit_code}\n\{result.stderr_text()}")
  }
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
async fn download(archive : Archive, trace? : Trace) -> Bytes {
  let args = [
    ..isolation(),
    ..network_args(),
    "--",
    "/usr/bin/curl",
    "-qfsSL",
    "--proto",
    "=https",
    "--proto-redir",
    "=https",
    "--retry",
    "2",
    "--max-time",
    "30",
    "--max-filesize",
    "5000000",
    "https://download.mooncakes.io/user/\{archive.name}/\{archive.version}.zip",
  ]
  let result = timed(args, ".", 95000, limit=5000000)
  if trace is Some(t) {
    t.command = args
    t.exit = Some(result.exit_code)
    t.log.write_string(
      "$ " +
      args.join(" ") +
      "\nexit \{result.exit_code}, \{result.stdout.length()} bytes\n" +
      result.stderr_text() +
      "\n",
    )
  }
  check_success(result, "Download " + archive.name)
  result.stdout
}

///|
async fn verify(archive : Archive, path : String, trace? : Trace) -> Unit {
  guard @fs.kind(path, follow_symlink=false) == Regular else {
    fail("Expected file: " + path)
  }
  let sum = @process.run(
    "/usr/bin/sha256sum",
    ["--", path],
    stdout=Collect,
    stderr=Collect,
  )
  if trace is Some(t) {
    t.command = ["/usr/bin/sha256sum", "--", path]
    t.exit = Some(sum.exit_code)
    t.log.write_string(
      "$ " +
      t.command.join(" ") +
      "\nexit \{sum.exit_code}\n" +
      sum.stdout_text() +
      sum.stderr_text(),
    )
  }
  guard sum.exit_code == 0 else { fail(sum.stderr_text()) }
  guard sum.stdout_text().has_prefix(archive.checksum + " ") else {
    fail("SHA-256 mismatch: " + path)
  }
}

///|
async fn fetch_archive(archive : Archive, cache : String) -> Unit {
  let path = cache + "/" + archive.file()
  let data = download(archive)
  let tmp = path + ".part-\{@env.now()}"
  @fs.write_binary(tmp, data, create_mode=CreateNew)
  defer @fs.remove(tmp, allow_missing=true)
  verify(archive, tmp)
  @fs.rename(tmp, path, replace=false)
}

///|
#derive(@json.FromJson, @json.ToJson)
priv struct Prepared {
  generation : String
  toolchain : String
  preparation_ms : Int32
  archive_ms : Int32
  unpack_ms : Int32
  bootstrap_ms : Int32
  archives : Array[String]
}

///|
/// Materialize a fresh generation. Publish the pointer only after a successful
/// bootstrap so a failed preparation cannot invalidate a working offline run.
pub async fn prepare(cache~ : String, toolchain~ : String) -> Unit {
  let start = @bench.monotonic_clock_start()
  let moon = @fs.realpath(toolchain)
  guard @path.Path(moon).basename() == "moon" else {
    fail("Expected the toolchain bin/moon executable")
  }
  let toolchain = version(moon)
  guard !cache.trim().is_empty() else { fail("Empty cache path") }
  @fs.mkdir(cache, recursive=true, allow_existing=true)
  let cache = @fs.realpath(cache)
  let generation = @env.now().to_string()
  let root = cache + "/work-" + generation
  let archives = [..community, ..bootstrap]
  // Refuse a corrupt cache before starting any network activity. Only
  // acquisition overlaps. Build/test timing still uses one target at a time.
  let pending : Array[async () -> Unit] = []
  for archive in archives {
    let path = cache + "/" + archive.file()
    if @fs.exists(path) {
      verify(archive, path)
    } else {
      pending.push(() => fetch_archive(archive, cache))
    }
  }
  ignore(@async.all(pending, max_concurrency=3))
  let archive_ms = elapsed_ms(start)
  @fs.mkdir(root, allow_existing=false)
  let mut published = false
  defer (if !published { @fs.remove(root, recursive=true, allow_missing=true) })
  let unpack_start = @bench.monotonic_clock_start()
  let unpacked = timed(
    [
      ..isolation(),
      ..archive_mounts(cache, community),
      "--bind",
      root,
      "/work",
      "--chdir",
      "/work",
      "--setenv",
      "PATH",
      "/usr/bin",
      "--",
      "/bin/bash",
      "-ec",
      unpack,
    ],
    ".",
    15000,
  )
  check_success(unpacked, "Unpack isolated module tree")
  let unpack_ms = elapsed_ms(unpack_start)
  let bootstrap_start = @bench.monotonic_clock_start()
  let built = timed(
    [
      ..sandbox(moon),
      ..archive_mounts(cache, bootstrap),
      "--bind",
      root + "/bin",
      "/output",
      "--",
      "/bin/bash",
      "-ec",
      build_generator,
    ],
    ".",
    60000,
  )
  check_success(built, "Build offline generator")
  let bootstrap_ms = elapsed_ms(bootstrap_start)
  let state : Prepared = {
    generation,
    toolchain,
    archive_ms,
    unpack_ms,
    bootstrap_ms,
    archives: archives.map(a => a.checksum),
    preparation_ms: elapsed_ms(start),
  }
  let tmp = cache + "/ready-" + generation + ".json"
  @fs.write_text(
    tmp,
    @json.ToJson::to_json(state).stringify(indent=2),
    create_mode=CreateNew,
  )
  defer @fs.remove(tmp, allow_missing=true)
  @fs.rename(tmp, cache + "/ready.json", replace=true)
  published = true
}

///|
async fn community_targets(
  moon : String,
  toolchain : String,
  cache : String,
) -> (Prepared, Array[Target], String) {
  guard @fs.exists(cache + "/ready.json") else {
    fail("Run cake-eval prepare --suite mvp first")
  }
  let cache = @fs.realpath(cache)
  let state : Prepared = @json.from_json(
    @json.parse(@fs.read_text(cache + "/ready.json")),
  )
  guard state.toolchain == toolchain &&
    state.archives == [..community, ..bootstrap].map(a => a.checksum) &&
    state.generation.iter().all(c => c >= '0' && c <= '9') else {
    fail("Cache and toolchain mismatch. Repeat prepare --suite mvp.")
  }
  let root = cache + "/work-" + state.generation
  let targets = []
  let mut cached = 0
  let tools = root + "/bin"
  guard @fs.realpath(tools) == tools && @fs.exists(tools + "/stage") else {
    fail("Missing tools. Repeat prepare --suite mvp.")
  }
  for archive in community {
    let dir = root + "/" + archive.short()
    guard @fs.realpath(dir) == dir else { fail("Invalid module directory") }
    // Record prior build directories, never infer a cache hit from elapsed time.
    if @fs.exists(dir + "/_build") {
      cached += 1
    }
    let workspace = archive.short() == "moon_config"
    let prefix = [
      ..sandbox(moon),
      "--ro-bind",
      tools,
      "/tools",
      "--bind",
      dir,
      "/work",
      "--chdir",
      if workspace {
        "/work/app"
      } else {
        "/work"
      },
      "--",
      "/tools/stage",
    ]
    targets.push(Target::{
      name: archive.name,
      path: archive.name + "@" + archive.version,
      version: Some(archive.version),
      execution: Sandboxed(prefix),
      cwd: ".",
      options: if workspace {
        [".", "--frozen"]
      } else {
        ["--frozen"]
      },
    })
  }
  let probe = timed([..sandbox(moon), "--", "/bin/true"], ".", 5000)
  check_success(probe, "Bubblewrap unavailable")
  let cache_state = if cached == 0 {
    "cold"
  } else if cached == targets.length() {
    "warm"
  } else {
    "partial"
  }
  (state, targets, cache_state)
}

///|
fn archive_mounts(cache : String, archives : Array[Archive]) -> Array[String] {
  let args = []
  for archive in archives {
    args.push("--ro-bind")
    args.push(cache + "/" + archive.file())
    args.push("/input/" + archive.short() + ".zip")
  }
  args
}

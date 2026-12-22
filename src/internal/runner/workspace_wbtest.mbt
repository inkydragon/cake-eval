///|
async test "unpack is scoped to one member, build only sees offline work and read-only tools" {
  let work = temporary()
  defer work.close()
  let unpack = work.extract_member(1, "/archive.zip").argv().join(" ")
  assert_true(unpack.contains("--ro-bind /archive.zip /input.zip"))
  assert_true(unpack.contains("--bind " + work.root + "/m1 /module"))
  assert_false(unpack.contains("--bind " + work.root + " /work"))
  assert_false(unpack.contains("--share-net"))
  assert_true(unpack.contains("/input.zip -x moon.work"))
  let cmd = work.moon("/sdk/bin/moon", ["build"], tools="/bin-cache")
  assert_eq(cmd.logical(), ["/moon/bin/moon", "build"])
  let full = cmd.argv().join(" ")
  assert_true(full.contains("--ro-bind /bin-cache /tools"))
  assert_true(
    full.contains("--ro-bind /bin-cache/assets /moon/registry/cache/assets"),
  )
  let scan = work.tool_commands(disk_bytes=1048576L).argv().join(" ")
  assert_true(scan.contains("--ro-bind " + work.root + " /work"))
  assert_false(scan.contains("--share-net"))
  assert_true(full.contains("--chdir /work/m0 -- /tools/stage"))
  assert_false(full.contains("--share-net"))
  assert_false(full.contains("--ro-bind /sdk /moon"))
}

///|
async test "closing a prepared workspace never deletes the cache" {
  let work = temporary()
  defer work.close()
  work.write_manifest("members = []")
  let cache = prepared(work.root, app=true)
  assert_true(
    cache
    .moon("/sdk/bin/moon", ["test"])
    .context()
    .contains("--chdir /work/app"),
  )
  cache.close()
  assert_true(@fs.exists(work.root + "/moon.work"))
  work.close()
  assert_false(@fs.exists(work.root))
}

///|
test "network profiles never expose writable host mounts" {
  for cmd in [registry("/sdk/bin/moon", ["moon", "view"]), downloader(["curl"])] {
    let args = cmd.argv()
    assert_true(args.contains("--share-net"))
    assert_false(args.contains("--bind"))
    assert_false(args.contains("/work"))
  }
}

///|
async test "an exhausted budget cannot disable GNU timeout" {
  let ms = budget(0).remaining()
  assert_eq(ms, 0)
  let rejected = try {
    ignore(host(["/bin/true"]).run(ms))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
async test "sandbox file cap follows the effective workspace size in bytes" {
  let w = temporary()
  defer w.close()
  let moon = "/sdk/bin/moon"
  assert_true(w.moon(moon, ["build"]).argv().contains("--fsize=62914560"))
  let disk_bytes = 536870912L
  for
    cmd in [
      w.extract_member(0, "/a.zip", disk_bytes~),
      prepare_tools(moon, [], "/tools", "", disk_bytes~),
      w.moon(moon, ["tree"], disk_bytes~),
      w.moon(moon, ["build"], disk_bytes~),
      w.moon(moon, ["test"], disk_bytes~),
    ] {
    assert_true(cmd.argv().contains("--fsize=322122547"))
  }
  let probe = isolated(isolation(disk_bytes~), [
    "/usr/bin/prlimit", "--fsize", "--noheadings", "--output", "SOFT", "--raw",
  ]).run(5000)
  guard probe.exit_code == 0 else {
    fail(
      "Sandbox file limit probe exited \{probe.exit_code}: " +
      probe.stderr_text(),
    )
  }
  assert_eq(probe.stdout_text().trim().to_owned(), "322122547")
}

///|
test "scratch mount rounds down to host pages and never requests unlimited space" {
  assert_eq(mount_bytes(100000L, 65536L), 65536L)
  assert_eq(mount_bytes(8192L, 4096L), 8192L)
  assert_true((Some(mount_bytes(4095L, 4096L)) catch { _ => None }) is None)
  assert_true((Some(mount_bytes(4096L, 0L)) catch { _ => None }) is None)
}

///|
async test "cleanup repairs archive directories without following links" {
  let root = @fs.tmpdir(prefix="cake-cleanup")
  defer @fs.remove(root, recursive=true)
  let log = root + "/run.log"
  let work = temporary()
  defer work.close()
  let src = work.directory() + "/src"
  let nested = src + "/network"
  @fs.mkdir(nested, recursive=true)
  @fs.write_text(nested + "/data", "temporary")
  @fs.mkdir(root + "/outside")
  @fs.chmod(root + "/outside", 0o755)
  @fs.write_text(root + "/outside/keep", "untouched")
  @fs.symlink(target=root + "/outside", nested + "/.link")
  @fs.chmod(nested, 0o644)
  @fs.chmod(src, 0o644)
  work.close(log~, context="id=0 target=example/network")
  assert_false(@fs.exists(work.directory()))
  assert_eq(@fs.read_text(root + "/outside/keep"), "untouched")
  let mode = host(["/usr/bin/stat", "-c", "%a", root + "/outside"]).run(5000)
  assert_eq(mode.stdout_text().trim().to_owned(), "755")
  // Privileged users may remove the tree without retrying.
  if @fs.exists(log) {
    let text = @fs.read_text(log)
    assert_true(
      text.contains(
        "FRAMEWORK WARN operation=cleanup kind=workspace id=0 target=example/network",
      ),
    )
    assert_true(text.contains("retry=removed"))
  }
}

///|
#cfg(target="native")
async test "native restart preserves argument boundaries" {
  let exe = @fs.realpath("/proc/self/exe")
  assert_eq(restart_command(["cake-eval", "run", "--out", "目录 a"]), [
    exe, "run", "--out", "目录 a",
  ])
}

///|
#cfg(target="wasm")
async test "wasm restart passes the absolute module path before CLI arguments" {
  let dir = @fs.tmpdir(prefix="cake-eval-restart")
  defer @fs.remove(dir, recursive=true)
  let file = dir + "/测 试.wasm"
  @fs.write_text(file, "")
  let exe = @fs.realpath("/proc/self/exe")
  assert_eq(restart_command([file, "run", "--out", "目录 a"]), [
    exe,
    @fs.realpath(file),
    "--",
    "run",
    "--out",
    "目录 a",
  ])
}

///|
async test "curl retry discards a partial response before emitting the archive" {
  @async.with_task_group() <| group => {
    let server = @http.Server(@socket.Addr::parse("127.0.0.1:0"))
    let mut requests = 0
    group.spawn_bg(no_wait=true) <| () => {
      server.run_forever() <| ((_, conn) => {
        requests += 1
        conn.send_response(200, "OK")
        if requests == 1 {
          conn.write(b"part")
          conn.flush_partial_data()
          @async.sleep(1400)
        } else {
          conn.write(b"complete")
        }
      })
    }
    let url = "http://127.0.0.1:\{server.local_addr().port}/test"
    let result = downloader([
      "/usr/bin/curl", "-qfsS", "--max-time", "1", "--retry", "1", url,
    ]).run(6000)
    assert_eq(requests, 2)
    assert_eq(result.exit_code, 0)
    assert_eq(result.stdout_text(), "complete")
  }
}

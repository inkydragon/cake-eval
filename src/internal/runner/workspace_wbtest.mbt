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

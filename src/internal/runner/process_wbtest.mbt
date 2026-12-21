///|
async test "timeout keeps partial output and frees the runner" {
  let slow = timed(["/bin/sh", "-c", "echo started; sleep 5"], ".", 100, env={
    "LC_ALL": "C",
  })
  assert_true(slow.expired())
  assert_true(slow.stdout_text().contains("started"))
  let next = timed(["/bin/true"], ".", 1000)
  assert_eq(next.exit_code, 0)
}

///|
async test "bounded pipes drain both streams and preserve non-timeout exit 124" {
  let r = timed(
    [
      "/bin/sh", "-c", "head -c 200000 /dev/zero; head -c 200000 /dev/zero >&2; exit 124",
    ],
    ".",
    2000,
    limit=4096,
  )
  assert_true(r.truncated && !r.expired())
  assert_eq(r.exit_code, 124)
  assert_true(r.stdout.length() < 4200 && r.stderr.length() < 4200)
}

///|
async test "a failed action survives the truncated middle of stderr" {
  let result = timed(
    [
      "/bin/sh", "-c", "printf '%500d\\n' 1 >&2; echo 'n2::work:42: build failed buildid=BuildId(1) location=a/b@Source@BuildCore:0' >&2; printf '%500d\\n' 2 >&2",
    ],
    ".",
    1000,
    limit=128,
  )
  assert_true(result.stderr_truncated && !result.stdout_truncated)
  assert_false(result.stderr_text().contains("BuildCore"))
  assert_true(@utf8.decode_lossy(result.tasks).contains("BuildCore"))
}

///|
test "ordinary task events cannot consume the failure reserve" {
  let tasks : Tasks = {
    line: Buffer(),
    discard: false,
    truncated: false,
    data: Buffer(),
  }
  tasks.data.write_bytesview(Bytes::make(786432, 32))
  tasks.accept(
    b"n2::work:3: build succeeded buildid=BuildId(1) location=org/pkg@Source@BuildCore:0\n",
  )
  assert_true(tasks.truncated)
  tasks.accept(
    b"n2::work:3: build failed buildid=BuildId(2) location=org/pkg@Source@BuildCore:0\n",
  )
  assert_true(tasks.data.length() > 786432)
}

///|
async test "a timed out target retains logs, skips tests and permits the next target" {
  let root = @fs.realpath(".") + "/_build/timeout-\{@env.now()}"
  @fs.mkdir(root, allow_existing=false, recursive=true)
  defer @fs.remove(root, recursive=true)
  @fs.mkdir(root + "/logs")
  let tool = root + "/mock-moon"
  @fs.write_text(
    tool,
    (
      #|#!/bin/sh
      #|echo "started $1"
      #|if [ "$1" = build ]; then sleep 8; fi
      #|echo 'Total tests: 1, passed: 1, failed: 0.'
    ),
    permission=0o755,
  )
  let first = fixture(tool, local_target(root), root, 0, budget_ms=150)
  assert_eq(first.outcome.key(), "timeout")
  assert_eq(first.stages[2].status.key(), "not_run")
  assert_true(first.tests is None)
  assert_true(
    @fs.read_text(root + "/logs/0-build.log").contains("started build"),
  )
  assert_true(first.stages[1].record.elapsed_ms.unwrap() < 4000)
  let next = fixture("/bin/echo", local_target(root), root, 1)
  assert_eq(next.stages[1].status.key(), "passed")
  assert_eq(next.outcome.key(), "unknown")
}

///|
async test "large diagnostics retain the actual final test summary" {
  let root = @fs.tmpdir(prefix="cake-eval-tail")
  defer @fs.remove(root, recursive=true)
  @fs.mkdir(root + "/logs")
  let tool = root + "/moon"
  @fs.write_text(
    tool,
    (
      #|#!/bin/sh
      #|head -c 1100000 /dev/zero
      #|echo
      #|if [ "$1" = test ]; then echo 'Total tests: 1, passed: 1, failed: 0.'; fi
    ),
    permission=0o755,
  )
  let item = fixture(tool, local_target(root), root, 0)
  assert_eq(item.outcome.key(), "passed")
  assert_true(item.stages[2].record.diagnosis.contains("截断"))
  assert_true(item.tests is Some({ passed: 1, .. }))
}

///|
async test "test timeout retains build evidence and the next target runs" {
  let dir = @fs.tmpdir(prefix="cake-eval-timeout")
  defer @fs.remove(dir, recursive=true)
  @fs.mkdir(dir + "/logs")
  let script = dir + "/moon"
  @fs.write_text(
    script,
    (
      #|#!/bin/sh
      #|if [ "$1" = test ]; then echo 'starting tests'; sleep 3; fi
    ),
    permission=0o755,
  )
  let slow = fixture(script, local_target(dir), dir, 0, budget_ms=300)
  assert_eq(slow.outcome.key(), "timeout")
  assert_eq(slow.stages[1].status.key(), "passed")
  assert_true(
    @fs.read_text(dir + "/logs/0-test.log").contains("starting tests"),
  )
  let next = fixture("/bin/true", local_target(dir), dir, 1)
  assert_eq(next.outcome.key(), "unknown")
}

///|
async fn fixture(
  tool : String,
  target : Target,
  root : String,
  id : Int32,
  budget_ms~ : Int32 = 5000,
) -> Package {
  let base = root + "/case-\{id}"
  @fs.mkdir(base)
  let batch = start_batch(Controlled, base, base, [], None)
  let pkg = batch.target(
    {
      id,
      request: target.name,
      scope: "package",
      synthetic: true,
      probe: None,
    },
    target.path,
    meter => evaluate(tool, target, meter~, budget_ms~),
  )
  for name in @fs.readdir(base + "/logs") {
    @fs.rename(base + "/logs/" + name, root + "/logs/" + name)
  }
  pkg
}

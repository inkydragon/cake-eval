///|
test "report timestamp is UTC including leap days" {
  assert_eq(utc("0"), "1970-01-01  00:00:00 UTC")
  assert_eq(utc("951782400000"), "2000-02-29  00:00:00 UTC")
  assert_eq(utc("invalid"), "—")
}

///|
test "log links stay within the logs directory" {
  assert_true(safe_log("logs/10-registry.log"))
  for
    path in [
      "logs/../private.log", "logs/%2e%2e/secret.log", "//bad", "logs/a\\b.log",
      "logs/\".log",
    ] {
    assert_false(safe_log(path))
  }
}

///|
test "relative log paths encode fragment and query delimiters" {
  assert_eq(log_base("."), "")
  assert_eq(log_base("../run #1?100%"), "../run%20%231%3F100%25/")
}

///|
test "budget hints keep cache states and failure causes separate" {
  let run = view_fixture(
    (
      #|{"source":"mixed","backend":"wasm-gc","started_ms":"0","toolchain":"moon","community_ms":11000,"cache_state":"warm",
      #| "packages":[{"synthetic":false,"name":"lib<a>","path":"src","outcome":"passed",
      #| "stages":[{"name":"build","status":"passed","command":[],"diagnosis":"","elapsed_ms":500},
      #| {"name":"test","status":"passed","command":[],"diagnosis":"","elapsed_ms":2000}]}]}
    ),
  )
  assert_eq(run.packages[0].elapsed(), Some(2500))
  let note = budget_note(run)
  assert_true(note.contains("lib&lt;a&gt; · 测试 2000 ms"))
  assert_eq(budget_note({ ..run, cache_state: Some("cold"), }), "")
  assert_eq(budget_note({ ..run, cache_state: Some("partial"), }), "")
  assert_eq(budget_note({ ..run, cache_state: None, }), "")
  assert_eq(summarize(run).counts["passed"], 1)
}

///|
test "summaries distinguish module failures from test counts and exclude fixtures" {
  let run = view_fixture(
    (
      #|{"source":"mixed","backend":"wasm-gc","started_ms":"0","toolchain":"moon","packages":[
      #|{"synthetic":false,"name":"a","path":"a","outcome":"execution_error","stages":[],"tests":{"total":3,"passed":2,"skipped":1,"failed":0}},
      #|{"synthetic":true,"name":"b","path":"b","outcome":"test_failure","stages":[],"tests":{"total":1,"passed":0,"skipped":0,"failed":1}}]}
    ),
  )
  let summary = summarize(run)
  assert_eq(summary.counts["failed"], 2)
  assert_true(summary.headline.contains("1 个真实模块评测失败"))
  assert_true(
    summary.headline.contains("3 条测试，2 通过、0 失败、1 跳过"),
  )
  let partial = summarize({
    ..run,
    packages: [{ ..run.packages[0], tests: None, }],
  })
  assert_true(partial.headline.contains("缺少测试计数"))
  assert_false(partial.headline.contains("0 条测试"))
}

///|
fn view_fixture(text : String) -> Run raise {
  @json.from_json(
    @json.parse(text).transform(
      Replacer((_, v) => if v is Null { None } else { Some(v) }),
    ),
  )
}

///|
test "report separates limits, unsupported backends and environment errors" {
  let run = view_fixture(
    (
      #|{"source":"community","backend":"wasm-gc","started_ms":"0","toolchain":"moon","packages":[
      #|{"name":"a","path":"a","outcome":"target_disk_limit","stages":[]},
      #|{"name":"b","path":"b","outcome":"timeout","stages":[]},
      #|{"name":"c","path":"c","outcome":"unsupported_backend","stages":[]},
      #|{"name":"d","path":"d","outcome":"environment_error","stages":[]},
      #|{"name":"e","path":"e","outcome":"test_failure","stages":[]}]}
    ),
  )
  let counts = summarize(run).counts
  assert_eq(counts["failed"], 1)
  assert_eq(counts["resources"], 2)
  let page = render(run, "")
  for key in ["failed", "resources", "unsupported_backend", "environment_error"] {
    assert_true(page.contains("data-status=\"" + key + "\""))
    assert_true(page.contains("<option value=\"" + key + "\""))
  }
}

///|
test "labels cover acquisition and execution outcomes" {
  assert_eq(label("test_failure"), "测试失败")
  for
    key in [
      "unsupported_backend", "environment_error", "resolution_error", "workspace_error",
    ] {
    assert_false(label(key) == "未判定")
  }
}

///|
test "public rows keep original totals, hide successful names and align anchors" {
  let run = view_fixture(
    (
      #|{"source":"community","toolchain":"tool","backend":"wasm-gc","started_ms":"0","packages":[
      #|{"name":"ok-hidden","path":"x","synthetic":false,"outcome":"passed","stages":[{"name":"build","elapsed_ms":5000,"command":[],"diagnosis":"","status":"passed"}]},
      #|{"name":"no","path":"x","outcome":"no_tests","stages":[]},
      #|{"name":"skip","path":"x","outcome":"skipped","stages":[]},
      #|{"name":"unexpected","path":"x","outcome":"passed","stages":[{"name":"build","command":[],"diagnosis":"","status":"failed"}]},
      #|{"name":"future","path":"x","outcome":"new","stages":[]}]}
    ),
  )
  let rows = run.packages.filter(issue)
  assert_eq(rows.length(), 2)
  let page = render({ ..run, packages: rows, }, "", full=summarize(run))
  assert_true(page.contains("评测目标<b>5</b>"))
  assert_false(page.contains("ok-hidden"))
  assert_true(page.contains("href=\"#target-1\""))
  assert_true(page.contains("id=\"target-1\""))
  let empty = { ..run, packages: [], }
  assert_true(
    render(empty, "", full=summarize(empty)).contains(
      "本次没有异常目标",
    ),
  )
}

///|
test "nested prebuild shares the parent log and does not add to elapsed time" {
  let run = view_fixture(
    (
      #|{"source":"community","backend":"wasm-gc","started_ms":"0","toolchain":"moon","packages":[{"name":"a","path":"a","outcome":"build_error","stages":[{"name":"build","status":"failed","command":[],"diagnosis":"missing","elapsed_ms":500,"steps":[{"name":"prebuild","status":"failed","diagnosis":"","command":[],"elapsed_ms":50,"reason":{"code":"missing_tool"}}]}]}]}
    ),
  )
  let p = run.packages[0]
  assert_eq(p.elapsed(), Some(500))
  assert_true(row(p, 0, run, "").contains("预构建 · 失败"))
  assert_true(failures(run, false).contains("编译 / 预构建"))
}

///|
test "group failures by cause across commands without changing outcomes" {
  let run = view_fixture(
    (
      #|{"source":"community","backend":"wasm-gc","started_ms":"0","toolchain":"moon","packages":[
      #|{"name":"a","path":"a","outcome":"build_error","stages":[{"name":"build","status":"failed","command":[],"diagnosis":"missing","reason":{"code":"missing_tool","subject":"<node>"}}]},
      #|{"name":"b","path":"b","outcome":"execution_error","stages":[{"name":"test","status":"failed","command":[],"diagnosis":"missing","reason":{"code":"missing_tool","subject":"awk"}}]}]}
    ),
  )
  let list = failures(run, false)
  assert_true(list.contains("缺少工具 <small>2</small>"))
  assert_true(list.contains("&lt;node&gt;"))
  assert_true(
    row(run.packages[0], 0, run, "").contains(
      "原因 · 缺少工具 · &lt;node&gt;",
    ),
  )
  assert_eq(summarize(run).counts["failed"], 2)
  let r : Redactor = { paths: [], }
  let p = run.packages[0]
  let stage = {
    ..p.stages[0],
    reason: Some({ code: "missing_input", subject: Some("/home/foreign/file"), }),
  }
  let clean = r.target({ ..p, stages: [stage], })
  assert_false(row(clean, 0, run, "").contains("/home/foreign"))
}

///|
test "only published details aggregate successful Moon tasks" {
  let action : @model.Action = {
    kind: BuildCore,
    raw_id: "a@Source@BuildCore:0",
    package_name: None,
    target: None,
    status: Passed,
    elapsed_ms: None,
    exit_code: None,
    diagnosis: None,
  }
  let tasks = [
    action,
    action,
    { ..action, status: Failed, raw_id: "broken", },
    { ..action, status: Unknown, raw_id: "pending", },
  ]
  let original = project("build", Failed, @model.empty_record(), None, tasks)
  assert_true(original.diagnosis.contains(action.raw_id))
  assert_true(original.passed_tasks is None)
  let site = project(
    "build",
    Failed,
    @model.empty_record(),
    None,
    tasks,
    published=true,
  )
  assert_eq(site.passed_tasks, Some(2))
  assert_false(site.diagnosis.contains(action.raw_id))
  assert_true(
    site.diagnosis.contains("broken") && site.diagnosis.contains("pending"),
  )
  assert_true(stage_details(site, "").contains("2 项任务通过"))
}

///|
test "compact successful steps never hide diagnostics or log links" {
  let step = project(
    "fetch",
    Passed,
    { ..@model.empty_record(), elapsed_ms: Some(7), },
    None,
    [],
  )
  assert_eq(step.compact_step(), Some("获取 · 通过 · 7 ms"))
  for
    full in [
      { ..step, log: Some("logs/fetch.log"), },
      { ..step, diagnosis: "warning", },
      { ..step, status: "failed", },
      { ..step, exit_code: Some(1), },
    ] {
    assert_true(full.compact_step() is None)
  }
  let parent = project("install", Passed, @model.empty_record(), None, [], steps=[
    step,
  ])
  assert_false(stage_details(parent, "").contains("compact passed"))
  assert_true(parent.detail().stringify().contains("获取 · 通过 · 7 ms"))
}

///|
test "published detail data cannot close its script or expose commands" {
  let message = "</script><img src=x onerror=alert(1)> & 中文"
  let stage = project(
    "test",
    Failed,
    {
      ..@model.empty_record(),
      command: ["private-command"],
      diagnosis: message,
      log: Some("logs/../outside"),
    },
    None,
    [],
  )
  let data = detail_payload([stage.detail()])
  assert_eq(data.split("</script>").count(), 2)
  assert_false(
    data.contains("<img") ||
    data.contains("private-command") ||
    data.contains("outside"),
  )
  let json = data
    .strip_prefix("<script type=\"application/json\">")
    .unwrap()
    .strip_suffix("</script>")
    .unwrap()
  assert_true(
    @json.parse(json.to_owned()) is [{ "text": String(text), .. }] &&
    text == message,
  )
}

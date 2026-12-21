///|
test "module specs accept exact versions and reject paths or version ranges" {
  assert_eq(module_spec("Milky2018/xml"), ("Milky2018/xml", None))
  assert_eq(
    module_spec("moonbit-community/mod@1.2.3-rc.1"),
    ("moonbit-community/mod", Some("1.2.3-rc.1")),
  )
  for
    s in [
      "", ".", "../x", "a/b/c", "a/b@*", "x/y@1", "x/y@v1.2.3", "x/y@1.2.3@2.0.0",
      "-x/y", "a/b@1.2.3;", "x/y@01.2.3", "a/b@1.2.3+dev..7", "x/y@1.2.3-01",
    ] {
    assert_true((Some(module_spec(s)) catch { _ => None }) is None)
  }
  for s in ["[]", "{}", "[true]", "[\"ok/pkg\",\"bad\"]"] {
    assert_true((Some(read_modules(s)) catch { _ => None }) is None)
  }
}

///|
test "root index can follow registry nodes and transitives must survive" {
  let text =
    #|{"status":"success","root":1,"modules":[
    #|{"name":"Milky2018/xml","version":"0.6.1","source":{"kind":"registry"}},
    #|{"name":"cake-eval/probe","source":{"kind":"local"}},
    #|{"name":"x/m","version":"0.3.0","source":{"kind":"registry"}},
    #|{"name":"y/n","version":"1.0.0","source":{"kind":"registry"}}]}
  assert_eq(graph_dependencies(text, community[1]), ["x/m@0.3.0", "y/n@1.0.0"])
  assert_true(
    (Some(graph_dependencies(text, community[0])) catch { _ => None }) is None,
  )
  assert_true(
    (Some(
      graph_dependencies(
        text.replace_all(old="registry", new="git"),
        community[1],
      ),
    ) catch {
      _ => None
    })
    is None,
  )
}

///|
test "package selection is scoped to the module and respects source directories" {
  let text =
    #|{"status":"success","root":[0,2],"nodes":[
    #|{"module":"Milky2018/xml","version":"0.6.1","rel":"","source":{"path":"/work/m0"}},
    #|{"module":"other/dep","version":"1.0.0","rel":"","source":{"path":"/work/m1"}},
    #|{"module":"Milky2018/xml","version":"0.6.1","rel":"sub","source":{"path":"/work/m0"}}]}
  assert_eq(root_packages(text, community[1], Some("src")), [
    "/work/m0/src/", "/work/m0/src/sub",
  ])
  assert_true(
    (Some(root_packages(text, community[1], Some("../outside"))) catch {
      _ => None
    })
    is None,
  )
}

///|
test "locked archives keep exact versions, digests and known generator pins" {
  let row = read_modules("[\"moonbitlang/lexer@0.4.5\"]")[0]
  let lock : ModuleLock = {
    format: 1,
    toolchain: "moon",
    modules: [{ ..row, selected: Some(community[2]), tools: bootstrap, }],
  }
  let text = @json.ToJson::to_json(lock).stringify()
  let decoded = read_modules(text)
  assert_true(
    decoded[0].selected == Some(community[2]) && decoded[0].tools == bootstrap,
  )
  for
    invalid in [
      text.replace_all(old="lexer@0.4.5", new="lexer@0.4.4"),
      text.replace_all(old=community[2].checksum, new="../invalid"),
      text.replace_all(old=bootstrap[0].version, new="1.2.3"),
    ] {
    assert_true((Some(read_modules(invalid)) catch { _ => None }) is None)
  }
}

///|
test "a matching digest does not substitute for verifying workspace names" {
  let text =
    #|{"status":"success","root":1,"modules":[
    #|{"name":"moonbitlang/lexer","version":"0.4.5","source":{"kind":"local","path":"/work/m1"}},
    #|{"name":"moonbitlang/moon_config","version":"0.4.6","source":{"kind":"local","path":"/work/m0"}}]}
  verify_workspace(text, [community[3], community[2]])
  assert_false(
    try {
      verify_workspace(text, [community[2], community[3]])
      true
    } catch {
      _ => false
    },
  )
}

///|
test "separate unsupported backends, infrastructure errors and compiler diagnostics" {
  let diagnostic = "Package 'x' does not support target backend 'wasm-gc'. Supported backends: [native, wasm]"
  let target = assess(
    "build",
    1,
    "",
    "Error: failed to run build\n" + diagnostic,
    false,
    15000,
  )
  assert_eq(target.outcome, "unsupported_backend")
  assert_eq(target.diagnosis, diagnostic)
  assert_eq(
    assess("build", 1, "", "bwrap: unavailable", false, 15000).outcome,
    "environment_error",
  )
  for
    key in [
      "unsupported_backend", "environment_error", "resolution_error", "workspace_error",
    ] {
    assert_eq(category(key), "failed")
  }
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
  let slow = evaluate(script, local_target(dir), dir, 0, budget_ms=300)
  assert_eq(slow.outcome, "timeout")
  assert_eq(slow.stages[0].status, "passed")
  assert_true(
    @fs.read_text(dir + "/logs/0-test.log").contains("starting tests"),
  )
  let next = evaluate("/bin/true", local_target(dir), dir, 1)
  assert_eq(next.outcome, "unknown")
}

///|
async test "an interruption after resolution preserves the replayable graph" {
  let dir = @fs.tmpdir(prefix="cake-eval-lock")
  defer @fs.remove(dir, recursive=true)
  @fs.mkdir(dir + "/logs")
  let work = @runner.temporary()
  defer work.close()
  let root = community[3]
  let row = read_modules("[\"" + root.spec() + "\"]")[0]
  let resolver : Resolution = {
    moon: "/unused",
    bin: dir,
    cache: dir,
    metadata: {},
    graphs: {},
  }
  resolver.metadata[root.spec()] = {
    archive: root,
    has_deps: true,
    source_dir: None,
  }
  resolver.graphs[root.spec()] = [community[2]]
  let mut partial = row
  let mut saved = row
  ignore(
    resolver.evaluate_entry(row, dir, 0, work, item => {
      if item.failure == Some("dependencies") {
        partial = item
      } else {
        saved = item
        fail("stop before fetch")
      }
    }),
  ) catch {
    _ => ()
  }
  let lock : ModuleLock = { format: 1, toolchain: "moon", modules: [partial], }
  let restored = read_modules(@json.ToJson::to_json(lock).stringify())[0]
  assert_true(restored.selected == Some(root))
  assert_eq(restored.failure, Some("dependencies"))
  assert_true(saved.selected == Some(root))
  assert_true(saved.dependencies == [community[2]])
  assert_true(saved.tools == bootstrap)
  assert_true(saved.failure is None)
  assert_false(@fs.exists(dir + "/logs/0-fetch.log"))
}

///|
test "selected packages can collectively reject wasm-gc" {
  let msg = "Selected package(s) do not support target backend 'wasm-gc': a/b ([js]), a/b/c ([native])"
  let result = assess(
    "build",
    1,
    "",
    "Error: failed to run build\n    " + msg,
    false,
    1000,
  )
  assert_eq(result.outcome, "unsupported_backend")
  assert_eq(result.diagnosis, msg)
}

///|
test "moon tree manifest failures identify the locked member and retain evidence" {
  let members = Array::make(12, community[0])
  members[11] = community[1]
  let raw =
    #|{"status":"failure","error":"failed to load `/work/m11/moon.mod`: `exclude` is no longer supported"}
  assert_eq(
    workspace_diagnosis(raw, members).0,
    "依赖 Milky2018/xml@0.6.1 · failed to load `/work/m11/moon.mod`: `exclude` is no longer supported",
  )
  assert_true(
    workspace_diagnosis(raw, members).1 ==
    Some(cause("unsupported_manifest", subject="Milky2018/xml@0.6.1")),
  )
  let old = "`moon.mod.json` at '/work/m0' is no longer supported."
  assert_eq(
    workspace_diagnosis(old, members).0,
    "目标 moonbit-community/prettyprinter@0.4.12 · " + old,
  )
  let unknown = "failed to load `/work/m12/moon.mod`"
  assert_eq(workspace_diagnosis(unknown, members).0, unknown)
  assert_eq(
    workspace_diagnosis("Timeout during workspace", members).0,
    "Timeout during workspace",
  )
}

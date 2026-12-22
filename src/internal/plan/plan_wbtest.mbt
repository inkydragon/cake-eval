///|
let other_archive : Archive = {
  name: "other/other",
  version: "1.0.0",
  checksum: "0".repeat(64),
}

///|
let xml_archive : Archive = {
  name: "Milky2018/xml",
  version: "0.6.1",
  checksum: "0".repeat(64),
}

///|
let lexer_archive : Archive = {
  name: "moonbitlang/lexer",
  version: "0.4.5",
  checksum: "0".repeat(64),
}

///|
let config_archive : Archive = {
  name: "moonbitlang/moon_config",
  version: "0.4.6",
  checksum: "0".repeat(64),
}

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
  assert_eq(graph_dependencies(text, xml_archive), ["x/m@0.3.0", "y/n@1.0.0"])
  assert_true(
    (Some(graph_dependencies(text, other_archive)) catch { _ => None }) is None,
  )
  assert_true(
    (Some(
      graph_dependencies(
        text.replace_all(old="registry", new="git"),
        xml_archive,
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
  assert_eq(root_packages(text, xml_archive, Some("src")), [
    "/work/m0/src/", "/work/m0/src/sub",
  ])
  assert_true(
    (Some(root_packages(text, xml_archive, Some("../outside"))) catch {
      _ => None
    })
    is None,
  )
}

///|
test "sandbox package paths always follow POSIX rules" {
  assert_eq(sandbox_package_path("", ""), "/work/m0/")
  assert_eq(sandbox_package_path("src", ".."), "/work/m0")
  assert_eq(sandbox_package_path("src//.", "a/../b/"), "/work/m0/src/b/")
  assert_eq(sandbox_package_path("src", "a\\b"), "/work/m0/src/a\\b")
  for rel in ["../../m1", "../../m0/sub"] {
    assert_true(
      (Some(sandbox_package_path("src", rel)) catch { _ => None }) is None,
    )
  }
}

///|
test "locked archives keep exact versions, digests and independent tool pins" {
  let row = read_modules("[\"moonbitlang/lexer@0.4.5\"]")[0]
  let tools : Array[Tool] = [
    { requested: "a/tool@1.2.0", version: "1.2.0", checksum: "0".repeat(64), },
  ]
  let lock : ModuleLock = {
    format: LOCK_FORMAT,
    toolchain: "moon",
    modules: [{ ..row, selected: Some(lexer_archive), tools: Some(tools), }],
  }
  let text = @json.ToJson::to_json(lock).stringify()
  let decoded = read_modules(text)
  assert_true(
    decoded[0].selected == Some(lexer_archive) &&
    decoded[0].tools == Some(tools),
  )
  for
    invalid in [
      text.replace_all(old="lexer@0.4.5", new="lexer@0.4.4"),
      text.replace_all(old=lexer_archive.checksum, new="../invalid"),
      text.replace_all(old="tool@1.2.0", new="tool@1.2.3"),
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
  verify_workspace(text, [config_archive, lexer_archive])
  assert_false(
    try {
      verify_workspace(text, [lexer_archive, config_archive])
      true
    } catch {
      _ => false
    },
  )
}

///|
test "duplicate selectors and appended fixtures have independent IDs" {
  let plan = schedule(["foo/bar", "foo/bar"], true, ["ok"])
  assert_eq(plan.targets.map(t => t.id), [0, 1, 2, 3, 4, 5])
  assert_eq(plan.targets[2].request, "fetch-error")
  assert_true(plan.targets[5].synthetic)
}

///|
test "tool locks keep independent versions and reject ambiguous requests" {
  let a : Tool = {
    requested: "a/generator",
    version: "1.2.3",
    checksum: "f".repeat(64),
  }
  let b : Tool = { ..a, requested: "a/generator@2.0.0", version: "2.0.0", }
  let row = read_modules("[\"moonbitlang/lexer\"]")[0]
  fn load(tools : Array[Tool]) -> Unit raise {
    let lock : ModuleLock = {
      format: LOCK_FORMAT,
      toolchain: "moon",
      modules: [{ ..row, selected: Some(lexer_archive), tools: Some(tools), }],
    }
    ignore(read_modules(@json.ToJson::to_json(lock).stringify()))
  }
  load([a, b])
  assert_true((Some(load([a, a])) catch { _ => None }) is None)
  assert_true(
    (Some(load([{ ..b, checksum: "bad", }])) catch { _ => None }) is None,
  )
}

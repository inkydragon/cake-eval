///|
test "escape spreadsheet formulas, commas, quotes and line breaks" {
  assert_eq(cell("a,\"b\"\nc"), "\"a,\"\"b\"\"\nc\"")
  assert_eq(cell("  =1+2"), "\"'  =1+2\"")
}

///|
test "keep ranking ties and exclude test or deprecated releases only from the run list" {
  let rows =
    #|[{"name":"b/x","version":"0.1.0","trends":5,"downloads":100,"keywords":[],"yanked":false,"license":"","description":"","repository":"","created_at":""},
    #|{"name":"a/y","version":"1.0.0","trends":5,"downloads":8,"keywords":["mooncakes-test"],"yanked":false,"license":"","description":"","repository":"","created_at":""},
    #|{"name":"a/z","version":"2.0.0","trends":0,"downloads":3,"keywords":[],"yanked":true,"license":"","description":"","repository":"","created_at":""}]
  let (csv, selected, stats) = ranking({ "popular": @json.parse(rows) }, Weekly)
  assert_eq(stats.rows, 3)
  assert_eq(stats.yanked, 1)
  assert_eq(stats.test_modules, 1)
  assert_eq(selected, ["b/x@0.1.0"])
  assert_true(csv.contains("2,\"a/y\",\"1.0.0\",5,false,true"))
  let (total, _, _) = ranking(@json.parse(rows), Total)
  assert_true(
    total.contains("downloads_total") &&
    total.contains("1,\"b/x\",\"0.1.0\",100,"),
  )
  for
    invalid in [
      rows.replace_all(old="a/y", new="b/x"),
      rows.replace_all(old=":8,", new=":101,"),
      rows.replace_all(old=":8,", new=":-1,"),
    ] {
    assert_true(
      (Some(ranking(@json.parse(invalid), Total)) catch { _ => None }) is None,
    )
  }
}

///|
test "the evaluation parser accepts the pinned list without losing CSV rows" {
  let rows = []
  for
    (name, version) in [
      ("owner/first", "1.2.3"),
      ("owner/nested/module", "1.0.0"),
      ("owner/模块", "1.0.0"),
      ("owner/bad", "latest"),
      ("owner/last", "2.0.0-rc.1+build"),
    ] {
    let entry : Json = {
      "name": name,
      "version": version,
      "trends": 7,
      "keywords": [],
      "yanked": false,
      "license": "",
      "description": "",
      "repository": "",
      "created_at": "",
    }
    rows.push(entry)
  }
  let (csv, selected, stats) = ranking(
    { "popular": rows },
    Weekly,
    registry_total=6,
  )
  assert_eq(stats.registry_total, Some(6))
  assert_eq(stats.invalid, 3)
  assert_eq(stats.rows, 5)
  assert_true(csv.contains("2,\"owner/nested/module\""))
  assert_true(csv.contains("5,\"owner/last\""))
  let parsed = @plan.read_modules(@json.ToJson::to_json(selected).stringify())
  assert_eq(parsed.map(m => m.requested), [
    "owner/first@1.2.3", "owner/last@2.0.0-rc.1+build",
  ])
}

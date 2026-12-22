///|
#derive(@json.FromJson)
priv struct Entry {
  name : String
  version : String
  trends : Double?
  downloads : Double?
  yanked : Bool
  keywords : Array[String]
  license : String
  repository : String
  description : String
  created_at : String
}

///|
/// Quote multiline fields and prevent registry text from becoming a formula
/// when the CSV is opened in a spreadsheet.
fn cell(text : String) -> String {
  let trimmed = text.trim_start()
  let prefix = if ["=", "+", "-", "@"].any(c => trimmed.has_prefix(c)) {
    "'"
  } else {
    ""
  }
  "\"" + prefix + text.replace_all(old="\"", new="\"\"") + "\""
}

///|
/// Exclusions are disjoint and counted in filter order.
pub struct Summary {
  rows : Int32
  registry_total : Int32?
  yanked : Int32
  test_modules : Int32
  invalid : Int32
}

///|
fn ranking(
  data : Json,
  metric : Metric,
  registry_total? : Int32,
) -> (String, Array[String], Summary) raise {
  let entries : Array[Entry] = if metric == Weekly {
    guard data is { "popular": items, .. } else {
      fail("Missing popular chart")
    }
    @json.from_json(items)
  } else {
    @json.from_json(data)
  }
  guard !entries.is_empty() else { fail("Empty download ranking") }
  let field = if metric == Weekly { "downloads_7d" } else { "downloads_total" }
  let csv = StringBuilder()
  csv.write_string(
    "rank,module,version,\{field},yanked,mooncakes_test,license,repository,description,created_at\r\n",
  )
  let selected : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let mut previous : Double? = None
  let mut yanked = 0
  let mut test_modules = 0
  let mut invalid = 0
  for i, e in entries {
    let count = if metric == Weekly { e.trends } else { e.downloads }
    guard count is Some(value) &&
      value >= 0.0 &&
      value <= 9007199254740991.0 &&
      value.to_int64().to_double() == value else {
      fail("Missing or invalid \{field} for " + e.name)
    }
    guard !seen.contains(e.name) else { fail("Duplicate module: " + e.name) }
    seen[e.name] = true
    if previous is Some(last) && last < value {
      fail("Unexpected ranking order for " + e.name)
    }
    previous = count
    let is_test = e.keywords.contains("mooncakes-test")
    csv.write_string(
      [
        (i + 1).to_string(),
        cell(e.name),
        cell(e.version),
        value.to_int64().to_string(),
        e.yanked.to_string(),
        is_test.to_string(),
        cell(e.license),
        cell(e.repository),
        cell(e.description),
        cell(e.created_at),
      ].join(",") +
      "\r\n",
    )
    if e.yanked {
      yanked += 1
    } else if is_test {
      test_modules += 1
    } else {
      let spec = e.name + "@" + e.version
      if (Some(@plan.module_spec(spec)) catch { _ => None }) is Some(_) {
        selected.push(spec)
      } else {
        invalid += 1
      }
    }
  }
  (
    csv.to_string(),
    selected,
    { rows: entries.length(), registry_total, yanked, test_modules, invalid, },
  )
}

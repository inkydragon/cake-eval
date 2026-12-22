///|
/// The search endpoint caps cumulative rankings at 100 modules.
pub const TOTAL_LIMIT = 100

///|
#derive(Eq)
pub(all) enum Metric {
  Weekly
  Total
}

///|
/// Bound each chart request independently of evaluation budgets.
const REQUEST_SECONDS = 60

///|
const REQUEST_RETRIES = 2

///|
const MAX_RESPONSE_BYTES = 33554432

///|
async fn get(path : String) -> Json {
  // Use a seekable response file so curl can discard partial retries.
  let tmp = @fs.tmpdir(prefix="cake-eval-ranking")
  defer @fs.remove(tmp, recursive=true)
  let file = tmp + "/response"
  let result = @process.run(
    "/usr/bin/curl",
    [
      "-qfsS",
      "--compressed",
      "--output",
      file,
      "--max-time",
      REQUEST_SECONDS.to_string(),
      "--retry",
      REQUEST_RETRIES.to_string(),
      "--max-filesize",
      MAX_RESPONSE_BYTES.to_string(),
      "https://mooncakes.io/api/v0/" + path,
    ],
    stdout=Collect,
    stderr=Collect,
  )
  guard result.exit_code == 0 else { fail(result.stderr_text()) }
  @json.parse(@fs.read_text(file))
}

///|
/// A missing top requests the complete weekly chart.
pub async fn export_ranking(
  metric : Metric,
  top~ : Int32?,
  out~ : String,
  modules~ : String?,
) -> Summary {
  guard out.has_suffix(".csv") else { fail("--out requires a .csv path") }
  if modules is Some(file) && !file.has_suffix(".json") {
    fail("--modules requires a .json path")
  }
  let n = match top {
    Some(n) => n
    None => {
      guard metric == Weekly else {
        fail("Full export is only available for --metric 7d")
      }
      guard get("modules/statistics") is { "total_modules": count, .. } else {
        fail("Missing module count")
      }
      @json.from_json(count)
    }
  }
  guard n > 0 else { fail("--top must be positive") }
  guard metric != Total || n <= TOTAL_LIMIT else {
    fail(
      "Mooncakes search allows at most \{TOTAL_LIMIT} results. Use --metric 7d for larger lists.",
    )
  }
  let data = match metric {
    Weekly => get("modules?popular=\{n}")
    Total => get("search?kw=%2F&limit=\{n}")
  }
  // Registry statistics and the weekly chart can differ even when fetched together.
  let (csv, selected, stats) = ranking(
    data,
    metric,
    registry_total?=if top is None { Some(n) } else { None },
  )
  guard stats.rows <= n else { fail("More entries than requested") }
  write(out, csv)
  // An empty list would be refused by run --modules.
  if modules is Some(file) && !selected.is_empty() {
    write(file, @json.ToJson::to_json(selected).stringify(indent=2) + "\n")
  }
  stats
}

///|
async fn write(path : String, content : String) -> Unit {
  @fs.mkdir(
    @path.Path(path).dirname().to_string(),
    recursive=true,
    allow_existing=true,
  )
  @fs.write_text(path, content)
}

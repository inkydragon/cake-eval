///|
/// Kept in sync with the module manifest by a test, even for standalone binaries.
pub const VERSION = "0.4.0-rc.2"

///|
#derive(@json.FromJson, @json.ToJson, Eq)
priv struct Limits {
  timeout_ms : Int32
  disk_bytes : Double
}

///|
#derive(@json.FromJson, @json.ToJson)
priv struct LogStats {
  mode : String
  stages : Array[String]?
  excluded_reasons : Array[String]?
  max_mib : Int32
  files : Int32
  bytes : Double
  omitted : Int32
}

///|
#derive(@json.FromJson, @json.ToJson)
priv struct Metadata {
  format : Int32
  detail_chunks : Int32
  context : String
  headline : String
  termination : String?
  preparation_ms : Int32?
  archive_ms : Int32?
  unpack_ms : Int32?
  bootstrap_ms : Int32?
  community_ms : Int32?
  id : String
  name : String
  started_ms : String
  elapsed_ms : Int32?
  cake_eval_version : String?
  generator_version : String
  toolchain : String
  backend : String
  source : String
  complete : Bool
  limits : Limits?
  total : Int32
  real : Int32
  real_passed : Int32
  synthetic : Int32
  issues : Int32
  counts : Map[String, Int32]
  logs : LogStats
}

///|
fn report_id(name : String, stamp : String) -> String raise {
  guard name.length() > 0 &&
    name.length() <= 80 &&
    name
    .iter()
    .all(c => {
      (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_'
    }) else {
    fail("Expected a report name using letters, digits, - or _")
  }
  let date = utc(stamp)
  guard date != "—" && stamp.iter().all(c => c is ('0'..<='9')) else {
    fail("Invalid start time")
  }
  let ms = (@string.parse_uint64(stamp) % 1000UL).to_int()
  let suffix = if ms < 100 { "0" + pad(ms) } else { ms.to_string() }
  date
  .replace_all(old="  ", new="T")
  .replace_all(old=":", new="")
  .replace_all(old=" UTC", new="") +
  suffix +
  "Z-" +
  name
}

///|
fn metadata(
  run : Run,
  name : String,
  overview : Overview,
  logs : LogStats,
  chunks~ : Int32 = 0,
) -> Metadata raise {
  let first = run.packages.get(0).bind(p => p.limits)
  let limits = if run.packages.all(p => p.limits == first) {
    first
  } else {
    None
  }
  {
    format: SITE_FORMAT,
    detail_chunks: chunks,
    context: overview.context,
    headline: overview.headline,
    termination: run.termination,
    preparation_ms: run.preparation_ms,
    archive_ms: run.archive_ms,
    unpack_ms: run.unpack_ms,
    bootstrap_ms: run.bootstrap_ms,
    community_ms: run.community_ms,
    id: report_id(name, run.started_ms),
    name,
    started_ms: run.started_ms,
    elapsed_ms: run.elapsed_ms,
    cake_eval_version: run.cake_eval_version,
    generator_version: VERSION,
    toolchain: run.toolchain,
    backend: run.backend,
    source: run.source,
    complete: run.termination is None,
    limits,
    total: overview.total,
    real: overview.real,
    real_passed: overview.real_passed,
    synthetic: overview.synthetic,
    issues: run.packages.filter(issue).length(),
    counts: overview.counts,
    logs,
  }
}

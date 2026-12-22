///|
/// UTF-8 payload budget including brackets and commas. A single record is
/// indivisible, even if it exceeds this target.
const DETAIL_BYTES = 131072

///|
const SITE_FORMAT = 3

///|
fn chunk_name(i : Int32) -> String {
  (if i < 100 { "0" } else { "" }) + pad(i) + ".json"
}

///|
priv struct Publication {
  chunks : Array[String]
  targets : String
}

///|
fn publication(
  run : Run,
  limit~ : Int32 = DETAIL_BYTES,
  common_limits~ : Limits? = None,
) -> Publication {
  let targets = []
  let chunks = []
  let mut records = []
  let mut size = 2
  for id, p in run.packages {
    let entry = p.detail_record(id).stringify()
    let bytes = @utf8.encode(entry).length()
    if !records.is_empty() && size + 1 + bytes > limit {
      chunks.push("[" + records.join(",") + "]")
      records = []
      size = 2
    }
    let target = p.target(run.source, id, chunks.length())
    // Per-target limits override the shared metadata default.
    targets.push(
      if target.limits == common_limits {
        { ..target, limits: None, }
      } else {
        target
      },
    )
    if !records.is_empty() {
      size += 1
    }
    size += bytes
    records.push(entry)
  }
  if !records.is_empty() {
    chunks.push("[" + records.join(",") + "]")
  }
  let data : Json = { "format": SITE_FORMAT, "targets": targets }
  { chunks, targets: data.stringify(), }
}

///|
async fn Publication::write(
  self : Publication,
  dest : String,
  redact : Redactor,
) -> Unit {
  if redact.rejects(self.targets) ||
    self.chunks.any(chunk => redact.rejects(chunk)) {
    fail("Publication contains local paths or sensitive data")
  }
  @fs.mkdir(dest + "/details")
  for i, chunk in self.chunks {
    @fs.write_text(dest + "/details/" + chunk_name(i), chunk)
  }
  @fs.write_text(dest + "/targets.json", self.targets)
}

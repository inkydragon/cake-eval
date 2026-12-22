///|
priv struct Export {
  root : String
  dest : String
  redact : Redactor
  mode : String
  stages : Array[String]
  excluded_reasons : Array[String]
  limit : Int64
  mut files : Int32
  mut bytes : Int64
  mut omitted : Int32
}

///|
fn Export::omit(self : Export, s : Stage, why : String) -> Stage {
  self.omitted += 1
  let sep = if s.diagnosis.is_empty() { "" } else { "\n" }
  { ..s, diagnosis: s.diagnosis + sep + "日志：" + why, }
}

///|
/// Never use the input filename as an output name. Each exported stage
/// gets a new, local, regular file after both byte checks have passed.
async fn Export::stage(
  self : Export,
  raw : Stage,
  clean : Stage,
  i : Int32,
  j : String,
  parent : String,
) -> Stage {
  if raw.steps is Some(items) && clean.steps is Some(children) {
    for k, item in items {
      children[k] = self.stage(
        item,
        children[k],
        i,
        j + "-" + k.to_string(),
        parent,
      )
    }
  }
  guard raw.log is Some(path) else {
    if raw.status == "failed" &&
      raw.steps.unwrap_or([]).is_empty() &&
      j.contains("-") == false {
      return self.omit(clean, "未生成")
    }
    return clean
  }
  if self.mode == "none" ||
    !self.stages.contains(parent) ||
    (
      self.mode == "failed" &&
      (raw.status != "failed" || raw.excluded(self.excluded_reasons))
    ) {
    if raw.status == "passed" {
      self.omitted += 1
      return clean
    }
    return self.omit(clean, "按发布策略省略")
  }
  guard safe_log(path) else { fail("Unsafe log path") }
  let src = self.root + "/" + path
  if !@fs.exists(src) {
    return self.omit(clean, "文件缺失")
  }
  guard @fs.kind(src, follow_symlink=false) == Regular else {
    fail("Not a regular log file")
  }
  if @fs.file_size(src) >= self.limit {
    return self.omit(clean, "超出大小限制")
  }
  let data = @fs.read_binary(src)
  if data.length().to_int64() >= self.limit {
    return self.omit(clean, "超出大小限制")
  }
  guard self.redact.log(data) is Some(text) else {
    return self.omit(clean, "未通过脱敏检查")
  }
  let bytes = @utf8.encode(text)
  if bytes.length().to_int64() >= self.limit {
    return self.omit(clean, "超出大小限制")
  }
  let rel = "logs/\{i}-\{j}.log"
  @fs.write_binary(self.dest + "/" + rel, bytes)
  self.files += 1
  self.bytes += bytes.length().to_int64()
  { ..clean, log: Some(rel), }
}

///|
async fn export_into(
  input : String,
  dest : String,
  run : Run,
  name : String,
  mode : String,
  max_mib : Int32,
  stages : Array[String],
  include_incompatible : Bool,
) -> Unit {
  guard ["none", "failed", "all"].contains(mode) else {
    fail("--logs expects none, failed or all")
  }
  guard max_mib > 0 else { fail("--max-log-mib must be positive") }
  if @fs.exists(input + "/logs") &&
    @fs.kind(input + "/logs", follow_symlink=false) != Directory {
    fail("Invalid logs directory")
  }
  let policy : Export = {
    root: input,
    dest,
    redact: redactor(input),
    mode,
    stages,
    excluded_reasons: excluded_log_reasons(mode, include_incompatible),
    limit: max_mib.to_int64() * 1048576L,
    files: 0,
    bytes: 0L,
    omitted: 0,
  }
  @fs.mkdir(dest + "/logs")
  let summary = summarize(run)
  let visible = policy.redact.header(run)
  for i, p in run.packages {
    if !issue(p) {
      continue
    }
    let target = policy.redact.target(p)
    for j, s in p.stages {
      target.stages[j] = policy.stage(
        s,
        target.stages[j],
        i,
        j.to_string(),
        s.name,
      )
    }
    visible.packages.push(target)
  }
  let stats : LogStats = {
    mode,
    max_mib,
    stages: Some(stages),
    excluded_reasons: Some(policy.excluded_reasons),
    files: policy.files,
    bytes: policy.bytes.to_double(),
    omitted: policy.omitted,
  }
  let meta = metadata(
    { ..visible, packages: run.packages, },
    name,
    summary,
    stats,
  )
  let data_files = publication(visible, common_limits=meta.limits)
  data_files.write(dest, policy.redact)
  let meta = { ..meta, detail_chunks: data_files.chunks.length(), }
  let data = @json.ToJson::to_json(meta).stringify(indent=2) + "\n"
  let page = report_template
  if policy.redact.rejects(page) || policy.redact.rejects(data) {
    fail("Publication contains local paths or sensitive data")
  }
  @fs.write_text(dest + "/metadata.json", data)
  @fs.write_text(dest + "/index.html", page)
}

///|
async fn site_root(out : String, input? : String) -> String {
  guard !out.trim().is_empty() else { fail("Missing site root") }
  guard !((out + "/").contains("/../") || ("/" + out + "/").contains("/.git/")) else {
    fail("Unsafe site path")
  }
  let mut parent = out
  while !@fs.exists(parent) {
    let next = @path.Path(parent).dirname().to_string()
    guard next != parent else { fail("Invalid site path") }
    parent = next
  }
  let ancestor = @fs.realpath(parent)
  if (ancestor + "/").contains("/.git/") ||
    (input is Some(src) && (ancestor + "/").has_prefix(src + "/")) {
    fail("Unsafe site path")
  }
  @fs.mkdir(out, recursive=true, allow_existing=true)
  // Only the site root may be an intentional symlink to another checkout.
  let root = @fs.realpath(out)
  guard root != "/" && !(root + "/").contains("/.git/") else {
    fail("Unsafe site root")
  }
  if input is Some(src) {
    guard !(root + "/").has_prefix(src + "/") &&
      !(src + "/").has_prefix(root + "/") else {
      fail("Site and input must be separate directories")
    }
  }
  // Fail before staging a report in a website with a different wire format.
  let index = root + "/reports.json"
  if @fs.exists(index) {
    guard @fs.kind(index, follow_symlink=false) == Regular &&
      @json.parse(@fs.read_text(index))
      is { "generator": "CakeEval", "format": 3, "reports": Array(_), .. } else {
      fail("Unsupported site index. Use a new site directory for format 3.")
    }
  }
  let reports = root + "/reports"
  if !@fs.exists(reports) {
    @fs.mkdir(reports)
  }
  guard @fs.kind(reports, follow_symlink=false) == Directory else {
    fail("Invalid reports directory")
  }
  root
}

///|
async fn read_metadata(dir : String, id : String) -> Metadata {
  guard @fs.kind(dir, follow_symlink=false) == Directory &&
    @fs.kind(dir + "/metadata.json", follow_symlink=false) == Regular &&
    @fs.kind(dir + "/index.html", follow_symlink=false) == Regular else {
    fail("Invalid report: " + id)
  }
  let data = @json.parse(@fs.read_text(dir + "/metadata.json"))
  guard data is { "format": 3, .. } else {
    fail("Unsupported report format. Use a new site directory.")
  }
  let m : Metadata = @json.from_json(data)
  guard m.format == SITE_FORMAT &&
    m.id == id &&
    report_id(m.name, m.started_ms) == id else {
    fail("Invalid metadata: " + id)
  }
  m
}

///|
async fn check_replace(dir : String, id : String) -> Unit {
  let meta = read_metadata(dir, id)
  validate(meta)
  guard @fs.read_text(dir + "/index.html") == report_template else {
    fail("Refusing to replace a modified report page")
  }
  guard @fs.kind(dir + "/targets.json", follow_symlink=false) == Regular &&
    @fs.kind(dir + "/details", follow_symlink=false) == Directory else {
    fail("Invalid report data")
  }
  guard @json.parse(@fs.read_text(dir + "/targets.json"))
    is { "format": 3, "targets": Array(rows), .. } &&
    rows.length() == meta.issues else {
    fail("Invalid target list")
  }
  let files = @fs.readdir(dir + "/details", include_hidden=true)
  guard files.length() == meta.detail_chunks else {
    fail("Unmanaged detail files")
  }
  for i in 0..<meta.detail_chunks {
    guard @fs.kind(dir + "/details/" + chunk_name(i), follow_symlink=false) ==
      Regular else {
      fail("Invalid detail file")
    }
  }
  for f in @fs.readdir(dir, include_hidden=true) {
    guard ["metadata.json", "index.html", "logs", "targets.json", "details"].contains(
      f,
    ) else {
      fail("Unmanaged file in report")
    }
  }
  let logs = dir + "/logs"
  guard @fs.kind(logs, follow_symlink=false) == Directory else {
    fail("Invalid log directory")
  }
  for f in @fs.readdir(logs, include_hidden=true) {
    guard safe_log("logs/" + f) &&
      @fs.kind(logs + "/" + f, follow_symlink=false) == Regular else {
      fail("Unmanaged file in logs")
    }
  }
}

///|
/// Export an existing evaluation, never running the evaluator or modifying its inputs.
pub async fn export_report(
  input : String,
  out~ : String,
  name~ : String,
  logs~ : String = DEFAULT_LOG_MODE,
  max_log_mib~ : Int32 = DEFAULT_LOG_MIB,
  log_stages? : String,
  include_incompatible~ : Bool = false,
  overwrite~ : Bool = false,
) -> String {
  let stages = log_stage_keys(log_stages)
  let src = @fs.realpath(input)
  guard @fs.kind(src + "/results.json", follow_symlink=false) == Regular else {
    fail("Invalid results.json")
  }
  let run = decode(@fs.read_text(src + "/results.json"), published=true)
  let id = report_id(name, run.started_ms)
  let root = site_root(out, input=src)
  let dest = root + "/reports/" + id
  let replace = @fs.exists(dest)
  if replace {
    guard overwrite else { fail("Report already exists: " + id) }
    check_replace(dest, id)
  }
  let stage = root + "/.export-\{@env.now()}"
  @fs.mkdir(stage)
  defer @fs.remove(stage, recursive=true, allow_missing=true)
  export_into(
    src, stage, run, name, logs, max_log_mib, stages, include_incompatible,
  )
  let backup = stage + "-old"
  if replace {
    @fs.rename(dest, backup, replace=false)
  }
  @fs.rename(stage, dest, replace=false) catch {
    e => {
      if replace {
        @fs.rename(backup, dest, replace=false)
      }
      fail(e.to_string())
    }
  }
  rebuild(root) catch {
    e => {
      @fs.rename(dest, stage, replace=false)
      if replace {
        @fs.rename(backup, dest, replace=false)
      }
      fail(e.to_string())
    }
  }
  if replace {
    @fs.remove(backup, recursive=true)
  }
  id
}

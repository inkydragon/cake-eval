///|
/// Presentation data shared by the static local view and the offline site.
/// Only export the fields shown in a detail row, never raw commands or records.
fn Stage::caption(self : Stage) -> String {
  label(self.name) + " · " + label(self.status)
}

///|
fn Stage::metrics(self : Stage) -> String {
  let parts = []
  if self.exit_code is Some(code) {
    parts.push("exit \{code}")
  }
  if self.elapsed_ms is Some(ms) {
    parts.push("\{ms} ms")
  }
  if self.passed_tasks is Some(n) {
    parts.push("\{n} 项任务通过")
  }
  parts.join(" · ")
}

///|
fn Stage::cause(self : Stage) -> String? {
  self.reason.map(r => {
    "原因 · " + label(r.code) + r.subject.map(v => " · " + v).unwrap_or("")
  })
}

///|
fn Stage::compact_step(self : Stage) -> String? {
  guard self.status == "passed" &&
    self.diagnosis.is_empty() &&
    self.reason is None &&
    self.log is None &&
    self.steps.unwrap_or([]).is_empty() &&
    self.exit_code.unwrap_or(0) == 0 else {
    return None
  }
  let parts = [label(self.name) + " · 通过"]
  if self.elapsed_ms is Some(ms) {
    parts.push("\{ms} ms")
  }
  if self.passed_tasks is Some(n) {
    parts.push("\{n} 项任务通过")
  }
  Some(parts.join(" · "))
}

///|
/// A string represents a compact success. Other entries carry named fields
/// for the detail renderer. The class and relative log path are allowlisted.
fn Stage::detail(self : Stage) -> Json {
  let fields : Map[String, Json] = {
    "title": Json::string(self.caption()),
    "color": Json::string(stage_color(self.status)),
  }
  let metrics = self.metrics()
  if !metrics.is_empty() {
    fields["metrics"] = Json::string(metrics)
  }
  if self.cause() is Some(cause) {
    fields["reason"] = Json::string(cause)
  }
  if !self.diagnosis.is_empty() {
    fields["text"] = Json::string(self.diagnosis)
  }
  if self.log is Some(path) && safe_log(path) {
    fields["log"] = Json::string("./" + path)
  }
  if self.steps is Some(steps) && !steps.is_empty() {
    fields["steps"] = Json::array(
      steps.map(s => {
        match s.compact_step() {
          Some(text) => Json::string(text)
          None => s.detail()
        }
      }),
    )
  }
  Json::object(fields)
}

///|
/// Escape '<' in the JSON itself so even a literal closing script tag is data.
fn detail_payload(stages : Array[Json]) -> String {
  let data = Json::array(stages).stringify().replace_all(old="<", new="\\u003c")
  "<script type=\"application/json\">" + data + "</script>"
}

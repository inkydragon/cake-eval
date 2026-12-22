///|
/// Rebuild `out/index.html` from a saved `results.json` without running MoonBit.
/// Links are relative to the original logs. Moving just the HTML breaks them.
pub async fn report(input : String, out~ : String) -> Unit {
  guard !out.trim().is_empty() else { fail("Empty output path") }
  let text = @fs.read_text(input)
  @fs.mkdir(out, recursive=true, allow_existing=true)
  let base = @path.Path(@fs.realpath(input))
    .dirname()
    .relative(base=@path.Path(@fs.realpath(out)))
    .to_string()
  @fs.write_text(out + "/index.html", render_json(text, base=log_base(base)))
}

///|
/// Keep relative separators while protecting URL delimiters in folder names.
fn log_base(path : String) -> String {
  if path == "" || path == "." {
    return ""
  }
  path
  .replace_all(old="%", new="%25")
  .replace_all(old="?", new="%3F")
  .replace_all(old="#", new="%23")
  .replace_all(old="\\", new="%5C")
  .replace_all(old=" ", new="%20") +
  "/"
}

///|
fn html(s : String) -> String {
  s
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&#39;")
}

///|
fn label(key : String) -> String {
  match key {
    "passed" => "通过"
    "failed" => "失败"
    "fetch" => "获取"
    "resolve" => "解析"
    "workspace" => "工作区"
    "workspace_error" => "工作区准备失败"
    "dependencies" => "依赖"
    "resolution_error" => "版本解析失败"
    "install" => "安装"
    "acquire" => "获取或安装"
    "fetch_error" => "获取失败"
    "dependency_error" => "依赖解析失败"
    "install_error" => "安装失败"
    "acquire_error" => "获取或安装失败"
    "compile_error" => "编译失败"
    "test_failure" => "测试失败"
    "test_compile_error" => "测试编译失败"
    "execution_error" => "执行异常"
    "target_timeout" => "单包超时"
    "target_disk_limit" => "单包空间超限"
    "run_timeout" => "整批超时"
    "run_disk_limit" => "整批空间超限"
    "resources" => "资源限制"
    "timeout" => "超时"
    "unsupported_backend" => "后端不支持"
    "environment_error" => "环境异常"
    "build_error" => "构建异常"
    "no_tests" => "无测试"
    "skipped" => "全部跳过"
    "not_run" => "未运行"
    "compiler_diagnostic" => "编译器报错"
    "command_failed" => "命令执行失败"
    "unsupported_manifest" => "模块清单不兼容"
    "manifest_error" => "模块清单加载失败"
    "missing_tool" => "缺少工具"
    "unsupported_tool" => "工具或版本不受支持"
    "missing_input" => "缺少输入文件"
    "prebuild_error" => "预构建失败"
    "plan" => "构建规划"
    "tools" => "工具准备"
    "extract" => "解压安装"
    "compile" => "源码编译"
    "link" => "链接"
    "execute" => "测试执行"
    "collect" => "结果收集"
    "invalid_summary" => "无有效测试摘要"
    "test_prebuild" => "测试预构建"
    "test_compile" => "测试编译"
    "prebuild" => "预构建"
    "build" => "编译"
    "test" => "测试"
    _ => "未判定"
  }
}

///|
// Keep stage execution status independent of report-level groupings.
fn report_category(key : String) -> String {
  match key {
    "target_timeout"
    | "target_disk_limit"
    | "run_timeout"
    | "run_disk_limit"
    | "timeout" => "resources"
    "unsupported_backend" | "environment_error" => key
    _ => category(key)
  }
}

///|
fn badge(key : String) -> String {
  "<span class=\"tag \{report_category(key)}\">\{label(key)}</span>"
}

///|
fn pad(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    n.to_string()
  }
}

// Unix milliseconds, UTC. Keep the display independent of the browser.

///|
fn utc(stamp : String) -> String {
  let seconds = try @string.parse_uint64(stamp) / 1000UL catch {
    _ => return "—"
  }
  if seconds > 253402300799UL {
    return "—"
  }
  let mut days = (seconds / 86400UL).to_int()
  let mut year = 1970
  fn leap(y : Int32) {
    y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)
  }
  while true {
    let n = if leap(year) { 366 } else { 365 }
    if days < n {
      break
    }
    days -= n
    year += 1
  }
  let mut month = 1
  for
    n in [
      31,
      if leap(year) {
        29
      } else {
        28
      },
      31,
      30,
      31,
      30,
      31,
      31,
      30,
      31,
      30,
      31,
    ] {
    if days < n {
      break
    }
    days -= n
    month += 1
  }
  let t = (seconds % 86400UL).to_int()
  "\{year}-\{pad(month)}-\{pad(days+1)}  \{pad(t/3600)}:\{pad(t/60%60)}:\{pad(t%60)} UTC"
}

///|
fn origin(p : Package, source : String) -> String {
  match p.synthetic {
    Some(true) => "synthetic"
    Some(false) => "community"
    None if source == "controlled" => "synthetic"
    _ => "unverified"
  }
}

///|
fn display_name(p : Package, source : String) -> String {
  let tag = match origin(p, source) {
    "synthetic" => "<span class=\"chip\">合成</span>"
    "community" => ""
    _ => "<span class=\"chip\">未验证</span>"
  }
  tag + html(p.name)
}

///|
fn safe_log(path : String) -> Bool {
  guard path.strip_prefix("logs/") is Some(file) else { return false }
  file.has_suffix(".log") &&
  !file.contains("..") &&
  file
  .iter()
  .all(c => {
    (c >= '0' && c <= '9') ||
    (c >= 'a' && c <= 'z') ||
    (c >= 'A' && c <= 'Z') ||
    c == '.' ||
    c == '-' ||
    c == '_'
  })
}

///|
fn stage_color(status : String) -> String {
  if status == "not_run" {
    "not_run"
  } else {
    category(status)
  }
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
fn stage_details(
  stage : Stage,
  base : String,
  published~ : Bool = false,
) -> String {
  let exit = match stage.exit_code {
    Some(code) => "exit \{code}"
    None => ""
  }
  let ms = match stage.elapsed_ms {
    Some(n) => "\{n} ms"
    None => ""
  }
  let tasks = stage.passed_tasks
    .map(n => " · \{n} 项任务通过")
    .unwrap_or("")
  let reason = match stage.reason {
    Some(r) => {
      let subject = r.subject.map(v => " · " + html(v)).unwrap_or("")
      "<div class=\"reason\">原因 · \{label(r.code)}\{subject}</div>"
    }
    None => ""
  }
  let child = stage.steps
    .unwrap_or([])
    .map(item => {
      if published && item.compact_step() is Some(text) {
        "<span class=\"compact passed\">" + html(text) + "</span>"
      } else {
        "<div class=\"substage\">" +
        stage_details(item, base, published~) +
        "</div>"
      }
    })
    .join("")
  let log = if stage.log is Some(path) && safe_log(path) {
    "<a href=\"./\{html(base)}\{html(path)}\">查看日志 ↗</a>"
  } else {
    ""
  }
  let evidence = if stage.command.is_empty() && stage.diagnosis == "" {
    ""
  } else {
    "<pre>\{html(stage.command.join(" "))}\n\{html(stage.diagnosis)}</pre>"
  }
  (
    $|<section><h4><span class="\{stage_color(stage.status)}">\{label(stage.name)} · \{label(stage.status)}</span> <code>\{exit}　\{ms}\{tasks}</code> \{log}</h4>\{child}\{reason}\{evidence}</section>
  )
}

///|
fn flow_step(name : String, status : String, hint : String) -> String {
  let color = stage_color(status)
  (
    $|<span class="step \{color}" role="img" tabindex="0" aria-label="\{label(name)} · \{hint}" data-status="\{hint}">\{label(name)}</span>
  )
}

///|
fn localized(s : Stage) -> Stage? {
  if s.reason is Some(_) || s.status != "failed" {
    return None
  }
  let failed = s.steps.unwrap_or([]).filter(t => t.status == "failed")
  if failed is [child] && child.reason is Some(_) {
    Some(child)
  } else {
    None
  }
}

///|
fn row(
  p : Package,
  i : Int32,
  run : Run,
  base : String,
  published~ : Bool = false,
) -> String {
  let source = run.source
  let mut flow = ""
  let mut details = ""
  for stage in p.stages {
    let status = if stage.name == "test" &&
      (p.outcome == "no_tests" || p.outcome == "skipped") {
      p.outcome
    } else {
      stage.status
    }
    if stage.name != "resources" {
      let focus = localized(stage).unwrap_or(stage)
      let name = if stage.name == "test" &&
        (focus.name == "prebuild" || focus.name == "compile") {
        "test_" + focus.name
      } else {
        focus.name
      }
      let why = focus.reason
        .map(r => {
          " · " +
          label(r.code) +
          r.subject.map(v => " · " + html(v)).unwrap_or("")
        })
        .unwrap_or("")
      let path = if name == stage.name {
        ""
      } else {
        label(stage.name) + " / " + label(name) + " · "
      }
      let hint = if stage.name == "install" &&
        stage.status == "not_run" &&
        p.scope == Some("package") {
        "本地样例，无需安装"
      } else if stage.name == "install" &&
        stage.status == "passed" &&
        stage.steps.unwrap_or([]).is_empty() &&
        run.preparation_ms is Some(_) {
        "已预先准备"
      } else {
        path + label(status) + why
      }
      flow += flow_step(name, status, hint)
    }
    details += stage_details({ ..stage, status, }, base, published~)
  }
  let ms = match p.elapsed() {
    Some(n) => "\{n} ms"
    None => "—"
  }
  let counts = match p.tests {
    Some({ unsupported: Some(n), .. } as c) if n > 0 =>
      "\{c.passed} / \{c.failed} / \{c.skipped}<small class=\"meta\">\{n} 不支持</small>"
    Some(c) => "\{c.passed} / \{c.failed} / \{c.skipped}"
    None => "—"
  }
  let version = match p.version {
    Some(v) => "v" + html(v)
    None => ""
  }
  let version = if p.stages.any(s => {
      s.steps.unwrap_or([]).any(t => t.name == "dependencies")
    }) {
    if p.path.split_once("@") is Some((_, requested)) {
      "指定 v" +
      html(requested.to_owned()) +
      (if version == "" { " · 未解析" } else { "" })
    } else {
      "自动 → " + (if version == "" { "未解析" } else { version })
    }
  } else {
    version
  }
  let scope = if p.scope == Some("module") { "Module" } else { "Package" }
  (
    $|<tbody id="target-\{i}" data-name="\{html(p.name)}" data-origin="\{origin(p,source)}" data-status="\{report_category(p.outcome)}">
    $|<tr><th scope="row"><button type="button" aria-expanded="true" aria-controls="details-\{i}">\{display_name(p,source)}</button>
    $|<small class="meta">\{scope}　\{version}</small></th>
    $|<td><div class="flow">\{flow}</div></td><td class="num">\{counts}</td><td class="num">\{ms}</td><td>\{badge(p.outcome)}</td></tr>
    $|<tr id="details-\{i}" class="evidence"><td colspan="5"><code>\{html(p.path)}</code>\{details}</td></tr></tbody>
  )
}

///|
fn failures(run : Run, published : Bool) -> String {
  let groups : Map[String, Array[String]] = Map([])
  let order = []
  for i, p in run.packages {
    if !published && category(p.outcome) != "failed" {
      continue
    }
    let mut key = p.outcome
    let mut stage = "未定位"
    let mut issue = if published {
      "展开查看阶段详情"
    } else {
      "详见阶段日志"
    }
    // A final resource check can supersede an earlier command failure.
    for s in p.stages.rev_iter() {
      if s.status == "failed" {
        let child = localized(s)
        stage = label(s.name) +
          child.map(t => " / " + label(t.name)).unwrap_or("")
        let s = child.unwrap_or(s)
        if s.diagnosis != "" {
          issue = s.diagnosis.split("\n").collect()[0].to_owned()
        }
        if s.reason is Some(reason) {
          key = reason.code
          if reason.subject is Some(subject) && !issue.contains(subject) {
            issue = subject + " · " + issue
          }
        }
        break
      }
    }
    if !groups.contains(key) {
      groups[key] = []
      order.push(key)
    }
    groups[key].push(
      (
        $|<a href="#target-\{i}"><b>\{display_name(p,run.source)}</b><span>\{stage}</span><code>\{html(issue)}</code><span>↘</span></a>
      ),
    )
  }
  if order.is_empty() {
    return "<p>本次无失败或受限目标</p>"
  }
  order
  .map(key => {
    let entries = groups[key]
    (
      $|<details open><summary>\{label(key)} <small>\{entries.length()}</small></summary>\{entries.join("\n")}</details>
    )
  })
  .join("\n")
}

///|
fn budget_note(run : Run) -> String {
  if run.packages.any(p => {
      p.stages.any(s => s.steps.unwrap_or([]).any(t => t.name == "dependencies"))
    }) {
    return ""
  }
  let over = match (budget_limit(run.cache_state), run.community_ms) {
    (Some(limit), Some(actual)) if actual > limit => true
    _ => false
  }
  let mut slowest = 0
  let mut description = ""
  for p in run.packages {
    if p.synthetic != Some(false) ||
      (!over && p.elapsed().unwrap_or(0) <= SLOW_MODULE_MS) {
      continue
    }
    for stage in p.stages {
      if stage.elapsed_ms is Some(ms) && ms > slowest {
        slowest = ms
        description = "\{html(p.name)} · \{label(stage.name)} \{ms} ms"
      }
    }
  }
  if description == "" {
    return ""
  }
  let reason = if over {
    "真实模块总耗时超过预算"
  } else {
    "单模块耗时超过 3 秒"
  }
  "<p class=\"unknown\">\{reason}，最耗时阶段为 \{description}。</p>"
}

///|
fn render(run : Run, base : String, full? : Overview, name? : String) -> String {
  let stop = match run.termination {
    Some(msg) =>
      "<p class=failed>评测已中止，仅展示已记录目标 · " +
      html(msg) +
      "</p>"
    None => ""
  }
  let title = match name {
    Some(n) => html(n) + " · 评测报告"
    None => "评测报告"
  }
  let published = full is Some(_)
  let overview = match full {
    Some(o) => o
    None => summarize(run)
  }
  let counts = overview.counts
  let issues = run.packages
    .filter(p => {
      if published {
        issue(p)
      } else {
        category(p.outcome) == "failed"
      }
    })
    .length()
  let total = overview.total
  let heading = if published { "异常目标" } else { "全部结果" }
  let note = if published {
    let rate = if overview.real > 0 {
      "真实模块通过 \{overview.real_passed}/\{overview.real}。"
    } else {
      ""
    }
    let fixtures = if overview.synthetic > 0 {
      "合成样例 \{overview.synthetic}。"
    } else {
      ""
    }
    "<p>汇总统计包含全部评测目标，详情仅展示异常目标。\{rate}\{fixtures}</p>"
  } else {
    budget_note(run)
  }
  let empty = if published && issues == 0 {
    "本次没有异常目标"
  } else {
    "没有匹配的目标，请调整筛选条件。"
  }
  let back = if published {
    "<p class=note><a href=\"../../index.html\">← 报告首页</a></p>"
  } else {
    ""
  }
  let mut stats = "<div>评测目标<b>\{total}</b></div>"
  let mut bar = ""
  let mut options = ""
  for key in categories {
    let n = counts.get(key).unwrap_or(0)
    stats += "<div class=\"\{key}\">\{label(key)}<b>\{n}</b></div>"
    if n > 0 {
      bar += "<i class=\"\{key}\" style=\"flex:\{n}\"></i>"
    }
    if published && !run.packages.any(p => report_category(p.outcome) == key) {
      continue
    }
    options += "<option value=\"\{key}\">\{label(key)}</option>"
  }
  let rows = []
  for i, p in run.packages {
    rows.push(row(p, i, run, base, published~))
  }
  let elapsed = match run.elapsed_ms {
    Some(ms) => "评测 \{ms} ms"
    None => ""
  }
  let cache = match run.cache_state {
    Some("cold") => "冷缓存"
    Some("warm") => "热缓存"
    Some("partial") => "部分缓存"
    _ => ""
  }
  let real_time = match run.community_ms {
    Some(_) if run.source == "community" => ""
    Some(ms) => "真实模块\{cache} \{ms} ms"
    None => ""
  }
  let timings = match (run.archive_ms, run.unpack_ms, run.bootstrap_ms) {
    (Some(a), Some(u), Some(b)) =>
      "\n归档与校验 \{a} ms · 解压 \{u} ms · 构建工具 \{b} ms"
    _ => ""
  }
  let prep = match run.preparation_ms {
    Some(ms) => "准备 \{ms} ms"
    None => ""
  }
  (
    $|<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    $|<title>CakeEval · \{title}</title><style>\{styles}</style></head><body>
    $|<header><div><strong><i></i>CakeEval</strong><span>MoonBit　/　\{html(run.backend)}</span><time>\{utc(run.started_ms)}</time></div></header>
    $|<main>\{back}<article class="intro"><div><h1>\{title}</h1><p>\{overview.context}</p></div>
    $|<details class="tool"><summary>\{html(run.toolchain.split("\n").collect()[0].to_owned())}</summary><pre>\{html(run.toolchain)}\{timings}</pre></details></article>
    $|<div class="panel"><aside>\{stats}</aside><div class="bar" aria-hidden="true">\{bar}</div></div>
    $|<div class="note"><span>\{overview.headline}</span><span>\{elapsed}　\{real_time}　\{prep}</span></div>
    $|\{stop}\{note}
    $|<details class="legend"><summary>状态说明</summary><p>资源限制、后端不支持和环境异常单独统计，不计入失败。通过要求至少实际运行一项测试且没有失败。无测试表示总数为 0，全部跳过表示有测试但均未运行。未判定表示证据不足，未运行表示该阶段未执行。测试数中的 — 表示未知。</p></details>
    $|<h2>失败与受限目标 <small>\{issues}</small></h2><article class="panel failures">\{failures(run,published)}</article>
    $|<h2>\{heading}</h2><form hidden><input type="search" aria-label="搜索名称" placeholder="搜索模块或包名…" autocomplete="off">
    $|<select aria-label="来源"><option value="">全部来源</option><option value="community">真实模块</option><option value="synthetic">合成样例</option></select>
    $|<select aria-label="结论"><option value="">全部结论</option>\{options}</select><button type="reset">清空</button><output aria-live="polite"></output></form>
    $|<div class="panel table"><table><thead><tr><th>名称 · 点击展开</th><th>执行阶段</th><th>通过 / 失败 / 跳过</th><th>耗时</th><th>结论</th></tr></thead>
    $|\{rows.join("\n")}</table><p id="empty" hidden>\{empty}</p></div>
    $|<footer>CakeEval　·　离线报告　/　统计限于本次输入，每行耗时为各阶段命令之和。</footer></main>
    $|<script>\{interactions}</script></body></html>
  )
}

///|
pub fn render_json(text : String, base~ : String = "") -> String raise {
  render(decode(text), base)
}

///|
/// Rebuild the offline dashboard using only a saved results file.
pub async fn report(input : String, out~ : String) -> Unit {
  guard !out.trim().is_empty() else { fail("Empty output path") }
  let run = decode(@fs.read_text(input))
  @fs.mkdir(out, recursive=true, allow_existing=true)
  let base = @path.Path(input)
    .resolve()
    .dirname()
    .relative(base=@path.Path(out).resolve())
    .to_string()
  @fs.write_text(
    out + "/index.html",
    render(run, if base == "" { "" } else { base + "/" }),
  )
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
    "resolve" => "依赖解析"
    "install" => "安装"
    "acquire" => "获取或安装"
    "fetch_error" => "获取失败"
    "dependency_error" => "依赖解析失败"
    "install_error" => "安装失败"
    "acquire_error" => "获取或安装失败"
    "compile_error" => "编译失败"
    "test_failure" => "断言失败"
    "test_compile_error" => "测试编译失败"
    "execution_error" => "执行异常"
    "timeout" => "超时"
    "build_error" => "构建异常"
    "no_tests" => "无测试"
    "skipped" => "全部跳过"
    "not_run" => "未运行"
    "build" => "编译"
    "test" => "测试"
    _ => "未判定"
  }
}

///|
fn category(key : String) -> String {
  match key {
    "passed" => "passed"
    "no_tests" | "skipped" | "not_run" => key
    "failed"
    | "fetch_error"
    | "dependency_error"
    | "install_error"
    | "acquire_error"
    | "compile_error"
    | "test_compile_error"
    | "test_failure"
    | "execution_error"
    | "timeout"
    | "build_error" => "failed"
    _ => "unknown"
  }
}

///|
fn badge(key : String) -> String {
  "<span class=\"tag \{category(key)}\">\{label(key)}</span>"
}

///|
fn totals(packages : Array[Package]) -> Map[String, Int32] {
  let counts = Map([])
  for p in packages {
    let key = category(p.outcome)
    counts[key] = counts.get(key).unwrap_or(0) + 1
  }
  counts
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
fn row(p : Package, base : String) -> String {
  let mut ms = 0
  let mut issue = ""
  let mut details = "<code>\{html(p.path)}</code>"
  let mut build = "unknown"
  let mut testing = "unknown"
  for stage in p.stages {
    ms += stage.elapsed_ms.unwrap_or(0)
    if stage.name == "build" {
      build = stage.status
    }
    if stage.name == "test" {
      testing = stage.status
    }
    if issue == "" && stage.diagnosis != "" {
      issue = stage.diagnosis.split("\n").collect()[0].to_owned()
    }
    let stage_label = if stage.name == "test" &&
      (p.outcome == "no_tests" || p.outcome == "skipped") {
      label(p.outcome)
    } else {
      label(stage.status)
    }
    let exit = match stage.exit_code {
      Some(code) => "exit \{code} · \{stage.elapsed_ms.unwrap_or(0)} ms"
      None => "—"
    }
    details += "<h4>\{label(stage.name)} · \{stage_label}　\{exit}</h4>"
    if stage.log is Some(path) &&
      path.has_prefix("logs/") &&
      !path.contains("..") &&
      !path.contains("\\") {
      details += "<a href=\"./\{html(base)}\{html(path)}\">查看日志 ↗</a>"
    }
    details += "<pre>\{html(stage.command.join(" "))}\n\{html(stage.diagnosis)}</pre>"
  }
  let counts = match p.tests {
    Some(c) => "\{c.passed} / \{c.failed} / \{c.skipped}"
    None => "—"
  }
  if p.outcome == "no_tests" || p.outcome == "skipped" {
    testing = p.outcome
  }
  (
    $|<tr><th scope="row">\{html(p.name)}</th><td>\{badge(build)}</td><td>\{badge(testing)}</td>
    $|<td class="mono">\{counts}</td><td class="mono">\{ms} ms</td><td>\{badge(p.outcome)}</td>
    $|<td><details><summary>\{if issue == "" { "查看详情" } else { html(issue) }}</summary>\{details}</details></td></tr>
  )
}

///|
fn render(run : Run, base : String) -> String {
  let counts = totals(run.packages)
  let mut stats = "<div>评测包数<b>\{run.packages.length()}</b></div>"
  for key in ["passed", "failed", "no_tests", "skipped", "unknown"] {
    stats += "<div class=\"\{key}\">\{label(key)}<b>\{counts.get(key).unwrap_or(0)}</b></div>"
  }
  let rows = run.packages.map(p => row(p, base)).join("\n")
  let source = if run.source == "controlled" {
    "受控样例实测"
  } else {
    "来源未验证"
  }
  (
    $|<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    $|<title>CakeEval · 评测报告</title><style>\{styles}</style>
    $|<header><strong><i></i>CakeEval</strong><span>MoonBit　/　\{html(run.backend)}</span></header>
    $|<main><section><div><small>\{source}</small><h1>包评测报告</h1><time>\{utc(run.started_ms)}</time></div>
    $|<pre>\{html(run.toolchain)}</pre></section>
    $|<aside>\{stats}</aside><h2>逐包结果</h2>
    $|<article><table><thead><tr><th>样例</th><th>编译</th><th>测试</th><th>通过 / 失败 / 跳过</th><th>耗时</th><th>结论</th><th>诊断与日志</th></tr></thead>
    $|<tbody>\{rows}</tbody></table></article>
    $|<footer>统计仅限本次输入。测试计数中的 — 表示没有可用数据。展开诊断可查看命令、退出码与日志。</footer></main></html>
  )
}

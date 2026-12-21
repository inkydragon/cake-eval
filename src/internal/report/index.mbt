///|
let categories : Array[String] = [
  "passed", "failed", "resources", "unsupported_backend", "environment_error", "no_tests",
  "skipped", "unknown",
]

///|
fn validate(m : Metadata) -> Unit raise {
  let mut sum = 0L
  for key, n in m.counts {
    guard categories.contains(key) && n >= 0 else {
      fail("Invalid report count: " + m.id)
    }
    sum += n.to_int64()
  }
  guard sum == m.total.to_int64() &&
    m.issues >= 0 &&
    m.issues <= m.total &&
    m.real_passed >= 0 &&
    m.real_passed <= m.real &&
    m.real_passed <= m.counts.get("passed").unwrap_or(0) &&
    m.synthetic >= 0 &&
    m.real <= m.total - m.synthetic &&
    m.logs.files >= 0 &&
    m.logs.bytes >= 0 &&
    m.logs.omitted >= 0 else {
    fail("Inconsistent metadata: " + m.id)
  }
}

///|
fn rate(m : Metadata) -> String {
  if m.real == 0 {
    return "—"
  }
  let n = ((m.real_passed.to_int64() * 1000L + m.real.to_int64() / 2L) /
  m.real.to_int64()).to_int()
  "\{n/10}.\{n%10}%"
}

///|
fn card(m : Metadata, latest : Bool) -> String {
  let mut bar = ""
  let mut legend = ""
  for key in categories {
    let n = m.counts.get(key).unwrap_or(0)
    if n > 0 {
      bar += "<i class=\"\{key}\" style=\"flex:\{n}\"></i>"
      legend += "<span class=\"\{key}\">\{label(key)} \{n}</span>"
    }
  }
  let date = utc(m.started_ms)
  let status = if m.complete {
    ""
  } else {
    "<span class=\"tag failed\">已中止 · 部分结果</span>"
  }
  let duration = match m.elapsed_ms {
    Some(ms) => "\{ms/1000}.\{ms/100%10} s"
    None => "耗时未知"
  }
  let limits = match m.limits {
    Some(l) =>
      "\{l.timeout_ms/1000} s / \{(l.disk_bytes/1048576.0).to_int()} MiB"
    None => "未知或不统一"
  }
  let compiler = m.toolchain
    .split("\n")
    .filter(l => l.has_prefix("moonc "))
    .next()
    .map(l => l.to_owned())
    .unwrap_or(m.toolchain.split("\n").next().unwrap_or("").to_owned())
  let version = html(m.cake_eval_version.unwrap_or("未知"))
  let kind = if latest { "latest" } else { "history" }
  let ratio = if m.real == 0 {
    "无真实模块"
  } else if latest {
    "真实模块通过率"
  } else {
    "通过率"
  }
  let source = if m.synthetic > 0 {
    " · \{m.synthetic} 个合成样例"
  } else {
    ""
  }
  (
    $|<article class="panel \{kind}"><div class="identity"><div><a href="reports/\{m.id}/index.html">\{html(m.name)} ↗</a> \{status}</div><time>\{date}</time></div>
    $|<div class="metrics"><div><small>已记录目标</small><b>\{m.total}</b></div><div><small>\{ratio}</small><b class="passed">\{rate(m)}</b></div><div><small>异常目标</small><b>\{m.issues}</b></div><div><small>评测耗时</small><b>\{duration}</b></div></div>
    $|<div class="bar" aria-hidden="true">\{bar}</div><div class="legend">\{legend}</div>
    $|<div class="spec"><code>\{html(compiler)} · \{html(m.backend)} · CakeEval \{version}</code><span>单目标 \{limits}\{source}</span></div></article>
  )
}

///|
let home_styles =
  #|header a{margin-left:auto}
  #|main{max-width:1000px}
  #|.panel{padding:22px 26px;margin:12px 0}
  #|.latest{border-top:3px solid var(--mint)}
  #|.identity,.spec,.metrics,.legend{display:flex;align-items:center;gap:10px 24px;flex-wrap:wrap}
  #|.identity a{font-size:20px;font-weight:650;overflow-wrap:anywhere}
  #|.identity time,.spec{color:var(--hint)}
  #|.metrics{margin:20px 0;display:grid;grid-template-columns:repeat(4,1fr)}
  #|.metrics b{display:block;font:600 26px/1.5 ui-monospace,monospace}
  #|.legend{margin:14px 0}
  #|.spec{border-top:1px solid var(--line);padding-top:12px;justify-content:space-between;font-size:13px}
  #|.history .metrics b,.history .identity a{font-size:17px}
  #|@media(min-width:900px){
  #|  .history{display:grid;grid-template-columns:minmax(190px,1fr) 2.3fr;gap:10px 25px;padding:16px 24px}
  #|  .history .identity{display:block;grid-row:1/4;align-self:center}
  #|  .history .identity time{display:block;margin-top:4px}
  #|  .history .metrics,.history .legend{margin:0}.history .metrics{gap:8px;grid-template-columns:repeat(4,auto)}
  #|  .history .legend{gap:4px 16px}
  #|  .history .spec{grid-column:1/-1;padding-top:8px}
  #|}
  #|@media(max-width:899px){.history .metrics{margin:10px 0}}
  #|.history .metrics div{display:flex;align-items:center;gap:8px}
  #|@media(max-width:740px){.panel{padding:16px}.metrics{grid-template-columns:1fr 1fr}.metrics b{font-size:20px}.identity time{margin:0}.history .metrics div{display:block}.spec code{min-width:0}}

///|
fn homepage(items : Array[Metadata]) -> String {
  let mut body = "<p class=\"panel\">暂无评测报告</p>"
  if !items.is_empty() {
    let cards = []
    for i, m in items {
      if i == 1 {
        cards.push("<h2>历史报告 <small>\{items.length()-1}</small></h2>")
      }
      cards.push(card(m, i == 0))
    }
    body = cards.join("\n")
  }
  (
    $|<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    $|<title>CakeEval Reports</title><style>\{styles} \{home_styles}</style></head><body>
    $|<header><div><strong><i></i>CakeEval Reports</strong><a href="https://github.com/inkydragon/cake-eval">GitHub ↗</a></div></header>
    $|<main><div class="intro"><h1>最新评测</h1><small>按开始时间倒序 · UTC</small></div>\{body}
    $|<footer>通过率仅统计已记录的真实模块。异常目标包含失败、受限、不支持和未判定的目标。 · <a href="reports.json">JSON 索引</a></footer></main></body></html>
  )
}

///|
/// Stage both files before changing either one. Keep backups outside
/// the scratch directory so a failed restore never deletes original data.
async fn save_index(root : String, page : String, data : String) -> Unit {
  let files = ["reports.json", "index.html"]
  let stage = root + "/.index-\{@env.now()}"
  @fs.mkdir(stage)
  defer @fs.remove(stage, recursive=true)
  @fs.write_text(stage + "/index.html", page)
  @fs.write_text(stage + "/reports.json", data)
  let saved = []
  let written = []
  try {
    for file in files {
      let dest = root + "/" + file
      if @fs.exists(dest) {
        guard @fs.kind(dest, follow_symlink=false) == Regular else {
          fail("Invalid index destination")
        }
        let old = @fs.read_text(dest)
        guard (
            file == "index.html" &&
            old.contains("<title>CakeEval Reports</title>")
          ) ||
          (
            file == "reports.json" &&
            @json.parse(old)
            is { "generator": "CakeEval", "reports": Array(_), .. }
          ) else {
          fail("Refusing to replace unrelated file: " + file)
        }
        @fs.rename(dest, stage + "-" + file, replace=false)
        saved.push(file)
      }
      @fs.rename(stage + "/" + file, dest, replace=false)
      written.push(file)
    }
  } catch {
    e => {
      for file in written {
        @fs.remove(root + "/" + file)
      }
      for file in saved {
        @fs.rename(stage + "-" + file, root + "/" + file, replace=false)
      }
      fail(e.to_string())
    }
  }
  for file in saved {
    @fs.remove(stage + "-" + file)
  }
}

///|
async fn rebuild(root : String) -> Unit {
  let items = []
  let reports = root + "/reports"
  for id in @fs.readdir(reports) {
    let meta = read_metadata(reports + "/" + id, id)
    validate(meta)
    items.push(meta)
  }
  // IDs start with a fixed-width UTC timestamp including milliseconds.
  items.sort_by((a, b) => b.id.lexical_compare(a.id))
  let index : Json = { "generator": "CakeEval", "format": 1, "reports": items }
  let data = index.stringify(indent=2) + "\n"
  let page = homepage(items)
  let check = redactor(root)
  if check.rejects(data) || check.rejects(page) {
    fail("Unsafe site metadata")
  }
  save_index(root, page, data)
}

///|
pub async fn site_index(out~ : String) -> Unit {
  rebuild(site_root(out))
}

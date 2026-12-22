///|
fn downloads_command() -> @argparse.Command {
  @argparse.Command(
    "downloads",
    about="通过 curl 导出 Mooncakes 下载榜 CSV，可同时生成固定版本的评测名单。",
    options=[
      OptionArg(
        "metric",
        default_values=["7d"],
        about="7d 为近七天下载量，total 为累计下载量。按模块汇总，降序排列，同分保留接口顺序",
      ),
      OptionArg(
        "top",
        about="取前 N 名（正整数）。7d 默认 all，total 默认且最多 \{@downloads.TOTAL_LIMIT} 名",
      ),
      OptionArg(
        "out",
        default_values=["run/downloads.csv"],
        about="UTF-8 .csv 输出路径，保留已撤回和测试模块",
      ),
      OptionArg(
        "modules",
        about="另写固定版本的 .json 名单。排除已撤回、mooncakes-test 和名称或版本不合法的模块，不递补",
      ),
    ],
  )
}

///|
async fn downloads(options : @argparse.Matches) -> Unit {
  let opts = options.values
  let metric : @downloads.Metric = match opts["metric"][0] {
    "7d" => Weekly
    "total" => Total
    _ => fail("--metric must be 7d or total")
  }
  let top = match opts.get("top") {
    None => if metric == Total { Some(@downloads.TOTAL_LIMIT) } else { None }
    Some(["all"]) => None
    Some(args) => Some(positive_option("top", args[0]))
  }
  let out = opts["out"][0]
  let modules = opts.get("modules").map(args => args[0])
  let stats = @downloads.export_ranking(metric, top~, out~, modules~)
  if stats.registry_total is Some(total) && total != stats.rows {
    println(
      "Warning: Mooncakes reports \{total} modules, but the weekly chart returned \{stats.rows}. Only ranked modules were exported.",
    )
  }
  println("\{out} · \{stats.rows} modules · " + opts["metric"][0])
  if modules is Some(file) {
    let skipped = stats.yanked + stats.test_modules + stats.invalid
    println(
      "\{skipped} excluded · yanked=\{stats.yanked} mooncakes-test=\{stats.test_modules} invalid=\{stats.invalid}",
    )
    guard stats.rows > skipped else {
      fail("No eligible modules. CSV saved, module list not written: " + file)
    }
    println("\{file} · \{stats.rows - skipped} pinned modules")
  }
}

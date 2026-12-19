///|
async fn cli() -> Unit {
  let cmd = @argparse.Command("cake-eval", subcommand_required=true, subcommands=[
    Command("prepare", about="准备固定版本归档及离线工具", options=[
      OptionArg("suite", required=true, about="mvp"),
      OptionArg(
        "cache",
        about="真实模块缓存目录，默认 _build/community",
      ),
      OptionArg(
        "toolchain",
        about="moon 可执行文件，默认使用 MOON_HOME 或 ~/.moon",
      ),
    ]),
    Command("report", about="从 results.json 离线重建看板", options=[
      OptionArg("input", required=true, about="已保存的 results.json"),
      OptionArg("out", required=true, about="报告输出目录"),
    ]),
    Command("run", about="评测指定目标并生成离线报告", options=[
      OptionArg("toolchain", required=true, about="moon 可执行文件路径"),
      OptionArg("list", about="合成样例 JSON 名单"),
      OptionArg(
        "cache",
        about="真实模块缓存目录，默认 _build/community",
      ),
      OptionArg(
        "suite",
        about="mvp（统一评测）或 controlled（仅合成样例）",
      ),
      OptionArg("package", about="单个合成样例目录"),
      OptionArg("out", required=true, about="报告输出目录"),
    ]),
  ])
  guard cmd.parse().subcommand is Some((action, options)) else {
    fail("Missing command")
  }
  let cache = options.values.get("cache").unwrap_or(["_build/community"])[0]
  if options.values.contains("cache") &&
    options.values.get("suite") != Some(["mvp"]) {
    fail("--cache requires --suite mvp")
  }
  if action == "prepare" {
    guard options.values["suite"] is ["mvp"] else {
      fail("Only --suite mvp requires preparation")
    }
    let home = @env.get_env_var("MOON_HOME").unwrap_or(
      @env.get_env_var("HOME").unwrap_or(".") + "/.moon",
    )
    let toolchain = options.values
      .get("toolchain")
      .unwrap_or([home + "/bin/moon"])[0]
    @eval.prepare(cache~, toolchain~)
    println(cache + "/ready.json")
    return
  }
  let out = options.values["out"][0]
  let results = if action == "report" {
    options.values["input"][0]
  } else {
    let input : @eval.Input = match
      (
        options.values.get("package"),
        options.values.get("list"),
        options.values.get("suite"),
      ) {
      (Some([path]), None, None) => Single(path)
      (None, Some([path]), None) => ListFile(path)
      (None, None, Some(["controlled"])) => Controlled
      (None, None, Some(["mvp"])) => Mvp(cache)
      _ =>
        fail(
          "Specify exactly one of --package, --list or --suite controlled|mvp",
        )
    }
    ignore(
      @eval.run(toolchain=options.values["toolchain"][0], input~, out~, on_package=pkg => {
        let tag = if pkg.synthetic == Some(true) { "[合成] " } else { "" }
        println("\{tag}\{pkg.name}  \{pkg.outcome}")
      }),
    )
    out + "/results.json"
  }
  @eval.report(results, out~)
  println(out + "/index.html")
}

///|
async fn main {
  cli() catch {
    e => {
      println("cake-eval: \{e}")
      @env.exit(1)
    }
  }
}

///|
async fn cli() -> Unit {
  let cmd = @argparse.Command("cake-eval", subcommand_required=true, subcommands=[
    Command("prepare", about="准备固定版本归档及离线工具", options=[
      OptionArg("suite", required=true, about="mvp"),
      OptionArg("cache", about="真实模块缓存目录"),
      OptionArg(
        "toolchain",
        about="moon 可执行文件，默认使用 MOON_HOME 或 ~/.moon",
      ),
    ]),
    Command("report", about="从 results.json 离线重建看板", options=[
      OptionArg("input", required=true, about="已保存的 results.json"),
      OptionArg("out", required=true, about="报告输出目录"),
    ]),
    Command(
      "run",
      about="评测指定目标并生成离线报告",
      flags=[FlagArg("include-synthetic", about="追加九个合成样例")],
      options=[
        OptionArg(
          "run-timeout",
          about="整批限时 1h（默认）或 unlimited",
        ),
        OptionArg("modules", about="公开 Module 名单或 modules.lock.json"),
        OptionArg(
          "toolchain",
          required=true,
          about="moon 可执行文件路径",
        ),
        OptionArg("list", about="合成样例 JSON 名单"),
        OptionArg("cache", about="真实模块缓存目录"),
        OptionArg(
          "suite",
          about="mvp（统一评测）或 controlled（仅合成样例）",
        ),
        OptionArg("package", about="单个合成样例目录"),
        OptionArg("out", required=true, about="报告输出目录"),
      ],
    ),
  ])
  guard cmd.parse().subcommand is Some((action, options)) else {
    fail("Missing command")
  }
  let modules = options.values.get("modules")
  let synthetic = options.flags.get("include-synthetic").unwrap_or(false)
  if synthetic && modules is None {
    fail("--include-synthetic requires --modules")
  }
  let cache = options.values
    .get("cache")
    .unwrap_or([
      if modules is Some(_) {
        "_build/modules"
      } else {
        "_build/community"
      },
    ])[0]
  if options.values.contains("cache") &&
    modules is None &&
    options.values.get("suite") != Some(["mvp"]) {
    fail("--cache requires --modules or --suite mvp")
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
  if action == "report" {
    @eval.report(options.values["input"][0], out~)
  } else {
    let input : @eval.Input = match
      (
        options.values.get("package"),
        options.values.get("list"),
        options.values.get("suite"),
        modules,
      ) {
      (None, None, None, Some([file])) => Modules(file, cache, synthetic)
      (Some([path]), None, None, None) => Single(path)
      (None, Some([path]), None, None) => ListFile(path)
      (None, None, Some(["controlled"]), None) => Controlled
      (None, None, Some(["mvp"]), None) => Mvp(cache)
      _ =>
        fail(
          "Specify exactly one of --package, --list, --modules or --suite controlled|mvp",
        )
    }
    let unlimited = match options.values.get("run-timeout") {
      None | Some(["1h"]) => false
      Some(["unlimited"]) => true
      _ => fail("--run-timeout expects 1h or unlimited")
    }
    if modules is Some(_) &&
      @runner.mount_for_modules(out, cache) is Some(status) {
      @env.exit(status)
    }
    let run = @eval.run(
      unlimited~,
      toolchain=options.values["toolchain"][0],
      input~,
      out~,
      on_package=pkg => {
        let tag = if pkg.synthetic == Some(true) { "[合成] " } else { "" }
        let selected = match pkg.version {
          Some(v) => pkg.name + "@" + v
          None if pkg.synthetic == Some(false) => pkg.path
          None => pkg.name
        }
        println("\{tag}\{selected}  \{pkg.outcome}")
      },
    )
    if run.termination is Some(reason) {
      println(out + "/index.html")
      println("cake-eval: " + reason)
      @env.exit(1)
    }
  }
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

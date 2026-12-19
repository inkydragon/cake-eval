///|
async fn cli() -> Unit {
  let cmd = @argparse.Command("cake-eval", subcommand_required=true, subcommands=[
    Command("prepare", options=[
      OptionArg("suite", required=true),
      OptionArg("cache"),
      OptionArg("toolchain"),
    ]),
    Command("report", options=[
      OptionArg("input", required=true),
      OptionArg("out", required=true),
    ]),
    Command("run", options=[
      OptionArg("toolchain", required=true),
      OptionArg("list"),
      OptionArg("cache"),
      OptionArg("suite"),
      OptionArg("package"),
      OptionArg("out", required=true),
    ]),
  ])
  guard cmd.parse().subcommand is Some((action, options)) else {
    fail("Missing command")
  }
  let cache = options.values.get("cache").unwrap_or(["_build/community"])[0]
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
        println("\{pkg.name}  \{pkg.outcome}")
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

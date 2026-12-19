///|
async fn cli() -> Unit {
  let cmd = @argparse.Command("cake-eval", subcommand_required=true, subcommands=[
    Command("report", options=[
      OptionArg("input", required=true),
      OptionArg("out", required=true),
    ]),
    Command("run", options=[
      OptionArg("toolchain", required=true),
      OptionArg("list"),
      OptionArg("suite"),
      OptionArg("package"),
      OptionArg("out", required=true),
    ]),
  ])
  guard cmd.parse().subcommand is Some((action, options)) else {
    fail("Missing command")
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
      _ =>
        fail("Specify exactly one of --package, --list or --suite controlled")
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

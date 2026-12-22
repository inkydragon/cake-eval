///|
const MODULE_CACHE = "_build/modules"

///|
const DEMO_CACHE = "_build/community"

///|
fn command() -> @argparse.Command {
  @argparse.Command(
    "cake-eval",
    version=@report.VERSION,
    about="评测 MoonBit 模块或包，生成离线看板。用 cake-eval <命令> --help 查看参数。",
    subcommand_required=true,
    subcommands=[
      downloads_command(),
      site_command(),
      Command("prepare", about="准备固定版本归档及离线工具", options=[
        OptionArg(
          "suite",
          required=true,
          about="mvp，准备固定演示。自定义名单可直接 run",
        ),
        OptionArg(
          "cache",
          default_values=[DEMO_CACHE],
          about="归档和工作区目录，运行演示时沿用此目录",
        ),
        OptionArg(
          "toolchain",
          about="moon 可执行文件，默认使用 MOON_HOME 或 ~/.moon",
        ),
      ]),
      Command(
        "analyze",
        about="从 raw/ 离线重分析，跳过未封存目标并标记不完整",
        options=[
          OptionArg("input", required=true, about="包含 raw/ 的评测目录"),
          OptionArg(
            "out",
            required=true,
            about="输入目录外的新目录，保存结果、日志与看板",
          ),
        ],
      ),
      Command("report", about="从 results.json 离线重建看板", options=[
        OptionArg("input", required=true, about="已保存的 results.json"),
        OptionArg(
          "out",
          required=true,
          about="写入 index.html 的目录，日志仍引用原位置",
        ),
      ]),
      Command(
        "run",
        about="选择一种输入进行评测。单项目标失败会写入报告，整批中止返回非零退出码。",
        groups=[
          ArgGroup("input", required=true, multiple=false, args=[
            "modules", "package", "list", "suite",
          ]),
        ],
        flags=[
          FlagArg(
            "include-synthetic",
            requires=["modules"],
            about="仅与 --modules 合用，在 CakeEval 仓库根目录追加合成样例",
          ),
        ],
        options=[
          OptionArg(
            "run-timeout",
            default_values=["1h"],
            about="1h 或 unlimited，后者只取消整批时限",
          ),
          OptionArg(
            "target-disk-mib",
            default_values=[
              (@policy.DEFAULT_TARGET_DISK_BYTES / 1048576L).to_string(),
            ],
            about="每个目标的工作区上限（整数 MiB，1–\{@policy.MAX_TARGET_DISK_MIB}），整批预算仍生效",
          ),
          OptionArg(
            "target-timeout",
            default_values=[
              (@policy.DEFAULT_TARGET_TIMEOUT_MS / 1000).to_string(),
            ],
            about="单目标总时限（正整数秒），包含安装、编译和测试",
          ),
          OptionArg(
            "modules",
            about="JSON 数组文件，元素为 owner/module 或 owner/module@版本。也可传 modules.lock.json",
          ),
          OptionArg(
            "toolchain",
            about="被测 moon 可执行文件路径，默认从 PATH 查找",
          ),
          OptionArg(
            "list",
            about="仓库样例路径的 JSON 数组文件，路径相对名单目录",
          ),
          OptionArg(
            "cache",
            about="真实模块缓存。名单默认 \{MODULE_CACHE}，mvp 默认 \{DEMO_CACHE}",
          ),
          OptionArg(
            "suite",
            about="仅限仓库根目录。controlled 运行合成样例，mvp 运行已 prepare 的固定演示",
          ),
          OptionArg(
            "package",
            about="仓库内单个样例目录，如 fixtures/ok",
          ),
          OptionArg(
            "out",
            required=true,
            about="新评测目录，已有 raw 的目录不能复用",
          ),
        ],
      ),
    ],
  )
}

///|
fn positive_option(name : String, text : String) -> Int32 raise {
  let n = @string.parse_int(text, radix=10) catch {
    _ => fail("--" + name + " expects a positive integer")
  }
  guard n > 0 && text.iter().all(c => c >= '0' && c <= '9') else {
    fail("--" + name + " expects a positive integer")
  }
  n
}

///|
async fn run_toolchain(options : @argparse.Matches) -> String {
  if options.values.get("toolchain") is Some([path]) {
    return path
  }
  let found = @process.run(
    "/bin/sh",
    ["-c", "command -v moon"],
    stdout=Collect,
    accepted_exit_code=_ => true,
  )
  guard found.exit_code == 0 else {
    fail(
      "PATH 中找不到 moon，请用 --toolchain 指定可执行文件路径",
    )
  }
  found.stdout_text().trim_end(chars="\n").to_owned()
}

///|
fn print_help(text : String, args : ArrayView[String]) -> Unit {
  println(text)
  match args {
    ["run", ..]
    | ["downloads", ..]
    | ["help", "run" | "downloads"]
    | ["-h" | "--help"]
    | ["help"] =>
      println(
        (
          #|
          #|示例：
          #|  cake-eval downloads --top 10 --modules run/top.json
          #|  cake-eval run --modules run/top.json --out run/top
          #|  cake-eval run --modules run/top/modules.lock.json --out run/replay
        ),
      )
    _ => ()
  }
}

///|
async fn cli() -> Unit {
  let argv = @env.args()[1:]
  let parsed = match command().parse_outcome(argv~) {
    Help(text) => return print_help(text, argv)
    Version(text) => return println(text)
    Failed(e) => raise e
    Parsed(matches) => matches
  }
  guard parsed.subcommand is Some((action, options)) else {
    fail("Missing command")
  }
  if action == "downloads" {
    downloads(options)
    return
  }
  if action == "site" {
    site(options)
    return
  }
  let modules = options.values.get("modules")
  let synthetic = options.flags.get("include-synthetic").unwrap_or(false)
  let cache = options.values
    .get("cache")
    .unwrap_or([if modules is Some(_) { MODULE_CACHE } else { DEMO_CACHE }])[0]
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
  if action == "analyze" {
    let run = @eval.analyze(options.values["input"][0], out~)
    if run.termination is Some(detail) {
      println("cake-eval: " + detail)
    }
  } else if action == "report" {
    @eval.report(options.values["input"][0], out~)
  } else {
    let input : @eval.Input = if modules is Some([file]) {
      Modules(file, cache, synthetic)
    } else if options.values.get("package") is Some([path]) {
      Single(path)
    } else if options.values.get("list") is Some([path]) {
      ListFile(path)
    } else {
      match options.values["suite"] {
        ["controlled"] => Controlled
        ["mvp"] => Mvp(cache)
        _ => fail("--suite expects controlled or mvp")
      }
    }
    if !(input is Modules(_, _, false)) && !@fs.exists("fixtures") {
      fail(
        "样例需要 CakeEval 源码。请在可信的 CakeEval 仓库根目录运行，或使用 run --modules <名单.json> 评测真实模块。",
      )
    }
    let unlimited = match options.values.get("run-timeout") {
      Some(["1h"]) => false
      Some(["unlimited"]) => true
      _ => fail("--run-timeout expects 1h or unlimited")
    }
    let limits = @eval.target_limits(
      disk_mib=positive_option(
        "target-disk-mib",
        options.values["target-disk-mib"][0],
      ),
      timeout_seconds=positive_option(
        "target-timeout",
        options.values["target-timeout"][0],
      ),
    )
    if modules is Some(_) &&
      @runner.mount_for_modules(out, cache, target_bytes=limits.disk_bytes)
      is Some(status) {
      @env.exit(status)
    }
    let run = @eval.run(
      unlimited~,
      limits~,
      toolchain=run_toolchain(options),
      input~,
      out~,
      on_package=pkg => {
        let tag = if pkg.synthetic == Some(true) { "[合成] " } else { "" }
        let selected = match pkg.version {
          Some(v) => pkg.name + "@" + v
          None if pkg.synthetic == Some(false) => pkg.path
          None => pkg.name
        }
        println("\{tag}\{selected}  \{pkg.outcome.key()}")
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

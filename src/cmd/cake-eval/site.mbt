///|
fn site_command() -> @argparse.Command {
  @argparse.Command(
    "site",
    about="在本地生成静态报告网站，不执行评测、Git 操作或上传。",
    subcommand_required=true,
    subcommands=[
      Command(
        "index",
        about="扫描报告元信息并重建网站主页和 JSON 索引。",
        options=[OptionArg("out", required=true, about="网站根目录")],
      ),
      Command(
        "export",
        about="导出异常目标详情和脱敏日志，统计保留全部目标。公开前请人工检查。",
        options=[
          OptionArg(
            "input",
            required=true,
            about="完整评测目录，包含 results.json 和 logs/",
          ),
          OptionArg("out", required=true, about="网站根目录，例如 site"),
          OptionArg(
            "name",
            required=true,
            about="任务名，1–80 个 ASCII 字母、数字、- 或 _",
          ),
          OptionArg(
            "logs",
            default_values=[@report.DEFAULT_LOG_MODE],
            about="none 不附日志，failed 仅失败阶段，all 异常目标的全部阶段",
          ),
          OptionArg(
            "max-log-mib",
            default_values=[@report.DEFAULT_LOG_MIB.to_string()],
            about="单份日志在脱敏前后均须小于此值（正整数 MiB）",
          ),
        ],
        flags=[
          FlagArg(
            "overwrite",
            about="允许替换同一评测时间和任务名的已生成报告",
          ),
        ],
      ),
    ],
  )
}

///|
async fn site(options : @argparse.Matches) -> Unit {
  if options.subcommand is Some(("index", args)) {
    let out = args.values["out"][0]
    @report.site_index(out~)
    println(out + "/index.html")
    return
  }
  guard options.subcommand is Some(("export", args)) else {
    fail("Missing site command")
  }
  let out = args.values["out"][0]
  let id = @report.export_report(
    args.values["input"][0],
    out~,
    name=args.values["name"][0],
    logs=args.values["logs"][0],
    max_log_mib=positive_option("max-log-mib", args.values["max-log-mib"][0]),
    overwrite=args.flags.get("overwrite").unwrap_or(false),
  )
  println(out + "/reports/" + id + "/index.html")
}

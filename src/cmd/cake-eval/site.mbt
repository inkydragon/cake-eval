///|
fn site_command() -> @argparse.Command {
  @argparse.Command(
    "site",
    about="生成格式 3 静态网站，需通过 HTTP 浏览。不执行评测、Git 操作或上传。",
    subcommand_required=true,
    subcommands=[
      Command(
        "index",
        about="扫描格式 3 报告元信息并重建网站主页和 JSON 索引。",
        options=[OptionArg("out", required=true, about="网站根目录")],
      ),
      Command(
        "export",
        about="只读本地报告，在独立目录导出异常详情和脱敏日志，保留全部统计。通过 HTTP 浏览，公开前请人工检查。",
        options=[
          OptionArg(
            "input",
            required=true,
            about="完整评测目录，包含 results.json 和 logs/",
          ),
          OptionArg(
            "out",
            required=true,
            about="新目录或已有的格式 3 网站目录",
          ),
          OptionArg(
            "name",
            required=true,
            about="任务名，1–80 个 ASCII 字母、数字、- 或 _",
          ),
          OptionArg(
            "logs",
            default_values=[@report.DEFAULT_LOG_MODE],
            about="failed 默认省略清单和后端不兼容的失败日志，all 包含异常目标的成功和失败日志，none 不附日志",
          ),
          OptionArg(
            "log-stages",
            about="仅附指定阶段及子步骤的日志，逗号分隔，默认 install,build,test",
          ),
          OptionArg(
            "max-log-mib",
            default_values=[@report.DEFAULT_LOG_MIB.to_string()],
            about="单份日志在脱敏前后均须小于此值（正整数 MiB）",
          ),
        ],
        flags=[
          FlagArg(
            "include-incompatible",
            about="在 failed 模式下也保留模块清单不兼容和后端不支持的日志",
          ),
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
    log_stages?=args.values.get("log-stages").map(xs => xs[0]),
    include_incompatible=args.flags.get("include-incompatible").unwrap_or(false),
    max_log_mib=positive_option("max-log-mib", args.values["max-log-mib"][0]),
    overwrite=args.flags.get("overwrite").unwrap_or(false),
  )
  println(out + "/reports/" + id + "/index.html")
}

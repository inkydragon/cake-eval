"use strict";
const hist = (name, k, note = "B · 不含缺失值") => [
    name,
    "hist",
    "直方图|累计分布",
    note,
    k,
  ],
  xy = (x, y, note = "B · 点选或框选查看样本") => [
    title(x) + " × " + title(y),
    "scatter",
    "散点|密度",
    note,
    x,
    y,
  ],
  cat = (name, k, note = "B · 最多展示前 12 类，比例以字段可用目标为分母") => [
    name,
    "cat",
    "条形|矩形树图",
    note,
    k,
  ],
  multi = (name, k, note) => [name, "multi", "条形|点图", note, k],
  rank = (name, k) => [
    name,
    "rank",
    "条形|点图",
    "B · 前 12 项，点击看目标",
    k,
  ],
  dist = (name, k, note) => [name, "stages", "箱线图|分位柱|小提琴", note, k];
Object.assign(labels, {
  uncompressed: "展开 MiB",
  files: "文件数",
  published_logs: "发布日志 MiB",
  declared: "清单依赖候选",
  white: "白盒行",
  black: "黑盒行",
  example: "示例行",
  vendor: "第三方行",
  generated: "生成行",
  mbti: "接口行",
  test_ratio: "专用测试 / 实现",
  slow_build: "编译 ms / 千行",
  output: "留存输出 MiB",
  task_packages: "任务包数",
  actions: "任务",
  errors: "错误",
  warnings: "警告",
  tools: "工具",
  i_resolve: "查版本",
  i_dependencies: "依赖",
  i_fetch: "获取",
  i_extract: "解压",
  i_workspace: "工作区",
  i_tools: "工具",
  test_delta: "测试净增 MiB",
  test_disk: "测试后 MiB",
  resource_bytes: "资源 MiB",
  api_decl: "接口 pub",
  inline: "内嵌测试",
  doc_blocks: "文档块",
  core: "core 候选",
  imports: "导入边",
  recent: "90 天内发布数",
  releases: "发布版数",
  scan: "扫描成功",
  graph: "依赖图",
  package_roots: "包图",
  lex_async: "async",
  budget_ms: "10% 额度 ms",
});

const F = [
  "generic",
  "async",
  "trait",
  "match",
  "error",
  "extern",
  "conditional",
  "assert",
  "snapshot",
  "random",
].map((k) => "lex_" + k);
for (let k of F) labels[k] = k.slice(4);
basePages.push(
  [
    "下载与生态",
    "周下载量归属于模块名。发布统计截止至快照，含历史撤回版本。",
    [
      basePages[0][2][0],
      hist("周下载分布", "downloads", "A · 零值保留，未上榜单列为缺失"),
      cat("所有者集中度", "owner"),
      cat("许可证声明", "license"),
      xy("age_days", "downloads"),
      xy("recent", "downloads"),
      hist("历史发布版本数", "releases"),
      [
        "下载集中度",
        "lorenz",
        "洛伦兹曲线|头部贡献",
        "B · 仅下载量已知目标，按下载量排序",
      ],
    ],
  ],
  [
    "兼容性",
    "结论统计包括无测试目标。失败原因沿用当时的分类器。",
    [
      cat("最终结论", "outcome"),
      basePages[0][2][1],
      ["阶段流失", "flow", "漏斗|条形", "B · 进入阶段和观察到用例汇总分开"],
      [
        "按模块和按下载量比较",
        "weight",
        "分组|堆叠",
        "B · 同一批有下载量的模块，默认比例",
      ],
      cat("失败子步骤", "step"),
      cat("编译错误症状", "symptoms", "C · 替换引号、路径和数字后的错误摘要"),
      cat("诊断码 · 涉及目标", "codes", "A · 构建和测试 stdout，按目标去重"),
      cat("被归因对象", "subject", "A · 仅有明确 subject 的目标"),
      cat("历史判定来源", "reason_source", "A · 原因字段与日志匹配来源分开"),
    ],
  ],
  [
    "性能",
    "阶段已包含子步骤。命令耗时可能重叠，测试阶段含测试构建。",
    [
      dist("阶段时间", "ms", "A · ms，未执行排除"),
      [
        "安装步骤累计时间",
        "sum",
        "条形|点图",
        "A · 仅加同一级记录，单位秒",
        [
          "i_resolve",
          "i_dependencies",
          "i_fetch",
          "i_extract",
          "i_workspace",
          "i_tools",
        ],
      ],
      xy("build_ms", "test_ms"),
      rank("阶段累计耗时 · ms", "ms"),
      xy("deps", "install_ms"),
      xy("zip_bytes", "install_ms"),
      xy("impl", "build_ms"),
      rank("编译耗时 / 千行 · ms", "slow_build"),
    ],
  ],
  [
    "磁盘与日志",
    "采样峰值是已观察到的用量。工作区会清理，不能累加峰值推断整批空间。",
    [
      basePages[0][2][2],
      dist("阶段结束占用", "disk", "A · MiB，累计快照"),
      hist("工作区峰值 · MiB", "peak"),
      dist("阶段日志", "logs", "A · 留存日志 MiB"),
      rank("最大日志 · MiB", "logs"),
      xy("output", "logs"),
      [
        "阶段净变化",
        "water",
        "瀑布图|净增条形",
        "B · 仅三阶段齐全目标的均值，MiB",
      ],
      [
        "日志足迹",
        "sum",
        "条形|点图",
        "B · 输出流与日志各自合计，MiB，不相加",
        ["output", "logs", "published_logs"],
      ],
    ],
  ],
  [
    "源码规模",
    "按归档清点物理行。实现文件含内嵌测试，第三方及生成文件按路径和文件头识别。",
    [
      hist("实现文件行数", "impl"),
      xy("zip_bytes", "uncompressed"),
      xy("files", "impl"),
      xy("packages", "impl"),
      [
        "代码组成",
        "sum",
        "条形|点图",
        "C · 按文件分类，物理行",
        ["impl", "white", "black", "example", "generated", "vendor", "mbti"],
      ],
      rank("最大归档 · MiB", "zip_bytes"),
      xy("impl", "peak"),
      xy("resource_bytes", "uncompressed"),
    ],
  ],
  [
    "测试",
    "用例统计来自执行汇总。专用测试行与词法候选无法衡量运行覆盖率。",
    [
      hist("用例数量", "tests", "A · 区分未取得和已确认零用例"),
      xy("tests", "test_ms"),
      xy("impl", "test_lines", "C · 参考线为测试 / 实现 0.5、1、2"),
      hist("测试 / 实现行数", "test_ratio", "C · 实现为零时未定义"),
      xy("test_lines", "tests"),
      xy("tests", "test_delta"),
      multi(
        "测试组织",
        "white black inline doc_blocks",
        "C · 每种模式出现的模块数，可重叠",
      ),
      [
        "用例汇总",
        "sum",
        "条形|点图",
        "A · 不含未取得计数的模块",
        ["cases_passed", "cases_failed", "cases_skipped", "cases_unsupported"],
      ],
    ],
  ],
  [
    "依赖生态",
    "以单个目标的解析结果建图。锁包含传递依赖，工作区图优先，探测图作为补充。",
    [
      cat("锁中反复出现的依赖", "depends", "B · 独立目标数，含传递依赖"),
      [
        "版本分散",
        "versions",
        "版本热力图|版本数",
        "B · 前 10 个依赖，各按引用数排序，热图取前 8 版",
      ],
      [
        "局部依赖关系",
        "network",
        "关系图|下游条形",
        "B · 最多 12 个调用方 × 热门 8 个锁内依赖",
      ],
      hist("解析深度", "depth"),
      xy("direct", "deps"),
      xy("declared", "direct", "C · 字面版本候选 × 图中直接依赖"),
      xy("deps", "build_ms"),
      cat("任务类型", "tasks", "A · 包含此类任务的目标数"),
      hist("自有 Package 导入边", "imports", "B · 仅有 Package 图的目标"),
    ],
  ],
  [
    "语言与工程",
    "词法识别是候选证据，含自有测试代码。没有解析同名符号或展开宏。",
    [
      multi("语言特性候选", F.join(" "), "C · 模块去重，允许重叠"),
      ["特性共现", "co", "共现矩阵|模块数", "C · 两种词法模式同时出现"],
      cat("core 包导入候选", "core", "C · 来自包清单中的显式路径"),
      cat("core 调用候选", "symbols", "C · 归档内别名匹配，未消除跨包歧义"),
      multi(
        "工程声明候选",
        "prebuild moonx backend mod_json mod_new pkg_json pkg_new",
        "C · 关键词与文件存在性",
      ),
      xy("mbti", "api_decl"),
      hist("可见公开声明候选", "lex_pub"),
      xy("lex_async", "deps"),
    ],
  ],
  [
    "评测策略",
    "比较当前筛选内的历史成本。Daily 是固定候选，Top 50 在筛选内重排。",
    [
      [
        "覆盖与成本",
        "cost",
        "成本曲线|模块数",
        "B · 以周下载份额与阶段累计分钟衡量",
      ],
      ["不同评测名单", "sets", "分钟|覆盖率|模块数", "B · 各名单存在重叠"],
      [
        "工作区阈值",
        "limits",
        "超出数|超出比例",
        "B · 仅比较观测峰值，不预测复测结果",
      ],
      [
        "静态采集预算",
        "budget",
        "预算秒数|可容纳数",
        "B · 每项最多 1 秒，可容纳数仅比较扫描用时",
      ],
      xy("budget_ms", "scan_ms"),
      cat("Daily 30 入选理由", "daily"),
    ],
  ],
  [
    "数据质量",
    "有记录不代表完整。命令输出截断、缺少阶段和扫描跳过分别计数。",
    [
      [
        "证据取得率",
        "quality",
        "完整度矩阵|可用数",
        "B · 按历史结论分组，矩阵为组内取得百分比",
      ],
      cat("源码来源", "origin"),
      cat("依赖图来源", "graph"),
      cat("命令输出截断次数", "truncated"),
      cat("缺失的命令输出流数", "absent_streams"),
      cat("扫描跳过文件数", "skipped"),
      cat("封存尝试次数", "attempts"),
      cat("首轮结论", "initial"),
      cat("锁中预构建工具数", "tools"),
    ],
  ],
);
function other({ chart, o, a, spec, mode, log, ratio, cats, legend }) {
  const [, kind, , , k] = spec;
  let caption = "",
    items = [];
  function bars(list, style = mode) {
    if (!list.length) {
      a = [];
      return;
    }
    const names = list.map((x) => x[0]);
    if (style === 2) {
      delete o.xAxis;
      delete o.yAxis;
      o.series = [
        {
          type: "treemap",
          roam: false,
          nodeClick: false,
          breadcrumb: { show: false },
          width: "97%",
          height: "94%",
          data: list.map(([name, value]) => ({ name, value })),
          label: {
            show: true,
            color: "#101c28",
            fontSize: 11,
            overflow: "truncate",
            formatter: "{b}\n{c}",
          },
          itemStyle: { gapWidth: 2, borderColor: css("panel") },
        },
      ];
      click(chart, (p) => list.find((v) => v[0] === p.name)?.[2]);
      return;
    }
    o.yAxis = {
      ...axis("category"),
      inverse: true,
      data: names,
      axisLabel: {
        color: css("sub"),
        width: Math.min(152, chart.getWidth() * 0.34),
        overflow: "truncate",
        fontSize: 11,
        interval: 0,
      },
    };
    o.grid.right = 40;
    o.series = [
      {
        type: style ? "scatter" : "bar",
        symbolSize: 10,
        barMaxWidth: 24,
        label: {
          show: true,
          position: "right",
          color: css("sub"),
          fontSize: 10,
          formatter: (p) => fmt(+p.value.toFixed(2)),
        },
        data: list.map((x) => x[1]),
      },
    ];
    click(chart, (p) => list[p.dataIndex]?.[2]);
  }
  function matrix(h, v, cells) {
    cats(h);
    o.xAxis.axisLabel = {
      rotate: 35,
      fontSize: 10,
      color: css("sub"),
      interval: 0,
    };
    o.yAxis = {
      ...axis("category"),
      data: v,
      axisLabel: {
        fontSize: 10,
        width: chart.getWidth() * 0.28,
        overflow: "truncate",
        color: css("sub"),
        interval: 0,
      },
    };
    o.visualMap = {
      show: false,
      min: 0,
      max: Math.max(1, ...cells.map((c) => Math.log1p(c[2]))),
      inRange: { color: [css("line"), "#237d86", "#44b498"] },
    };
    o.series = [
      {
        type: "heatmap",
        data: cells.map(([i, j, z]) => [i, j, Math.log1p(z)]),
        label: {
          show: chart.getWidth() > 450,
          color: css("text"),
          fontSize: 9,
          formatter: (p) => cells[p.dataIndex][2] || "",
        },
      },
    ];
    o.tooltip.formatter = (p) => {
      const [i, j, z, b, label] = cells[p.dataIndex];
      return v[j] + " × " + (label || h[i]) + "\n" + fmt(z);
    };
    click(chart, (p) => cells[p.dataIndex][3]);
  }
  const measure = (b) =>
    ratio ? +((100 * b.length) / (a.length || 1)).toFixed(1) : b.length;
  function many(fn) {
    let m = new Map();
    for (let r of a)
      for (let key of fn(r)) {
        if (!m.has(key)) m.set(key, []);
        m.get(key).push(r);
      }
    return [...m].sort((x, y) => y[1].length - x[1].length);
  }
  if (kind === "cat") {
    const special = ["symptoms", "tasks", "codes", "core", "symbols"].includes(
      k,
    );
    if (!special) a = a.filter((r) => r[k] != null);
    else if (["core", "symbols"].includes(k))
      a = a.filter((r) => r.scan === "ok");
    const classes = special
      ? many((r) => patterns[r.id][k])
      : k === "depends"
        ? many((r) => r.depends)
        : pop(a, (r) => String(r[k]));
    bars(
      classes.slice(0, 12).map(([s, b]) => [s, measure(b), b]),
      mode * 2,
    );
  } else if (kind === "rank") {
    a = a.filter((r) => r[k] != null).sort((x, y) => y[k] - x[k]);
    bars(a.slice(0, 12).map((r) => [r.name, val(r, k), [r]]));
  } else if (kind === "hist" || kind === "lorenz" || kind === "cost") {
    const field = k || "downloads";
    a = a
      .filter((r) => r[field] != null)
      .sort(
        (x, y) =>
          (x[field] - y[field]) *
          (kind !== "hist" && !!mode !== (kind === "cost") ? -1 : 1),
      );
    if (kind === "cost") a.sort((x, y) => x.rank - y.rank);
    if (log) {
      caption = "非正值 " + a.filter((r) => r[field] <= 0).length + " 项不绘制";
      a = a.filter((r) => r[field] > 0);
    }
    const vals = a.map((r) => val(r, field));
    if (!mode && kind === "hist") {
      const v = vals.map((x) => (log ? Math.log10(x) : x)),
        lo = v[0],
        w = (v.at(-1) - lo || 1) / 18;
      const bins = Array.from({ length: 18 }, () => []);
      v.forEach((x, i) =>
        bins[Math.min(17, Math.floor((x - lo) / w))].push(a[i]),
      );
      let edge = (i) => (log ? 10 ** (lo + i * w) : lo + i * w);
      cats(bins.map((_, i) => Number(edge(i).toPrecision(3)).toString()));
      o.series = [
        {
          type: "bar",
          barGap: 0,
          barCategoryGap: "5%",
          data: bins.map((b) => b.length),
        },
      ];
      o.tooltip.formatter = (p) =>
        "[" +
        fmt(edge(p.dataIndex)) +
        ", " +
        fmt(edge(p.dataIndex + 1)) +
        (p.dataIndex === 17 ? "]" : ")") +
        " · " +
        p.value;
      click(chart, (p) => bins[p.dataIndex]);
    } else {
      let t = sum(a, (r) => r[field]),
        c = 0,
        m = 0;
      const points = a.map((r, i) => {
        c += r[field];
        m += r.ms;
        return kind === "hist"
          ? [vals[i], (100 * (i + 1)) / a.length]
          : kind === "cost"
            ? [mode ? i + 1 : m / 60000, (c * 100) / (t || 1)]
            : [(100 * (i + 1)) / a.length, (c * 100) / (t || 1)];
      });
      o.xAxis = axis(
        log ? "log" : "value",
        kind === "cost"
          ? mode
            ? "模块数"
            : "累计分钟"
          : kind === "lorenz"
            ? "模块占比 %"
            : title(field),
      );
      o.series = [
        {
          type: "line",
          data: points,
          symbolSize: 4,
          showAllSymbol: false,
          areaStyle: { opacity: 0.12 },
        },
      ];
      o.tooltip.trigger = "axis";
      o.tooltip.formatter = (p) =>
        p.length ? fmt(p[0].value[0]) + " → " + fmt(p[0].value[1]) + "%" : "";
      chart.getZr().on("click", (e) => {
        let pos = [e.offsetX, e.offsetY];
        if (chart.containPixel({ gridIndex: 0 }, pos)) {
          let x = chart.convertFromPixel({ gridIndex: 0 }, pos)[0];
          select(a.filter((_, i) => points[i][0] <= x));
        }
      });
      caption += " · 纵轴累计 %";
    }
  } else if (kind === "multi" || kind === "sum") {
    const keys = kind === "sum" ? k : k.split(" ");
    a = a.filter((r) => keys.some((s) => r[s] != null));
    bars(
      keys.map((s) => {
        let b = a.filter((r) => r[s] > 0);
        return [
          title(s),
          kind === "multi"
            ? measure(b)
            : sum(b, (r) => val(r, s)) / (s.startsWith("i_") ? 1000 : 1),
          b,
        ];
      }),
    );
  } else if (kind === "flow") {
    const list = ["install", "build", "test", "汇总", "非零用例", "通过"].map(
      (s, i) => [
        s,
        a.filter((r) =>
          i < 3
            ? r[s] !== "not_run"
            : i === 3
              ? r.tests != null
              : i === 4
                ? r.tests > 0
                : r.outcome === "passed",
        ),
      ],
    );
    if (mode)
      bars(
        list.map(([s, b]) => [s, measure(b), b]),
        0,
      );
    else {
      delete o.xAxis;
      delete o.yAxis;
      o.series = [
        {
          type: "funnel",
          sort: "none",
          top: 5,
          bottom: 5,
          label: { position: "inside", formatter: "{b}   {c}" },
          data: list.map(([name, b]) => ({ name, value: measure(b) })),
        },
      ];
      click(chart, (p) => list[p.dataIndex][1]);
    }
  } else if (kind === "weight") {
    a = a.filter((r) => r.downloads != null);
    const gr = pop(a, (r) => r.outcome);
    cats(["模块", "下载量"]);
    legend();
    o.series = gr.map(([name, b]) => ({
      name,
      type: "bar",
      stack: mode ? "one" : undefined,
      data: [b.length, sum(b, (r) => r.downloads)].map((v, j) =>
        ratio
          ? v
          : (100 * v) / ((j ? sum(a, (r) => r.downloads) : a.length) || 1),
      ),
    }));
    click(chart, (p) => gr[p.seriesIndex][1]);
    caption = ratio ? "原始数量 · 单位不同" : "纵轴 %";
  } else if (["co", "quality", "versions"].includes(kind)) {
    if (kind === "versions") {
      const best = many((r) => r.depends).slice(0, 10);
      let v = best.map(([s, b]) => pop(b, (r) => relations[r.id][s]));
      if (mode)
        bars(
          best.map(([s, b], i) => [s, v[i].length, b]),
          0,
        );
      else
        matrix(
          Array.from({ length: 8 }, (_, i) => "#" + (i + 1)),
          best.map((x) => x[0]),
          v.flatMap((list, j) =>
            list.slice(0, 8).map(([s, b], i) => [i, j, b.length, b, s]),
          ),
        );
    } else {
      if (kind === "co") a = a.filter((r) => r.scan === "ok");
      const ks =
        kind === "co"
          ? F
          : [
              "downloads",
              "graph",
              "package_roots",
              "build_ms",
              "tests",
              "tools",
              "impl",
              "test_ratio",
            ];
      const has = (r, k) => (kind === "co" ? r[k] > 0 : r[k] != null);
      const gr =
        kind === "co"
          ? F.map((s) => [title(s), a.filter((r) => has(r, s))])
          : pop(a, (r) => r.outcome);
      if (mode)
        bars(
          ks.map((k) => {
            let b = a.filter((r) => has(r, k));
            return [title(k), b.length, b];
          }),
          0,
        );
      else
        matrix(
          ks.map(title),
          gr.map((x) => x[0]),
          gr.flatMap(([, b], j) =>
            ks.map((k, i) => {
              let z = b.filter((r) => has(r, k));
              return [
                i,
                j,
                kind === "co"
                  ? z.length
                  : Math.round((100 * z.length) / (b.length || 1)),
                z,
              ];
            }),
          ),
        );
    }
  } else if (kind === "network") {
    let top = many((r) => r.depends).slice(0, 8);
    if (mode)
      bars(
        top.map(([s, b]) => [s, b.length, b]),
        0,
      );
    else {
      const candidates = a
        .filter((r) => top.some(([s]) => r.depends.includes(s)))
        .slice(0, 12);
      delete o.xAxis;
      delete o.yAxis;
      let links = candidates.flatMap((r) =>
        top
          .filter(([s]) => r.depends.includes(s))
          .map(([s]) => ({ source: "m" + r.id, target: "d" + s })),
      );
      o.series = [
        {
          type: "graph",
          layout: "none",
          left: "33%",
          right: "33%",
          top: 16,
          bottom: 16,
          symbolSize: 9,
          label: {
            show: true,
            color: css("text"),
            fontSize: 10,
            overflow: "truncate",
            width: chart.getWidth() * 0.29,
            formatter: (p) => p.data.name,
          },
          data: [
            ...candidates.map((r, i) => ({
              id: "m" + r.id,
              name: r.name,
              x: 0,
              y: i * 12,
              label: { position: "left" },
            })),
            ...top.map(([s], i) => ({
              id: "d" + s,
              name: s,
              x: 120,
              y: i * 18,
              itemStyle: { color: colors[1] },
            })),
          ],
          links,
          lineStyle: { color: colors[0], opacity: 0.6 },
        },
      ];
      click(chart, (p) => {
        let id = p.data.source || p.data.id;
        return id[0] === "m"
          ? [all[+id.slice(1)]]
          : a.filter((r) => r.depends.includes(id.slice(1)));
      });
    }
  } else if (kind === "water") {
    a = a.filter((r) =>
      ["install", "build", "test"].every((s) => r[s + "_delta"] != null),
    );
    const v = ["install", "build", "test"].map(
      (s) => sum(a, (r) => val(r, s + "_delta")) / (a.length || 1),
    );
    cats(["安装", "编译", "测试"]);
    o.series = [
      {
        type: "bar",
        stack: "a",
        silent: true,
        itemStyle: { opacity: 0 },
        data: v.map((_, i) =>
          mode ? 0 : v.slice(0, i).reduce((a, b) => a + b, 0),
        ),
      },
      { type: "bar", stack: "a", data: v },
    ];
    click(chart, () => a);
  } else {
    if (kind === "sets") {
      const sorted = a
        .filter((r) => r.downloads != null)
        .sort((x, y) => x.rank - y.rank);
      items = [
        ["Daily", a.filter((r) => r.daily)],
        ["Top 50", sorted.slice(0, 50)],
        ...[1000, 300, 70].map((k) => [
          "≥ " + k,
          sorted.filter((r) => r.downloads >= k),
        ]),
        ["全部", a],
      ];
      bars(
        items.map(([s, b]) => [
          s,
          !mode
            ? sum(b, (r) => r.ms) / 60000
            : mode === 1
              ? (100 * sum(b, (r) => r.downloads)) /
                (sum(a, (r) => r.downloads) || 1)
              : b.length,
          b,
        ]),
        0,
      );
    } else if (kind === "limits") {
      a = a.filter((r) => r.peak != null);
      bars(
        [32, 64, 100, 128, 256, 384, 512].map((t) => {
          let b = a.filter((r) => val(r, "peak") > t);
          return [
            t + " MiB",
            mode ? (100 * b.length) / (a.length || 1) : b.length,
            b,
          ];
        }),
        0,
      );
    } else if (kind === "budget") {
      bars(
        [1, 5, 10, 20].map((t) => {
          let v = (r) => Math.min(1000, (r.ms * t) / 100),
            b = a.filter((r) => r.scan_ms != null && r.scan_ms <= v(r));
          return [t + "%", mode ? b.length : sum(a, v) / 1000, mode ? b : a];
        }),
        0,
      );
    }
  }
  return [a.length, caption];
}
init().catch((e) => {
  $("#intro").textContent = "数据加载失败 · " + e.message;
  console.error(e);
});

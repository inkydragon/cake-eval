"use strict";
const $ = (s) => document.querySelector(s),
  el = (tag, parent, text, cls) => {
    const n = document.createElement(tag);
    if (text != null) n.textContent = text;
    if (cls) n.className = cls;
    parent.append(n);
    return n;
  },
  read = async (name) => {
    const res = await fetch(name + ".json");
    if (!res.ok) throw Error(name);
    return res.json();
  },
  fmt = (v) =>
    v == null
      ? "—"
      : typeof v === "number"
        ? v.toLocaleString("zh-CN", { maximumFractionDigits: 2 })
        : String(v),
  sum = (a, f) => a.reduce((n, r) => n + (f(r) || 0), 0),
  pct = (n, d) => (d ? fmt((100 * n) / d) + "%" : "—"),
  groups = (a, f) => {
    let m = new Map();
    for (let r of a) {
      let k = f(r) ?? "未知";
      if (!m.has(k)) m.set(k, []);
      m.get(k).push(r);
    }
    return [...m];
  },
  pop = (a, f) => groups(a, f).sort((a, b) => b[1].length - a[1].length),
  colors = [
    "#42cbb3",
    "#729dfc",
    "#ffb569",
    "#c590fd",
    "#ed7787",
    "#50bbdd",
    "#c5d96a",
    "#ad97ea",
  ],
  css = (k) =>
    getComputedStyle(document.documentElement).getPropertyValue("--" + k),
  params = new URLSearchParams(location.search),
  filters = ["q", "range", "outcome", "phase", "feature", "dep"],
  labels = {
    ms: "总耗时 ms",
    peak: "峰值 MiB",
    downloads: "周下载",
    tests: "测试数",
    impl: "实现行",
    deps: "依赖",
    logs: "日志 MiB",
    test_lines: "测试行",
    packages: "包目录",
    zip_bytes: "ZIP MiB",
    build_ms: "编译 ms",
    install_ms: "安装 ms",
    test_ms: "测试 ms",
    age_days: "发布距快照 天",
    recent: "近 90 天发布",
    budget_ms: "10% 额度 ms",
    scan_ms: "扫描 ms",
    outcome: "结论",
    module: "Module",
    phase: "失败阶段",
    owner: "所有者",
    reason: "失败原因",
    direct: "直接依赖",
    depth: "依赖深度",
    downstream: "下游",
    step: "失败步骤",
  },
  units = (k) =>
    /(_delta|_disk|_logs|_bytes|^logs$|^peak$|^uncompressed$|^output$)/.test(k)
      ? 1048576
      : 1,
  val = (r, k) => (r[k] == null ? null : r[k] / units(k)),
  title = (k) => labels[k] || k,
  quant = (v, p) => {
    let j = (v.length - 1) * p;
    return v[Math.floor(j)] + (j % 1) * (v[Math.ceil(j)] - v[Math.floor(j)]);
  };
let all = [],
  rows = [],
  selection = null,
  sort = [["downloads", -1]],
  page = 0,
  tab = 0,
  charts = [],
  extra = false,
  patterns,
  relations,
  epoch = 0;
const options = (s, list) => list.forEach((x) => s.add(new Option(x, x)));
const basePages = [
  [
    "全量概览",
    "点图查看目标，框选散点可定位高成本模块。",
    [
      [
        "周下载覆盖曲线",
        "coverage",
        "累计份额|排名长尾",
        "B · 下载榜按名称匹配，横轴为排名顺序",
      ],
      [
        "失败集中在哪一步",
        "failure",
        "热力图|堆叠柱|流向",
        "B · 仅失败目标，阶段内占比以该阶段失败数为分母",
      ],
      [
        "工作区净增量",
        "stages",
        "箱线图|分位柱|小提琴",
        "A · MiB，净增量可为负，未执行留空",
        "delta",
      ],
      [
        "高成本目标",
        "scatter",
        "散点|密度",
        "A · 阶段耗时和 × 采样峰值，虚线为 512 MiB",
        "ms",
        "peak",
      ],
    ],
  ],
];
function axis(type = "value", name = "") {
  return {
    type,
    name,
    nameLocation: "middle",
    nameGap: 26,
    axisTick: { show: false },
    axisLine: { lineStyle: { color: css("line") } },
    axisLabel: { color: css("sub"), hideOverlap: true },
    splitLine: { lineStyle: { color: css("line"), opacity: 0.6 } },
  };
}
function base() {
  return {
    animation: false,
    color: colors,
    textStyle: { color: css("sub"), fontFamily: "system-ui,sans-serif" },
    grid: { left: 9, top: 36, right: 16, bottom: 39, containLabel: true },
    tooltip: { trigger: "item", renderMode: "richText", confine: true },
    xAxis: axis(),
    yAxis: axis(),
    series: [],
  };
}
function click(chart, f) {
  chart.on("click", (p) => {
    let a = f(p);
    if (a) select(a);
  });
}
function select(a) {
  selection = a;
  page = 0;
  table();
  $("#list").scrollIntoView({ behavior: "smooth" });
}
function draw(node, spec, mode, log, ratio) {
  const [name, kind, , note, key, y] = spec,
    chart = echarts.init(node, null, { renderer: "canvas" }),
    o = base();
  charts.push(chart);
  let a = rows,
    extraNote = "",
    n = a.length;
  const use = (b) => {
      a = b;
      n = a.length;
    },
    cats = (names) => (o.xAxis = { ...axis("category"), data: names }),
    legend = () =>
      (o.legend = {
        type: "scroll",
        textStyle: { color: css("sub"), fontSize: 10 },
        itemHeight: 8,
        itemWidth: 12,
      }),
    color = (r) =>
      r.outcome === "passed"
        ? colors[0]
        : r.phase === "install"
          ? colors[2]
          : r.phase === "test"
            ? colors[4]
            : r.phase === "build"
              ? colors[3]
              : colors[1];
  if (kind === "coverage") {
    use(a.filter((r) => r.downloads != null).sort((a, b) => a.rank - b.rank));
    let t = sum(a, (r) => r.downloads),
      c = 0;
    const xy = a.map((r, i) => [
      i + 1,
      mode ? r.downloads : t ? (100 * (c += r.downloads)) / t : 0,
    ]);
    o.xAxis = axis(log ? "log" : "value", "模块数");
    o.yAxis = axis(mode && log ? "log" : "value");
    const marks = [80, 90, 95].map((p) => [
      p,
      xy.findIndex((v) => v[1] >= p) + 1,
    ]);
    extraNote = mode
      ? "零下载 " + a.filter((r) => !r.downloads).length
      : marks.map(([p, i]) => p + "% · " + (i || "—")).join("　");
    o.series = [
      {
        type: "line",
        showSymbol: false,
        areaStyle: { opacity: 0.13 },
        data: xy,
        triggerLineEvent: true,
        markLine: mode
          ? null
          : {
              silent: true,
              symbol: "none",
              label: { show: false },
              data: marks.filter((v) => v[1]).map(([p]) => ({ yAxis: p })),
            },
      },
    ];
    o.tooltip = {
      ...o.tooltip,
      trigger: "axis",
      formatter: (p) => {
        let v = p[0]?.value;
        return v
          ? a[v[0] - 1].name +
              "\n前 " +
              v[0] +
              " 项 · " +
              fmt(v[1]) +
              (mode ? " 次" : "%")
          : "";
      },
    };
    chart.getZr().on("click", (e) => {
      let pos = [e.offsetX, e.offsetY];
      if (chart.containPixel({ gridIndex: 0 }, pos))
        select(
          a.slice(
            0,
            Math.max(
              1,
              Math.round(chart.convertFromPixel({ gridIndex: 0 }, pos)[0]),
            ),
          ),
        );
    });
  } else if (kind === "failure") {
    use(a.filter((r) => r.phase));
    const stages = ["install", "build", "test"],
      reasons = pop(a, (r) => r.reason).map((x) => x[0]),
      matrix = [];
    for (let [i, k] of stages.entries()) {
      let b = a.filter((r) => r.phase === k);
      reasons.forEach((z, j) => {
        let l = b.filter((r) => r.reason === z);
        matrix.push([
          j,
          i,
          ratio ? +((100 * l.length) / (b.length || 1)).toFixed(1) : l.length,
          l,
        ]);
      });
    }
    cats(reasons);
    o.xAxis.axisLabel = {
      color: css("sub"),
      rotate: 35,
      interval: 0,
      fontSize: 10,
      width: 90,
      overflow: "truncate",
    };
    if (mode === 2) {
      delete o.xAxis;
      delete o.yAxis;
      o.series = [
        {
          type: "sankey",
          left: 6,
          right: 144,
          nodeWidth: 10,
          nodeGap: 6,
          label: { color: css("text"), fontSize: 10 },
          data: [...new Set([...a.map((r) => r.phase), ...reasons])].map(
            (name) => ({ name }),
          ),
          links: matrix
            .filter((x) => x[2])
            .map(([j, i, value]) => ({
              source: stages[i],
              target: reasons[j],
              value,
            })),
        },
      ];
      click(chart, (p) =>
        a.filter((r) =>
          p.dataType === "edge"
            ? r.phase === p.data.source && r.reason === p.data.target
            : r.phase === p.name || r.reason === p.name,
        ),
      );
    } else if (mode) {
      legend();
      o.series = stages.map((s, i) => ({
        type: "bar",
        stack: "s",
        name: s,
        data: matrix.filter((x) => x[1] === i).map((x) => x[2]),
      }));
      click(
        chart,
        (p) => matrix[p.seriesIndex * reasons.length + p.dataIndex][3],
      );
    } else {
      o.yAxis = { ...axis("category"), data: stages };
      o.visualMap = {
        show: false,
        min: 0,
        max: Math.log1p(Math.max(1, ...matrix.map((x) => x[2]))),
        inRange: { color: [css("line"), "#327781", "#40c9b2"] },
      };
      o.series = [
        {
          type: "heatmap",
          data: matrix.map((v) => [v[0], v[1], Math.log1p(v[2])]),
          label: {
            show: true,
            fontSize: 10,
            color: css("text"),
            formatter: (p) => matrix[p.dataIndex][2] || "",
          },
          itemStyle: { borderColor: css("panel"), borderWidth: 2 },
        },
      ];
      o.tooltip.formatter = (p) =>
        reasons[p.value[0]] +
        " · " +
        stages[p.value[1]] +
        "\n" +
        matrix[p.dataIndex][2] +
        (ratio ? "%" : " 项");
      click(chart, (p) => matrix[p.dataIndex][3]);
    }
  } else if (kind === "stages") {
    const keys = ["install", "build", "test"].map((s) => s + "_" + key),
      data = keys.map((k) =>
        a.filter((r) => r[k] != null).sort((x, y) => x[k] - y[k]),
      ),
      values = data.map((b, i) => b.map((r) => val(r, keys[i]))),
      q = values.map((v) =>
        v.length
          ? [0, 0.25, 0.5, 0.75, 0.9, 0.99, 1].map((p) => quant(v, p))
          : [],
      );
    n = a.filter((r) => keys.some((k) => r[k] != null)).length;
    extraNote =
      data.map((b) => b.length).join(" / ") +
      " 项" +
      (!mode ? " · 须线 min–max" : "");
    cats(["安装", "编译", "测试"]);
    o.yAxis = axis(log ? "log" : "value");
    if (mode === 0)
      o.series = [
        {
          type: "boxplot",
          data: q.map((z) => (z.length ? [z[0], z[1], z[2], z[3], z[6]] : "-")),
          itemStyle: { color: "#349e93", borderColor: colors[0] },
        },
      ];
    if (mode === 1) {
      legend();
      o.series = ["P50", "P90", "P99"].map((name, j) => ({
        name,
        type: "bar",
        data: q.map((z) => z[[2, 4, 5][j]] ?? "-"),
      }));
    }
    if (mode === 2) {
      // Normalize each kernel density independently. Counts stay in the caption.
      const shapes = values.map((v, i) => {
        if (!v.length) return [];
        const lo = q[i][0],
          hi = q[i][5],
          step = (hi - lo || 1) / 80;
        const bw = Math.max(
          step,
          ((0.9 * (q[i][3] - q[i][1])) / 1.34) * v.length ** -0.2,
        );
        const density = Array.from({ length: 81 }, (_, j) => {
          const y = lo + step * j;
          return [y, sum(v, (x) => Math.exp(-0.5 * ((x - y) / bw) ** 2))];
        });
        const max = Math.max(...density.map((d) => d[1]));
        return density.map(([y, z]) => [y, z / max]);
      });
      extraNote += " · 各组独立归一，绘到 P99，横线为中位数";
      o.series = [
        {
          type: "custom",
          encode: { x: 0, y: [1, 2] },
          data: q.flatMap((z, i) => (z.length ? [[i, z[0], z[5], z[2]]] : [])),
          renderItem: (_, api) => {
            const i = api.value(0),
              shape = shapes[i],
              w = api.size([1, 0])[0] * 0.38;
            const [cx, cy] = api.coord([i, api.value(3)]);
            const half = (sign) =>
              shape.map(([y, z]) => [cx + w * sign * z, api.coord([i, y])[1]]);
            return {
              type: "group",
              children: [
                {
                  type: "polygon",
                  shape: { points: half(1).concat(half(-1).reverse()) },
                  style: { fill: colors[i], opacity: 0.8 },
                },
                {
                  type: "line",
                  shape: { x1: cx - w / 2, x2: cx + w / 2, y1: cy, y2: cy },
                  style: { stroke: css("text"), lineWidth: 2 },
                },
              ],
            };
          },
        },
      ];
      o.tooltip.formatter = (p) =>
        ["安装", "编译", "测试"][p.value[0]] +
        " · P50 " +
        fmt(p.value[3]) +
        " · P99 " +
        fmt(p.value[2]);
    }
    click(chart, (p) => {
      let i = mode === 2 ? p.value[0] : p.dataIndex;
      return mode === 1
        ? data[i].filter((r) => val(r, keys[i]) >= p.value)
        : data[i];
    });
  } else if (kind === "scatter") {
    use(a.filter((r) => r[key] != null && r[y] != null));
    let zeros = a.filter((r) => r[key] <= 0 || r[y] <= 0).length;
    if (log) a = a.filter((r) => r[key] > 0 && r[y] > 0);
    n = a.length;
    extraNote = "纵轴 " + title(y) + (log ? " · 隐藏非正值 " + zeros : "");
    o.xAxis = axis(log ? "log" : "value", title(key));
    o.yAxis = axis(log ? "log" : "value");
    const points = a.map((r) => [val(r, key), val(r, y), r.id]);
    if (!mode) {
      const buckets = groups(a, (r) => r.phase || r.outcome);
      legend();
      o.legend.right = 98;
      o.legend.left = 0;
      o.series = buckets.map(([name, b]) => ({
        type: "scatter",
        name,
        symbolSize: 6,
        itemStyle: { color: color(b[0]), opacity: 0.6 },
        data: b.map((r) => [val(r, key), val(r, y), r.id]),
      }));
      o.brush = {
        toolbox: ["rect", "clear"],
        xAxisIndex: 0,
        throttleType: "debounce",
        throttleDelay: 180,
      };
      chart.on("brushSelected", (e) => {
        const chosen = e.batch[0].selected.flatMap((s) =>
          s.dataIndex.map((i) => buckets[s.seriesIndex][1][i]),
        );
        if (chosen.length) select(chosen);
      });
    } else {
      let bins = points.map((x) =>
        [0, 1].map((i) => (log ? Math.log10(x[i]) : x[i])),
      );
      const limits = [0, 1].map((i) => [
        Math.min(...bins.map((x) => x[i])),
        Math.max(...bins.map((x) => x[i])),
      ]);
      let cells;
      cells = groups(a, (r) =>
        [key, y]
          .map((k, i) => {
            let [l, h] = limits[i];
            return Math.floor(
              (24 * ((log ? Math.log10(val(r, k)) : val(r, k)) - l)) /
                (h - l || 1),
            );
          })
          .join(),
      );
      o.series = [
        {
          type: "scatter",
          data: cells.map(([, b]) => [
            sum(b, (r) => val(r, key)) / b.length,
            sum(b, (r) => val(r, y)) / b.length,
            b.length,
          ]),
          symbolSize: (v) => 6 + Math.log2(v[2]) * 3,
        },
      ];
      click(chart, (p) => cells[p.dataIndex][1]);
    }
    if (y === "test_lines" && points.length && o.series.length) {
      const lo = Math.min(...points.map((p) => p[0])),
        hi = Math.max(...points.map((p) => p[0]));
      o.series[0].markLine = {
        symbol: "none",
        silent: true,
        label: { show: false },
        data: [0.5, 1, 2].map((m) => [
          { coord: [lo, m * lo] },
          { coord: [hi, m * hi] },
        ]),
      };
    }
    if (y === "peak" && o.series.length)
      o.series[0].markLine = {
        symbol: "none",
        data: [{ yAxis: 512 }],
        label: { show: false },
        silent: true,
      };
    o.tooltip.formatter = (p) =>
      (mode ? p.value[2] + " 项" : all[p.value[2]].name) +
      "\n" +
      fmt(p.value[0]) +
      " × " +
      fmt(p.value[1]);
    if (!mode) click(chart, (p) => [all[p.value[2]]]);
  } else {
    [n, extraNote] = other({
      chart,
      o,
      a,
      spec,
      mode,
      log,
      ratio,
      cats,
      legend,
    });
  }
  if (n) chart.setOption(o);
  else
    chart.setOption({
      title: {
        text: "当前筛选无可用数据",
        left: "center",
        top: "middle",
        textStyle: { color: css("sub"), fontSize: 13 },
      },
    });
  return (
    "有效 " +
    fmt(n) +
    " / " +
    fmt(rows.length) +
    " · " +
    note +
    (extraNote ? "　" + extraNote : "")
  );
}
function put(k, v) {
  if (v) params.set(k, v);
  else params.delete(k);
  history.replaceState(null, "", "?" + params);
}
function render() {
  charts.forEach((c) => c.dispose());
  charts = [];
  $("#charts").replaceChildren();
  let [name, desc, specs] = basePages[tab];
  $("h1").textContent = name;
  $("#intro").textContent = desc;
  const known = rows.filter((r) => r.downloads != null),
    passed = rows.filter((r) => r.outcome === "passed");
  $("#kpi").replaceChildren();
  for (const [k, v, d] of [
    ["评测模块", fmt(rows.length), "共 " + fmt(all.length) + " 个目标"],
    [
      "模块通过率",
      pct(passed.length, rows.length),
      fmt(passed.length) + " 个通过",
    ],
    [
      "周下载量",
      fmt(sum(known, (r) => r.downloads)),
      fmt(known.length) + " 个匹配",
    ],
    [
      "阶段累计耗时",
      fmt(sum(rows, (r) => r.ms) / 60000) + " min",
      "不含批次间隔",
    ],
  ]) {
    const div = el("div", $("#kpi"), null, "metric");
    el("small", div, k);
    el("b", div, v);
    el("small", div, d);
  }
  specs.forEach((spec, i) => {
    const key = "g" + tab + "_" + i,
      types = spec[2].split("|"),
      pair = $("#pair").checked,
      mode = Math.max(0, types.indexOf(params.get(key)));
    const fig = el("figure", $("#charts"), null, pair ? "wide" : ""),
      head = el("div", fig, null, "toolbar");
    el("h2", head, spec[0]);
    const sel = el("select", head);
    options(sel, types);
    sel.selectedIndex = mode;
    sel.ariaLabel = spec[0];
    sel.onchange = () => {
      put(key, sel.value);
      render();
    };
    const toggle = (k, n) => {
      const b = el("button", head, n);
      b.onclick = () => {
        put(key + k, params.has(key + k) ? "" : 1);
        render();
      };
    };
    const log = params.has(key + "l"),
      ratio = params.has(key + "r");
    if (["scatter", "coverage", "hist"].includes(spec[1]))
      toggle("l", log ? "对数" : "线性");
    if (["failure", "cat", "flow", "multi", "weight"].includes(spec[1]))
      toggle("r", ratio !== (spec[1] === "weight") ? "占比" : "数量");
    const group = el("div", fig, null, pair ? "dual" : "");
    const sources = {
      coverage: "下载榜",
      failure: "阶段记录",
      scatter: "关联指标",
      stages: "阶段记录",
      versions: "锁文件",
      network: "锁文件",
      flow: "结果文件",
      quality: "证据清点",
      budget: "阶段 × 扫描",
      sets: "榜单 × 结果",
      limits: "采样峰值",
    };
    const origin =
      sources[spec[1]] ||
      [
        "结果 × 下载榜",
        "注册表快照",
        "结果与命令",
        "阶段记录",
        "阶段与日志",
        "归档扫描",
        "源码 × 测试",
        "锁与依赖图",
        "词法与清单",
        "历史结果",
        "证据清点",
      ][tab];
    for (let j of pair ? [mode, (mode + 1) % types.length] : [mode]) {
      const cell = el("div", group);
      if (pair) el("small", cell, types[j]);
      const node = el("div", cell, null, "plot");
      let caption = draw(node, spec, j, log, ratio);
      el("figcaption", cell, origin + " · " + caption);
      const b = el("button", head, pair ? types[j] + " ↓" : "PNG");
      b.title = "保存图形";
      b.onclick = () => {
        let link = document.createElement("a");
        link.download = spec[0] + types[j] + ".png";
        link.href = echarts
          .getInstanceByDom(node)
          .getDataURL({ pixelRatio: 2, backgroundColor: css("panel") });
        link.click();
      };
    }
  });
  table();
}
function order(a, b) {
  for (let [k, d] of sort) {
    if (a[k] == null && b[k] == null) continue;
    if (a[k] == null) return 1;
    if (b[k] == null) return -1;
    if (a[k] !== b[k]) return (a[k] < b[k] ? -1 : 1) * d;
  }
  return a.id - b.id;
}
function table() {
  const list = [...(selection ?? rows)].sort(order),
    total = Math.max(1, Math.ceil(list.length / 20));
  page = Math.max(0, Math.min(page, total - 1));
  $("#count").textContent =
    (selection ? "图选 " : "目标明细 ") + fmt(list.length);
  $("#clear").hidden = !selection;
  $(".pager span").textContent = page + 1 + " / " + total;
  $("thead").replaceChildren();
  $("tbody").replaceChildren();
  const cols = [
    ...new Set([
      "module",
      "outcome",
      "downloads",
      "ms",
      "peak",
      "tests",
      "deps",
      "impl",
      ...basePages[tab][2].flatMap((s) =>
        s
          .slice(4)
          .filter(
            (k) =>
              typeof k === "string" &&
              all.some((r) => typeof r[k] === "number"),
          ),
      ),
    ]),
  ];
  const h = el("tr", $("thead"));
  for (let k of cols) {
    const i = sort.findIndex((s) => s[0] === k),
      th = el(
        "th",
        h,
        title(k) + (i < 0 ? "" : (sort[i][1] === 1 ? " ↑" : " ↓") + (i + 1)),
      );
    th.onclick = (e) => {
      sort = [
        ...(e.shiftKey ? sort.filter((s) => s[0] !== k) : []),
        [k, i < 0 ? -1 : -sort[i][1]],
      ];
      page = 0;
      table();
    };
  }
  for (let r of list.slice(page * 20, page * 20 + 20)) {
    let tr = el("tr", $("tbody"));
    tr.onclick = () => detail(r);
    for (let k of cols)
      el("td", tr, fmt(typeof r[k] === "number" ? val(r, k) : r[k]));
  }
  $("#csv").onclick = async () => {
    await metrics();
    const fields = Object.keys(all[0]),
      csv = (v) => {
        let s = String(v ?? "");
        if (typeof v !== "number" && /^[\s]*[=+@-]/.test(s)) s = "'" + s;
        return '"' + s.replaceAll('"', '""') + '"';
      };
    const text = [fields, ...list.map((r) => fields.map((k) => r[k]))]
      .map((x) => x.map(csv).join(","))
      .join("\r\n");
    const l = document.createElement("a");
    l.download = "allcakes-" + list.length + ".csv";
    l.href = URL.createObjectURL(
      new Blob(["\uFEFF", text], { type: "text/csv" }),
    );
    l.click();
    setTimeout(() => URL.revokeObjectURL(l.href), 1000);
  };
}
async function detail(r) {
  const x = (await read("chunk-" + Math.floor(r.id / 40)))[r.id % 40],
    t = x.target;
  const a = $("article");
  a.replaceChildren();
  el("h2", a, t.module);
  el(
    "p",
    a,
    t.outcome + "　·　" + (t.reason || "无失败原因") + "　" + (t.subject || ""),
  );
  el(
    "small",
    a,
    t.source.replace("recovered", "report") +
      "/raw/targets/" +
      t.local_id +
      "/　·　SHA-256 " +
      t.checksum,
  );
  const table = el("table", el("div", a, null, "scroll"));
  for (let line of [
    ["阶段", "状态", "ms", "结束 MiB", "净增 MiB", "日志 KiB"],
    ...["install", "build", "test"].map((k) => [
      k,
      t[k],
      t[k + "_ms"],
      val(t, k + "_disk"),
      val(t, k + "_delta"),
      t[k + "_logs"] == null ? null : t[k + "_logs"] / 1024,
    ]),
  ]) {
    const tr = el("tr", table);
    line.forEach((v) => el("td", tr, fmt(v)));
  }
  for (let [label, content] of [
    [
      "用例与诊断",
      {
        total: t.tests,
        passed: t.cases_passed,
        failed: t.cases_failed,
        skipped: t.cases_skipped,
        unsupported: t.cases_unsupported,
        codes: x.evidence.codes,
      },
    ],
    ["子步骤 · 状态与耗时 ms", x.evidence.steps],
    ["锁定依赖与局部关系", x.graph],
    ["源码与词法候选", x.scan],
    [
      "命令 · 编号、阶段、步骤、程序、ms、退出码、留存字节、截断",
      x.evidence.commands,
    ],
    ["错误症状", x.evidence.symptoms],
    [
      "任务及产物路径样例",
      {
        tasks: x.evidence.tasks,
        artifacts: x.evidence.artifacts,
        paths: x.evidence.artifact_examples,
      },
    ],
    ["命令事件 · 时间戳 ms", x.evidence.timeline],
    ["全部指标", t],
  ]) {
    const item = el("details", a);
    el("summary", item, label);
    el("pre", item, JSON.stringify(content, null, 2));
  }
  $("dialog").showModal();
  $("dialog").scrollTop = 0;
}
async function columns(key) {
  let d = await read(key);
  d.rows.forEach((line, i) => {
    all[i] ??= {};
    d.keys.forEach((k, j) => (all[i][k] = line[j]));
  });
}
async function metrics() {
  if (!extra) extra = columns("metrics");
  await extra;
}
async function activate(t) {
  let code = ++epoch;
  put("tab", t);
  document
    .querySelectorAll("nav button")
    .forEach((b, i) => b.classList.toggle("active", i === t));
  if (t) await metrics();
  if ([2, 7, 8].includes(t)) patterns ??= await read("patterns");
  if (t === 7) relations ??= await read("relations");
  if (code !== epoch) return;
  tab = t;
  filter();
}
function filter() {
  selection = null;
  page = 0;
  let [q, b, o, p, k, d] = filters.map((k) => $("#" + k).value);
  rows = all.filter(
    (r) =>
      (!q || r.module.toLowerCase().includes(q.toLowerCase())) &&
      (!o || r.outcome === o) &&
      (!p || r.phase === p) &&
      (!k || r[k] > 0) &&
      (!d ||
        r.depends.some((s) => s.toLowerCase().includes(d.toLowerCase()))) &&
      (!b ||
        (b === "daily"
          ? r.daily
          : b === "na"
            ? r.downloads == null
            : b === "0"
              ? r.downloads === 0
              : r.downloads >= +b)),
  );
  render();
}
async function init() {
  await columns("index");
  options($("#outcome"), [...new Set(all.map((r) => r.outcome))]);
  options(
    $("#feature"),
    Object.keys(all[0]).filter((k) => k.startsWith("lex_")),
  );
  let timer;
  filters.forEach((k) => {
    let s = $("#" + k);
    s.value = params.get(k) || "";
    s.oninput = () => {
      put(k, s.value);
      clearTimeout(timer);
      timer = setTimeout(filter, 160);
    };
  });
  $("#reset").onclick = () => {
    filters.forEach((k) => {
      $("#" + k).value = "";
      put(k, "");
    });
    filter();
  };
  $("#prev").onclick = () => {
    page--;
    table();
  };
  $("#next").onclick = () => {
    page++;
    table();
  };
  $("#clear").onclick = () => {
    selection = null;
    page = 0;
    table();
  };
  $("#close").onclick = () => $("dialog").close();
  $("#theme").onclick = () => {
    put("light", document.documentElement.classList.toggle("light") ? 1 : "");
    render();
  };
  document.documentElement.classList.toggle("light", params.has("light"));
  $("#pair").checked = params.has("pair");
  $("#pair").onchange = (e) => {
    put("pair", e.target.checked ? 1 : "");
    render();
  };
  basePages.forEach(([n], i) => {
    let b = el("button", $("nav"));
    el("b", b, String(i + 1).padStart(2, "0"));
    el("span", b, n);
    b.onclick = () => {
      window.scrollTo(0, 0);
      activate(i);
    };
  });
  window.onresize = () => charts.forEach((c) => c.resize());
  await activate(basePages[+params.get("tab")] ? +params.get("tab") : 0);
}

///|
let styles =
  #|*{box-sizing:border-box}
  #|body{margin:0;background:#f4f6f9;color:#162540;font:14px/1.55 system-ui,"Noto Sans CJK SC",sans-serif}
  #|header,section,aside{display:flex;align-items:center;justify-content:space-between}
  #|header{background:#14243e;color:#cad8e9;padding:16px max(5%,calc(50% - 620px));font:14px monospace}
  #|strong{font:700 21px system-ui;letter-spacing:-.6px;color:white}
  #|i{display:inline-block;width:22px;height:5px;transform:skew(-18deg);background:#59dec4;box-shadow:0 7px #59dec4,0 -7px #59dec4;margin:0 12px 5px 3px}
  #|main{width:90%;max-width:1240px;margin:auto}
  #|section{margin:34px 0 26px;gap:12px;flex-wrap:wrap}
  #|h1{font-size:30px;line-height:1.3;margin:6px 0}
  #|small{font-size:13px;color:#087467;font-weight:700}
  #|time,footer,section pre{color:#546681}
  #|pre,code,.mono,time,th[scope]{font:13px/1.7 ui-monospace,monospace;overflow-wrap:anywhere;white-space:pre-wrap}
  #|aside,article{background:white;border:1px solid #dce3ed;border-radius:12px;overflow:hidden}
  #|aside{padding:22px 0;display:grid;grid-template-columns:repeat(6,1fr)}
  #|aside div{padding:0 20%;color:#56647c;border-left:1px solid #e3e9f0;font-size:13px}
  #|aside div:first-child{border:0}
  #|b{display:block;font-size:30px;font-weight:600;color:var(--ink,#162540);font-variant-numeric:tabular-nums}
  #|h2{margin:32px 0 15px;font-size:19px}
  #|table{width:100%;border-collapse:collapse;text-align:left;table-layout:fixed}
  #|thead{background:#eaf0f6;color:#51627c;font-size:13px}
  #|th,td{padding:15px 12px;vertical-align:top}
  #|th:first-child{width:17%;padding-left:20px}
  #|th:nth-child(2),th:nth-child(3),th:nth-child(5){width:9%}
  #|th:nth-child(4){width:14%}th:nth-child(6){width:13%}
  #|th[scope]{font-weight:bold}
  #|tbody tr{border-top:1px solid #e5eaf1}
  #|tbody tr:hover{background:#fafcfe}
  #|.tag{display:inline-block;font-size:12px;font-weight:600;color:var(--ink,#55657c);background:var(--bg,#edf1f6);border-radius:5px;padding:3px 8px}
  #|.passed{--ink:#08715a;--bg:#def6ec}.failed{--ink:#b7323e;--bg:#ffe9e9}
  #|.skipped,.no_tests{--ink:#8a5500;--bg:#fff2d5}.unknown{--ink:#6247a2;--bg:#f1ecff}
  #|summary,a{color:#2259a5;cursor:pointer;overflow-wrap:anywhere;font-size:13px}
  #|summary:hover{text-decoration:underline}details[open] summary{margin-bottom:12px}
  #|h4{margin:12px 0 0;font-size:13px}details pre{padding:10px;border-radius:6px;background:#edf2f8;font-size:12px}
  #|footer{padding:18px 0 40px;font-size:13px}
  #|@media(max-width:1000px){
  #|aside{grid-template-columns:repeat(3,1fr);row-gap:16px}aside div:nth-child(4){border:0}
  #|thead{display:none}table,tbody{display:block}tbody tr{display:grid;grid-template-columns:1fr 1fr;padding:12px}
  #|th:first-child,td:last-child{grid-column:1/-1;width:100%;padding:6px}
  #|td{padding:5px 6px;min-width:0}td:nth-child(6){grid-row:2;grid-column:1/-1}
  #|td:nth-child(2):before{content:"编译　"}td:nth-child(3):before{content:"测试　"}
  #|td:nth-child(4):before{content:"通过 / 失败 / 跳过";display:block;font-size:11px}
  #|td:nth-child(5):before{content:"耗时";display:block;font-size:11px}
  #|section pre{max-width:100%;font-size:11px}header{font-size:11px}aside div{padding:0 12%}}

///|
let styles =
  #|:root{color-scheme:dark;--bg:#0d1119;--surface:#151c27;--line:#293344;--hint:#a1b0c6;--ink:#edf3ff;--mint:#63e2c0;--red:#ff9296;--blue:#98beff}
  #|*{box-sizing:border-box}
  #|[hidden]{display:none!important}
  #|body{margin:0;background:var(--bg);color:var(--ink);font:14px/1.55 system-ui,"Noto Sans CJK SC",sans-serif}
  #|header{background:#121923;border-bottom:1px solid var(--line)}
  #|header div,main{width:min(1160px,92%);margin:auto}
  #|header div,.intro,.note,form,h4{display:flex;align-items:center;gap:12px;flex-wrap:wrap}
  #|header div{min-height:62px;color:var(--hint);gap:24px}
  #|strong{font-size:21px;letter-spacing:-.7px;color:var(--ink)}
  #|strong i{display:inline-block;width:21px;height:4px;transform:skew(-24deg);background:var(--mint);box-shadow:0 7px var(--mint),0 -7px var(--mint);margin:0 12px 5px 4px}
  #|time,output,h4 a{margin-left:auto}
  #|.intro,.note{justify-content:space-between}
  #|.intro{margin:28px 0 20px}
  #|h1,h2,h4,p{margin:0}
  #|h1{font-size:29px;letter-spacing:.02em}
  #|h2{font-size:19px;margin:28px 0 12px}
  #|h4{font-size:14px;margin:16px 0 8px}
  #|h4 code{color:var(--hint);font-weight:400}
  #|.intro p{color:var(--mint);margin-top:4px}
  #|.tool,code,pre,time,.num,output,tbody button{font:13px/1.6 ui-monospace,Consolas,monospace}
  #|.tool{max-width:100%;color:var(--hint)}
  #|pre{margin:0;padding:12px 16px;background:#0b1018;border-radius:6px;white-space:pre-wrap;overflow-wrap:anywhere;max-height:19rem;overflow:auto}
  #|code,summary,button{overflow-wrap:anywhere}
  #|.panel{background:var(--surface);border:1px solid var(--line);border-radius:10px;overflow:hidden}
  #|aside{display:grid;grid-template-columns:repeat(9,1fr);padding:20px 0}
  #|aside div{padding-left:18%;border-left:1px solid var(--line);font-size:13px}
  #|aside div:first-child{border:0}
  #|aside b{display:block;font:600 29px/1.3 ui-monospace,monospace;margin-top:6px}
  #|.bar,.flow{display:flex;gap:4px}
  #|.bar i{height:5px;background:currentColor}
  #|.passed{color:var(--mint)}.failed{color:var(--red)}.unknown{color:#ffcf79}
  #|.resources{color:#ffb86c}.unsupported_backend{color:#94baff}.environment_error{color:#efa5dc}
  #|.skipped{color:#bcaee5}.no_tests{color:#b1c6dc}.not_run{color:var(--hint)}
  #|.note,.legend,footer,small,output{color:var(--hint);font-size:13px}
  #|.note{margin:12px 0 5px}
  #|.legend p{max-width:72ch;padding-top:6px}
  #|summary,button,select{cursor:pointer}
  #|summary::marker{color:var(--hint)}
  #|:focus-visible{outline:2px solid var(--mint);outline-offset:2px}
  #|h2 small,.failures small{display:inline-block;padding:0 8px;border:1px solid #364255;border-radius:20px;vertical-align:2px}
  #|.failures details+details,tbody{border-top:1px solid var(--line)}
  #|.failures summary{padding:9px 18px;font-weight:600;color:var(--red)}
  #|.failures a{display:grid;grid-template-columns:28% 82px 1fr 16px;align-items:baseline;padding:5px 18px 11px 36px;gap:10px}
  #|.failures code{color:#d1dbea;white-space:nowrap;text-overflow:ellipsis;overflow:hidden}
  #|.failures b{overflow-wrap:anywhere;font:500 14px ui-monospace,monospace}
  #|.failures a>span{font-size:13px;color:var(--hint)}
  #|.panel p{padding:18px}
  #|a,tbody button{color:var(--blue);text-decoration:none}
  #|a:hover,button:hover,summary:hover{color:var(--mint)}
  #|form{margin:0 0 14px;gap:8px}
  #|select,input,button{border:1px solid #39465b;border-radius:6px;padding:8px 12px;color:var(--ink);font:inherit;background:var(--surface);min-height:36px}
  #|input{width:min(310px,100%)}
  #|input::placeholder{color:var(--hint)}
  #|table{border-collapse:collapse;width:100%;text-align:left;table-layout:fixed}
  #|th,td{padding:13px 16px;font-weight:400}
  #|thead{background:#1b2533;color:#c3cfe0;font-size:13px}
  #|thead th:first-child{width:31%}thead th:nth-child(2){width:29%}thead th:nth-child(3){width:16%}thead th:nth-child(4){width:11%}
  #|tbody{scroll-margin-top:12px}
  #|tbody:hover,.failures a:hover,tbody:target{background:#1a2534}
  #|tbody button{font-weight:600;padding:0;background:none;border:0;text-align:left;min-height:0}
  #|tbody button::before{content:'▸';display:inline-block;width:16px;color:var(--hint)}
  #|tbody button[aria-expanded=true]::before{content:'▾'}
  #|.meta{display:block;overflow-wrap:anywhere;margin-left:16px;font:12px/1.7 ui-monospace,monospace}
  #|.flow{flex-wrap:wrap;gap:6px 12px}
  #|.step{position:relative;white-space:nowrap;font-size:13px;cursor:help}
  #|.step+.step::before{content:"";position:absolute;right:calc(100% + 3px);top:50%;width:6px;border-top:1px solid #63738a}
  #|.step:focus-visible{outline:1px solid currentColor;outline-offset:2px}
  #|.step:hover::after,:where(.table:not(:has(.step:hover))) .step:focus-visible::after{content:attr(data-status);position:absolute;z-index:2;bottom:calc(100% + 5px);left:50%;transform:translateX(-50%);background:#080d15;border:1px solid #405069;box-shadow:0 3px 10px #0005;border-radius:5px;padding:4px 8px;font-size:12px;pointer-events:none}
  #|.compact{display:inline-block;font-size:13px;margin:2px 16px 2px 0}
  #|.evidence{background:#111722}
  #|.evidence td{padding:18px 24px}
  #|.tag,.chip{border-radius:5px;font:600 12px/1.5 system-ui,sans-serif;display:inline-block;padding:3px 8px;background:color-mix(in srgb,currentColor 10%,transparent)}
  #|.chip{font-size:11px;color:#b3c1d4;background:#273244;margin-right:8px;padding:1px 6px}
  #|footer{text-align:center;padding:32px 0}
  #|@media(max-width:920px){
  #|  .table{overflow:auto}table{min-width:875px}
  #|  .failures a{grid-template-columns:1fr auto;padding-left:22px}
  #|  .failures code{white-space:normal}
  #|  aside{grid-template-columns:repeat(3,1fr);row-gap:16px}
  #|  aside div:nth-child(3n+1){border:0}
  #|}
  #|@media(max-width:600px){
  #|  header div{padding:10px 0;gap:4px 18px}time{width:100%}
  #|  .intro{margin-top:18px}.note{gap:4px}input{width:100%}
  #|  select,form button{padding:6px}output{width:100%}
  #|  table,tbody,th,td{display:block;min-width:0;width:100%}
  #|  thead{display:none}tr{display:grid;grid-template-columns:1fr auto auto;align-items:center;padding:12px}
  #|  th,td,.evidence td{padding:5px 0}
  #|  .step:first-child::after{left:0;transform:none}
  #|  th,td:nth-child(2),.evidence td{grid-column:1/-1}
  #|  td:nth-child(3)::before{content:'通过 / 失败 / 跳过';display:block;color:var(--hint);font-size:11px}
  #|  td:last-child{padding-left:12px}
  #|  .evidence{grid-template-columns:minmax(0,1fr)}
  #|  pre{padding:10px}
  #|}

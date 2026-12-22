///|
/// Published rows embed inert JSON. Build each detail tree once on first open.
let interactions =
  #|const form = document.querySelector('form');
  #|const [source, status] = form.querySelectorAll('select');
  #|const search = form.querySelector('input');
  #|const rows = [...document.querySelectorAll('tbody')];
  #|function element(tag, text, cls) {
  #|  const node = document.createElement(tag);
  #|  if (text) node.textContent = text;
  #|  if (cls) node.className = cls;
  #|  return node;
  #|}
  #|function detail(s) {
  #|  const section = element('section');
  #|  const heading = element('h4');
  #|  heading.append(element('span', s.title, s.color));
  #|  if (s.metrics) heading.append(element('code', s.metrics));
  #|  if (s.log) {
  #|    const link = element('a', '查看日志 ↗');
  #|    link.href = s.log;
  #|    heading.append(link);
  #|  }
  #|  section.append(heading);
  #|  for (const step of s.steps || []) {
  #|    if (typeof step === 'string') {
  #|      section.append(element('span', step, 'compact passed'));
  #|    } else {
  #|      const sub = element('div', '', 'substage');
  #|      sub.append(detail(step));
  #|      section.append(sub);
  #|    }
  #|  }
  #|  if (s.reason) section.append(element('div', s.reason, 'reason'));
  #|  if (s.text) section.append(element('pre', s.text));
  #|  return section;
  #|}
  #|function expand(row, open) {
  #|  const evidence = row.querySelector('.evidence');
  #|  if (open) {
  #|    const data = evidence.querySelector('script[type="application/json"]');
  #|    if (data) data.replaceWith(...JSON.parse(data.textContent).map(detail));
  #|  }
  #|  row.querySelector('button').setAttribute('aria-expanded', String(open));
  #|  evidence.hidden = !open;
  #|}
  #|function filter() {
  #|  const q = search.value.trim().toLowerCase();
  #|  let visible = 0;
  #|  for (const row of rows) {
  #|    const d = row.dataset;
  #|    row.hidden = !d.name.toLowerCase().includes(q) ||
  #|      (source.value && source.value !== d.origin) ||
  #|      (status.value && status.value !== d.status);
  #|    if (!row.hidden) visible++;
  #|  }
  #|  form.querySelector('output').textContent = '匹配 ' + visible + ' / ' + rows.length;
  #|  document.getElementById('empty').hidden = visible > 0;
  #|}
  #|for (const row of rows) {
  #|  expand(row, false);
  #|  row.querySelector('button').onclick = () => expand(row, row.querySelector('.evidence').hidden);
  #|}
  #|form.hidden = rows.length === 0;
  #|form.oninput = filter;
  #|form.onsubmit = e => e.preventDefault();
  #|form.onreset = () => queueMicrotask(filter);
  #|filter();
  #|function reveal(id) {
  #|  const row = document.getElementById(id);
  #|  if (!row || !rows.includes(row)) return;
  #|  if (row.hidden) { form.reset(); filter(); }
  #|  expand(row, true);
  #|  row.querySelector('button').focus({preventScroll:true});
  #|  row.scrollIntoView({block:'start'});
  #|}
  #|document.querySelectorAll('.failures a').forEach(a => {
  #|  a.onclick = () => reveal(a.hash.slice(1));
  #|});
  #|reveal(location.hash.slice(1));

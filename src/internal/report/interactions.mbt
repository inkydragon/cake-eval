///|
/// All evidence is in the HTML. No JSON, external assets or network needed.
let interactions =
  #|const form = document.querySelector('form');
  #|const [source, status] = form.querySelectorAll('select');
  #|const search = form.querySelector('input');
  #|const rows = [...document.querySelectorAll('tbody')];
  #|function expand(row, open) {
  #|  row.querySelector('button').setAttribute('aria-expanded', String(open));
  #|  row.querySelector('.evidence').hidden = !open;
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

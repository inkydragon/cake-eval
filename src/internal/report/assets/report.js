'use strict';
const cache = new Map();
function chunk(number) {
  if (!Number.isSafeInteger(number) || number < 0) throw Error('Invalid chunk');
  if (!cache.has(number)) {
    const path = 'details/' + String(number).padStart(3, '0') + '.json';
    const request = read(path).then(records => {
      const items = new Map();
      for (const record of records) {
        if (!Array.isArray(record.stages) || items.has(record.id)) throw Error(path);
        items.set(record.id, record);
      }
      return items;
    }).catch(error => {
      cache.delete(number);
      throw error;
    });
    cache.set(number, request);
  }
  return cache.get(number);
}

// The format-3 columns are written by Stage::record in projection.mbt.
function stageView(record, nested, outcome) {
  const [name, status, ms, exit, passed, reason, subject, text, log, , , , steps] = record;
  const state = name === 'test' && ['skipped','no_tests'].includes(outcome) ? outcome : status;
  const caption = label(name) + ' · ' + label(state);
  const metrics = [];
  if (ms != null) metrics.push(ms + ' ms');
  if (passed) metrics.push(passed + ' 项任务通过');
  if (nested && state === 'passed' && !exit && !text && !reason && !log && !steps.length) {
    return el('span', [caption, ...metrics].join(' · '), 'compact passed');
  }
  if (exit != null) metrics.unshift('exit ' + exit);
  const section = el('section', null, nested ? 'substage' : '');
  const heading = el('h4');
  heading.append(el('span', caption, state));
  if (metrics.length) heading.append(el('code', metrics.join(' · ')));
  if (log && /^logs\/[0-9]+(?:-[0-9]+)+\.log$/.test(log)) {
    const link = el('a', '查看日志 ↗');
    link.href = './' + log;
    heading.append(link);
  }
  section.append(heading);
  for (const step of steps) section.append(stageView(step, true, outcome));
  if (reason) section.append(el('div', ['原因', label(reason), subject].filter(Boolean).join(' · '), 'reason'));
  if (text) section.append(el('pre', text));
  return section;
}
async function showDetails(cell, target) {
  cell.textContent = '正在加载详情…';
  try {
    const records = await chunk(target.detail_chunk);
    const record = records.get(target.id);
    cell.replaceChildren(el('code', record.path),
      ...record.stages.map(s => stageView(s, false, target.outcome)));
  } catch {
    cache.delete(target.detail_chunk);
    retry(cell, '详情加载失败。', () => showDetails(cell, target));
  }
}

function display(target) {
  const node = el('span');
  if (target.origin !== 'community') node.append(el('span', label(target.origin), 'chip'));
  node.append(target.name);
  return node;
}
function failureStage(f) {
  return f ? [f.stage, f.step].filter(Boolean).map(label).join(' / ') : '未定位';
}
function flow(target, prepared) {
  const box = el('div', null, 'flow');
  for (const name of ['install','build','test']) {
    const f = target.failure?.stage === name ? target.failure : null;
    const status = name === 'test' && ['no_tests','skipped'].includes(target.outcome)
      ? target.outcome : target.stages[name] || 'not_run';
    const step = name === 'test' && ['prebuild','compile'].includes(f?.step)
      ? 'test_' + f.step : f?.step || name;
    let hint = label(status);
    if (f) hint = [f.step && failureStage(f), hint, label(f.reason), f.subject].filter(Boolean).join(' · ');
    if (name === 'install' && status === 'not_run' && target.scope === 'package') hint = '本地样例，无需安装';
    if (name === 'install' && status === 'passed' && target.requested == null && prepared) hint = '已预先准备';
    const item = el('span', label(step), 'step ' + status);
    item.tabIndex = 0;
    item.dataset.status = hint;
    item.setAttribute('role','img');
    item.setAttribute('aria-label', item.textContent + ' · ' + hint);
    box.append(item);
  }
  return box;
}
function row(target, prepared) {
  const body = el('tbody');
  body.id = 'target-' + target.id;
  const tr = el('tr');
  const th = el('th');
  th.scope = 'row';
  const toggle = el('button');
  toggle.append(display(target));
  let version = target.version ? 'v' + target.version : '';
  if (target.requested != null) {
    version = target.requested ? '指定 v' + target.requested + (version ? '' : ' · 未解析')
      : '自动 → ' + (version || '未解析');
  }
  th.append(toggle, el('small', (target.scope === 'module' ? 'Module' : 'Package') + '　' + version, 'meta'));
  const stages = el('td');
  stages.append(flow(target, prepared));
  const t = target.tests;
  const tests = el('td', t ? [t.passed,t.failed,t.skipped].join(' / ') : '—', 'num');
  if (t?.unsupported) tests.append(el('small', t.unsupported + ' 不支持', 'meta'));
  const badge = el('td');
  badge.append(el('span', label(target.outcome), 'tag ' + target.category));
  tr.append(th, stages, tests, el('td', target.elapsed_ms == null ? '—' : target.elapsed_ms + ' ms', 'num'), badge);
  const details = el('tr', null, 'evidence');
  const cell = el('td');
  cell.colSpan = 5;
  details.id = 'details-' + target.id;
  details.hidden = true;
  details.append(cell);
  toggle.setAttribute('aria-controls', details.id);
  toggle.setAttribute('aria-expanded','false');
  toggle.onclick = () => {
    details.hidden = !details.hidden;
    toggle.setAttribute('aria-expanded', String(!details.hidden));
    if (!details.hidden && !cell.hasChildNodes()) showDetails(cell, target);
  };
  body.append(tr, details);
  return body;
}
function overview(m) {
  document.title = 'CakeEval · ' + m.name;
  $('time').textContent = utc(m.started_ms);
  $('#backend').textContent = 'MoonBit　/　' + m.backend;
  $('h1').textContent = m.name + ' · 评测报告';
  $('.intro p').textContent = m.context;
  $('.tool summary').textContent = m.toolchain.split('\n')[0];
  $('.tool pre').textContent = m.toolchain + (m.archive_ms == null ? '' :
    '\n归档与校验 ' + m.archive_ms + ' ms · 解压 ' + m.unpack_ms + ' ms · 构建工具 ' + m.bootstrap_ms + ' ms');
  for (const key of ['total', ...categories]) {
    const stat = el('div', key === 'total' ? '评测目标' : label(key), key);
    stat.append(el('b', key === 'total' ? m.total : m.counts[key] || 0));
    $('aside').append(stat);
  }
  distribution($('.bar'), m.counts);
  const times = [['评测',m.elapsed_ms],['准备',m.preparation_ms],['真实模块',m.community_ms]]
    .filter(([,ms]) => ms != null).map(([title,ms]) => title + ' ' + ms + ' ms');
  $('#summary').append(el('span',m.headline), el('span',times.join(' · ')));
  if (!m.complete) {
    $('#stop').hidden = false;
    $('#stop').textContent = '评测已中止，仅展示已记录目标 · ' + m.termination;
  }
  $('#scope').textContent = '汇总统计包含全部评测目标，详情仅展示异常目标。' +
    (m.real ? '真实模块通过 ' + m.real_passed + '/' + m.real + '。' : '') +
    (m.synthetic ? '合成样例 ' + m.synthetic + '。' : '');
  $('h2 small').textContent = m.issues;
}
function results(targets, prepared) {
  $('form').hidden = true;
  $('.failures').hidden = true;
  $('h2').hidden = true;
  $('#empty').hidden = targets.length > 0;
  $('#empty').textContent = '本次没有异常目标';
  for (const target of targets) $('table').append(row(target, prepared));
}
load($('#loading'), async () => {
  const [meta, list] = await Promise.all([read('metadata.json'),read('targets.json')]);
  if (meta.format !== 3 || list.format !== 3 || !Array.isArray(list.targets) ||
      list.targets.length !== meta.issues) throw Error('Invalid report');
  overview(meta);
  results(list.targets, meta.preparation_ms != null);
  $('#loading').hidden = true;
  $('#content').hidden = false;
});

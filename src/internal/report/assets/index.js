'use strict';
function card(m, latest) {
  const article = el('article', null, latest ? 'panel latest' : 'panel history');
  const identity = el('div', null, 'identity');
  const title = el('div');
  const link = el('a', m.name + ' ↗');
  if (!/^[0-9TZ-]+-[A-Za-z0-9_-]+$/.test(m.id) || m.format !== 3) throw Error('Invalid report');
  link.href = 'reports/' + m.id + '/index.html';
  title.append(link);
  if (!m.complete) title.append(el('span', '已中止 · 部分结果', 'tag failed'));
  identity.append(title, el('time', utc(m.started_ms)));
  const metrics = el('div', null, 'metrics');
  const rate = m.real ? (m.real_passed * 100 / m.real).toFixed(1) + '%' : '—';
  const duration = m.elapsed_ms == null ? '耗时未知' : (m.elapsed_ms / 1000).toFixed(1) + ' s';
  for (const [heading, value, cls] of [
    ['已记录目标', m.total], [m.real ? '真实模块通过率' : '无真实模块', rate, 'passed'],
    ['异常目标', m.issues], ['评测耗时', duration],
  ]) {
    const item = el('div');
    item.append(el('small', heading), el('b', value, cls));
    metrics.append(item);
  }
  const bar = el('div', null, 'bar');
  distribution(bar, m.counts);
  const legend = el('div', null, 'legend');
  for (const key of categories) {
    if (m.counts[key]) legend.append(el('span', label(key) + ' ' + m.counts[key], key));
  }
  const spec = el('div', null, 'spec');
  const lines = m.toolchain.split('\n');
  const compiler = lines.find(line => line.startsWith('moonc ')) || lines[0];
  const limits = m.limits ? m.limits.timeout_ms / 1000 + ' s / ' +
    m.limits.disk_bytes / 1048576 + ' MiB' : '未知或不统一';
  spec.append(el('code', [compiler, m.backend, 'CakeEval ' + (m.cake_eval_version || '未知')].join(' · ')),
    el('span', '单目标 ' + limits + (m.synthetic ? ' · 合成样例 ' + m.synthetic : '')));
  article.append(identity, metrics, bar, legend, spec);
  return article;
}

load($('#reports'), async () => {
  const index = await read('reports.json');
  if (index.generator !== 'CakeEval' || index.format !== 3 || !Array.isArray(index.reports)) {
    throw Error('Invalid index');
  }
  const cards = document.createDocumentFragment();
  if (!index.reports.length) cards.append(el('p', '暂无评测报告', 'panel'));
  index.reports.forEach((report, i) => {
    if (i === 1) cards.append(el('h2', '历史报告 · ' + (index.reports.length - 1)));
    cards.append(card(report, i === 0));
  });
  $('#reports').replaceChildren(cards);
});

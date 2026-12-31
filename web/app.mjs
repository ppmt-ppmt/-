import { apply } from './engine.mjs';
const $ = (id) => document.getElementById(id);
const key = 'lesson-credit-ledger.demo.v1';
const accountPrefix = key + '.account.';
const selectedKey = key + '.selected';
let activeAccount = '';
let unsaved = false;
let lastReport = null;
const reportFields = [
  ['opening', '期初余额'], ['granted', '发放'], ['consumed', '扣减'],
  ['restored', '撤销恢复'], ['expired', '自然过期'], ['closing', '期末余额'],
  ['reversal_expired', '撤销时已过期未恢复'], ['operations', '成功操作数'],
];
const accountKey = (name) => name === '' ? key : accountPrefix + name;
const MAX = 2147483647;
const labels = {
  InvalidId: '编号不能为空。',
  InvalidQuantity: '数量必须为正整数。',
  DuplicateId: '编号已存在，不允许重复操作。',
  InvalidDay: '日期无效：不能早于最近一次操作，到期日必须晚于发放日。',
  Overflow: '额度超出整数范围。',
  InsufficientCredit: '可用课时不足，本次扣减已拒绝，原额度不变。',
  UnknownOperation: '找不到原扣减记录。',
  AlreadyReversed: '此扣减已撤销，不可重复恢复。',
  InvalidStorage: '无效的账本数据，原账本未被覆盖。',
  UnknownAction: '未知操作。',
};
let saved = '',
  day = 1,
  view = null;
function status(text, error = false) {
  $('notice').textContent = text;
  $('notice').classList.toggle('error', error);
}
function calculate(data, action, args = {}) {
  const { id = '', units = 0, at = day, expiry = -1, ref = '' } = args;
  return JSON.parse(apply(data, action, id, units, at, expiry, ref));
}
function persist() {
  try {
    localStorage.setItem(accountKey(activeAccount), JSON.stringify({ saved, day }));
    return true;
  } catch {
    return false;
  }
}
function safeInt(value, { min = 0, empty = false } = {}) {
  if (value === '' && empty) return -1;
  if (value.trim() === '' || !/^\d+$/.test(value))
    throw Error('请输入有效整数。');
  const n = Number(value);
  if (!Number.isSafeInteger(n) || n < min || n > MAX)
    throw Error('数值超出允许范围。');
  return n;
}
function showResult(result, newDay, message, { store = true } = {}) {
  if (!result.ok) {
    status(labels[result.error] || '操作失败，原账本不变。', true);
    return false;
  }
  saved = result.saved;
  day = newDay;
  view = result;
  render();
  const stored = !store || persist();
  unsaved = !stored;
  status(
    message + (stored ? '' : '（浏览器存储不可用，请导出 JSON 备份。）'),
    !stored,
  );
  return true;
}
function mutation(action, args, message) {
  try {
    const result = calculate(saved, action, args);
    return showResult(
      result,
      day,
      typeof message === 'function' ? message(result) : message,
    );
  } catch {
    status('操作未完成，原账本不变。', true);
    return false;
  }
}
function renderedRow(container, cells) {
  const row = document.createElement('tr');
  for (const c of cells) {
    const td = document.createElement('td');
    if (c instanceof Node) td.append(c);
    else td.textContent = String(c);
    row.append(td);
  }
  container.append(row);
}
function badge(text, expired = false) {
  const e = document.createElement('span');
  e.className = 'badge' + (expired ? ' expired' : '');
  e.textContent = text;
  return e;
}
function blankRow(container, count, message) {
  const row = document.createElement('tr');
  const td = document.createElement('td');
  td.colSpan = count;
  td.textContent = message;
  row.append(td);
  container.append(row);
}
function render() {
  $('available').querySelector('strong').textContent = view.available;
  $('expiring').querySelector('strong').textContent = view.expiring_soon;
  $('expired').querySelector('strong').textContent = view.expired_unused;
  $('event-count').querySelector('strong').textContent = view.events.length;
  $('day').value = day;
  $('statement-from').value = 0;
  $('statement-to').value = day;
  clearReport();
  const forecast = $('expiry-schedule');
  forecast.replaceChildren();
  for (const row of view.expiry_schedule)
    renderedRow(forecast, [row.day, row.units, row.remaining_after]);
  if (!view.expiry_schedule.length) blankRow(forecast, 3, '暂无未来到期的剩余课时。');
  const lots = $('lots');
  lots.replaceChildren();
  for (const l of view.lots)
    renderedRow(lots, [
      l.id,
      l.granted,
      l.remaining,
      l.expires_on ?? '永久',
      badge(l.active ? '有效' : '已过期', !l.active),
    ]);
  if (!view.lots.length) blankRow(lots, 5, '暂无课时批次，请先发放课时。');
  const events = $('events');
  events.replaceChildren();
  for (const e of [...view.events].reverse()) {
    const name =
      { grant: '发放', consume: '扣减', reverse: '撤销' }[e.kind] ?? e.kind;
    let detail =
      e.kind === 'consume'
        ? e.allocations.map((a) => `${a.lot_id} × ${a.units}`).join('、') +
          (e.reversed ? '（已撤销）' : '')
        : e.kind === 'reverse'
          ? `恢复 ${e.units}，过期未恢复 ${e.expired}；原编号 ${e.reference ?? ''}`
          : '已发放';
    renderedRow(events, [
      `第 ${e.day} 天`,
      `${name} · ${e.id}`,
      e.units,
      detail,
    ]);
  }
  if (!view.events.length) blankRow(events, 4, '暂无操作记录。');
  const target = $('reverse-target');
  const selected = target.value;
  target.replaceChildren();
  const valid = view.events.filter((e) => e.kind === 'consume' && !e.reversed);
  const placeholder = new Option(
    valid.length ? '请选择上课记录' : '暂无可撤销记录',
    '',
  );
  target.append(placeholder);
  for (const e of valid)
    target.append(new Option(`${e.id}（${e.units} 节）`, e.id));
  if (valid.some((e) => e.id === selected)) target.value = selected;
  $('reverse-form').querySelector('button').disabled = valid.length === 0;
}
function example() {
  let r = calculate('', 'grant', { id: '体验课', units: 10, at: 1, expiry: 8 });
  if (!r.ok) throw Error(r.error);
  r = calculate(r.saved, 'grant', { id: '常规课', units: 5, at: 1 });
  return r;
}
function form(id, fn) {
  $(id).addEventListener('submit', (event) => {
    event.preventDefault();
    try {
      fn();
    } catch (e) {
      status(e.message || '输入无效。', true);
    }
  });
}
form('grant-form', () => {
  const id = $('grant-id').value.trim();
  const units = safeInt($('grant-units').value, { min: 1 });
  const expiry = safeInt($('grant-expiry').value, { empty: true });
  if (mutation('grant', { id, units, expiry }, `已发放 ${units} 节课时。`))
    $('grant-id').value = '';
});
form('consume-form', () => {
  const id = $('consume-id').value.trim();
  const units = safeInt($('consume-units').value, { min: 1 });
  if (
    mutation(
      'consume',
      { id, units },
      (r) =>
        `扣减成功：${r.allocations.map((a) => `${a.lot_id} ${a.units} 节`).join('、')}。`,
    )
  )
    $('consume-id').value = '';
});
form('reverse-form', () => {
  const id = $('reverse-id').value.trim();
  const ref = $('reverse-target').value;
  if (
    mutation(
      'reverse',
      { id, ref },
      (r) => `撤销成功：恢复 ${r.restored} 节，已过期未恢复 ${r.expired} 节。`,
    )
  )
    $('reverse-id').value = '';
});
function setDay(nextDay) {
  const r = calculate(saved, 'inspect', { at: nextDay });
  showResult(r, nextDay, `已切换到第 ${nextDay} 天，过期课时已自动排除。`);
}
form('day-form', () => setDay(safeInt($('day').value)));
$('advance-day').onclick = () => {
  if (day >= MAX) status('日期已达最大值。', true);
  else setDay(day + 1);
};
$('load-demo').onclick = () => {
  if (
    !view?.events.length ||
    window.confirm('加载示例会替换当前演示账本，确认继续？')
  )
    showResult(example(), 1, '已加载合成示例：10 节体验课 + 5 节常规课。');
};
$('new-ledger').onclick = () => {
  if (
    !view?.events.length ||
    window.confirm('新建空账本会替换当前演示账本，确认继续？')
  )
    showResult(calculate('', 'inspect', { at: 0 }), 0, '已创建空账本。');
};
$('export-data').onclick = () => {
  $('json-data').value = saved;
  status('已导出可重放的账本 JSON。');
};
$('download-data').onclick = () => {
  const url = URL.createObjectURL(
    new Blob([saved], { type: 'application/json' }),
  );
  const link = document.createElement('a');
  link.href = url;
  link.download = 'lesson-credit-ledger.json';
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  status('已生成 JSON 备份下载。');
};
$('import-data').onclick = () => {
  try {
    const raw = $('json-data').value.trim();
    if (!raw || raw.length > 1024 * 1024)
      throw Error('无效的账本数据，演示仅支持不超过1 MB的JSON。');
    const parsed = JSON.parse(raw);
    const ops = parsed.operations;
    if (!Array.isArray(ops)) throw Error('无效的账本数据。');
    const last = ops.length ? ops.at(-1).day : 0;
    if (!Number.isInteger(last) || last < 0 || last > MAX)
      throw Error('无效的账本日期。');
    const at = Math.max(day, last);
    showResult(calculate(raw, 'inspect', { at }), at, '已导入并恢复账本。');
  } catch {
    status('无效的账本数据，原账本未被覆盖。', true);
  }
};
function clearReport() {
  lastReport = null;
  for (const [field] of reportFields) $('report-' + field).textContent = '—';
  $('download-report').disabled = true;
}
form('statement-form', () => {
  const from = safeInt($('statement-from').value);
  const to = safeInt($('statement-to').value);
  if (to < from) throw Error('结束日不能早于起始日。');
  const result = calculate(saved, 'statement', { units: from, at: to });
  if (!result.ok) {
    clearReport();
    status(labels[result.error] || '无法生成报表。', true);
    return;
  }
  lastReport = { from, to, values: result.statement };
  for (const [field] of reportFields)
    $('report-' + field).textContent = result.statement[field];
  $('download-report').disabled = false;
  status(`已生成第 ${from} 至 ${to} 天对账报表，当前账本未改变。`);
});
$('statement-form').addEventListener('input', clearReport);
$('download-report').onclick = () => {
  if (!lastReport) return;
  const { from, to, values } = lastReport;
  // Only fixed headers and numeric values; no user-entered spreadsheet formulas.
  const csv = '\ufeff起始日,结束日,' + reportFields.map(([,label]) => label).join(',') +
    '\r\n' + [from, to, ...reportFields.map(([field]) => values[field])].join(',') + '\r\n';
  const url = URL.createObjectURL(new Blob([csv], {type: 'text/csv;charset=utf-8'}));
  const link = document.createElement('a');
  link.href = url;
  link.download = 'lesson-credit-statement.csv';
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
};
function accountNames() {
  const names = [''];
  for (let i = 0; i < localStorage.length; i++) {
    const k = localStorage.key(i);
    if (k?.startsWith(accountPrefix)) names.push(k.slice(accountPrefix.length));
  }
  return names.sort();
}
function renderAccounts() {
  let names = [''];
  try { names = accountNames(); } catch { /* default remains available */ }
  const select = $('account-select');
  select.replaceChildren();
  for (const name of names)
    select.append(new Option(name || '默认账本', name));
  select.value = activeAccount;
}
function loadAccount(name) {
  const raw = localStorage.getItem(accountKey(name));
  if (raw === null) {
    if (name !== '') throw Error('找不到该账本。');
    return { result: example(), day: 1, fresh: true };
  }
  const data = JSON.parse(raw);
  if (typeof data.saved !== 'string' || !Number.isInteger(data.day) ||
      data.day < 0 || data.day > MAX)
    throw Error('账本数据无效。');
  const result = calculate(data.saved, 'inspect', { at: data.day });
  if (!result.ok) throw Error('账本数据无效。');
  return { result, day: data.day, fresh: false };
}
function switchAccount(name) {
  if (name === activeAccount) return;
  // Validate the destination before changing the visible or saved source.
  const target = loadAccount(name);
  if (unsaved && !persist()) throw Error('当前账本无法保存，请先导出 JSON 备份。');
  localStorage.setItem(selectedKey, name);
  activeAccount = name;
  $('json-data').value = '';
  $('grant-id').value = '';
  $('grant-units').value = 5;
  $('grant-expiry').value = '';
  $('consume-id').value = '';
  $('consume-units').value = 1;
  $('reverse-id').value = '';
  showResult(target.result, target.day, `已切换至 ${name || '默认账本'}。`, {store: target.fresh});
  renderAccounts();
}
$('account-select').onchange = () => {
  try { switchAccount($('account-select').value); }
  catch (e) {
    renderAccounts();
    status(e.message || '切换失败，当前账本未改变。', true);
  }
};
form('account-form', () => {
  const name = $('account-name').value.trim();
  if (!name || name.length > 40) throw Error('请输入 1–40 字的账本代号。');
  if (accountNames().includes(name)) throw Error('账本代号已存在。');
  if (unsaved && !persist()) throw Error('当前账本无法保存，请先导出 JSON。');
  const empty = calculate('', 'inspect', { at: 0 });
  localStorage.setItem(accountKey(name), JSON.stringify({saved: empty.saved, day: 0}));
  switchAccount(name);
  $('account-name').value = '';
});
try {
  const preferred = localStorage.getItem(selectedKey) || '';
  const target = loadAccount(preferred);
  activeAccount = preferred;
  showResult(target.result, target.day, target.fresh
    ? '已加载合成示例：10 节体验课 + 5 节常规课。'
    : '已恢复上次保存的账本。', {store: target.fresh});
} catch {
  activeAccount = '';
  try {
    const fallback = loadAccount('');
    showResult(fallback.result, fallback.day, '无法读取上次所选账本，已打开默认账本；未覆盖原数据。', {store: false});
  } catch {
    showResult(calculate('', 'inspect', {at: 0}), 0,
      '原有存储无法读取，当前为空账本。请导入备份或加载示例。', {store: false});
  }
  status('原有存储无法读取，数据未被自动覆盖。请导入备份或加载示例。', true);
}
renderAccounts();

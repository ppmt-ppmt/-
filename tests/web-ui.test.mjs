import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { JSDOM } from 'jsdom';
const html = await readFile(
  new URL('../web/index.html', import.meta.url),
  'utf8',
);
let count = 0;
async function open(savedState, entries = {}) {
  const dom = new JSDOM(html, { url: 'https://example.test/ledger/' });
  globalThis.document = dom.window.document;
  globalThis.Node = dom.window.Node;
  globalThis.Option = dom.window.Option;
  globalThis.window = dom.window;
  Object.defineProperty(globalThis, 'localStorage', {
    value: dom.window.localStorage,
    configurable: true,
  });
  for (const [k, v] of Object.entries(entries)) localStorage.setItem(k, v);
  if (savedState)
    localStorage.setItem('lesson-credit-ledger.demo.v1', savedState);
  await import(`../web/app.mjs?run=${++count}`);
  return dom;
}
const $ = (id) => document.getElementById(id),
  value = (id, v) => {
    $(id).value = v;
  },
  click = (id) => $(id).click();
const submit = (id) =>
  $(id).dispatchEvent(
    new window.Event('submit', { bubbles: true, cancelable: true }),
  );
const available = () =>
  Number($('available').querySelector('strong').textContent);
const notice = () => $('notice').textContent;
test('UI drives compiled MoonBit, checks errors, restores and imports without overwriting bad data', async () => {
  let dom = await open();
  assert.equal(available(), 15);
  value('consume-id', 'class-01');
  value('consume-units', '3');
  submit('consume-form');
  assert.equal(available(), 12);
  assert.match(notice(), /体验课/);
  value('consume-id', 'too-much');
  value('consume-units', '99');
  submit('consume-form');
  assert.equal(available(), 12);
  assert.match(notice(), /不足/);
  const saved = localStorage.getItem('lesson-credit-ledger.demo.v1');
  dom.window.close();
  dom = await open(saved);
  assert.equal(available(), 12);
  assert.match(notice(), /恢复/);
  value('reverse-id', 'undo-01');
  value('reverse-target', 'class-01');
  submit('reverse-form');
  assert.equal(available(), 15);
  value('day', '10');
  submit('day-form');
  assert.equal(available(), 5);
  click('export-data');
  const json = $('json-data').value;
  assert.match(json, /class-01/);
  const prior = localStorage.getItem('lesson-credit-ledger.demo.v1');
  value('json-data', 'bad JSON');
  click('import-data');
  assert.match(notice(), /无效/);
  assert.equal(available(), 5);
  assert.equal(localStorage.getItem('lesson-credit-ledger.demo.v1'), prior);
  value('json-data', json);
  click('import-data');
  assert.match(notice(), /导入/);
  assert.equal(available(), 5);
  // Invalid numeric input cannot wrap around Int32 at the JS boundary.
  value('grant-id', 'out-of-range');
  value('grant-units', '2147483648');
  submit('grant-form');
  assert.match(notice(), /范围/);
  assert.equal(available(), 5);
  // User-provided IDs are rendered as text, not HTML.
  value('grant-id', '<img src=x onerror=alert(1)>');
  value('grant-units', '2');
  value('grant-expiry', '');
  submit('grant-form');
  assert.equal(available(), 7);
  assert.equal(document.querySelector('#lots img'), null);
  assert.match($('lots').textContent, /<img/);
  dom.window.close();
});
test('single-file build loads the embedded compiler output and UI without external code', async () => {
  const inline = await readFile(
    new URL('../dist/standalone.html', import.meta.url),
    'utf8',
  );
  const dom = new JSDOM(inline, { url: 'https://standalone.example.test/' });
  globalThis.document = dom.window.document;
  globalThis.Node = dom.window.Node;
  globalThis.Option = dom.window.Option;
  globalThis.window = dom.window;
  Object.defineProperty(globalThis, 'localStorage', {
    value: dom.window.localStorage,
    configurable: true,
  });
  const source = dom.window.document.querySelector(
    'script[type=module]',
  ).textContent;
  assert.match(
    source,
    /import \{ apply \} from "data:text\/javascript;base64,/,
  );
  assert.equal(dom.window.document.querySelector('script[src]'), null);
  await import(
    'data:text/javascript;base64,' + Buffer.from(source).toString('base64')
  );
  assert.equal(available(), 15);
  value('consume-id', 'portable');
  value('consume-units', '2');
  submit('consume-form');
  assert.equal(available(), 13);
  dom.window.close();
});
test('historical report and forecast remain read-only after later operations', async () => {
  const dom = await open();
  assert.match($('expiry-schedule').textContent, /8/);
  value('consume-id', 'lesson-a');
  value('consume-units', '3');
  submit('consume-form');
  value('day', '8');
  submit('day-form');
  value('statement-from', '1');
  value('statement-to', '2');
  submit('statement-form');
  assert.equal($('report-opening').textContent, '0');
  assert.equal($('report-consumed').textContent, '3');
  assert.equal($('report-closing').textContent, '12');
  assert.equal(available(), 5);
  assert.equal($('day').value, '8');
  dom.window.close();
});
test('separate local accounts preserve balances and restore the selected account', async () => {
  let dom = await open();
  value('account-name', 'group B');
  submit('account-form');
  assert.equal(available(), 0);
  value('grant-id', 'trial-B');
  value('grant-units', '7');
  submit('grant-form');
  assert.equal(available(), 7);
  value('account-select', '');
  $('account-select').dispatchEvent(new window.Event('change'));
  assert.equal(available(), 15);
  value('account-select', 'group B');
  $('account-select').dispatchEvent(new window.Event('change'));
  assert.equal(available(), 7);
  value('account-name', 'group B');
  submit('account-form');
  assert.match(notice(), /已存在/);
  assert.equal(available(), 7);
  const entries = Object.fromEntries(Array.from({length: localStorage.length}, (_, i) => {
    const k = localStorage.key(i);
    return [k, localStorage.getItem(k)];
  }));
  dom.window.close();
  dom = await open(undefined, entries);
  assert.equal($('account-select').value, 'group B');
  assert.equal(available(), 7);
  dom.window.close();
});
test('creating a new account does not overwrite an unreadable legacy default', async () => {
  const original = '{broken legacy state';
  const dom = await open(original);
  assert.equal(available(), 0);
  assert.match(notice(), /未被自动覆盖/);
  value('account-name', 'recover-new');
  submit('account-form');
  assert.equal($('account-select').value, 'recover-new');
  assert.equal(localStorage.getItem('lesson-credit-ledger.demo.v1'), original);
  value('account-select', '');
  $('account-select').dispatchEvent(new window.Event('change'));
  assert.equal($('account-select').value, 'recover-new');
  assert.equal(localStorage.getItem('lesson-credit-ledger.demo.v1'), original);
  dom.window.close();
});
test('CSV download includes only exact numeric statement fields and fixed headers', async () => {
  const dom = await open();
  value('statement-from', '0');
  value('statement-to', '1');
  submit('statement-form');
  const capture = URL.createObjectURL;
  const clickLink = dom.window.HTMLAnchorElement.prototype.click;
  let blob, filename;
  URL.createObjectURL = (b) => { blob = b; return 'blob:test'; };
  dom.window.HTMLAnchorElement.prototype.click = function () { filename = this.download; };
  try {
    click('download-report');
    assert.equal(filename, 'lesson-credit-statement.csv');
    assert.match(await blob.text(), /\r\n0,1,0,15,0,0,0,15,0,2\r\n$/);
  } finally {
    URL.createObjectURL = capture;
    dom.window.HTMLAnchorElement.prototype.click = clickLink;
    dom.window.close();
  }
});

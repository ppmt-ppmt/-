import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { JSDOM } from 'jsdom';
const html = await readFile(
  new URL('../web/index.html', import.meta.url),
  'utf8',
);
let count = 0;
async function open(savedState) {
  const dom = new JSDOM(html, { url: 'https://example.test/ledger/' });
  globalThis.document = dom.window.document;
  globalThis.Node = dom.window.Node;
  globalThis.Option = dom.window.Option;
  globalThis.window = dom.window;
  Object.defineProperty(globalThis, 'localStorage', {
    value: dom.window.localStorage,
    configurable: true,
  });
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

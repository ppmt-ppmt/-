import { test } from 'node:test';
import assert from 'node:assert/strict';
import { apply } from '../web/engine.mjs';
const call = (
  saved,
  action,
  { id = '', units = 0, day = 0, expiry = -1, ref = '' } = {},
) => JSON.parse(apply(saved, action, id, units, day, expiry, ref));
function next(state, action, args) {
  const r = call(state.saved, action, args);
  assert.equal(r.ok, true, r.error);
  return r;
}
test('real MoonBit engine grants in lots, consumes earliest expiry, and reverses after expiry', () => {
  let r = call('', 'inspect');
  assert.equal(r.ok, true);
  assert.equal(r.available, 0);
  r = next(r, 'grant', { id: '长期课', units: 4, day: 1 });
  r = next(r, 'grant', { id: '体验课', units: 2, day: 1, expiry: 3 });
  r = next(r, 'consume', { id: '上课', units: 3, day: 2 });
  assert.equal(r.available, 3);
  assert.deepEqual(
    r.allocations.map((x) => [x.lot_id, x.units]),
    [
      ['体验课', 2],
      ['长期课', 1],
    ],
  );
  assert.equal(r.lots.find((x) => x.id === '体验课').remaining, 0);
  assert.equal(r.events.length, 3);
  r = next(r, 'inspect', { day: 3 });
  assert.equal(r.available, 3);
  r = next(r, 'reverse', { id: '撤销', ref: '上课', day: 3 });
  assert.equal(r.available, 4);
  assert.equal(r.restored, 1);
  assert.equal(r.expired, 2);
  const dup = call(r.saved, 'reverse', { id: 'again', ref: '上课', day: 3 });
  assert.equal(dup.ok, false);
  assert.equal(dup.error, 'AlreadyReversed');
  assert.equal(dup.saved, r.saved);
});
test('failed mutations and invalid imports do not overwrite prior ledger', () => {
  const r = next(call('', 'inspect'), 'grant', {
    id: 'a',
    units: 2,
    day: 1,
    expiry: 4,
  });
  for (const [action, args, error] of [
    ['consume', { id: 'too-many', units: 3, day: 2 }, 'InsufficientCredit'],
    ['grant', { id: 'a', units: 2, day: 2 }, 'DuplicateId'],
    ['grant', { id: 'bad', units: 0, day: 2 }, 'InvalidQuantity'],
    ['inspect', { day: 0 }, 'InvalidDay'],
    ['bad', {}, 'UnknownAction'],
  ]) {
    const failed = call(r.saved, action, args);
    assert.equal(failed.ok, false);
    assert.equal(failed.error, error);
    assert.equal(failed.saved, r.saved);
  }
  assert.equal(call('{"version":99}', 'inspect').ok, false);
  assert.equal(call('not json', 'inspect').ok, false);
  const restored = call(r.saved, 'inspect', { day: 4 });
  assert.equal(restored.ok, true);
  assert.equal(restored.available, 0);
  assert.equal(restored.expired_unused, 2);
});
test('summary horizon and audit receipts use wrapper data', () => {
  let r = next(call('', 'inspect'), 'grant', {
    id: 'soon',
    units: 5,
    day: 0,
    expiry: 7,
  });
  assert.equal(r.expiring_soon, 5);
  r = next(r, 'consume', { id: 'use', units: 2, day: 1 });
  assert.deepEqual(r.events.find((e) => e.id === 'use').allocations, [
    { lot_id: 'soon', units: 2 },
  ]);
  assert.equal(r.events.find((e) => e.id === 'use').reversed, false);
  r = next(r, 'reverse', { id: 'undo', ref: 'use', day: 2 });
  assert.equal(r.events.find((e) => e.id === 'use').reversed, true);
});
test('expiry forecast and historical period statement use actual MoonBit calculations', () => {
  let r = next(call('', 'inspect'), 'grant', { id: 'trial', units: 10, day: 1, expiry: 5 });
  r = next(r, 'grant', { id: 'permanent', units: 5, day: 1 });
  r = next(r, 'consume', { id: 'lesson', units: 4, day: 2 });
  assert.deepEqual(r.expiry_schedule, [{ day: 5, units: 6, remaining_after: 5 }]);
  r = next(r, 'reverse', { id: 'undo', day: 5, ref: 'lesson' });
  r = next(r, 'grant', { id: 'later', day: 7, units: 3 });
  const report = call(r.saved, 'statement', { units: 2, day: 5 });
  assert.equal(report.ok, true, report.error);
  assert.equal(report.saved, r.saved);
  assert.deepEqual(report.statement, {
    opening: 15, granted: '0', consumed: '4', restored: '0',
    expired: '6', reversal_expired: '4', closing: 5, operations: 2,
  });
  assert.equal(call(r.saved, 'statement', { units: 6, day: 5 }).error, 'InvalidDay');
});

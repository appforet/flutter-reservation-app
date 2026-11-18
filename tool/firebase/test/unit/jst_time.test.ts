import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  jstDateTime,
  jstStartOfDay,
  jstWeekday,
  slotId,
  slotStarts,
} from '../../src/jst_time.ts';
import { buildSampleReservations } from '../../src/seed_data.ts';

const jst = (text: string) => new Date(`${text}+09:00`);

test('占有の記録の ID は、開始時刻の Unix 時間の秒数になる', () => {
  assert.equal(slotId(jst('2026-11-12T10:00:00')), '1794445200');
});

test('日本時間の 0:00 は、UTC では前日になる時刻でも日本時間の日付で決まる', () => {
  // 日本時間 11/12 8:59 は、UTC では 11/11 23:59。
  assert.deepEqual(
    jstStartOfDay(jst('2026-11-12T08:59:00')),
    jst('2026-11-12T00:00:00'),
  );
  assert.deepEqual(
    jstStartOfDay(jst('2026-11-12T23:59:59')),
    jst('2026-11-12T00:00:00'),
  );
  assert.deepEqual(
    jstStartOfDay(jst('2026-11-12T00:00:00')),
    jst('2026-11-12T00:00:00'),
  );
});

test('日付と時刻の文字列から日本時間の日時を作る', () => {
  assert.deepEqual(
    jstDateTime(jst('2026-11-12T00:00:00'), '15:30'),
    jst('2026-11-12T15:30:00'),
  );
});

test('曜日は日本時間で決まる', () => {
  // 2026-11-16 は月曜日。日本時間 0:00 は、UTC ではまだ日曜日。
  assert.equal(jstWeekday(jst('2026-11-16T00:00:00')), 'monday');
  assert.equal(jstWeekday(jst('2026-11-15T23:59:00')), 'sunday');
});

test('占有する時間を 30 分単位に分ける', () => {
  assert.deepEqual(slotStarts(jst('2026-11-12T10:00:00'), 90), [
    jst('2026-11-12T10:00:00'),
    jst('2026-11-12T10:30:00'),
    jst('2026-11-12T11:00:00'),
  ]);
  assert.throws(() => slotStarts(jst('2026-11-12T10:00:00'), 45));
});

test('30 分の境界にない開始時刻からは、占有の記録を作らない', () => {
  assert.throws(() => slotStarts(jst('2026-11-12T10:15:00'), 30), /30 分/);
  assert.throws(() => slotId(jst('2026-11-12T10:15:00')), /30 分/);
  assert.throws(() => slotId(new Date(1794445200500)), /30 分/);
});

test('サンプル予約は、翌日以降の営業する日に 4 件入り、定休日（月曜）を飛ばす', () => {
  // 2026-11-14 は土曜日。翌日以降の営業する日は 15（日）・17（火）・18（水）。
  const reservations = buildSampleReservations(jst('2026-11-14T23:30:00'));

  assert.deepEqual(
    reservations.map(({ data }) => [data.startAt, data.endAt]),
    [
      [jst('2026-11-15T10:00:00'), jst('2026-11-15T11:00:00')],
      [jst('2026-11-15T14:00:00'), jst('2026-11-15T14:30:00')],
      [jst('2026-11-17T11:00:00'), jst('2026-11-17T12:30:00')],
      [jst('2026-11-18T15:30:00'), jst('2026-11-18T16:30:00')],
    ],
  );
  assert.deepEqual(
    reservations.map((reservation) => reservation.slotStarts.length),
    [2, 1, 3, 2],
  );
});

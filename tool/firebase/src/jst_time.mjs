import { JST_OFFSET_MINUTES, SLOT_MINUTES } from './constants.mjs';

const MINUTE_MS = 60 * 1000;
const DAY_MS = 24 * 60 * MINUTE_MS;
const JST_OFFSET_MS = JST_OFFSET_MINUTES * MINUTE_MS;

const WEEKDAY_KEYS = [
  'sunday',
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
];

/** その時刻を含む日の、日本時間 0:00。 */
export function jstStartOfDay(date) {
  const shifted = date.getTime() + JST_OFFSET_MS;
  return new Date(Math.floor(shifted / DAY_MS) * DAY_MS - JST_OFFSET_MS);
}

export function addDays(date, days) {
  return new Date(date.getTime() + days * DAY_MS);
}

export function addMinutes(date, minutes) {
  return new Date(date.getTime() + minutes * MINUTE_MS);
}

/** 日本時間 0:00 の日付と `"10:00"` の形の時刻から、その日時を作る。 */
export function jstDateTime(startOfDay, time) {
  const [hours, minutes] = time.split(':').map(Number);
  return addMinutes(startOfDay, hours * 60 + minutes);
}

/** 日本時間での曜日。営業時間のドキュメントのキー（`monday` など）と同じ。 */
export function jstWeekdayKey(date) {
  return WEEKDAY_KEYS[new Date(date.getTime() + JST_OFFSET_MS).getUTCDay()];
}

/** 占有の記録の ID。その 30 分の開始時刻を Unix 時間の秒数で表した文字列。 */
export function slotId(startAt) {
  return String(startAt.getTime() / 1000);
}

/** 予約が占有する時間を 30 分単位に分けた、それぞれの開始時刻。 */
export function slotStarts(startAt, durationMinutes) {
  if (durationMinutes <= 0 || durationMinutes % SLOT_MINUTES !== 0) {
    throw new Error(
      `所要時間は ${SLOT_MINUTES} 分の倍数にしてください: ${durationMinutes}`,
    );
  }
  const starts = [];
  for (let offset = 0; offset < durationMinutes; offset += SLOT_MINUTES) {
    starts.push(addMinutes(startAt, offset));
  }
  return starts;
}

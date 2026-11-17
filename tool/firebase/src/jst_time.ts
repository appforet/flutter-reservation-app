import { JST_OFFSET_MINUTES, SLOT_MINUTES } from './constants.ts';

const MINUTE_MS = 60 * 1000;
const DAY_MS = 24 * 60 * MINUTE_MS;
const JST_OFFSET_MS = JST_OFFSET_MINUTES * MINUTE_MS;
const SLOT_MS = SLOT_MINUTES * MINUTE_MS;

/** 曜日。営業時間のドキュメントのキーと同じ。並びは `Date.getUTCDay()` の順（日曜始まり）。 */
export const WEEKDAYS = [
  'sunday',
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
] as const;

export type Weekday = (typeof WEEKDAYS)[number];

/** `"10:00"` の形の時刻。 */
export type TimeOfDay = `${number}:${number}`;

/** その時刻を含む日の、日本時間 0:00。 */
export function jstStartOfDay(date: Date): Date {
  const shifted = date.getTime() + JST_OFFSET_MS;
  return new Date(Math.floor(shifted / DAY_MS) * DAY_MS - JST_OFFSET_MS);
}

export function addDays(date: Date, days: number): Date {
  return new Date(date.getTime() + days * DAY_MS);
}

export function addMinutes(date: Date, minutes: number): Date {
  return new Date(date.getTime() + minutes * MINUTE_MS);
}

/** 日本時間 0:00 の日付と `"10:00"` の形の時刻から、その日時を作る。 */
export function jstDateTime(startOfDay: Date, time: TimeOfDay): Date {
  const [hours = 0, minutes = 0] = time.split(':').map(Number);
  return addMinutes(startOfDay, hours * 60 + minutes);
}

/** 日本時間での曜日。 */
export function jstWeekday(date: Date): Weekday {
  // getUTCDay() は 0〜6 なので、必ず見つかる。
  return WEEKDAYS[new Date(date.getTime() + JST_OFFSET_MS).getUTCDay()]!;
}

/** 占有の記録の ID。その 30 分の開始時刻を Unix 時間の秒数で表した文字列。 */
export function slotId(startAt: Date): string {
  // 境界からずれた時刻を ID にすると、同じ時間の記録とぶつからず、二重予約を防げなくなる。
  if (startAt.getTime() % SLOT_MS !== 0) {
    throw new Error(
      `占有の記録の開始時刻は ${SLOT_MINUTES} 分の境界にしてください: ${startAt.toISOString()}`,
    );
  }
  return String(startAt.getTime() / 1000);
}

/** 予約が占有する時間を 30 分単位に分けた、それぞれの開始時刻。 */
export function slotStarts(startAt: Date, durationMinutes: number): Date[] {
  if (durationMinutes <= 0 || durationMinutes % SLOT_MINUTES !== 0) {
    throw new Error(
      `所要時間は ${SLOT_MINUTES} 分の倍数にしてください: ${durationMinutes}`,
    );
  }
  if (startAt.getTime() % SLOT_MS !== 0) {
    throw new Error(
      `予約の開始時刻は ${SLOT_MINUTES} 分の境界にしてください: ${startAt.toISOString()}`,
    );
  }
  const starts: Date[] = [];
  for (let offset = 0; offset < durationMinutes; offset += SLOT_MINUTES) {
    starts.push(addMinutes(startAt, offset));
  }
  return starts;
}

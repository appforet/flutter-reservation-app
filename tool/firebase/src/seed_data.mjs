import {
  addDays,
  addMinutes,
  jstDateTime,
  jstStartOfDay,
  jstWeekdayKey,
  slotStarts,
} from './jst_time.mjs';

// 初期データ（仕様書の要件 71）。Firestore の型（Timestamp など）には依存しない。

/** 店舗名は仕様書で未定のため、画面の構成案と同じ仮の値にしている。 */
export const STORE = Object.freeze({ name: '[店舗名]' });

const OPEN_DAY = Object.freeze({
  isOpen: true,
  openTime: '10:00',
  closeTime: '19:00',
});

/** 営業時間: 月曜は定休日、火〜日は 10:00〜19:00。 */
export const BUSINESS_HOURS = Object.freeze({
  monday: Object.freeze({ ...OPEN_DAY, isOpen: false }),
  tuesday: OPEN_DAY,
  wednesday: OPEN_DAY,
  thursday: OPEN_DAY,
  friday: OPEN_DAY,
  saturday: OPEN_DAY,
  sunday: OPEN_DAY,
});

/** メニュー。並び順（追加した順）はこの配列の順。 */
export const MENUS = Object.freeze([
  { id: 'zenshin-60', name: '全身整体', durationMinutes: 60, priceYen: 6000 },
  { id: 'zenshin-90', name: '全身整体', durationMinutes: 90, priceYen: 8500 },
  {
    id: 'kata-kubi-30',
    name: '肩・首集中ケア',
    durationMinutes: 30,
    priceYen: 3500,
  },
]);

/** 担当者（1 人）。 */
export const STAFF_MEMBER = Object.freeze({
  id: 'incho',
  displayName: '院長',
  isActive: true,
});

/** サンプル予約の架空のお客さん。`uid` は Auth に存在しない固定の値。 */
export const SAMPLE_CUSTOMER = Object.freeze({
  uid: 'sample-customer',
  name: '山田 花子',
});

/**
 * 初期データの `createdAt` に使う固定の時刻。
 * 実行した時刻を使うと、実行のたびにデータが変わってしまうため。
 */
export const SEED_CREATED_AT = new Date('2026-01-01T00:00:00+09:00');

/** サンプル予約。`dayIndex` は「翌日以降の営業する日」の何番目か。 */
const SAMPLE_PLAN = Object.freeze([
  { dayIndex: 0, time: '10:00', menuId: 'zenshin-60' },
  { dayIndex: 0, time: '14:00', menuId: 'kata-kubi-30' },
  { dayIndex: 1, time: '11:00', menuId: 'zenshin-90' },
  { dayIndex: 2, time: '15:30', menuId: 'zenshin-60' },
]);

/** 翌日以降の営業する日（日本時間 0:00）を、近い順に `count` 日ぶん返す。 */
function upcomingOpenDays(now, count) {
  const days = [];
  let day = addDays(jstStartOfDay(now), 1);
  while (days.length < count) {
    if (BUSINESS_HOURS[jstWeekdayKey(day)].isOpen) {
      days.push(day);
    }
    day = addDays(day, 1);
  }
  return days;
}

/**
 * サンプル予約と、それぞれの占有の記録の開始時刻を作る。
 *
 * @param {Date} now 現在時刻。予約はこの翌日以降（日本時間）に入る。
 * @returns {{ id: string, data: object, slotStarts: Date[] }[]}
 */
export function buildSampleReservations(now) {
  const dayCount = Math.max(...SAMPLE_PLAN.map((plan) => plan.dayIndex)) + 1;
  const days = upcomingOpenDays(now, dayCount);
  return SAMPLE_PLAN.map((plan, index) => {
    const menu = MENUS.find((candidate) => candidate.id === plan.menuId);
    const startAt = jstDateTime(days[plan.dayIndex], plan.time);
    return {
      id: `sample-${index + 1}`,
      data: {
        customerUid: SAMPLE_CUSTOMER.uid,
        customerName: SAMPLE_CUSTOMER.name,
        staffMemberId: STAFF_MEMBER.id,
        menuId: menu.id,
        menuName: menu.name,
        durationMinutes: menu.durationMinutes,
        priceYen: menu.priceYen,
        startAt,
        endAt: addMinutes(startAt, menu.durationMinutes),
        status: 'booked',
        createdAt: SEED_CREATED_AT,
      },
      slotStarts: slotStarts(startAt, menu.durationMinutes),
    };
  });
}

import {
  type TimeOfDay,
  type Weekday,
  addDays,
  addMinutes,
  jstDateTime,
  jstStartOfDay,
  jstWeekday,
  slotStarts,
} from './jst_time.ts';

// 初期データ（仕様書の要件 71）と、Firestore に入れるデータの形（技術的な決定 47）。
// 日時は Date で持ち、Firestore の型（Timestamp）への変換は書き込むところで行う。

/** `stores/{storeId}` */
export interface Store {
  readonly name: string;
}

/** 1 つの曜日の営業時間。定休日（`isOpen: false`）でも時刻は持つ。 */
export interface DayHours {
  readonly isOpen: boolean;
  readonly openTime: TimeOfDay;
  readonly closeTime: TimeOfDay;
}

/** `stores/{storeId}/settings/businessHours` */
export type BusinessHours = Readonly<Record<Weekday, DayHours>>;

/** `stores/{storeId}/settings/bookingRules`（#112 技術的な決定 1） */
export interface BookingRules {
  /** 予約枠の間隔（分）。30・60。 */
  readonly slotIntervalMinutes: 30 | 60;
  /** 予約を受け付ける期間（今日から何日後の日まで）。14・30・60・90。 */
  readonly bookingDaysAhead: 14 | 30 | 60 | 90;
  /** 当日予約の締切（開始の何時間前まで）。null は当日の予約を受け付けない。 */
  readonly sameDayCutoffHours: null | 1 | 2 | 3 | 6;
  /** キャンセル受付期限（予約日の前日の何時まで。日本時間）。24 は予約日の 0:00。 */
  readonly customerCancelDeadlineHour: 12 | 15 | 18 | 21 | 24;
}

/** `stores/{storeId}/menus/{menuId}`（`isPublished`・`createdAt` は書き込むときに足す） */
export interface SeedMenu {
  readonly id: string;
  readonly name: string;
  /** 30 分の単位（SLOT_MINUTES）の倍数。テストで確かめている（constants.test.ts）。 */
  readonly durationMinutes: number;
  readonly priceYen: number;
}

/** `stores/{storeId}/staffMembers/{staffMemberId}` */
export interface SeedStaffMember {
  readonly id: string;
  readonly displayName: string;
  readonly isActive: boolean;
}

/** `stores/{storeId}/reservations/{reservationId}`（予約済みのもの） */
export interface BookedReservation {
  readonly customerUid: string;
  readonly customerName: string;
  readonly staffMemberId: string;
  readonly menuId: string;
  readonly menuName: string;
  readonly durationMinutes: number;
  readonly priceYen: number;
  readonly startAt: Date;
  readonly endAt: Date;
  readonly status: 'booked';
  readonly createdAt: Date;
}

export interface SampleReservation {
  readonly id: string;
  readonly data: BookedReservation;
  /** 占有の記録（30 分ごと）の開始時刻。 */
  readonly slotStarts: readonly Date[];
}

/** 店舗名。アプリの ARB の storeName と同じ名前にする（#87 要件 19）。 */
export const STORE: Store = { name: 'ななかまど整体' };

const OPEN_DAY: DayHours = {
  isOpen: true,
  openTime: '10:00',
  closeTime: '19:00',
};

/** 営業時間: 月曜は定休日、火〜日は 10:00〜19:00。 */
export const BUSINESS_HOURS: BusinessHours = {
  monday: { ...OPEN_DAY, isOpen: false },
  tuesday: OPEN_DAY,
  wednesday: OPEN_DAY,
  thursday: OPEN_DAY,
  friday: OPEN_DAY,
  saturday: OPEN_DAY,
  sunday: OPEN_DAY,
};

/**
 * 予約の決まりの設定の初期値。毎日のリセットで、この値に戻す（#112 技術的な決定 5）。
 * 当日予約の締切だけは、アプリの BookingRules.defaults（受け付けない）と違い、
 * 開始の 2 時間前までにする（デモで当日の予約を試せるように）。
 */
export const BOOKING_RULES: BookingRules = {
  slotIntervalMinutes: 30,
  bookingDaysAhead: 30,
  sameDayCutoffHours: 2,
  customerCancelDeadlineHour: 24,
};

const ZENSHIN_60: SeedMenu = {
  id: 'zenshin-60',
  name: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
};
const ZENSHIN_90: SeedMenu = {
  id: 'zenshin-90',
  name: '全身整体',
  durationMinutes: 90,
  priceYen: 8500,
};
const KATA_KUBI_30: SeedMenu = {
  id: 'kata-kubi-30',
  name: '肩・首集中ケア',
  durationMinutes: 30,
  priceYen: 3500,
};

/** メニュー。並び順（追加した順）はこの配列の順。 */
export const MENUS: readonly SeedMenu[] = [ZENSHIN_60, ZENSHIN_90, KATA_KUBI_30];

/** 担当者（1 人）。 */
export const STAFF_MEMBER: SeedStaffMember = {
  id: 'incho',
  displayName: '院長',
  isActive: true,
};

/**
 * サンプル予約の架空のお客さん。`uid` は Auth に存在しない固定の値。
 * 「これからの予約は 1 人 3 件まで」（要件 21）を超えないよう、2 人に分ける。
 */
const SAMPLE_CUSTOMER_YAMADA = { uid: 'sample-customer-1', name: '山田 花子' };
const SAMPLE_CUSTOMER_SATO = { uid: 'sample-customer-2', name: '佐藤 健一' };

/**
 * 初期データの `createdAt` に使う固定の時刻。
 * 実行した時刻を使うと、実行のたびにデータが変わってしまうため。
 */
export const SEED_CREATED_AT = new Date('2026-01-01T00:00:00+09:00');

/** サンプル予約。`dayIndex` は「翌日以降の営業する日」の何番目か。 */
const SAMPLE_PLAN: readonly {
  dayIndex: number;
  time: TimeOfDay;
  menu: SeedMenu;
  customer: { uid: string; name: string };
}[] = [
  { dayIndex: 0, time: '10:00', menu: ZENSHIN_60, customer: SAMPLE_CUSTOMER_YAMADA },
  { dayIndex: 0, time: '14:00', menu: KATA_KUBI_30, customer: SAMPLE_CUSTOMER_SATO },
  { dayIndex: 1, time: '11:00', menu: ZENSHIN_90, customer: SAMPLE_CUSTOMER_SATO },
  { dayIndex: 2, time: '15:30', menu: ZENSHIN_60, customer: SAMPLE_CUSTOMER_YAMADA },
];

/** 翌日以降の営業する日（日本時間 0:00）を、近い順に `count` 日ぶん返す。 */
function upcomingOpenDays(now: Date, count: number): Date[] {
  const days: Date[] = [];
  let day = addDays(jstStartOfDay(now), 1);
  while (days.length < count) {
    if (BUSINESS_HOURS[jstWeekday(day)].isOpen) {
      days.push(day);
    }
    day = addDays(day, 1);
  }
  return days;
}

/**
 * サンプル予約と、それぞれの占有の記録の開始時刻を作る。
 *
 * @param now 現在時刻。予約はこの翌日以降（日本時間）に入る。
 */
export function buildSampleReservations(now: Date): SampleReservation[] {
  const dayCount = Math.max(...SAMPLE_PLAN.map((plan) => plan.dayIndex)) + 1;
  const days = upcomingOpenDays(now, dayCount);
  return SAMPLE_PLAN.map(({ dayIndex, time, menu, customer }, index) => {
    const day = days[dayIndex];
    if (!day) {
      throw new Error(`サンプル予約を入れる日がありません: ${dayIndex}`);
    }
    const startAt = jstDateTime(day, time);
    return {
      id: `sample-${index + 1}`,
      data: {
        customerUid: customer.uid,
        customerName: customer.name,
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

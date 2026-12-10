import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/closed_days.dart';
import 'package:reservation_app/features/store_settings/domain/schedule_changes.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'store_settings_repository.g.dart';

/// 店舗設定（営業時間・休業日・予約の決まり）の読み書き（Firestore）。
///
/// 書き込みは `runTransaction` で行い（技術的な決定 9）、失敗は
/// `WriteException`（`lib/core/errors/write_exception.dart`）に変えて投げる（技術的な決定 52）。
/// オフラインでは失敗し、あとで送り直されない。
///
/// 形のおかしいデータがあっても、その部分だけを安全な側（定休日・休業日なし）に
/// 倒して記録し、ストリーム全体は失敗させない。1 か所のために、すべての
/// お客さんの日時選択が読めなくならないようにするためである。
class StoreSettingsRepository {
  StoreSettingsRepository({
    required FirebaseFirestore firestore,
    required AppLogger logger,
  }) : _firestore = firestore,
       _logger = logger;

  final FirebaseFirestore _firestore;
  final AppLogger _logger;

  /// 営業時間を購読する。まだ決まっていなければ [BusinessHours.allClosed]。
  ///
  /// 通信できず、端末のキャッシュにもないときは、[BusinessHoursUnavailableException]
  /// を流す（[businessHoursFromSnapshots]）。通信が戻ってサーバーの結果が届けば、
  /// 同じ購読に値が流れる。
  Stream<BusinessHours> watchBusinessHours({required String storeId}) =>
      businessHoursFromSnapshots(
        _businessHoursRef(storeId)
            // 読み込み元だけが変わったとき（キャッシュの「ドキュメントなし」のあとに、
            // サーバーも「ドキュメントなし」と答えたとき）も受け取る。受け取らないと、
            // 中身が同じなので知らせが来ず、読めなかったままになる（メンバーの
            // 役割の読み込みと同じ）。
            .snapshots(includeMetadataChanges: true)
            .map(
              (snapshot) => (
                isFromCache: snapshot.metadata.isFromCache,
                data: snapshot.data(),
              ),
            ),
        onInvalid: _logger.error,
      );

  /// 予約の決まりの設定を購読する。ドキュメントがなければ [BookingRules.defaults]。
  ///
  /// 通信できず、端末のキャッシュにもないときは、[BookingRulesUnavailableException]
  /// を流す（営業時間と同じ。#112 要件 20）。
  Stream<BookingRules> watchBookingRules({required String storeId}) =>
      bookingRulesFromSnapshots(
        _bookingRulesRef(storeId)
            // 営業時間と同じく、読み込み元だけが変わったときも受け取る。
            .snapshots(includeMetadataChanges: true)
            .map(
              (snapshot) => (
                isFromCache: snapshot.metadata.isFromCache,
                data: snapshot.data(),
              ),
            ),
        onInvalid: _logger.error,
      );

  /// 予約の決まりの設定を 1 回だけ読む。お客さんのキャンセルの直前に、その時点の
  /// キャンセル受付期限を確かめるために使う（#112 要件 14）。
  ///
  /// 読めなかった（Firestore の失敗・[bookingRulesFetchTimeout] の時間切れ・
  /// 通信できずキャッシュにもない）ときは、[BookingRulesUnavailableException] を投げる
  /// （Firebase の例外をそのまま外に出さない。技術的な決定 52 と同じ考え方）。
  Future<BookingRules> fetchBookingRules({required String storeId}) async {
    final DocumentSnapshot<Map<String, Object?>> snapshot;
    try {
      snapshot = await _bookingRulesRef(
        storeId,
      ).get().timeout(bookingRulesFetchTimeout);
    } on FirebaseException catch (error) {
      throw BookingRulesUnavailableException(error);
    } on TimeoutException catch (error) {
      throw BookingRulesUnavailableException(error);
    }
    return bookingRulesFromSnapshot(
      isFromCache: snapshot.metadata.isFromCache,
      data: snapshot.data(),
      onInvalid: _logger.error,
    );
  }

  DocumentReference<Map<String, Object?>> _businessHoursRef(String storeId) =>
      _firestore.doc('stores/$storeId/settings/businessHours');

  DocumentReference<Map<String, Object?>> _bookingRulesRef(String storeId) =>
      _firestore.doc('stores/$storeId/settings/bookingRules');

  /// [from]〜[to]（両端を含む）の休業日を購読する。
  Stream<Set<JstDate>> watchClosedDates({
    required String storeId,
    required JstDate from,
    required JstDate to,
  }) => _firestore
      .collection('stores/$storeId/dateOverrides')
      // `date` は yyyy-MM-dd の文字列なので、文字列の順が日付の順になる。
      .where('date', isGreaterThanOrEqualTo: from.toIsoString())
      .where('date', isLessThanOrEqualTo: to.toIsoString())
      .snapshots()
      .map(
        (snapshot) => closedDatesFromFirestore([
          for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
        ], onInvalid: _logger.error),
      );

  /// [from] 以降（[from] を含む）の休業日を購読する。スタッフの休業日の一覧に使う。
  Stream<Set<JstDate>> watchClosedDatesFrom({
    required String storeId,
    required JstDate from,
  }) => _firestore
      .collection('stores/$storeId/dateOverrides')
      .where('date', isGreaterThanOrEqualTo: from.toIsoString())
      .snapshots()
      .map(
        (snapshot) => closedDatesFromFirestore([
          for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
        ], onInvalid: _logger.error),
      );

  /// [date] を休業日に追加する。すでに休業日なら、そのままにする。
  Future<void> addClosedDate({
    required String storeId,
    required JstDate date,
  }) {
    final ref = _closedDateRef(storeId, date);
    return _runTransaction(
      (transaction) => transaction.set(ref, closedDateToFirestore(date)),
    );
  }

  /// [date] を休業日から外す。
  Future<void> removeClosedDate({
    required String storeId,
    required JstDate date,
  }) {
    final ref = _closedDateRef(storeId, date);
    return _runTransaction((transaction) => transaction.delete(ref));
  }

  DocumentReference<Map<String, Object?>> _closedDateRef(
    String storeId,
    JstDate date,
  ) => _firestore.doc(
    'stores/$storeId/dateOverrides/${closedDateDocumentId(date)}',
  );

  /// 営業時間・予約枠の画面の変えた項目 [changes] を、1 回のトランザクションで書く
  /// （#281 要件 12、技術的な決定 4）。
  ///
  /// トランザクションの中で、変えた項目がある設定の最新の値を読み、変えた項目だけを
  /// 差し替えて書く（[scheduleWriteFromFirestore]）。どれかだけが保存されることはない。
  /// [today] は、保存する時点の日本時間の今日（今日より前の休業日を書かない）。
  ///
  /// 書く営業時間が保存できない形のときは、何も書かずに [WriteNetworkException] を
  /// 投げる（ルールに拒ませると、認証の失効としてログアウトになるため）。
  Future<void> saveSchedule({
    required String storeId,
    required ScheduleChanges changes,
    required JstDate today,
  }) async {
    final hoursRef = _businessHoursRef(storeId);
    final rulesRef = _bookingRulesRef(storeId);
    final written = await runFirestoreWrite(
      () => _firestore.runTransaction<bool>((transaction) async {
        // 読み込みは、書き込みより前にすべて行う（トランザクションの決まり）。
        final hoursData = changes.days.isEmpty
            ? null
            : (await transaction.get(hoursRef)).data();
        final rulesData = changes.ruleFields.isEmpty
            ? null
            : (await transaction.get(rulesRef)).data();
        final ScheduleWrite write;
        try {
          write = scheduleWriteFromFirestore(
            changes,
            businessHoursData: hoursData,
            bookingRulesData: rulesData,
            today: today,
            onInvalid: _logger.error,
          );
        } on UnsavableBusinessHoursException {
          // 例外をトランザクションの外に投げると、プラットフォームによって形が変わる
          // ことがあるので、書かなかったことを値で返す。
          return false;
        }
        if (write.businessHours case final hours?) {
          transaction.set(hoursRef, businessHoursToFirestore(hours));
        }
        if (write.bookingRules case final rules?) {
          transaction.set(rulesRef, bookingRulesToFirestore(rules));
        }
        for (final date in write.addClosedDates) {
          transaction.set(
            _closedDateRef(storeId, date),
            closedDateToFirestore(date),
          );
        }
        for (final date in write.removeClosedDates) {
          transaction.delete(_closedDateRef(storeId, date));
        }
        return true;
      }, timeout: firestoreWriteTimeout),
    );
    if (!written) {
      throw const WriteNetworkException(UnsavableBusinessHoursException());
    }
  }

  /// 書き込みを 1 回のトランザクションで行う。失敗はドメインのエラーにして投げる。
  Future<void> _runTransaction(void Function(Transaction transaction) write) =>
      runFirestoreWrite(
        () => _firestore.runTransaction<void>(
          (transaction) async => write(transaction),
          timeout: firestoreWriteTimeout,
        ),
      );
}

/// Firestore の曜日の項目名（`monday`〜`sunday`）。`DateTime.monday` の順。
const _weekdayFields = [
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
];

/// [BusinessHours] を、Firestore の営業時間のドキュメントの形にする。
///
/// 月〜日のすべてを書く（定休日も時刻を持つ）。ルールは 7 曜日がそろっていることを確かめる。
Map<String, Object?> businessHoursToFirestore(BusinessHours hours) {
  final byWeekday = BusinessHours.editable(hours).byWeekday;
  return {
    for (var i = 0; i < _weekdayFields.length; i++)
      _weekdayFields[i]: _dayHoursToFirestore(byWeekday[DateTime.monday + i]!),
  };
}

Map<String, Object?> _dayHoursToFirestore(DayHours day) => {
  'isOpen': day.isOpen,
  'openTime': day.openTime.toHhMm(),
  'closeTime': day.closeTime.toHhMm(),
};

/// トランザクションの中で読んだ最新の営業時間・予約の決まりのドキュメント
/// [businessHoursData]・[bookingRulesData] に、変えた項目 [changes] を当てて、書く値を
/// 作る（#281 要件 12）。
///
/// 画面に出すときと同じ読み方（[businessHoursFromFirestore]・[bookingRulesFromFirestore]）
/// で読み、ドキュメントがない・選択肢の外の値は、既定の値に直してから差し替える。
/// 書く営業時間が保存できない形なら、[UnsavableBusinessHoursException] を投げる
/// （[planScheduleWrite]）。
ScheduleWrite scheduleWriteFromFirestore(
  ScheduleChanges changes, {
  required Map<String, Object?>? businessHoursData,
  required Map<String, Object?>? bookingRulesData,
  required JstDate today,
  void Function(String message) onInvalid = _ignore,
}) => planScheduleWrite(
  changes,
  latestBusinessHours: businessHoursFromFirestore(
    businessHoursData,
    onInvalid: onInvalid,
  ),
  latestBookingRules: bookingRulesFromFirestore(
    bookingRulesData,
    onInvalid: onInvalid,
  ),
  today: today,
);

/// 休業日のドキュメントの ID（日本時間の日付 `yyyy-MM-dd`）。
String closedDateDocumentId(JstDate date) => date.toIsoString();

/// 休業日のドキュメントの中身。MVP では `isClosed` は常に `true`（技術的な決定 47）。
Map<String, Object?> closedDateToFirestore(JstDate date) => {
  'date': date.toIsoString(),
  'isClosed': true,
};

/// 営業時間を読めなかったこと（通信できず、端末のキャッシュにもない）。
///
/// 画面は、ほかの読み込みの失敗と同じに扱う（お客さん・スタッフの画面はエラーと
/// 「再試行」、ログインしていない人のお店の画面は固定の文言。#87 要件 25）。
final class BusinessHoursUnavailableException implements Exception {
  const BusinessHoursUnavailableException();

  @override
  String toString() => 'BusinessHoursUnavailableException';
}

/// 営業時間のドキュメントの読み込み結果（どこから読んだかと中身）。
typedef BusinessHoursSnapshot = ({
  bool isFromCache,
  Map<String, Object?>? data,
});

/// 営業時間のドキュメントの読み込み結果の流れを、[BusinessHours] の流れにする。
///
/// 1 つずつ [businessHoursFromSnapshot] で変換する。キャッシュの「ドキュメントなし」は
/// エラーとして流し、購読は続ける。あとでサーバーの結果が届けば、値が流れる。
Stream<BusinessHours> businessHoursFromSnapshots(
  Stream<BusinessHoursSnapshot> snapshots, {
  void Function(String message) onInvalid = _ignore,
}) => snapshots.map(
  (snapshot) => businessHoursFromSnapshot(
    isFromCache: snapshot.isFromCache,
    data: snapshot.data,
    onInvalid: onInvalid,
  ),
);

/// 営業時間のドキュメントの読み込み結果を [BusinessHours] に変換する。
///
/// 端末のキャッシュから流れた「ドキュメントなし」は、[BusinessHoursUnavailableException]
/// を投げる。オフラインでは、Firestore はキャッシュにないドキュメントを「なし」として
/// 流すので、そのまま読むと、すべての曜日を定休日として出してしまうためである
/// （メンバーの役割の読み込みと同じ考え方。`member_repository.dart`）。
/// サーバーで確かめた「ドキュメントなし」は、[businessHoursFromFirestore] のとおり
/// すべての曜日を定休日にする。
BusinessHours businessHoursFromSnapshot({
  required bool isFromCache,
  required Map<String, Object?>? data,
  void Function(String message) onInvalid = _ignore,
}) {
  if (isFromCache && data == null) {
    throw const BusinessHoursUnavailableException();
  }
  return businessHoursFromFirestore(data, onInvalid: onInvalid);
}

/// Firestore の営業時間のドキュメントを [BusinessHours] に変換する。
///
/// ドキュメントがなければ、すべての曜日を定休日にする。形のおかしい曜日
/// （時刻がない営業日・読めない時刻など）は定休日として扱い、[onInvalid] に知らせる。
/// 時刻を持たない定休日（`isOpen: false` だけ）は、正しいデータとして扱う。
BusinessHours businessHoursFromFirestore(
  Map<String, Object?>? data, {
  void Function(String message) onInvalid = _ignore,
}) {
  if (data == null) return BusinessHours.allClosed;
  final byWeekday = <int, DayHours>{};
  for (var i = 0; i < _weekdayFields.length; i++) {
    final field = _weekdayFields[i];
    final day = data[field];
    if (day == null) continue;
    if (day case {'isOpen': false}) continue;
    final hours = _dayHoursOrNull(day);
    if (hours == null) {
      onInvalid('営業時間の $field の形が正しくないので、定休日として扱います: $day');
      continue;
    }
    byWeekday[DateTime.monday + i] = hours;
  }
  return BusinessHours(byWeekday: byWeekday);
}

DayHours? _dayHoursOrNull(Object? day) {
  if (day case {
    'isOpen': final bool isOpen,
    'openTime': final String openTime,
    'closeTime': final String closeTime,
  }) {
    try {
      return DayHours(
        isOpen: isOpen,
        openTime: JstTime.parse(openTime),
        closeTime: JstTime.parse(closeTime),
      );
    } on FormatException {
      return null;
    }
  }
  return null;
}

/// キャンセルの直前の、予約の決まりの設定の 1 回の読み込み（[StoreSettingsRepository.fetchBookingRules]）
/// を待つ時間。書き込み（`firestoreWriteTimeout`）とは別に決める。キャンセル全体では、
/// この読み込みと書き込みの待ち時間を足した長さまで待つことがある。
const bookingRulesFetchTimeout = Duration(seconds: 10);

/// 予約の決まりの設定を読めなかったこと（通信できず、端末のキャッシュにもない）。
///
/// お客さんの画面は、既定の値では動かずに、読み込みの失敗（再試行）を出す（#112 要件 20）。
final class BookingRulesUnavailableException implements Exception {
  const BookingRulesUnavailableException([this.cause]);

  /// 元になった例外（Firestore の失敗・時間切れ）。キャッシュにもないときは `null`。
  final Object? cause;

  @override
  String toString() => 'BookingRulesUnavailableException';
}

/// 予約の決まりの設定のドキュメントの読み込み結果（どこから読んだかと中身）。
typedef BookingRulesSnapshot = ({bool isFromCache, Map<String, Object?>? data});

/// 予約の決まりの設定の読み込み結果の流れを、[BookingRules] の流れにする。
///
/// 1 つずつ [bookingRulesFromSnapshot] で変換する。ただし、この購読でサーバーの結果を
/// 一度でも受け取ったあとは、キャッシュから届いた「ドキュメントなし」も既定の値にする
/// （エラーにしない）。営業時間と違い、設定は「ドキュメントなし」（既定の値）がふつうの
/// 状態なので、サーバーで確かめて既定の値で出したあとに通信が切れたとき、画面を読み込みの
/// 失敗に替えないためである（PR #129 のレビュー）。サーバーで確かめる前のキャッシュの
/// 「なし」だけは、読めなかったことにする（#112 要件 20）。
Stream<BookingRules> bookingRulesFromSnapshots(
  Stream<BookingRulesSnapshot> snapshots, {
  void Function(String message) onInvalid = _ignore,
}) {
  var heardFromServer = false;
  return snapshots.map((snapshot) {
    if (!snapshot.isFromCache) heardFromServer = true;
    return bookingRulesFromSnapshot(
      isFromCache: snapshot.isFromCache && !heardFromServer,
      data: snapshot.data,
      onInvalid: onInvalid,
    );
  });
}

/// 予約の決まりの設定のドキュメントの読み込み結果を [BookingRules] に変換する。
///
/// 端末のキャッシュから流れた「ドキュメントなし」は、[BookingRulesUnavailableException]
/// を投げる（オフラインで、既定の値で動いてしまわないように。#112 要件 20）。
/// サーバーで確かめた「ドキュメントなし」は、既定の値にする。
BookingRules bookingRulesFromSnapshot({
  required bool isFromCache,
  required Map<String, Object?>? data,
  void Function(String message) onInvalid = _ignore,
}) {
  if (isFromCache && data == null) {
    throw const BookingRulesUnavailableException();
  }
  return bookingRulesFromFirestore(data, onInvalid: onInvalid);
}

/// Firestore の予約の決まりの設定のドキュメントを [BookingRules] に変換する。
///
/// ドキュメント・フィールドがなければ既定の値にする。選択肢の外の値や型の違う値は、
/// そのフィールドだけ既定の値にして、[onInvalid] に知らせる（#112 要件 13・20）。
BookingRules bookingRulesFromFirestore(
  Map<String, Object?>? data, {
  void Function(String message) onInvalid = _ignore,
}) {
  if (data == null) return BookingRules.defaults;
  const defaults = BookingRules.defaults;
  T pick<T>(String field, List<T> options, T fallback) {
    if (!data.containsKey(field)) return fallback;
    final value = data[field];
    if (value is T && options.contains(value)) return value;
    onInvalid('予約の決まりの $field の値 $value は選択肢にないので、既定の値 $fallback として扱います');
    return fallback;
  }

  return BookingRules(
    slotIntervalMinutes: pick(
      'slotIntervalMinutes',
      BookingRules.slotIntervalMinutesOptions,
      defaults.slotIntervalMinutes,
    ),
    bookingDaysAhead: pick(
      'bookingDaysAhead',
      BookingRules.bookingDaysAheadOptions,
      defaults.bookingDaysAhead,
    ),
    sameDayCutoffHours: pick(
      'sameDayCutoffHours',
      BookingRules.sameDayCutoffHoursOptions,
      defaults.sameDayCutoffHours,
    ),
    customerCancelDeadlineHour: pick(
      'customerCancelDeadlineHour',
      BookingRules.customerCancelDeadlineHourOptions,
      defaults.customerCancelDeadlineHour,
    ),
  );
}

/// [BookingRules] を、Firestore の予約の決まりの設定のドキュメントの形にする。
/// 4 つのフィールドをすべて書く（当日予約の締切の `null` も書く）。ルールは 4 つが
/// そろっていることを確かめる。
Map<String, Object?> bookingRulesToFirestore(BookingRules rules) => {
  'slotIntervalMinutes': rules.slotIntervalMinutes,
  'bookingDaysAhead': rules.bookingDaysAhead,
  'sameDayCutoffHours': rules.sameDayCutoffHours,
  'customerCancelDeadlineHour': rules.customerCancelDeadlineHour,
};

/// Firestore の休業日のドキュメントから、休業日の集まりを作る。
///
/// `date` が読めないときは、ドキュメントの ID（同じ yyyy-MM-dd の文字列）を使う。
/// どちらも読めないものは外して [onInvalid] に知らせる。
Set<JstDate> closedDatesFromFirestore(
  List<({String id, Map<String, Object?> data})> docs, {
  void Function(String message) onInvalid = _ignore,
}) {
  final result = <JstDate>{};
  for (final doc in docs) {
    if (doc.data['isClosed'] != true) continue;
    final date = _parseDate(doc.data['date']) ?? _parseDate(doc.id);
    if (date == null) {
      onInvalid('休業日 ${doc.id} の日付が読めないので、外します');
      continue;
    }
    if (_parseDate(doc.data['date']) == null) {
      onInvalid('休業日 ${doc.id} の date が読めないので、ドキュメントの ID を使います');
    }
    result.add(date);
  }
  return result;
}

JstDate? _parseDate(Object? value) {
  if (value is! String) return null;
  try {
    return JstDate.parse(value);
  } on FormatException {
    return null;
  }
}

void _ignore(String message) {}

/// 店舗設定のリポジトリ。Firebase の初期化（`startFirebase`）の後に、初めて使われる
/// ときに作られる。テストでは、このクラスを `implements` した偽物に差し替える。
@Riverpod(keepAlive: true)
StoreSettingsRepository storeSettingsRepository(Ref ref) =>
    StoreSettingsRepository(
      firestore: FirebaseFirestore.instance,
      logger: ref.watch(appLoggerProvider),
    );

/// 営業時間。お客さんのホーム・日時選択と、スタッフの営業時間の画面が読む。
@Riverpod(retry: noRetry)
Stream<BusinessHours> businessHours(Ref ref) => ref
    .watch(storeSettingsRepositoryProvider)
    .watchBusinessHours(storeId: ref.watch(storeIdProvider));

/// 日時選択の表に出す日付の範囲 [range]（`BookingPeriod.shownRange`。今日から）の、
/// 表に出す日の休業日。
///
/// 最後の週は期間の外の日も表に出すので、最後の週の終わりまで読む
/// （期間の外の臨時の休業日も「休」にして、定休日の曜日とそろえる）。
@Riverpod(retry: noRetry)
Stream<Set<JstDate>> closedDates(Ref ref, BookingDateRange range) => ref
    .watch(storeSettingsRepositoryProvider)
    .watchClosedDates(
      storeId: ref.watch(storeIdProvider),
      from: range.first,
      to: BookingWeek.lastShownDateOf(range),
    );

/// 予約の決まりの設定（#112）。お客さんのお店・日時選択・内容の確認・予約詳細、
/// 管理者のホーム、営業時間・予約枠の画面が読む。
@Riverpod(retry: noRetry)
Stream<BookingRules> bookingRules(Ref ref) => ref
    .watch(storeSettingsRepositoryProvider)
    .watchBookingRules(storeId: ref.watch(storeIdProvider));

/// [from]〜[to]（両端を含む）の休業日。お店の画面・管理者のホーム（本日の空きの枠数）が、今日〜今日の 30 日後を読む。
@Riverpod(retry: noRetry)
Stream<Set<JstDate>> closedDatesBetween(Ref ref, JstDate from, JstDate to) =>
    ref
        .watch(storeSettingsRepositoryProvider)
        .watchClosedDates(
          storeId: ref.watch(storeIdProvider),
          from: from,
          to: to,
        );

/// [from] 以降の休業日（早い順）。スタッフの休業日の一覧が、今日を渡して読む
/// （過ぎた休業日は一覧に出さない）。
@Riverpod(retry: noRetry)
Stream<List<JstDate>> upcomingClosedDates(Ref ref, JstDate from) => ref
    .watch(storeSettingsRepositoryProvider)
    .watchClosedDatesFrom(storeId: ref.watch(storeIdProvider), from: from)
    .map(sortedClosedDates);

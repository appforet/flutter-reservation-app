import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/store_settings_repository.dart';

/// [StoreSettingsRepository] を Firestore で実装したもの。
///
/// 書き込みは `runTransaction` で行う（技術的な決定 9）。オフラインでは失敗し、
/// あとで送り直されない。
///
/// 形のおかしいデータがあっても、その部分だけを安全な側（定休日・休業日なし）に
/// 倒して記録し、ストリーム全体は失敗させない。1 か所のために、すべての
/// お客さんの日時選択が読めなくならないようにするためである。
class FirestoreStoreSettingsRepository implements StoreSettingsRepository {
  FirestoreStoreSettingsRepository({
    required FirebaseFirestore firestore,
    required AppLogger logger,
  }) : _firestore = firestore,
       _logger = logger;

  final FirebaseFirestore _firestore;
  final AppLogger _logger;

  @override
  Stream<BusinessHours> watchBusinessHours({required String storeId}) =>
      _firestore
          .doc('stores/$storeId/settings/businessHours')
          .snapshots()
          .map(
            (snapshot) => businessHoursFromFirestore(
              snapshot.data(),
              onInvalid: _logger.error,
            ),
          );

  @override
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

  @override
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

  @override
  Future<void> saveBusinessHours({
    required String storeId,
    required BusinessHours hours,
  }) {
    final ref = _firestore.doc('stores/$storeId/settings/businessHours');
    return _runTransaction(
      (transaction) => transaction.set(ref, businessHoursToFirestore(hours)),
    );
  }

  @override
  Future<void> addClosedDate({
    required String storeId,
    required JstDate date,
  }) {
    final ref = _closedDateRef(storeId, date);
    return _runTransaction(
      (transaction) => transaction.set(ref, closedDateToFirestore(date)),
    );
  }

  @override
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

/// 休業日のドキュメントの ID（日本時間の日付 `yyyy-MM-dd`）。
String closedDateDocumentId(JstDate date) => date.toIsoString();

/// 休業日のドキュメントの中身。MVP では `isClosed` は常に `true`（技術的な決定 47）。
Map<String, Object?> closedDateToFirestore(JstDate date) => {
  'date': date.toIsoString(),
  'isClosed': true,
};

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

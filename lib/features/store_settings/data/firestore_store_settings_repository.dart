import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/store_settings_repository.dart';

/// [StoreSettingsRepository] を Firestore で実装したもの。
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

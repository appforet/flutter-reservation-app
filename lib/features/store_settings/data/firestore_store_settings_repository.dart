import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/store_settings_repository.dart';

/// [StoreSettingsRepository] を Firestore で実装したもの。
class FirestoreStoreSettingsRepository implements StoreSettingsRepository {
  FirestoreStoreSettingsRepository({required FirebaseFirestore firestore})
    : _firestore = firestore;

  final FirebaseFirestore _firestore;

  @override
  Stream<BusinessHours> watchBusinessHours({required String storeId}) =>
      _firestore
          .doc('stores/$storeId/settings/businessHours')
          .snapshots()
          .map((snapshot) => businessHoursFromFirestore(snapshot.data()));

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
        (snapshot) => {
          for (final doc in snapshot.docs)
            if (doc.data()['isClosed'] == true)
              JstDate.parse(doc.data()['date']! as String),
        },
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
/// ドキュメントがなければ、すべての曜日を定休日にする。
BusinessHours businessHoursFromFirestore(Map<String, Object?>? data) {
  if (data == null) return BusinessHours.allClosed;
  return BusinessHours(
    byWeekday: {
      for (var i = 0; i < _weekdayFields.length; i++)
        if (data[_weekdayFields[i]] case final Map<String, Object?> day)
          DateTime.monday + i: DayHours(
            isOpen: day['isOpen']! as bool,
            openTime: JstTime.parse(day['openTime']! as String),
            closeTime: JstTime.parse(day['closeTime']! as String),
          ),
    },
  );
}

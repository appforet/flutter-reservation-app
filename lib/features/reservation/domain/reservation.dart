import 'package:freezed_annotation/freezed_annotation.dart';

part 'reservation.freezed.dart';

/// 予約の状態。
enum ReservationStatus {
  /// 予約済み。
  booked,

  /// キャンセル済み。
  cancelled,
}

/// 誰がキャンセルしたか（要件 41）。Firestore の `cancelledBy` と同じ綴り。
enum CancelledBy {
  /// お客さん。
  customer,

  /// スタッフ。
  staff,
}

/// 予約（`stores/{storeId}/reservations/{reservationId}`、技術的な決定 47）。
///
/// メニューの名前・所要時間・料金は、予約した時点のものを写して持つ（要件 42）。
@freezed
abstract class Reservation with _$Reservation {
  const factory Reservation({
    required String id,
    required String menuName,
    required int durationMinutes,
    required int priceYen,

    /// 開始時刻（UTC）。
    required DateTime startAt,
    required ReservationStatus status,

    /// 予約した時点のお客さんのお名前（`customerName`、技術的な決定 49）。
    /// スタッフの予約一覧に表示する（要件 45）。表示名がなかったときは空。
    @Default('') String customerName,

    /// 誰がキャンセルしたか。キャンセル済みの予約だけが持つ。
    CancelledBy? cancelledBy,
  }) = _Reservation;
  const Reservation._();

  /// 終了時刻（UTC）。開始時刻に所要時間を足した値（Firestore の `endAt` と同じ）。
  DateTime get endAt => startAt.add(Duration(minutes: durationMinutes));
}

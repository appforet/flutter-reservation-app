import 'package:freezed_annotation/freezed_annotation.dart';

part 'reservation.freezed.dart';

/// 予約の状態。
enum ReservationStatus {
  /// 予約済み。
  booked,

  /// キャンセル済み。
  cancelled,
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
  }) = _Reservation;
}

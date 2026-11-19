import 'package:freezed_annotation/freezed_annotation.dart';

part 'occupied_slot.freezed.dart';

/// 占有の記録（`stores/{storeId}/staffMembers/{staffMemberId}/slots/{slotId}`）。
///
/// 予約が占有する時間を 30 分ずつに分けたもの（技術的な決定 3・5）。
@freezed
abstract class OccupiedSlot with _$OccupiedSlot {
  const factory OccupiedSlot({
    /// 30 分の開始時刻（UTC）。
    required DateTime startAt,

    /// この時間を占有する予約の ID。
    required String reservationId,
  }) = _OccupiedSlot;
}

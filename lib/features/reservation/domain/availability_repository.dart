import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'availability_repository.g.dart';

/// 空き枠の計算に使う、担当者と占有の記録の読み込み。
abstract interface class AvailabilityRepository {
  /// 予約を受け付ける担当者（MVP の 1 人）を購読する。`isActive` の担当者が
  /// いなければ `null`。お客さんは担当者を選ばない（要件 15）。
  Stream<StaffMember?> watchAssignedStaffMember({required String storeId});

  /// [staffMemberId] の担当者の、開始時刻が [from] 以上 [to] 未満の占有の記録を購読する。
  Stream<List<OccupiedSlot>> watchOccupiedSlots({
    required String storeId,
    required String staffMemberId,
    required DateTime from,
    required DateTime to,
  });
}

/// 担当者と占有の記録のリポジトリ。`app_container.dart` で Firestore の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
AvailabilityRepository availabilityRepository(Ref ref) =>
    throw UnimplementedError('app_container.dart またはテストで差し替える');

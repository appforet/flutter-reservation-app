import 'package:freezed_annotation/freezed_annotation.dart';

part 'staff_member.freezed.dart';

/// 担当者（`stores/{storeId}/staffMembers/{staffMemberId}`）。MVP では 1 人（技術的な決定 54）。
@freezed
abstract class StaffMember with _$StaffMember {
  const factory StaffMember({
    /// 担当者の ID。
    required String id,

    /// 表示名。
    required String displayName,
  }) = _StaffMember;
}

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';

part 'new_reservation.freezed.dart';

/// 予約に写すお客さんのお名前の長さの上限（UTF-16 の単位。セキュリティルールと同じ）。
const maxCustomerNameLength = 100;

/// 予約に写すお客さんのお名前（技術的な決定 49）。表示名が長すぎるときは、
/// [maxCustomerNameLength] までに切り詰める（サロゲートペアの途中では切らない）。
/// 表示名がなければ空にする。
String customerNameOf(String? displayName) {
  final name = displayName ?? '';
  if (name.length <= maxCustomerNameLength) return name;
  final buffer = StringBuffer();
  for (final rune in name.runes) {
    final char = String.fromCharCode(rune);
    if (buffer.length + char.length > maxCustomerNameLength) break;
    buffer.write(char);
  }
  return buffer.toString();
}

/// これから作る予約（「予約を確定する」で書く内容）。
@freezed
abstract class NewReservation with _$NewReservation {
  const factory NewReservation({
    /// 予約するお客さんのアカウントの ID。
    required String customerUid,

    /// 予約した時点のお客さんのお名前（表示名、技術的な決定 49）。
    required String customerName,

    /// 予約を受け付ける担当者の ID。
    required String staffMemberId,

    /// 予約した時点のメニュー。名前・所要時間・料金を写す（要件 42）。
    required Menu menu,

    /// 開始時刻（UTC）。
    required DateTime startAt,
  }) = _NewReservation;
  const NewReservation._();

  /// 終了時刻。開始時刻に所要時間を足したもの。
  DateTime get endAt => startAt.add(Duration(minutes: menu.durationMinutes));

  /// 占有する 30 分ずつの開始時刻（例: 60 分なら 2 件、技術的な決定 3）。
  List<DateTime> get slotStarts => [
    for (var m = 0; m < menu.durationMinutes; m += slotMinutes)
      startAt.add(Duration(minutes: m)),
  ];
}

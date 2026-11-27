import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';

/// 最終受付が、営業時間の終了の何分前か（お店の画面の「（最終受付は終了30分前）」）。
///
/// 予約は、営業時間の終了までに終わる枠だけを受け付ける（slot_availability の
/// `markAt`）。営業時間もメニューの所要時間も 30 分（[slotMinutes]）単位なので、予約枠の
/// 間隔 [slotIntervalMinutes] が 30 分を割り切るとき（今の選択肢では 30 分）は、30 分の
/// 区切りがどれも予約枠の開始になり、最後に始められる枠は、終了から「いちばん短い
/// メニューの所要時間」だけ前になる。メニューの所要時間はスタッフが変えられるので、
/// 固定の文言にしない。
///
/// 予約枠の間隔が 30 分を割り切らないとき（60 分）は `null`（注記を出さない、#132）。
/// 60 分のときは、最後に始められる枠が営業時間の開始時刻によって変わり、曜日ごとに
/// 違うことがあるので、1 つの文言では正しく書けない（たとえば 10:00〜19:00 で 30 分の
/// メニューがあると、最後に始められるのは 18:00 で、終了の 60 分前になる）。
///
/// [publishedMenus] は、お客さんに出す公開中のメニュー。ないときも `null`。
int? lastReceptionMinutesBeforeClose(
  List<Menu> publishedMenus, {
  required int slotIntervalMinutes,
}) {
  if (slotMinutes % slotIntervalMinutes != 0 || publishedMenus.isEmpty) {
    return null;
  }
  return [
    for (final menu in publishedMenus) menu.durationMinutes,
  ].reduce((a, b) => a < b ? a : b);
}

import 'package:reservation_app/features/menu/domain/menu.dart';

/// 最終受付が、営業時間の終了の何分前か（お店の画面の「（最終受付は終了30分前）」）。
///
/// 予約は、営業時間の終了までに終わる枠だけを受け付ける（slot_availability の
/// `markAt`）。予約枠の間隔が 30 分なら、枠は営業開始から 30 分おきに並び、営業時間も
/// メニューの所要時間も 30 分単位なので、最後に始められる枠は、終了から「いちばん短い
/// メニューの所要時間」だけ前になる。メニューの所要時間はスタッフが変えられるので、
/// 固定の文言にしない。
///
/// 予約枠の間隔 [slotIntervalMinutes] が 30 分でないとき（60 分）は `null`（注記を
/// 出さない、#132）。60 分のときは、最後に始められる枠が営業時間の開始時刻によって
/// 変わり、曜日ごとに違うことがあるので、1 つの文言では正しく書けない（たとえば
/// 10:00〜19:00 で 30 分のメニューがあると、最後に始められるのは 18:00 で、終了の
/// 60 分前になる）。
///
/// [publishedMenus] は、お客さんに出す公開中のメニュー。ないときも `null`。
int? lastReceptionMinutesBeforeClose(
  List<Menu> publishedMenus, {
  required int slotIntervalMinutes,
}) {
  if (slotIntervalMinutes != 30 || publishedMenus.isEmpty) return null;
  return [
    for (final menu in publishedMenus) menu.durationMinutes,
  ].reduce((a, b) => a < b ? a : b);
}

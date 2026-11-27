import 'package:reservation_app/features/menu/domain/menu.dart';

/// 最終受付が、営業時間の終了の何分前か（お店の画面の「（最終受付は終了30分前）」）。
///
/// 予約は、営業時間の終了までに終わる枠だけを受け付ける（slot_availability の
/// `markAt`）。予約枠の間隔が 30 分なら、枠は営業開始から 30 分おきに並び、営業時間も
/// メニューの所要時間も 30 分単位なので、最後に始められる枠は、終了から「いちばん短い
/// メニューの所要時間」だけ前になる。メニューの所要時間はスタッフが変えられるので、
/// 固定の文言にしない。予約枠の間隔が 60 分のときは、営業時間によってはこれより前に
/// なる（ここでは予約枠の間隔を見ていない）。
///
/// [publishedMenus] は、お客さんに出す公開中のメニュー。ないときは `null`
/// （注記を出さない）。
int? lastReceptionMinutesBeforeClose(List<Menu> publishedMenus) {
  if (publishedMenus.isEmpty) return null;
  return [
    for (final menu in publishedMenus) menu.durationMinutes,
  ].reduce((a, b) => a < b ? a : b);
}

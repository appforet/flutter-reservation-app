import 'package:flutter/material.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約のキャンセルの確認を出す（要件 36）。お客さんの予約詳細と、スタッフの
/// 予約一覧（要件 46。[byStaff] を `true` にする）で使う。
///
/// 「キャンセルする」（スタッフは「キャンセルを確定」）なら `true`、「戻る」や
/// ダイアログの外を押して閉じたときは `false` を返す。
Future<bool> showCancelReservationDialog(
  BuildContext context, {
  required Reservation reservation,
  bool byStaff = false,
}) => showAppDialog(
  context,
  builder: (context) =>
      CancelReservationDialog(reservation: reservation, byStaff: byStaff),
);

/// 予約のキャンセルの確認。内容の箱に、キャンセルする予約の日時とメニューを出す。
///
/// - お客さん（D-01）: カレンダーのアイコン、題名「この予約をキャンセルしますか？」、
///   本文「キャンセル後は元に戻せません。」、ボタン「キャンセルする」「戻る」
/// - スタッフ（A-06）: アイコンなし、題名「{お客さんの名前} 様の予約をキャンセル」、
///   ボタン「キャンセルを確定」「戻る」（理由の選択とお知らせの送信は置かない）
///
/// デザイン案: docs/2-basic-design/design/DialogsUser.dc.html（D-01）、
/// docs/2-basic-design/design/DialogsAdmin.dc.html（A-06）
class CancelReservationDialog extends StatelessWidget {
  const CancelReservationDialog({
    required this.reservation,
    this.byStaff = false,
    super.key,
  });

  /// キャンセルする予約。
  final Reservation reservation;

  /// スタッフの予約一覧から開いたか。
  final bool byStaff;

  static const backKey = Key('cancelReservation.back');
  static const confirmKey = Key('cancelReservation.confirm');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final startAt = reservation.startAt;
    final details = <AppDialogDetail>[
      (
        label: l10n.reservationDateTimeLabel,
        value: l10n.selectedDateTimeValue(
          l10n.monthDayWeekdayOf(JstDate.fromInstant(startAt)),
          formatTime(JstTime.fromInstant(startAt)),
        ),
      ),
      (label: l10n.reservationMenuLabel, value: reservation.menuName),
    ];
    final name = reservation.customerName;
    return AppDialog(
      tone: AppDialogTone.danger,
      icon: byStaff ? null : AppIconGlyph.calendar,
      title: byStaff
          ? (name.isEmpty
                ? l10n.staffCancelConfirmTitleNoName
                : l10n.staffCancelConfirmTitle(name))
          : l10n.cancelConfirm,
      message: byStaff ? null : l10n.cancelConfirmNote,
      details: details,
      confirmLabel: byStaff
          ? l10n.staffCancelConfirmAction
          : l10n.cancelConfirmAction,
      cancelLabel: l10n.back,
      confirmKey: confirmKey,
      cancelKey: backKey,
    );
  }
}

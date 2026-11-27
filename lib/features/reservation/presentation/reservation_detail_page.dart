import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_timer.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/my_page_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_card.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/reservation/application/signed_in_customer_reservations_provider.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/customer_reservation_cancel_controller.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_display_status_badge.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約詳細の Key（文言の変更で壊れないもの）。
///
/// 前の予約一覧（`/reservations`）から役割が残る部品（キャンセルの操作）は、
/// 前の Key の値のままにする（技術的な決定 4）。
abstract final class ReservationDetailKeys {
  static const deadlineNotice = Key('reservationDetail.deadlineNotice');
  static const notFound = Key('reservationDetail.notFound');
  static const backToMypage = Key('reservationDetail.backToMypage');

  /// [reservationId] の予約の状態の印。
  ///
  /// 下に残るマイページの予約履歴の印（`MyPageKeys.status`。前の Key の値）と
  /// 重ならないように、別の値にする。
  static Key status(String reservationId) =>
      ValueKey('reservationDetail.status:$reservationId');

  /// [reservationId] の予約の「予約をキャンセルする」。
  static Key cancel(String reservationId) =>
      ValueKey('customerReservations.cancel:$reservationId');

  /// [reservationId] の予約のキャンセルの処理中の進行表示。
  static Key cancelling(String reservationId) =>
      ValueKey('customerReservations.cancelling:$reservationId');

  /// [reservationId] の予約の「キャンセルの期限を過ぎました。お店へお電話ください」
  /// （キャンセル受付期限を過ぎた予約に出す。期限によっては前日にも出る。#112 要件 16）。
  static Key cancelDeadlinePassedNotice(String reservationId) =>
      ValueKey('reservationDetail.cancelDeadlinePassedNotice:$reservationId');
}

/// 予約詳細（`/mypage/reservations/:reservationId`、技術的な決定 5・8）。
///
/// 状態・日時・メニュー・料金・お店と、これからの予約なら変更・キャンセルの期限と
/// 「予約をキャンセルする」を出す。予約は、ログイン中のお客さんの予約の購読から
/// ID で探し、見つからないとき（ない ID・ほかの人の予約の ID）は「予約が見つかりません」
/// とマイページに戻るボタンを出す。キャンセル受付期限（予約日の前日の設定の時刻）を
/// 過ぎたら、「予約をキャンセルする」の代わりに「キャンセルの期限を過ぎました。
/// お店へお電話ください」を出す（#112 要件 16）。
///
/// 予約の決まりの設定を読めないときは、既定の値では動かず、予約と同じ読み込みの
/// 失敗（再試行）を出す（#112 要件 20）。
///
/// デザイン案: docs/design/ReservationDetail.dc.html
class ReservationDetailPage extends ConsumerStatefulWidget {
  const ReservationDetailPage({required this.reservationId, super.key});

  final String reservationId;

  @override
  ConsumerState<ReservationDetailPage> createState() =>
      _ReservationDetailPageState();
}

class _ReservationDetailPageState extends ConsumerState<ReservationDetailPage>
    with SingleNavigation, RefreshTimer {
  /// 確認のダイアログを開いてから、キャンセルの処理が終わるまでの間か。
  /// この間は、次の「予約をキャンセルする」を受け付けない（ダイアログが 2 つ開かない
  /// ようにする）。
  bool _cancelInProgress = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final busy = ref
        .watch(customerReservationCancelControllerProvider)
        .isLoading;
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.reservationDetailTitle,
        onBack: _backToMypage,
      ),
      body: AsyncSection(
        value: combineAsync(
          [
            ref.watch(signedInCustomerReservationsProvider),
            ref.watch(bookingRulesProvider),
          ],
          () {
            final reservations = ref
                .read(signedInCustomerReservationsProvider)
                .requireValue;
            final rules = ref.read(bookingRulesProvider).requireValue;
            return (reservations: reservations, rules: rules);
          },
        ),
        onRetry: () => ref
          ..invalidate(customerReservationsProvider)
          ..invalidate(bookingRulesProvider),
        data: (loaded) {
          final reservation = loaded.reservations
              .where((reservation) => reservation.id == widget.reservationId)
              .firstOrNull;
          if (reservation == null) return _NotFound(onBack: _backToMypage);
          final deadlineHour = loaded.rules.customerCancelDeadlineHour;
          final now = ref.read(clockProvider).now();
          final status = reservationDisplayStatusOf(reservation, now: now);
          final cancelDeadline = customerCancelDeadlineOf(
            reservation.startAt,
            deadlineHour: deadlineHour,
          );
          // 開いたまま次の時刻になったら、描き直す。
          // - キャンセル受付期限（「予約をキャンセルする」を期限を過ぎた案内に替える、
          //   #112 要件 16）
          // - 開始時刻（「予約確定」から「来店済み」に替わる、要件 21）
          // - 次の日本時間の 0:00
          scheduleRefresh(
            now: now,
            deadline: status != ReservationDisplayStatus.upcoming
                ? null
                : now.isBefore(cancelDeadline)
                ? cancelDeadline
                : reservation.startAt,
          );
          return _Detail(
            reservation: reservation,
            status: status,
            deadlineHour: deadlineHour,
            canCancel: canCustomerCancel(
              reservation,
              now: now,
              deadlineHour: deadlineHour,
            ),
            busy: busy,
            onCancel: () => unawaited(_cancel(reservation)),
          );
        },
      ),
    );
  }

  /// マイページに戻る。予約詳細は `/mypage` の下に積んであるので、戻れるときは
  /// 閉じて戻る（`go` で移ると、Web のブラウザの履歴が 1 件増え、ブラウザの戻るで
  /// 予約詳細がもう一度開く）。戻れないときだけ `/mypage` に移る。
  void _backToMypage() => navigateOnce(() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.mypage);
    }
  });

  /// 確認のダイアログを出し、「キャンセルする」ならキャンセルする（要件 36・59・62）。
  ///
  /// ダイアログが出る前の二度押しや、処理中の「予約をキャンセルする」では何もしない
  /// （要件 60）。
  Future<void> _cancel(Reservation reservation) async {
    if (_cancelInProgress) return;
    _cancelInProgress = true;
    try {
      await _confirmAndCancel(reservation);
    } finally {
      _cancelInProgress = false;
    }
  }

  Future<void> _confirmAndCancel(Reservation reservation) async {
    final confirmed = await showCancelReservationDialog(
      context,
      reservation: reservation,
    );
    if (!confirmed || !mounted) return;
    final l10n = AppLocalizations.of(context);
    // 認証の失効は、ダイアログ（D-11）を出してからログイン画面へ（要件 63、#87
    // 要件 36）。それ以外は、画面を移動せずに「保存できませんでした。…」を出す
    // （要件 59）。キャンセルの間に画面を離れても知らせられるよう、先に取り出しておく。
    final onFailure = WriteFailureHandler.of(
      context,
      ref,
      signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
    );
    final result = await ref
        .read(customerReservationCancelControllerProvider.notifier)
        .cancel(reservation);
    // 確認の間に期限を過ぎていたとき（結果が null）は、何も書いていない。描き直して、
    // 「キャンセルの期限を過ぎました。…」に替える。
    if (mounted) setState(() {});
    switch (result) {
      case AsyncData() when mounted:
        // 元の画面のまま、画面下部に出す（要件 62）。
        showWriteSucceeded(context, l10n.reservationCancelled);
      case AsyncError(:final error):
        await onFailure(error);
      case _:
        break;
    }
  }
}

/// 予約が見つからないときの「予約が見つかりません」と「マイページに戻る」。
class _NotFound extends StatelessWidget {
  const _NotFound({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      key: ReservationDetailKeys.notFound,
      padding: _bodyPadding(context),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MyPageSizes.sectionContentGap,
            children: [
              Text(
                l10n.reservationNotFound,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: ReservationDetailSizes.infoValueFontSize,
                  color: AppColors.ink,
                ),
              ),
              AppOutlinedButton(
                key: ReservationDetailKeys.backToMypage,
                label: l10n.backToMypage,
                onPressed: onBack,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 本文の余白。下は、MediaQuery の下の余白（下のタブの中では 0）を足す。
EdgeInsets _bodyPadding(BuildContext context) =>
    MyPageSizes.bodyPadding.copyWith(
      bottom:
          MyPageSizes.bodyPadding.bottom + MediaQuery.paddingOf(context).bottom,
    );

/// 予約の中身。
class _Detail extends StatelessWidget {
  const _Detail({
    required this.reservation,
    required this.status,
    required this.deadlineHour,
    required this.canCancel,
    required this.busy,
    required this.onCancel,
  });

  final Reservation reservation;
  final ReservationDisplayStatus status;

  /// キャンセル受付期限（予約日の前日の何時まで）。
  final int deadlineHour;

  /// キャンセル受付期限より前で、お客さんがキャンセルできるか（#112 要件 12）。
  final bool canCancel;

  /// キャンセルの処理中か。処理中は「予約をキャンセルする」を押せず、進行表示を出す。
  final bool busy;

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final id = reservation.id;
    final upcoming = status == ReservationDisplayStatus.upcoming;
    return ListView(
      padding: _bodyPadding(context),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MyPageSizes.sectionGap,
          children: [
            _Hero(reservation: reservation, status: status),
            _Info(reservation: reservation),
            if (upcoming)
              _DeadlineNotice(
                reservation: reservation,
                deadlineHour: deadlineHour,
              ),
            if (upcoming && canCancel)
              _CancelButton(
                buttonKey: ReservationDetailKeys.cancel(id),
                progressKey: ReservationDetailKeys.cancelling(id),
                busy: busy,
                onPressed: onCancel,
              )
            else if (upcoming)
              Text(
                l10n.cancelDeadlinePassedNotice,
                key: ReservationDetailKeys.cancelDeadlinePassedNotice(id),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: ReservationDetailSizes.noticeFontSize,
                  color: AppColors.sub,
                ),
              ),
          ],
        ),
        // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
        const SnackBarInsetSpacer(),
      ],
    );
  }
}

/// 状態の印・日付・時刻のカード。
class _Hero extends StatelessWidget {
  const _Hero({required this.reservation, required this.status});

  final Reservation reservation;
  final ReservationDisplayStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final start = reservation.startAt;
    final end = reservation.endAt;
    return Container(
      padding: ReservationDetailSizes.heroPadding,
      decoration: const BoxDecoration(
        color: AppColors.soft,
        borderRadius: BorderRadius.all(
          Radius.circular(ReservationDetailSizes.heroRadius),
        ),
      ),
      child: Column(
        spacing: ReservationDetailSizes.heroGap,
        children: [
          ReservationDisplayStatusBadge(
            key: ReservationDetailKeys.status(reservation.id),
            status: status,
          ),
          Text(
            l10n.monthDayWeekdayOf(JstDate.fromInstant(start)),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: AppFonts.heading,
              fontFamilyFallback: AppFonts.headingFallback,
              fontSize: ReservationDetailSizes.heroDateFontSize,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          Text(
            l10n.reservationDetailTimeRange(
              formatTime(JstTime.fromInstant(start)),
              formatTime(JstTime.fromInstant(end)),
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: ReservationDetailSizes.heroTimeFontSize,
              fontWeight: FontWeight.w700,
              color: AppColors.pd,
            ),
          ),
        ],
      ),
    );
  }
}

/// メニュー・料金・お店のカード。
class _Info extends StatelessWidget {
  const _Info({required this.reservation});

  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const divider = Divider(
      height: MyPageSizes.rowDividerThickness,
      thickness: MyPageSizes.rowDividerThickness,
      color: AppColors.line,
    );
    return AppCard(
      padding: ReservationDetailSizes.infoPadding,
      child: Column(
        children: [
          _InfoRow(
            icon: Icons.format_list_bulleted_rounded,
            label: l10n.reservationDetailMenuLabel,
            value: l10n.reservationMenuWithDuration(
              reservation.menuName,
              reservation.durationMinutes,
            ),
          ),
          divider,
          _InfoRow(
            icon: Icons.currency_yen_rounded,
            label: l10n.reservationDetailPriceLabel,
            value: l10n.reservationDetailPrice(reservation.priceYen),
          ),
          divider,
          _InfoRow(
            icon: Icons.place_outlined,
            label: l10n.reservationDetailStoreLabel,
            value: '${l10n.storeName}\n${l10n.storeAddress}',
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: ReservationDetailSizes.infoRowPadding,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: ReservationDetailSizes.infoRowGap,
      children: [
        Icon(
          icon,
          size: ReservationDetailSizes.infoIconSize,
          color: AppColors.pd,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: ReservationDetailSizes.infoLineGap,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: ReservationDetailSizes.infoLabelFontSize,
                  color: AppColors.sub,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: ReservationDetailSizes.infoValueFontSize,
                  height: ReservationDetailSizes.infoValueHeight,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// 変更・キャンセルの期限の案内。期限の時刻は、キャンセル受付期限の直前の時刻
/// （前日18時なら「前日 17:59 まで」）を出す（#112 要件 16・21）。
class _DeadlineNotice extends StatelessWidget {
  const _DeadlineNotice({
    required this.reservation,
    required this.deadlineHour,
  });

  final Reservation reservation;
  final int deadlineHour;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lastMinute = customerCancelLastMinuteOf(
      reservation.startAt,
      deadlineHour: deadlineHour,
    );
    return Container(
      key: ReservationDetailKeys.deadlineNotice,
      padding: ReservationDetailSizes.noticePadding,
      decoration: const BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.all(
          Radius.circular(ReservationDetailSizes.noticeRadius),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: ReservationDetailSizes.noticeGap,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: ReservationDetailSizes.noticeIconSize,
            color: AppColors.accent,
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: l10n.cancelDeadlineNoticeLead),
                  TextSpan(
                    text: l10n.cancelDeadlineNoticeDeadline(
                      formatTime(JstTime.fromInstant(lastMinute)),
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: l10n.cancelDeadlineNoticeTail),
                ],
              ),
              style: const TextStyle(
                fontSize: ReservationDetailSizes.noticeFontSize,
                height: ReservationDetailSizes.noticeHeight,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 「予約をキャンセルする」（差し色の文字だけのボタン）。
class _CancelButton extends StatelessWidget {
  const _CancelButton({
    required this.buttonKey,
    required this.progressKey,
    required this.busy,
    required this.onPressed,
  });

  /// ボタンの Key（テストで、押せるかどうかを確かめる）。
  final Key buttonKey;
  final Key progressKey;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TextButton(
      key: buttonKey,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size.fromHeight(
          ReservationDetailSizes.cancelButtonHeight,
        ),
        textStyle: const TextStyle(
          fontFamily: AppFonts.body,
          fontSize: ReservationDetailSizes.cancelButtonFontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
      // 処理中は押せない状態にして、進行表示を出す（要件 60）。
      onPressed: busy ? null : onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: ReservationDetailSizes.actionsGap,
        children: [
          if (busy)
            SizedBox.square(
              key: progressKey,
              dimension: ReservationDetailSizes.cancelProgressSize,
              child: const CircularProgressIndicator(
                strokeWidth: ReservationDetailSizes.cancelProgressStrokeWidth,
              ),
            ),
          Flexible(
            child: Text(
              l10n.cancelReservationLink,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

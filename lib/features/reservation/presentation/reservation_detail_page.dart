import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/my_page_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_card.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_detail_view_model.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_display_status_badge.dart';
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
/// デザイン案: docs/2-basic-design/design/ReservationDetail.dc.html
class ReservationDetailPage extends ConsumerStatefulWidget {
  const ReservationDetailPage({required this.reservationId, super.key});

  final String reservationId;

  @override
  ConsumerState<ReservationDetailPage> createState() =>
      _ReservationDetailPageState();
}

class _ReservationDetailPageState extends ConsumerState<ReservationDetailPage>
    with SingleNavigation {
  /// 確認のダイアログを開いてから、キャンセルの処理が終わるまでの間か。
  /// この間は、次の「予約をキャンセルする」を受け付けない（ダイアログが 2 つ開かない
  /// ようにする）。
  bool _cancelInProgress = false;

  /// アプリが前面に戻ったことを知るためのもの。
  late final AppLifecycleListener _lifecycle;

  ReservationDetailViewModelProvider get _viewModel =>
      reservationDetailViewModelProvider(widget.reservationId);

  @override
  void initState() {
    super.initState();
    // Android では、端末のスリープ中に Timer が進まない。前面に戻ったら、その時点の
    // 時刻で求め直させ、タイマーも仕掛け直させる（#202 要件 18）。
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (mounted) ref.read(_viewModel.notifier).refresh();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.reservationDetailTitle,
        onBack: _backToMypage,
      ),
      body: AsyncSection(
        value: ref.watch(_viewModel),
        onRetry: ref.read(_viewModel.notifier).retry,
        data: (state) => switch (state) {
          ReservationDetailNotFound() => _NotFound(onBack: _backToMypage),
          final ReservationDetailFound found => _Detail(
            state: found,
            onCancel: () => unawaited(_cancel(found.reservation)),
          ),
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
    final viewModel = ref.read(_viewModel.notifier);
    // 認証の失効は、ダイアログ（D-11）を出してからログイン画面へ（要件 63、#87
    // 要件 36）。それ以外は、画面を移動せずに「保存できませんでした。…」を出す
    // （要件 59）。キャンセルの間に画面を離れても知らせられるよう、先に取り出しておく。
    final onFailure = WriteFailureHandler(
      context,
      signOut: viewModel.signOutAfterSessionExpired,
    );
    // 確認の間に期限を過ぎていたとき（結果が null）は、何も書いていない。表示は
    // ViewModel が求め直して、「キャンセルの期限を過ぎました。…」に替える。
    final result = await viewModel.cancel(reservation);
    switch (result) {
      case ReservationDetailCancelSucceeded() when mounted:
        // 元の画面のまま、画面下部に出す（要件 62）。
        showWriteSucceeded(context, l10n.reservationCancelled);
      case ReservationDetailCancelFailed(:final error):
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
                  fontSize: ReservationDetailSizes.notFoundFontSize,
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
EdgeInsets _bodyPadding(BuildContext context) => AppSizes.pagePadding.copyWith(
  bottom: AppSizes.pagePadding.bottom + MediaQuery.paddingOf(context).bottom,
);

/// 予約の中身。
class _Detail extends StatelessWidget {
  const _Detail({required this.state, required this.onCancel});

  final ReservationDetailFound state;

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reservation = state.reservation;
    final id = reservation.id;
    final upcoming = state.status == ReservationDisplayStatus.upcoming;
    return ListView(
      padding: _bodyPadding(context),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MyPageSizes.sectionGap,
          children: [
            _Hero(reservation: reservation, status: state.status),
            _Info(reservation: reservation),
            if (upcoming)
              _DeadlineNotice(lastMinute: state.cancelLastMinute),
            if (upcoming && state.canCancel)
              _CancelButton(
                buttonKey: ReservationDetailKeys.cancel(id),
                progressKey: ReservationDetailKeys.cancelling(id),
                busy: state.cancelling,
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
      height: AppSizes.dividerThickness,
      thickness: AppSizes.dividerThickness,
      color: AppColors.line,
    );
    return AppCard(
      padding: AppSizes.infoCardPadding,
      child: Column(
        children: [
          _InfoRow(
            glyph: AppIconGlyph.list,
            label: l10n.reservationDetailMenuLabel,
            value: l10n.reservationMenuWithDuration(
              reservation.menuName,
              reservation.durationMinutes,
            ),
          ),
          divider,
          _InfoRow(
            glyph: AppIconGlyph.yen,
            label: l10n.reservationDetailPriceLabel,
            value: l10n.reservationDetailPrice(reservation.priceYen),
          ),
          divider,
          _InfoRow(
            glyph: AppIconGlyph.mapPin,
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
    required this.glyph,
    required this.label,
    required this.value,
  });

  final AppIconGlyph glyph;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: AppSizes.infoRowPadding,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSizes.infoRowGap,
      children: [
        AppIcon(
          glyph,
          size: AppSizes.infoIconSize,
          color: AppColors.pd,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSizes.infoLabelGap,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: AppSizes.infoLabelFontSize,
                  color: AppColors.sub,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: AppSizes.infoValueFontSize,
                  height: AppSizes.infoValueLineHeight,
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
  const _DeadlineNotice({required this.lastMinute});

  /// キャンセルできる最後の分（キャンセル受付期限の直前の時刻）。
  final DateTime lastMinute;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
          const AppIcon(
            AppIconGlyph.info,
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

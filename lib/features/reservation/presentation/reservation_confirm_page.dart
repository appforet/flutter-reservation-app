import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_reservation_steps.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/reservation/application/slot_availability_providers.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_rejection.dart';
import 'package:reservation_app/features/reservation/presentation/booking_action_bar.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_controller.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_summary_card.dart';
import 'package:reservation_app/features/reservation/presentation/slot_conflict_dialog.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 内容の確認の Key（文言の変更で壊れないもの）。
abstract final class ReservationConfirmKeys {
  static const confirmButton = Key('confirm.submit');
  static const progress = Key('confirm.progress');

  /// 予約の内容のカードの下の、キャンセル受付期限の 1 行（#112 要件 17）。
  static const cancelDeadline = Key('confirm.cancelDeadline');
}

/// 予約の流れの 3: 内容の確認（`/reserve/confirm`、要件 25・27・30・31、#33 要件 26）。
///
/// 「予約を確定する」を押すまで、Firestore には何も書かない（要件 27）。
///
/// デザイン案: docs/design/BookConfirm.dc.html
class ReservationConfirmPage extends ConsumerWidget {
  const ReservationConfirmPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final draft = ref.watch(reservationFlowProvider);
    final menu = draft.menu;
    final startAt = draft.startAt;
    // 確定の処理は、選んだメニューと日時ごとに分かれている。今の選択の結果にだけ
    // 反応し、前の流れ（処理中にタブで離れたものなど）の結果は受け取らない。
    final controller = menu == null || startAt == null
        ? null
        : reservationConfirmControllerProvider(menu.id, startAt);
    final busy = controller != null && ref.watch(controller).isLoading;
    // 予約に写すお名前と同じもの（技術的な決定 49）を出す。
    final customerName = switch (ref.watch(appSessionProvider)) {
      SignedIn(:final user) => customerNameOf(user.displayName),
      _ => null,
    };

    if (controller != null) {
      ref.listen(controller, (previous, next) {
        switch (next) {
          case AsyncData() when previous?.isLoading ?? false:
            // 完了画面は、メニュー選択の上に置き換えて開く。完了画面の「戻る」は
            // メニュー選択に戻り、内容の確認には戻らない（要件 28）。前の失敗の
            // 通知が出ていれば、完了画面には持ち込まない。
            ScaffoldMessenger.of(context).removeCurrentSnackBar();
            context.go(AppRoutes.reserveComplete);
          case AsyncError(:final error, isLoading: false):
            unawaited(_onFailed(context, ref, error));
          default:
            break;
        }
      });
    }

    // 処理中は「戻る」で閉じない（閉じても処理は続くが、結果が見えなくなる）。
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppTopBar(
          title: l10n.reserveFlowTitle,
          // 処理中は PopScope が閉じさせない（maybePop はそれに従う）。
          onBack: () => Navigator.maybePop(context),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppReservationSteps(current: ReservationStep.confirm),
            // 日時まで選ばずに開いたときは、経路の redirect でメニュー選択に戻す。
            if (menu != null && startAt != null)
              Expanded(
                child: ListView(
                  padding: AppSizes.bookingBodyPadding,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.confirmHeading,
                        style: const TextStyle(
                          fontFamily: AppFonts.heading,
                          fontFamilyFallback: AppFonts.headingFallback,
                          fontSize: AppSizes.bookingHeadingFontSize,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSizes.bookingConfirmGap),
                    ReservationSummaryCard(
                      menu: menu,
                      startAt: startAt,
                      showPrice: true,
                      customerName: customerName,
                    ),
                    const SizedBox(height: AppSizes.bookingConfirmNoteGap),
                    // キャンセル受付期限の 1 行。設定を読めないときは、この場所だけに
                    // 再試行を出す（既定の値の時刻は出さない。#112 要件 20）。
                    AsyncSection(
                      value: ref.watch(bookingRulesProvider),
                      onRetry: () => ref.invalidate(bookingRulesProvider),
                      data: (rules) => Text(
                        l10n.confirmCancelDeadlineNote(
                          formatTime(
                            JstTime.fromInstant(
                              customerCancelLastMinuteOf(
                                startAt,
                                deadlineHour: rules.customerCancelDeadlineHour,
                              ),
                            ),
                          ),
                        ),
                        key: ReservationConfirmKeys.cancelDeadline,
                        style: const TextStyle(
                          fontSize: AppSizes.bookingConfirmNoteFontSize,
                          height: AppSizes.bookingConfirmNoteLineHeight,
                          color: AppColors.sub,
                        ),
                      ),
                    ),
                    // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
                    const SnackBarInsetSpacer(),
                  ],
                ),
              ),
          ],
        ),
        // 画面下部の通知は、bottomNavigationBar の上に出る（ボタンに重ならない、#53）。
        bottomNavigationBar: controller == null
            ? null
            : BookingActionBar(
                // 処理中は押せない状態にして進行表示を出す（要件 30・60）。
                button: AppPrimaryButton(
                  key: ReservationConfirmKeys.confirmButton,
                  label: l10n.confirmButton,
                  busy: busy,
                  busyKey: ReservationConfirmKeys.progress,
                  onPressed: () =>
                      unawaited(_confirm(context, ref, controller)),
                ),
              ),
      ),
    );
  }

  /// 「予約を確定する」。結果は、画面に残っていれば上の `ref.listen` で受け取る。
  ///
  /// 処理中に別のタブなどで画面を離れたときは、認証の失効だけを知らせる（ダイアログ
  /// （D-11）を出してログアウトする。#87 要件 36）。そのために、出し先などを先に
  /// 取り出しておく。それ以外の失敗は、今までどおり記録だけにする。
  Future<void> _confirm(
    BuildContext context,
    WidgetRef ref,
    ReservationConfirmControllerProvider controller,
  ) async {
    final onExpired = WriteFailureHandler.of(
      context,
      ref,
      signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
    );
    final result = await ref.read(controller.notifier).confirm();
    if (context.mounted) return;
    if (result case AsyncError(:final WriteSessionExpiredException error)) {
      await onExpired(error);
    }
  }

  /// 確定できなかったときの画面の動き（技術的な決定 52）。
  Future<void> _onFailed(
    BuildContext context,
    WidgetRef ref,
    Object error,
  ) async {
    final l10n = AppLocalizations.of(context);
    switch (error) {
      case WriteConflictException():
        // 通知は出さず、予約の重複のダイアログ（D-05）を出す。どう閉じても
        // 日時選択に戻す（#87 要件 35）。
        await showSlotConflictDialog(context);
        if (!context.mounted) return;
        _backToDatetime(context, ref);
      case OutsideBookingPeriodRejection():
        _backToDatetime(context, ref, message: l10n.outsideBookingPeriod);
      case MenuChangedRejection():
        // メニュー選択には最新のメニューが出ているので、選び直してもらう。
        final messenger = ScaffoldMessenger.of(context);
        context.go(AppRoutes.reserve);
        showAppSnackBarOn(
          messenger,
          l10n.menuChanged,
          kind: AppToastKind.error,
        );
      case UpcomingLimitRejection():
        showAppSnackBar(
          context,
          l10n.upcomingLimitReached,
          kind: AppToastKind.error,
        );
      default:
        // 認証の失効は、ダイアログ（D-11）を閉じたらログアウトしてログイン画面へ
        // （要件 63、#87 要件 36）。それ以外は、画面を
        // 移動せず、選んだ内容も消さずに「保存できませんでした。…」を出す（要件 59）。
        await handleWriteFailure(
          context,
          ref,
          error,
          signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
        );
    }
  }

  /// 選んでいたメニューのまま、選んだ日を含む週の表（日時選択）に戻し、
  /// [message] があれば画面下部に出す（要件 31、#33 要件 40）。表は占有の記録を
  /// 購読しているので、最新の状態で出る。
  void _backToDatetime(
    BuildContext context,
    WidgetRef ref, {
    String? message,
  }) {
    final startAt = ref.read(reservationFlowProvider).startAt;
    final messenger = ScaffoldMessenger.of(context);
    // 開いたまま日付が変わっていたら、予約できる期間を求め直す。占有の記録と
    // 担当者は購読しているので、競合の元になった記録はもう届いている。
    ref.invalidate(bookingPeriodProvider);
    context.go(
      AppRoutes.reserveDatetime,
      extra: startAt == null ? null : JstDate.fromInstant(startAt),
    );
    if (message != null) {
      showAppSnackBarOn(messenger, message, kind: AppToastKind.error);
    }
  }
}

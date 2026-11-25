import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/reservation/application/slot_availability_providers.dart';
import 'package:reservation_app/features/reservation/domain/reservation_rejection.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_controller.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_steps.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_summary_card.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 内容の確認の Key（文言の変更で壊れないもの）。
abstract final class ReservationConfirmKeys {
  static const confirmButton = Key('confirm.submit');
  static const progress = Key('confirm.progress');
}

/// 予約の流れの 3: 内容の確認（`/reserve/confirm`、要件 25・27・30・31、#33 要件 26）。
///
/// 「予約を確定する」を押すまで、Firestore には何も書かない（要件 27）。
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
        appBar: AppBar(
          title: Text(l10n.reserveTitle),
          actions: const [AccountMenuButton()],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ReservationSteps(current: ReservationStep.confirm),
            // 日時まで選ばずに開いたときは、経路の redirect でメニュー選択に戻す。
            if (menu != null && startAt != null)
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        l10n.confirmHeading,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    ReservationSummaryCard(menu: menu, startAt: startAt),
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
            // 浮いたタブバーのぶんの余白（外枠が渡す）の上に置く。
            : SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: _ConfirmButton(
                    busy: busy,
                    onPressed: () =>
                        unawaited(ref.read(controller.notifier).confirm()),
                  ),
                ),
              ),
      ),
    );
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
        _backToDatetime(context, ref, l10n.slotConflict);
      case OutsideBookingPeriodRejection():
        _backToDatetime(context, ref, l10n.outsideBookingPeriod);
      case MenuChangedRejection():
        // メニュー選択には最新のメニューが出ているので、選び直してもらう。
        final messenger = ScaffoldMessenger.of(context);
        final errorColor = Theme.of(context).colorScheme.error;
        context.go(AppRoutes.reserve);
        showAppSnackBarOn(messenger, l10n.menuChanged, errorColor: errorColor);
      case UpcomingLimitRejection():
        showAppSnackBar(context, l10n.upcomingLimitReached, error: true);
      default:
        // 認証の失効はログアウトしてログイン画面へ（要件 63）。それ以外は、画面を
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
  /// 画面下部に [message] を出す（要件 31、#33 要件 40）。表は占有の記録を
  /// 購読しているので、最新の状態で出る。
  void _backToDatetime(BuildContext context, WidgetRef ref, String message) {
    final startAt = ref.read(reservationFlowProvider).startAt;
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    // 開いたまま日付が変わっていたら、予約できる期間を求め直す。占有の記録と
    // 担当者は購読しているので、競合の元になった記録はもう届いている。
    ref.invalidate(bookingPeriodProvider);
    context.go(
      AppRoutes.reserveDatetime,
      extra: startAt == null ? null : JstDate.fromInstant(startAt),
    );
    showAppSnackBarOn(messenger, message, errorColor: errorColor);
  }
}

/// 「予約を確定する」。処理中は押せない状態にして進行表示を出す（要件 30・60）。
class _ConfirmButton extends StatelessWidget {
  const _ConfirmButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FilledButton(
      key: ReservationConfirmKeys.confirmButton,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      onPressed: busy ? null : onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          if (busy)
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                key: ReservationConfirmKeys.progress,
                strokeWidth: 2.5,
              ),
            ),
          Text(l10n.confirmButton),
        ],
      ),
    );
  }
}

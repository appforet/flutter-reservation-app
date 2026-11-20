import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_summary_card.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 完了画面の Key（文言の変更で壊れないもの）。
abstract final class ReservationCompleteKeys {
  static const back = Key('complete.back');
  static const viewReservations = Key('complete.viewReservations');
}

/// 予約の流れの 4: 完了（`/reserve/complete`、要件 25・28、#33 要件 24）。
///
/// 手順の表示は出さない（画面に共通の決まり 2）。
class ReservationCompletePage extends ConsumerWidget {
  const ReservationCompletePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final draft = ref.watch(reservationFlowProvider);
    final menu = draft.menu;
    final startAt = draft.startAt;
    return Scaffold(
      appBar: AppBar(
        // 「戻る」はメニュー選択に戻る。内容の確認には戻らない（要件 28）。
        leading: IconButton(
          key: ReservationCompleteKeys.back,
          tooltip: l10n.backToMenuSelection,
          icon: const BackButtonIcon(),
          onPressed: () => context.go(AppRoutes.reserve),
        ),
        title: Text(l10n.reserveTitle),
        actions: const [AccountMenuButton()],
      ),
      // 予約が完了していないときは、経路の redirect でメニュー選択に戻す。
      body: menu == null || startAt == null
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                    children: [
                      Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.secondaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Icon(
                              Icons.check,
                              size: 44,
                              color: colors.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n.reservationCompleted,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 24),
                      ReservationSummaryCard(menu: menu, startAt: startAt),
                      // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
                      const SnackBarInsetSpacer(),
                    ],
                  ),
                ),
                Padding(
                  // 下は、浮いたタブバーのぶんの余白（外枠が渡す）を足す。
                  padding: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    16 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: FilledButton(
                    key: ReservationCompleteKeys.viewReservations,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      textStyle: const TextStyle(fontSize: 16),
                    ),
                    onPressed: () => context.go(AppRoutes.reservations),
                    child: Text(l10n.viewReservations),
                  ),
                ),
              ],
            ),
    );
  }
}

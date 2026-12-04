import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_view_model.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_summary_card.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 完了画面の Key（文言の変更で壊れないもの）。
abstract final class ReservationCompleteKeys {
  /// 「ホームに戻る」。
  static const backToHome = Key('complete.backToHome');
}

/// 予約の流れの 4: 完了（`/reserve/complete`、要件 25・28、#33 要件 24）。
///
/// 手順の表示と上部のバーは出さない。端末の「戻る」はメニュー選択に戻り、
/// 内容の確認には戻らない（要件 28。完了画面はメニュー選択の上に置き換えて開く）。
///
/// デザイン案: docs/2-basic-design/design/BookDone.dc.html
class ReservationCompletePage extends ConsumerWidget {
  const ReservationCompletePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(reservationCompleteViewModelProvider);
    const padding = AppSizes.bookingDonePadding;
    return Scaffold(
      // 予約が完了していないときは、経路の redirect でメニュー選択に戻す。
      body: state == null
          ? const SizedBox.shrink()
          : SafeArea(
              // 下は、MediaQuery の下の余白（下のタブの中では 0）を足す。
              bottom: false,
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: padding.copyWith(
                        bottom:
                            padding.bottom +
                            MediaQuery.paddingOf(context).bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSizes.bookingDoneGap,
                        children: [
                          const Center(child: _DoneMark()),
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.reservationCompleted,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: AppFonts.heading,
                                fontFamilyFallback: AppFonts.headingFallback,
                                fontSize: AppSizes.bookingDoneTitleFontSize,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          Text(
                            l10n.reservationCompletedMessage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: AppSizes.bookingDoneMessageFontSize,
                              height: AppSizes.bookingDoneMessageLineHeight,
                              color: AppColors.sub,
                            ),
                          ),
                          ReservationSummaryCard(
                            menu: state.menu,
                            startAt: state.startAt,
                            showsYear: state.showsYear,
                          ),
                          const Spacer(),
                          AppPrimaryButton(
                            key: ReservationCompleteKeys.backToHome,
                            label: l10n.backToHome,
                            onPressed: () => context.go(AppRoutes.home),
                          ),
                          // 通知が出ている間も、ボタンを通知の上に出せる（#56）。
                          const SnackBarInsetSpacer(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// 完了の印（薄い丸の中に、メインの色の丸とチェック）。
class _DoneMark extends StatelessWidget {
  const _DoneMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.bookingDoneOuterCircleSize,
      height: AppSizes.bookingDoneOuterCircleSize,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.soft,
        shape: BoxShape.circle,
      ),
      child: Container(
        width: AppSizes.bookingDoneInnerCircleSize,
        height: AppSizes.bookingDoneInnerCircleSize,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
        child: const AppIcon(
          AppIconGlyph.check,
          size: AppSizes.bookingDoneCheckIconSize,
          color: AppColors.onp,
          strokeWidth: AppSizes.bookingDoneCheckStrokeWidth,
        ),
      ),
    );
  }
}

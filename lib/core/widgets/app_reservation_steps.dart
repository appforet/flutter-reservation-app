import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約の流れの手順。
enum ReservationStep { menu, datetime, confirm }

/// 予約の流れの 1〜3 の画面の上に出す、手順の表示「1 メニュー / 2 日時 / 3 確認」（要件 7）。
///
/// 済んだ手順はチェックの丸、今の手順は番号の丸（どちらもメインの色）、まだの手順は
/// 枠線の丸で見分ける。済んだ手順のあとの線はメインの色になる。
///
/// デザイン案: docs/2-basic-design/design/BookMenu.dc.html・BookDate.dc.html・BookConfirm.dc.html の
/// `aria-label="ステップ n / 3"`
class AppReservationSteps extends StatelessWidget {
  const AppReservationSteps({required this.current, super.key});

  final ReservationStep current;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = {
      ReservationStep.menu: l10n.reserveStepMenu,
      ReservationStep.datetime: l10n.reserveStepDatetime,
      ReservationStep.confirm: l10n.reserveStepConfirm,
    };
    return Semantics(
      container: true,
      label: l10n.reserveStepsLabel,
      child: Padding(
        padding: AppSizes.stepsPadding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final step in ReservationStep.values) ...[
              if (step.index > 0)
                Expanded(
                  child: Container(
                    key: AppReservationStepsKeys.connector(step),
                    height: AppSizes.stepConnectorThickness,
                    margin: const EdgeInsets.only(
                      top:
                          (AppSizes.stepCircleSize -
                              AppSizes.stepConnectorThickness) /
                          2,
                    ),
                    decoration: BoxDecoration(
                      color: step.index <= current.index
                          ? AppColors.primary
                          : AppColors.line,
                      borderRadius: BorderRadius.circular(
                        AppSizes.stepConnectorThickness / 2,
                      ),
                    ),
                  ),
                ),
              _Step(
                key: AppReservationStepsKeys.step(step),
                number: step.index + 1,
                label: labels[step]!,
                state: step.index < current.index
                    ? _StepState.done
                    : step == current
                    ? _StepState.current
                    : _StepState.upcoming,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// [AppReservationSteps] の部品の Key（テストで使う）。
abstract final class AppReservationStepsKeys {
  static Key step(ReservationStep step) =>
      ValueKey('reservationSteps.step.${step.name}');

  /// [step] の前の線。
  static Key connector(ReservationStep step) =>
      ValueKey('reservationSteps.connector.${step.name}');
}

enum _StepState { done, current, upcoming }

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.label,
    required this.state,
    super.key,
  });

  final int number;
  final String label;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reached = state != _StepState.upcoming;
    const numberStyle = TextStyle(
      fontSize: AppSizes.stepNumberFontSize,
      fontWeight: FontWeight.w700,
      height: AppSizes.stepNumberLineHeight,
    );
    final circle = Container(
      width: AppSizes.stepCircleSize,
      height: AppSizes.stepCircleSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: reached ? AppColors.primary : AppColors.surface,
        border: reached
            ? null
            : Border.all(
                color: AppColors.line,
                width: AppSizes.stepCircleBorderWidth,
              ),
      ),
      child: switch (state) {
        _StepState.done => AppIcon(
          AppIconGlyph.check,
          size: AppSizes.stepCheckIconSize,
          color: AppColors.onp,
          strokeWidth: AppSizes.stepCheckStrokeWidth,
          semanticLabel: l10n.reserveStepDone,
        ),
        _StepState.current => Text(
          '$number',
          style: numberStyle.copyWith(color: AppColors.onp),
          // 丸の大きさは変わらないので、数字は文字の大きさの設定で大きくしない。
          textScaler: TextScaler.noScaling,
        ),
        _StepState.upcoming => Text(
          '$number',
          style: numberStyle.copyWith(color: AppColors.sub),
          textScaler: TextScaler.noScaling,
        ),
      },
    );
    return Semantics(
      selected: state == _StepState.current,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: AppSizes.stepWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSizes.stepLabelGap,
          children: [
            ExcludeSemantics(
              excluding: state != _StepState.done,
              child: circle,
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: AppSizes.stepLabelFontSize,
                fontWeight: FontWeight.w700,
                color: reached ? AppColors.pd : AppColors.sub,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:reservation_app/core/widgets/app_reservation_steps.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

export 'package:reservation_app/core/widgets/app_reservation_steps.dart'
    show ReservationStep;

/// 予約の流れの 1〜3 の画面の上に出す、手順の表示「メニュー」「日時」「確認」
/// （画面に共通の決まり 2）。今の手順は主な色、済んだ手順はミントの印で見分ける。
///
/// デザイン案の見た目の部品は `AppReservationSteps`（`lib/core/widgets/`）。
/// 予約の流れの画面を作り直すとき（#95）に、そちらに置き換えてこのファイルを消す。
class ReservationSteps extends StatelessWidget {
  const ReservationSteps({required this.current, super.key});

  final ReservationStep current;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = {
      ReservationStep.menu: l10n.reserveStepMenu,
      ReservationStep.datetime: l10n.reserveStepDatetime,
      ReservationStep.confirm: l10n.reserveStepConfirm,
    };
    final divider = Theme.of(context).colorScheme.outlineVariant;
    return Semantics(
      container: true,
      label: l10n.reserveStepsLabel,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Row(
          spacing: 8,
          children: [
            for (final step in ReservationStep.values) ...[
              if (step.index > 0)
                Expanded(child: Container(height: 1, color: divider)),
              _Step(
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

enum _StepState { done, current, upcoming }

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.label, required this.state});

  final int number;
  final String label;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final badge = switch (state) {
      _StepState.done => CircleAvatar(
        radius: 11,
        backgroundColor: colors.secondaryContainer,
        child: Icon(
          Icons.check,
          size: 14,
          color: colors.onSecondaryContainer,
          semanticLabel: l10n.reserveStepDone,
        ),
      ),
      _StepState.current => CircleAvatar(
        radius: 11,
        backgroundColor: colors.primary,
        child: Text(
          '$number',
          style: TextStyle(fontSize: 12, color: colors.onPrimary),
        ),
      ),
      _StepState.upcoming => Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: colors.outline),
        ),
        child: Text('$number', style: const TextStyle(fontSize: 12)),
      ),
    };
    return Semantics(
      selected: state == _StepState.current,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ExcludeSemantics(
            excluding: state != _StepState.done,
            child: badge,
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: state == _StepState.current
                  ? FontWeight.w700
                  : FontWeight.w400,
              color: state == _StepState.current
                  ? colors.onSurface
                  : colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

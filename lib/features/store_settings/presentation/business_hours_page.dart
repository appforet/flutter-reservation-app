import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_impact_dialog.dart';
import 'package:reservation_app/features/store_settings/presentation/store_settings_providers.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 営業時間の画面の Key（文言の変更で壊れないもの）。
abstract final class BusinessHoursKeys {
  /// [weekday] の「営業する」のスイッチ。
  static Key openSwitch(int weekday) => ValueKey('hours.isOpen:$weekday');

  /// [weekday] の開始時刻の選択。
  static Key openTime(int weekday) => ValueKey('hours.openTime:$weekday');

  /// [weekday] の終了時刻の選択。
  static Key closeTime(int weekday) => ValueKey('hours.closeTime:$weekday');

  /// [weekday] の「定休日」の表示。
  static Key regularHoliday(int weekday) =>
      ValueKey('hours.regularHoliday:$weekday');

  /// 時刻の選択肢（開いた一覧の中の [time] の行）。
  static Key timeOption(JstTime time) =>
      ValueKey('hours.timeOption:${time.toHhMm()}');

  static const save = Key('hours.save');
  static const saving = Key('hours.saving');
}

/// 営業時間（`/staff/settings/hours`、要件 48・49）。
///
/// 曜日ごとの行に、営業するかのスイッチと、開始・終了時刻の選択を置く。
/// 定休日の行は「定休日」と出す。画面下部に「保存する」。
class BusinessHoursPage extends ConsumerStatefulWidget {
  const BusinessHoursPage({super.key});

  @override
  ConsumerState<BusinessHoursPage> createState() => _BusinessHoursPageState();
}

class _BusinessHoursPageState extends ConsumerState<BusinessHoursPage> {
  /// 画面で編集している営業時間。最初の読み込みまでは `null`。
  BusinessHours? _draft;

  /// [_draft] の元にした、保存済みの営業時間。
  BusinessHours? _saved;

  @override
  void initState() {
    super.initState();
    // 届いた値の反映は、描画（build）ではなく、届いたときに行う。
    ref.listenManual(editingBusinessHoursProvider, (_, next) {
      if (next case AsyncData(:final value)) _receive(value);
    }, fireImmediately: true);
  }

  /// 保存済みの営業時間 [hours] が届いたら、編集の元にする。
  ///
  /// 編集していなければ、届いた値をそのまま出す（他の方が変えた設定も反映する）。
  /// 編集の途中なら、入力した内容を消さない。
  void _receive(BusinessHours hours) {
    final saved = BusinessHours.editable(hours);
    setState(() {
      if (_draft == null || _draft == _saved) _draft = saved;
      _saved = saved;
    });
  }

  /// [draft] を保存する。予約済みの予約にかかるときは、先に確認を出す（要件 53）。
  /// 「戻る」なら保存せず、入力した内容はそのまま残す。
  Future<void> _save(BusinessHours draft) => ref
      .read(businessHoursSaverProvider.notifier)
      .save(
        draft,
        before: _saved!,
        confirm: (count) async =>
            mounted && await showSettingsImpactDialog(context, count: count),
      );

  void _update(int weekday, DayHours hours) =>
      setState(() => _draft = _draft!.withDay(weekday, hours));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saving = ref.watch(businessHoursSaverProvider).isLoading;

    ref.listen(businessHoursSaverProvider, (previous, next) {
      if (previous?.isLoading != true || next.isLoading) return;
      switch (next) {
        case AsyncError(:final error):
          unawaited(handleWriteFailure(context, ref, error));
        case AsyncData(value: SettingsWriteStep.saved):
          showWriteSucceeded(context, l10n.saved);
        case AsyncData() || AsyncLoading():
          break;
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.businessHoursTitle),
        actions: const [AccountMenuButton()],
      ),
      body: AsyncSection(
        value: ref.watch(editingBusinessHoursProvider),
        onRetry: () => ref.invalidate(editingBusinessHoursProvider),
        data: (_) {
          // 値が届いた直後で、まだ反映していない間は、読み込み中のままにする。
          final draft = _draft;
          if (draft == null) return const LoadingSection();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (
                      var weekday = DateTime.monday;
                      weekday <= DateTime.sunday;
                      weekday++
                    )
                      _DayRow(
                        weekday: weekday,
                        hours: draft.byWeekday[weekday]!,
                        enabled: !saving,
                        onChanged: (hours) => _update(weekday, hours),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: _SaveButton(
                  saving: saving,
                  onPressed: draft.canSave
                      ? () => unawaited(_save(draft))
                      : null,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 1 つの曜日の行。曜日・スイッチ・開始〜終了（定休日なら「定休日」）。
class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.weekday,
    required this.hours,
    required this.enabled,
    required this.onChanged,
  });

  final int weekday;
  final DayHours hours;
  final bool enabled;
  final ValueChanged<DayHours> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final weekdayName = l10n.weekdayNameOf(weekday);
    // 終了が開始より後でない行は、時刻の枠をエラーの色にする（要件 49）。
    final invalid = !hours.canSave;
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        spacing: 10,
        children: [
          SizedBox(
            width: 24,
            child: Text(
              weekdayName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          Semantics(
            container: true,
            label: l10n.businessHoursOpenSwitch(weekdayName),
            child: Switch(
              key: BusinessHoursKeys.openSwitch(weekday),
              value: hours.isOpen,
              onChanged: enabled
                  ? (isOpen) => onChanged(hours.copyWith(isOpen: isOpen))
                  : null,
            ),
          ),
          Expanded(
            child: hours.isOpen
                ? Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _TimeSelect(
                        key: BusinessHoursKeys.openTime(weekday),
                        label: l10n.openTimeLabel,
                        value: hours.openTime,
                        invalid: invalid,
                        onChanged: enabled
                            ? (time) =>
                                  onChanged(hours.copyWith(openTime: time))
                            : null,
                      ),
                      Text(
                        l10n.businessHoursSeparator,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      _TimeSelect(
                        key: BusinessHoursKeys.closeTime(weekday),
                        label: l10n.closeTimeLabel,
                        value: hours.closeTime,
                        invalid: invalid,
                        onChanged: enabled
                            ? (time) =>
                                  onChanged(hours.copyWith(closeTime: time))
                            : null,
                      ),
                    ],
                  )
                : Text(
                    l10n.regularHoliday,
                    key: BusinessHoursKeys.regularHoliday(weekday),
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// 時刻の選択。30 分単位の時刻だけを選べる（要件 49）。
class _TimeSelect extends StatelessWidget {
  const _TimeSelect({
    required this.label,
    required this.value,
    required this.invalid,
    required this.onChanged,
    super.key,
  });

  final String label;
  final JstTime value;
  final bool invalid;
  final ValueChanged<JstTime>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 30 分単位でない時刻が保存されていたとき（開発者が直接書いたなど）も、
    // 今の値を出せるよう、選択肢に加える。そのままでは保存できない。
    final options = businessHoursTimeOptions.contains(value)
        ? businessHoursTimeOptions
        : ([...businessHoursTimeOptions, value]..sort());
    return Semantics(
      container: true,
      label: label,
      child: Container(
        height: 40,
        padding: const EdgeInsets.only(left: 12, right: 4),
        decoration: BoxDecoration(
          border: Border.all(color: invalid ? colors.error : colors.outline),
          borderRadius: BorderRadius.circular(4),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<JstTime>(
            value: value,
            onChanged: onChanged == null
                ? null
                : (time) {
                    if (time != null) onChanged!(time);
                  },
            menuMaxHeight: 320,
            style: TextStyle(
              fontSize: 15,
              color: colors.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            // 押す前の表示には Key を付けない（開いた一覧の行と Key が重ならないように）。
            selectedItemBuilder: (context) => [
              for (final option in options)
                Center(child: Text(formatTime(option))),
            ],
            items: [
              for (final option in options)
                DropdownMenuItem(
                  key: BusinessHoursKeys.timeOption(option),
                  value: option,
                  child: Text(formatTime(option)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 「保存する」。処理中は押せず、進行表示を出す（要件 60）。
class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.saving, required this.onPressed});

  final bool saving;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FilledButton(
      key: BusinessHoursKeys.save,
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      onPressed: saving ? null : onPressed,
      child: saving
          ? const SizedBox.square(
              key: BusinessHoursKeys.saving,
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(l10n.saveButton),
    );
  }
}

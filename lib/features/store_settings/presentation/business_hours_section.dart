import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_list_card.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 曜日ごとの営業時間の欄の Key（文言の変更で壊れないもの）。
abstract final class BusinessHoursKeys {
  /// [weekday] の「営業日にする」のスイッチ。
  static Key openSwitch(int weekday) => ValueKey('hours.isOpen:$weekday');

  /// [weekday] の営業時間の枠（開始〜終了の時刻の選択を囲む）。
  static Key hoursRange(int weekday) => ValueKey('hours.range:$weekday');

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

/// 曜日ごとの営業時間のカード（要件 48・49）。
///
/// 月〜日の行に、曜日・営業時間の枠（開始〜終了の時刻の選択。定休日なら「定休日」）・
/// 「営業日にする」のスイッチを並べる。編集した内容は [onChanged] で渡し、保存は
/// 画面（`SchedulePage`）の「保存する」で行う。
///
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html の「曜日ごとの営業時間」
class BusinessHoursCard extends StatelessWidget {
  const BusinessHoursCard({
    required this.hours,
    required this.enabled,
    required this.onChanged,
    super.key,
  });

  /// 画面で編集している営業時間。
  final BusinessHours hours;

  /// 操作できるか（保存の処理中は `false`）。
  final bool enabled;

  /// 曜日（`DateTime.monday`〜`DateTime.sunday`）の営業時間を変えたときに呼ぶ。
  final void Function(int weekday, DayHours hours) onChanged;

  @override
  Widget build(BuildContext context) {
    return ScheduleListCard(
      children: [
        for (
          var weekday = DateTime.monday;
          weekday <= DateTime.sunday;
          weekday++
        )
          _DayRow(
            weekday: weekday,
            hours: hours.byWeekday[weekday]!,
            enabled: enabled,
            onChanged: (dayHours) => onChanged(weekday, dayHours),
          ),
      ],
    );
  }
}

/// 1 つの曜日の行。曜日・営業時間の枠（定休日なら「定休日」）・スイッチ。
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
    final weekdayName = l10n.weekdayNameOf(weekday);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.listRowMinHeight),
      child: Padding(
        padding: AppSizes.listRowPadding,
        child: Row(
          spacing: AppSizes.scheduleRowGap,
          children: [
            SizedBox(
              width: AppSizes.scheduleWeekdayWidth,
              child: Text(
                weekdayName,
                style: const TextStyle(
                  fontSize: AppSizes.listRowFontSize,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: hours.isOpen
                    ? _HoursRange(
                        weekday: weekday,
                        hours: hours,
                        enabled: enabled,
                        onChanged: onChanged,
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.scheduleTimeHorizontalPadding,
                        ),
                        child: Text(
                          l10n.regularHoliday,
                          key: BusinessHoursKeys.regularHoliday(weekday),
                          style: const TextStyle(
                            fontSize: AppSizes.scheduleTimeFontSize,
                            color: AppColors.sub,
                          ),
                        ),
                      ),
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
                // デザイン案のスイッチ（52×32、オンは primary・オフは line の地に白の丸）。
                activeTrackColor: AppColors.primary,
                inactiveTrackColor: AppColors.line,
                thumbColor: const WidgetStatePropertyAll(AppColors.surface),
                trackOutlineColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                // 丸の大きさをオンとオフでそろえる（アイコンがあると、オフの丸も大きくなる）。
                thumbIcon: const WidgetStatePropertyAll(Icon(null)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 営業時間の枠。開始〜終了の時刻の選択を、1 つの枠（デザイン案の「10:00 〜 20:00」の
/// ボタン）に並べる。終了が開始より後でないときは、枠を差し色にする（要件 49）。
class _HoursRange extends StatelessWidget {
  const _HoursRange({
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
    final invalid = !hours.canSave;
    // 枠は中身の幅にする（デザイン案のボタンと同じ）。高さは 44 以上で、時刻を上下の中央に置く。
    return Container(
      key: BusinessHoursKeys.hoursRange(weekday),
      constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
      decoration: BoxDecoration(
        color: AppColors.bg,
        border: Border.all(
          color: invalid ? AppColors.accent : AppColors.line,
        ),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppSizes.scheduleTimeRadius),
        ),
      ),
      // 文字を大きくして 1 行に収まらないときは、折り返して枠が伸びる。
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        runAlignment: WrapAlignment.center,
        spacing: AppSizes.scheduleTimeSeparatorGap,
        children: [
          // 枠の左右の余白（`padding:0 12px`）は、それぞれの時刻の押せる範囲に含める。
          _TimeSelect(
            key: BusinessHoursKeys.openTime(weekday),
            padding: const EdgeInsetsDirectional.only(
              start: AppSizes.scheduleTimeHorizontalPadding,
            ),
            label: l10n.openTimeLabel,
            value: hours.openTime,
            onChanged: enabled
                ? (time) => onChanged(hours.copyWith(openTime: time))
                : null,
          ),
          Text(l10n.businessHoursSeparator, style: _timeStyle),
          _TimeSelect(
            key: BusinessHoursKeys.closeTime(weekday),
            padding: const EdgeInsetsDirectional.only(
              end: AppSizes.scheduleTimeHorizontalPadding,
            ),
            label: l10n.closeTimeLabel,
            value: hours.closeTime,
            onChanged: enabled
                ? (time) => onChanged(hours.copyWith(closeTime: time))
                : null,
          ),
        ],
      ),
    );
  }
}

/// 営業時間の枠の時刻の文字（`font-size:14px;font-weight:500;tabular-nums`）。
///
/// 時刻の選択（DropdownButton）は、この文字の形をそのまま使い、テーマの文字の
/// 形と合わせないので、フォントも指定する。
const _timeStyle = TextStyle(
  fontFamily: AppFonts.body,
  fontSize: AppSizes.scheduleTimeFontSize,
  fontWeight: FontWeight.w500,
  color: AppColors.ink,
  fontFeatures: [FontFeature.tabularFigures()],
);

/// 時刻の選択。30 分単位の時刻だけを選べる（要件 49）。
///
/// 押す前は時刻だけを出す（枠と矢印は出さず、[_HoursRange] の枠に収める）。
/// 押せる範囲は 44×44 以上（枠の高さいっぱい）にする。
class _TimeSelect extends StatelessWidget {
  const _TimeSelect({
    required this.padding,
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  /// 時刻の文字のまわりの、押せる範囲に含める余白。
  final EdgeInsetsGeometry padding;

  final String label;
  final JstTime value;
  final ValueChanged<JstTime>? onChanged;

  @override
  Widget build(BuildContext context) {
    // 30 分単位でない時刻が保存されていたとき（開発者が直接書いたなど）も、
    // 今の値を出せるよう、選択肢に加える。そのままでは保存できない。
    final options = businessHoursTimeOptions.contains(value)
        ? businessHoursTimeOptions
        : ([...businessHoursTimeOptions, value]..sort());
    return Semantics(
      container: true,
      label: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: AppSizes.tapTarget,
          minHeight: AppSizes.tapTarget,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<JstTime>(
            value: value,
            onChanged: onChanged == null
                ? null
                : (time) {
                    if (time != null) onChanged!(time);
                  },
            isDense: true,
            padding: padding,
            icon: const SizedBox.shrink(),
            menuMaxHeight: AppSizes.scheduleTimeMenuMaxHeight,
            style: _timeStyle,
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

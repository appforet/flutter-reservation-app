import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/domain/week_grid.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 週の表の Key（文言の変更で壊れないもの）。
abstract final class WeekTableKeys {
  /// 日付 [date] の [time] のます目。
  static Key cell(JstDate date, JstTime time) =>
      ValueKey('slotCell:${date.toIsoString()}T${time.toHhMm()}');

  /// 日付 [date] の列の見出し。
  static Key header(JstDate date) =>
      ValueKey('slotHeader:${date.toIsoString()}');

  /// ます目の行の部分（表の中ではスクロールしない）。
  static const body = Key('slotTable.body');
}

/// 日時選択の週の表（#33 要件 28〜35・41〜43）。縦が時刻（予約枠の間隔の刻み、#112 要件 15）、横が 7 日。
///
/// ◎ は予約できる枠、× は予約できない枠、「休」はお休み（定休日・休業日）の日、
/// 「−」は営業時間外・予約できる期間の外。◎ を押すと [onSelect] を呼ぶ。
/// 当日予約を受け付けないときの今日の列は、見出しを「今日」にし、空いている枠を
/// 電話の印にする。電話の印を押すと [onCall] を呼ぶ（デザイン案 BookDate）。
/// 選んでいる枠（[selected]）はメインの色の地にし、その日の見出しを薄い地にする。
///
/// 横には並べきり（横スクロールなし）、縦は営業時間のすべての行を並べる。表の中では
/// スクロールせず、画面の本文全体のスクロールで見る（高さの制約のない場所に置く）。
///
/// デザイン案: docs/2-basic-design/design/BookDate.dc.html の `role="table"`
class WeekTable extends StatelessWidget {
  const WeekTable({
    required this.grid,
    required this.onSelect,
    required this.onCall,
    this.selected,
    super.key,
  });

  final WeekGrid grid;

  /// ◎ のますを押したとき。
  final void Function(JstDate date, JstTime time) onSelect;

  /// 電話の印のますを押したとき。
  final void Function(JstDate date, JstTime time) onCall;

  /// 選んでいる枠の開始時刻（UTC）。予約できる枠のときだけ渡す。
  final DateTime? selected;

  /// 表の部分に空けておく最低の高さ（見出しの行と 3 行ぶん）。
  ///
  /// 読み込み中・失敗の表示のとき、表の部分が縮みすぎないように使う。
  static double minHeightOf(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    const padding = AppSizes.weekTablePadding;
    return padding.vertical +
        _headerHeightOf(scaler) +
        AppSizes.weekTableHeaderBottomPadding +
        _rowHeightOf(scaler) * 3;
  }

  /// 見出しの行の高さ。文字を大きくしても曜日と日付が欄からはみ出さないよう広げる。
  static double _headerHeightOf(TextScaler scaler) => math.max(
    AppSizes.weekTableHeaderHeight,
    (scaler.scale(AppSizes.weekTableWeekdayFontSize) +
                scaler.scale(AppSizes.weekTableDateFontSize)) *
            AppSizes.weekTableHeaderLineHeight +
        AppSizes.weekTableCellPadding * 4,
  );

  /// 行の高さ。文字を大きくしても印が行からはみ出さないよう、文字に合わせて広げる。
  static double _rowHeightOf(TextScaler scaler) => math.max(
    AppSizes.weekTableRowHeight,
    scaler.scale(AppSizes.weekTableAvailableMarkFontSize) *
            AppSizes.weekTableAvailableMarkLineHeight +
        AppSizes.weekTableCellPadding * 2,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final rowHeight = _rowHeightOf(scaler);
    final timeColumnWidth = math.max(
      AppSizes.weekTableTimeColumnWidth,
      scaler.scale(AppSizes.weekTableTimeFontSize) *
          AppSizes.weekTableTimeColumnWidthFactor,
    );
    final selected = this.selected;
    final selectedDate = selected == null
        ? null
        : JstDate.fromInstant(selected);
    final selectedTime = selected == null
        ? null
        : JstTime.fromInstant(selected);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        // 枠線の太さは Border.all の既定の 1 で、AppSizes.weekTableBorderWidth と同じ
        // （既定と同じ値を書くと lint に止められるので、書いていない）。
        // 定数を変えるときは、ここに太さを書き足して、下の切り抜きの角とそろえる。
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(AppSizes.cardRadius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          AppSizes.cardRadius - AppSizes.weekTableBorderWidth,
        ),
        child: Padding(
          padding: AppSizes.weekTablePadding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  bottom: AppSizes.weekTableHeaderBottomPadding,
                ),
                child: _HeaderRow(
                  dates: grid.dates,
                  callOnlyDays: grid.callOnlyDays,
                  selectedDate: selectedDate,
                  timeColumnWidth: timeColumnWidth,
                  height: _headerHeightOf(scaler),
                ),
              ),
              Column(
                key: WeekTableKeys.body,
                children: [
                  for (var row = 0; row < grid.times.length; row++)
                    CustomPaint(
                      // 毎時 0 分の行の上は実線、30 分の行の上は点線。
                      foregroundPainter: _RowLinePainter(
                        dashed: grid.times[row].minute != 0,
                      ),
                      child: SizedBox(
                        height: rowHeight,
                        child: Row(
                          children: [
                            _TimeCell(
                              time: grid.times[row],
                              width: timeColumnWidth,
                            ),
                            for (var col = 0; col < grid.dates.length; col++)
                              Expanded(
                                child: _MarkCell(
                                  key: WeekTableKeys.cell(
                                    grid.dates[col],
                                    grid.times[row],
                                  ),
                                  mark: grid.marks[row][col],
                                  closedDay: grid.closedDays[col],
                                  selected:
                                      grid.dates[col] == selectedDate &&
                                      grid.times[row] == selectedTime,
                                  label: l10n.monthDayWeekdayOf(
                                    grid.dates[col],
                                  ),
                                  time: grid.times[row],
                                  onTap: () => onSelect(
                                    grid.dates[col],
                                    grid.times[row],
                                  ),
                                  onCall: () => onCall(
                                    grid.dates[col],
                                    grid.times[row],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.dates,
    required this.callOnlyDays,
    required this.selectedDate,
    required this.timeColumnWidth,
    required this.height,
  });

  final List<JstDate> dates;

  /// 列の日が、当日予約を受け付けないときの今日か（[WeekGrid.callOnlyDays]）。
  final List<bool> callOnlyDays;
  final JstDate? selectedDate;
  final double timeColumnWidth;
  final double height;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: height,
      child: Row(
        children: [
          SizedBox(
            width: timeColumnWidth,
            child: Semantics(
              label: l10n.timeColumnLabel,
              header: true,
              excludeSemantics: true,
              child: Center(
                child: _Fit(
                  child: Text(
                    l10n.timeColumnHeader,
                    style: const TextStyle(
                      fontSize: AppSizes.weekTableDateFontSize,
                      color: AppColors.sub,
                    ),
                  ),
                ),
              ),
            ),
          ),
          for (final (index, date) in dates.indexed)
            Expanded(
              child: Semantics(
                key: WeekTableKeys.header(date),
                header: true,
                selected: date == selectedDate,
                // 電話で受ける今日の列は、読み上げでも「今日」と分かるようにする。
                label: callOnlyDays[index]
                    ? l10n.weekTableTodayLabel(l10n.monthDayWeekdayOf(date))
                    : l10n.monthDayWeekdayOf(date),
                excludeSemantics: true,
                child: Container(
                  decoration: BoxDecoration(
                    color: date == selectedDate
                        ? AppColors.soft
                        : callOnlyDays[index]
                        ? AppColors.bg
                        : null,
                    borderRadius: BorderRadius.circular(
                      AppSizes.weekTableCellRadius,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      // 土曜は青、日曜は赤（#33 要件 31）。電話で受ける今日は sub。
                      color: callOnlyDays[index]
                          ? AppColors.sub
                          : switch (date.weekday) {
                              DateTime.saturday => AppColors.saturday,
                              DateTime.sunday => AppColors.sunday,
                              _ => AppColors.ink,
                            },
                      height: AppSizes.weekTableHeaderLineHeight,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Fit(
                          child: Text(
                            callOnlyDays[index]
                                ? l10n.weekTableToday
                                : l10n.weekdayOf(date),
                            style: const TextStyle(
                              fontSize: AppSizes.weekTableWeekdayFontSize,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        _Fit(
                          child: Text(
                            l10n.monthDaySlash(date.month, date.day),
                            style: const TextStyle(
                              fontSize: AppSizes.weekTableDateFontSize,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TimeCell extends StatelessWidget {
  const _TimeCell({required this.time, required this.width});

  final JstTime time;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      // 各ます目の読み上げに時刻を含めるので、時刻の列は読み上げない。
      child: ExcludeSemantics(
        child: Center(
          child: _Fit(
            child: Text(
              formatTime(time),
              style: const TextStyle(
                fontSize: AppSizes.weekTableTimeFontSize,
                color: AppColors.sub,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ます目。◎ と電話の印のますだけを押せる対象にする（#33 要件 42）。
class _MarkCell extends StatelessWidget {
  const _MarkCell({
    required this.mark,
    required this.closedDay,
    required this.selected,
    required this.label,
    required this.time,
    required this.onTap,
    required this.onCall,
    super.key,
  });

  final SlotMark mark;

  /// お休み（定休日・休業日）の日の列か。
  final bool closedDay;

  /// 選んでいる枠か。
  final bool selected;

  /// 日付の読み上げ（「11月20日（金）」）。
  final String label;
  final JstTime time;
  final VoidCallback onTap;

  /// 電話の印を押したとき。
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final timeText = formatTime(time);
    if (mark == SlotMark.callToBook) {
      return Semantics(
        label: l10n.slotCallToBookLabel(label, timeText),
        button: true,
        excludeSemantics: true,
        onTap: onCall,
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.weekTableCellPadding),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AppSizes.weekTableCellRadius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onCall,
              child: const Center(
                child: _Fit(
                  child: AppIcon(
                    AppIconGlyph.phone,
                    size: AppSizes.weekTableCallIconSize,
                    color: AppColors.pd,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    const closedStyle = TextStyle(
      fontSize: AppSizes.weekTableClosedMarkFontSize,
      fontWeight: FontWeight.w700,
      color: AppColors.sub,
    );
    final (text, style, background, semanticsLabel) = switch (mark) {
      SlotMark.available => (
        l10n.slotMarkAvailable,
        TextStyle(
          fontFamily: AppFonts.body,
          fontSize: AppSizes.weekTableAvailableMarkFontSize,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
          color: selected ? AppColors.onp : AppColors.primary,
        ),
        null,
        l10n.slotAvailableLabel(label, timeText),
      ),
      SlotMark.unavailable => (
        l10n.slotMarkUnavailable,
        const TextStyle(
          fontSize: AppSizes.weekTableUnavailableMarkFontSize,
          color: AppColors.sub,
        ),
        null,
        l10n.slotUnavailableLabel(label, timeText),
      ),
      SlotMark.notAccepting when closedDay => (
        l10n.slotMarkClosed,
        closedStyle,
        AppColors.bg,
        l10n.slotClosedLabel(label, timeText),
      ),
      SlotMark.notAccepting || SlotMark.callToBook => (
        l10n.slotMarkNotAccepting,
        closedStyle,
        AppColors.bg,
        l10n.slotNotAcceptingLabel(label, timeText),
      ),
    };
    final markText = _Fit(child: Text(text, style: style));
    final available = mark == SlotMark.available;
    return Semantics(
      label: semanticsLabel,
      button: available,
      selected: available && selected,
      excludeSemantics: true,
      onTap: available ? onTap : null,
      child: Container(
        color: background,
        padding: const EdgeInsets.all(AppSizes.weekTableCellPadding),
        alignment: Alignment.center,
        child: available
            ? Material(
                color: selected ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(
                  AppSizes.weekTableCellRadius,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: Center(child: markText),
                ),
              )
            : markText,
      ),
    );
  }
}

/// 行の上の線（実線または点線）。
class _RowLinePainter extends CustomPainter {
  const _RowLinePainter({required this.dashed});

  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    const y = 0.5;
    if (!dashed) {
      canvas.drawLine(const Offset(0, y), Offset(size.width, y), paint);
      return;
    }
    const dash = AppSizes.weekTableDashLength;
    for (var x = 0.0; x < size.width; x += dash * 2) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + dash, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RowLinePainter oldDelegate) =>
      oldDelegate.dashed != dashed;
}

/// 列の幅に収まらないときだけ縮める。文字を大きくしても隣と重ならないようにする。
class _Fit extends StatelessWidget {
  const _Fit({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: child);
}

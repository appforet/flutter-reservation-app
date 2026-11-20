import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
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

  /// 縦にスクロールする部分（ます目の行）。
  static const body = Key('slotTable.body');
}

/// 日時選択の週の表（#33 要件 28〜35・41〜43）。縦が時刻（30 分刻み）、横が 7 日。
///
/// 横には並べきり（横スクロールなし）、縦は行の部分だけをスクロールする。
/// 日付の見出しの行はスクロールの外に置くので、縦にスクロールしても画面に残る。
/// 時刻の列は各行の左端にあり、横にはスクロールしないので、常に画面に残る。
class WeekTable extends StatelessWidget {
  const WeekTable({required this.grid, required this.onSelect, super.key});

  final WeekGrid grid;

  /// ○ のますを押したとき。
  final void Function(JstDate date, JstTime time) onSelect;

  /// 時刻の列の、文字の倍率が 1 のときの幅。
  static const _timeColumnWidth = 46.0;

  /// 見出しの行の、上下それぞれの余白。
  static const _headerVerticalPadding = 4.0;

  /// 見出しの日付・曜日の文字の大きさと、行の高さ（文字の大きさに対する倍率）。
  static const _headerDayFontSize = 15.0;
  static const _headerWeekdayFontSize = 11.0;
  static const _headerLineHeight = 1.2;

  /// ○ の印の文字の大きさ。行の高さもこれに合わせる。
  static const _availableMarkFontSize = 15.0;

  /// 縦が足りないときにも保つ、表の高さ（見出しの行と 3 行ぶん）。
  ///
  /// 本文全体をスクロールする画面（日時選択、#60）が、表をこれより低くしない
  /// ために使う。外枠と見出しの下の線は、中身の上に描くだけで高さを取らない。
  static double minHeightOf(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final headerHeight =
        _headerVerticalPadding * 2 +
        (scaler.scale(_headerDayFontSize) +
                scaler.scale(_headerWeekdayFontSize)) *
            _headerLineHeight;
    return headerHeight + _rowHeightOf(scaler) * 3;
  }

  /// 行の高さ。文字を大きくしても印が行からはみ出さないよう、文字に合わせて広げる。
  static double _rowHeightOf(TextScaler scaler) =>
      math.max(32, scaler.scale(_availableMarkFontSize) * 1.5).toDouble();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final rowHeight = _rowHeightOf(scaler);
    final timeColumnWidth = math.max(
      _timeColumnWidth,
      scaler.scale(11) * 3.6,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.slotTableBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Column(
          children: [
            _HeaderRow(dates: grid.dates, timeColumnWidth: timeColumnWidth),
            Expanded(
              child: SingleChildScrollView(
                key: WeekTableKeys.body,
                // 端で跳ね返らずに、行き過ぎた分を知らせる（OverscrollNotification）。
                // 本文全体をスクロールする画面が、それを受けて本文を動かす（#60）。
                physics: const ClampingScrollPhysics(),
                child: Column(
                  children: [
                    for (var row = 0; row < grid.times.length; row++)
                      SizedBox(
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
                                  label: l10n.monthDayWeekdayOf(
                                    grid.dates[col],
                                  ),
                                  time: grid.times[row],
                                  onTap: () => onSelect(
                                    grid.dates[col],
                                    grid.times[row],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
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

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.dates, required this.timeColumnWidth});

  final List<JstDate> dates;
  final double timeColumnWidth;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppTheme.slotTableHeader,
        border: Border(bottom: BorderSide(color: AppTheme.slotTableBorder)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: timeColumnWidth,
              child: Semantics(label: l10n.timeColumnLabel, header: true),
            ),
            for (final date in dates)
              Expanded(
                child: Semantics(
                  key: WeekTableKeys.header(date),
                  header: true,
                  label: l10n.monthDayWeekdayOf(date),
                  excludeSemantics: true,
                  child: Container(
                    decoration: const BoxDecoration(
                      border: Border(
                        left: BorderSide(color: AppTheme.slotTableGrid),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      vertical: WeekTable._headerVerticalPadding,
                    ),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        // 土曜は青、日曜は赤（#33 要件 31）。
                        color: switch (date.weekday) {
                          DateTime.saturday => AppTheme.saturdayText,
                          DateTime.sunday => AppTheme.sundayText,
                          _ => onSurface,
                        },
                        height: WeekTable._headerLineHeight,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _Fit(
                            child: Text(
                              '${date.day}',
                              style: const TextStyle(
                                fontSize: WeekTable._headerDayFontSize,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          _Fit(
                            child: Text(
                              l10n.weekdayOf(date),
                              style: const TextStyle(
                                fontSize: WeekTable._headerWeekdayFontSize,
                                fontWeight: FontWeight.w500,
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
    return Container(
      width: width,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppTheme.slotTableHeader,
        border: Border(bottom: BorderSide(color: AppTheme.slotTableGrid)),
      ),
      // 各ます目の読み上げに時刻を含めるので、時刻の列は読み上げない。
      child: ExcludeSemantics(
        child: _Fit(
          child: Text(
            formatTime(time),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// ます目。○ のますだけを押せる対象にする（#33 要件 42）。
class _MarkCell extends StatelessWidget {
  const _MarkCell({
    required this.mark,
    required this.label,
    required this.time,
    required this.onTap,
    super.key,
  });

  final SlotMark mark;

  /// 日付の読み上げ（「11月20日（金）」）。
  final String label;
  final JstTime time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    final timeText = formatTime(time);
    final (text, style, background, semanticsLabel) = switch (mark) {
      SlotMark.available => (
        l10n.slotMarkAvailable,
        TextStyle(
          fontSize: WeekTable._availableMarkFontSize,
          fontWeight: FontWeight.w700,
          color: primary,
        ),
        Colors.white,
        l10n.slotAvailableLabel(label, timeText),
      ),
      SlotMark.unavailable => (
        l10n.slotMarkUnavailable,
        const TextStyle(fontSize: 13, color: AppTheme.slotUnavailableText),
        Colors.white,
        l10n.slotUnavailableLabel(label, timeText),
      ),
      SlotMark.notAccepting => (
        l10n.slotMarkNotAccepting,
        const TextStyle(fontSize: 13, color: AppTheme.slotNotAcceptingText),
        AppTheme.slotNotAcceptingBackground,
        l10n.slotNotAcceptingLabel(label, timeText),
      ),
    };
    final content = Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        border: const Border(
          left: BorderSide(color: AppTheme.slotTableGrid),
          bottom: BorderSide(color: AppTheme.slotTableGrid),
        ),
      ),
      child: _Fit(child: Text(text, style: style)),
    );
    return Semantics(
      label: semanticsLabel,
      button: mark == SlotMark.available,
      excludeSemantics: true,
      onTap: mark == SlotMark.available ? onTap : null,
      child: mark == SlotMark.available
          ? Material(
              color: Colors.transparent,
              child: InkWell(onTap: onTap, child: content),
            )
          : content,
    );
  }
}

/// 列の幅に収まらないときだけ縮める。文字を大きくしても隣と重ならないようにする。
class _Fit extends StatelessWidget {
  const _Fit({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: child);
}

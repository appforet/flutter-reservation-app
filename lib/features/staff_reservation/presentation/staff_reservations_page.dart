import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/staff_reservations_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_card.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_display_status_badge.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservation_row.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservations_view_model.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// スタッフの予約一覧の Key（文言の変更で壊れないもの）。
abstract final class StaffReservationsKeys {
  /// 年月の右の「日付を選ぶ」（押すと日付を選べる）。
  static const date = Key('staffReservations.date');
  static const previousWeek = Key('staffReservations.previousWeek');
  static const nextWeek = Key('staffReservations.nextWeek');

  /// 選んだ日の予約の件数と空きの枠数。
  static const summary = Key('staffReservations.summary');

  /// 空きの枠数を読み込めなかったときの「再試行」。
  static const slotsRetry = Key('staffReservations.slotsRetry');

  /// 予約のカード。
  static const list = Key('staffReservations.list');
  static const empty = Key('staffReservations.empty');

  /// 週の日付の切り替えの、[date] の日の札。
  static Key day(JstDate date) =>
      ValueKey('staffReservations.day:${date.toIsoString()}');

  /// 状態での絞り込みの札。[status] が `null` なら「すべて」。
  static Key filter(ReservationDisplayStatus? status) =>
      ValueKey('staffReservations.filter:${status?.name ?? 'all'}');

  /// [reservationId] の予約の行。
  static Key row(String reservationId) =>
      ValueKey('staffReservations.row:$reservationId');

  /// [reservationId] の予約の状態の印。
  static Key status(String reservationId) =>
      ValueKey('staffReservations.status:$reservationId');

  /// [reservationId] の予約の「キャンセル」。
  static Key cancel(String reservationId) =>
      ValueKey('staffReservations.cancel:$reservationId');

  /// [reservationId] の予約のキャンセルの処理中の進行表示。
  static Key cancelling(String reservationId) =>
      ValueKey('staffReservations.cancelling:$reservationId');
}

/// 日付を選ぶときに、今日から前後に選べる日数。スタッフの予約一覧は、過去の予約も
/// 見返せるように前にも広く取る（予約を受け付ける期間は長くても 90 日先までなので、
/// 後ろは十分）。
const staffDatePickerRangeDays = 365;

/// スタッフの予約一覧（`/staff/reservations`、要件 44〜47・62、#100）。
///
/// デザイン案: docs/2-basic-design/design/AdminReservations.dc.html
///
/// 上から、選んだ日の年月と「日付を選ぶ」・前の週・次の週、週（月曜〜日曜）の日付の
/// 切り替え（日ごとの予約の件数と「休」）、状態での絞り込み（すべて / 予約確定 /
/// 来店済み / キャンセル）、選んだ日の予約の件数と空きの枠数、予約のカード（開始時刻の順）。
/// キャンセル済みの予約も残して出す（要件 41）。電話のボタン・予約の手動追加・
/// 「この日の予約受付を停止する」は、後続の Spec で足す（#87 の表）。
class StaffReservationsPage extends ConsumerStatefulWidget {
  const StaffReservationsPage({super.key});

  @override
  ConsumerState<StaffReservationsPage> createState() =>
      _StaffReservationsPageState();
}

class _StaffReservationsPageState extends ConsumerState<StaffReservationsPage> {
  /// この画面の ViewModel を、ほかの画面（閉じている途中の、同じルートの画面）と
  /// 分けるための値（#278）。
  final _page = Object();

  StaffReservationsViewModelProvider get _provider =>
      staffReservationsViewModelProvider(_page);

  /// 確認のダイアログを開いてから、キャンセルの処理が終わるまでの間か。
  /// この間は、次の「キャンセル」を受け付けない（ダイアログが 2 つ開かないようにする）。
  bool _cancelInProgress = false;

  /// アプリが前面に戻ったことを知るためのもの。
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Android では、端末のスリープ中に Timer が進まない。前面に戻ったら、その時点の
    // 時刻で求め直させ、タイマーも仕掛け直させる（#202 要件 18）。
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (mounted) {
          ref.read(_provider.notifier).refresh();
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_provider);
    final viewModel = ref.read(_provider.notifier);
    const gap = SizedBox(height: StaffReservationsSizes.sectionGap);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppTopBar(
        title: l10n.staffReservationsTitle,
        badge: l10n.adminBadge,
      ),
      body: ListView(
        // 下は、MediaQuery の下の余白（下のタブの中では 0）を足す。
        padding: AppSizes.pagePadding.add(
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        ),
        children: [
          _MonthHeader(
            date: state.selectedDate,
            onPick: () => unawaited(
              _pickDate(date: state.selectedDate, today: state.today),
            ),
            onMoveWeek: (weeks) =>
                weeks < 0 ? viewModel.previousWeek() : viewModel.nextWeek(),
          ),
          gap,
          _WeekStrip(
            days: state.week,
            selected: state.selectedDate,
            today: state.today,
            onSelect: viewModel.selectDate,
          ),
          gap,
          AsyncSection(
            value: state.day,
            onRetry: viewModel.retry,
            data: (day) => _DayReservations(
              date: state.selectedDate,
              day: day,
              openSlotCount: state.openSlotCount,
              onRetrySlots: viewModel.retrySlots,
              filter: state.filter,
              onFilter: viewModel.selectFilter,
              cancellingId: state.cancellingId,
              onCancel: (reservation) => unawaited(_cancel(reservation)),
            ),
          ),
          // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
          const SnackBarInsetSpacer(),
        ],
      ),
    );
  }

  /// 日付を選ぶ（年月の右の「日付を選ぶ」）。
  Future<void> _pickDate({
    required JstDate date,
    required JstDate today,
  }) async {
    // 日付の選択は端末のタイムゾーンの DateTime で扱うので、日本時間の日付の
    // 年月日をそのまま写す（時刻は使わない）。
    DateTime local(JstDate d) => DateTime(d.year, d.month, d.day);
    final first = today.addDays(-staffDatePickerRangeDays);
    final last = today.addDays(staffDatePickerRangeDays);
    final picked = await showDatePicker(
      context: context,
      initialDate: local(date),
      // カレンダーの「今日」の丸を、週の日付の切り替えの今日の印と同じ日
      // （時計の日本時間の今日）に付ける。渡さないと端末の今日になる。
      currentDate: local(today),
      // 前の週・次の週で範囲の外に出ていても、選んでいる日を開けるようにする。
      firstDate: local(date.isBefore(first) ? date : first),
      lastDate: local(date.isAfter(last) ? date : last),
    );
    if (picked == null || !mounted) return;
    ref
        .read(_provider.notifier)
        .selectDate(JstDate(picked.year, picked.month, picked.day));
  }

  /// 確認のダイアログを出し、「キャンセルを確定」ならキャンセルする（要件 46・59・62）。
  ///
  /// ダイアログが出る前の二度押しや、処理中の「キャンセル」では何もしない（要件 60）。
  Future<void> _cancel(Reservation reservation) async {
    if (_cancelInProgress) return;
    _cancelInProgress = true;
    try {
      await _confirmAndCancel(reservation);
    } finally {
      _cancelInProgress = false;
    }
  }

  Future<void> _confirmAndCancel(Reservation reservation) async {
    final confirmed = await showCancelReservationDialog(
      context,
      reservation: reservation,
      byStaff: true,
    );
    if (!confirmed || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final viewModel = ref.read(_provider.notifier);
    // 認証の失効は、ダイアログ（D-11）を出してからログイン画面へ（要件 63、#87
    // 要件 36）。それ以外は、画面を移動せずに「保存できませんでした。…」を出す
    // （要件 59）。キャンセルの間に画面を離れても知らせられるよう、先に取り出しておく。
    final onFailure = WriteFailureHandler(
      context,
      signOut: viewModel.signOutAfterSessionExpired,
    );
    // 確認の間に開始時刻を過ぎていたとき（結果が null）は、何も書いていない。
    // 表示は ViewModel が求め直して、「キャンセル」を消す。
    final result = await viewModel.cancel(reservation);
    switch (result) {
      case StaffReservationsCancelSucceeded() when mounted:
        // 元の画面のまま、画面下部に出す（要件 62）。
        showWriteSucceeded(context, l10n.reservationCancelled);
      case StaffReservationsCancelFailed(:final error):
        await onFailure(error);
      case _:
        break;
    }
  }
}

/// 選んだ日の年月と、「日付を選ぶ」・前の週・次の週。
///
/// デザイン案の「週表示」の場所に、日付を選ぶリンクを置く（週表示は、
/// 後続の Spec で足すまで出さない）。前の週・次の週は、デザイン案に描かれていないので、
/// 上部のバーの戻ると同じ 44×44 のボタンで作る。
class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.date,
    required this.onPick,
    required this.onMoveWeek,
  });

  final JstDate date;
  final VoidCallback onPick;

  /// 週をずらす（前の週は -1、次の週は 1）。
  final ValueChanged<int> onMoveWeek;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget weekButton({
      required Key key,
      required String tooltip,
      required AppIconGlyph glyph,
      required int weeks,
    }) => IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: () => onMoveWeek(weeks),
      icon: AppIcon(glyph, size: StaffReservationsSizes.monthLinkIconSize),
      color: AppColors.pd,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(AppSizes.tapTarget),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(AppSizes.topBarButtonRadius),
          ),
        ),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            l10n.staffReservationsMonth(date.year, date.month),
            style: const TextStyle(
              fontFamily: AppFonts.heading,
              fontFamilyFallback: AppFonts.headingFallback,
              fontSize: StaffReservationsSizes.monthFontSize,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
        TextButton(
          key: StaffReservationsKeys.date,
          onPressed: onPick,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.pd,
            minimumSize: const Size(0, AppSizes.tapTarget),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(
              horizontal: StaffReservationsSizes.monthLinkGap,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: StaffReservationsSizes.monthLinkGap,
            children: [
              const AppIcon(
                AppIconGlyph.calendar,
                size: StaffReservationsSizes.monthLinkIconSize,
                color: AppColors.pd,
              ),
              Text(
                l10n.staffPickDate,
                style: const TextStyle(
                  fontSize: StaffReservationsSizes.monthLinkFontSize,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        weekButton(
          key: StaffReservationsKeys.previousWeek,
          tooltip: l10n.previousWeek,
          glyph: AppIconGlyph.chevronLeft,
          weeks: -1,
        ),
        weekButton(
          key: StaffReservationsKeys.nextWeek,
          tooltip: l10n.nextWeek,
          glyph: AppIconGlyph.chevronRight,
          weeks: 1,
        ),
      ],
    );
  }
}

/// 週の日付の切り替え（選んだ日を含む週の月曜〜日曜、L13）。
///
/// 札には、曜日・日・その日の予約済みの予約の件数（キャンセル済みは数えない、
/// #87 要件 29）を出す。定休日・休業日で予約がない日は、件数の代わりに「休」を出す
/// （お休みの日に入っている予約は、見落とさないよう件数を出す）。
/// 選んだ日は primary の地、今日は primary の枠線にする。
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.days,
    required this.selected,
    required this.today,
    required this.onSelect,
  });

  /// 週（月曜〜日曜）の日付の札。
  final List<StaffWeekDay> days;
  final JstDate selected;
  final JstDate today;
  final ValueChanged<JstDate> onSelect;

  @override
  Widget build(BuildContext context) {
    // 札の押せる範囲は、札どうしの間（dayGap）の半分ずつまで広げる（狭い端末でも
    // 44 以上にする、#87 要件 5）。両端の札の外側の余白は、本文の左右の余白に
    // はみ出させ、札の見た目の位置はデザイン案のままにする。
    const halfGap = StaffReservationsSizes.dayGap / 2;
    return LayoutBuilder(
      builder: (context, constraints) => OverflowBox(
        alignment: Alignment.centerLeft,
        // 縦は札の高さに合わせる（一覧の中なので、縦の上限がない）。
        fit: OverflowBoxFit.deferToChild,
        minWidth: constraints.maxWidth + StaffReservationsSizes.dayGap,
        maxWidth: constraints.maxWidth + StaffReservationsSizes.dayGap,
        child: Transform.translate(
          offset: const Offset(-halfGap, 0),
          child: Row(
            children: [
              for (final day in days)
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth:
                          StaffReservationsSizes.dayMaxWidth +
                          StaffReservationsSizes.dayGap,
                    ),
                    child: _DayButton(
                      key: StaffReservationsKeys.day(day.date),
                      date: day.date,
                      selected: day.date == selected,
                      isToday: day.date == today,
                      count: day.count,
                      closed: day.closed,
                      onTap: () => onSelect(day.date),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 週の日付の切り替えの 1 日の札。
class _DayButton extends StatelessWidget {
  const _DayButton({
    required this.date,
    required this.selected,
    required this.isToday,
    required this.count,
    required this.closed,
    required this.onTap,
    super.key,
  });

  final JstDate date;
  final bool selected;
  final bool isToday;

  /// その日の予約済みの予約の件数。読み込む前・読み込めなかったときは `null`。
  final int? count;

  /// 定休日・休業日か。
  final bool closed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = this.count;
    final caption = switch (count) {
      final count? when count > 0 => l10n.staffDayReservationCount(count),
      _ when closed => l10n.staffDayClosed,
      final count? => l10n.staffDayReservationCount(count),
      null => '',
    };
    final foreground = selected ? AppColors.onp : AppColors.ink;
    final weekdayColor = selected
        ? AppColors.onp
        : switch (date.weekday) {
            DateTime.saturday => AppColors.saturday,
            DateTime.sunday => AppColors.sunday,
            _ => AppColors.ink,
          };
    final border = selected || isToday ? AppColors.primary : AppColors.line;
    return Semantics(
      button: true,
      selected: selected,
      // 件数を読み込めないときは、日付だけを読む（末尾に「、」を残さない）。
      label: caption.isEmpty
          ? l10n.monthDayWeekdayOf(date)
          : l10n.staffDayLabel(l10n.monthDayWeekdayOf(date), caption),
      excludeSemantics: true,
      // 中の InkWell の読み上げを除くので、押す操作はここで渡す。
      onTap: onTap,
      // 札どうしの間（左右の余白）を押しても選べるようにする。
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: StaffReservationsSizes.dayGap / 2,
          ),
          child: Material(
            color: selected ? AppColors.primary : AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.all(
                Radius.circular(StaffReservationsSizes.dayRadius),
              ),
              // 枠線は 1px（デザイン案の `border:1px solid`、BorderSide の既定の太さ）。
              side: BorderSide(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              // 文字を大きくしたときは、札を縦に伸ばし、横は札の幅に収まるまで縮める
              // （7 日を 1 行に並べるので、札の幅は広げられない）。
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: StaffReservationsSizes.dayHeight,
                ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: StaffReservationsSizes.dayLineGap,
                      children: [
                        Text(
                          l10n.weekdayOf(date),
                          style: TextStyle(
                            fontSize: StaffReservationsSizes.dayWeekdayFontSize,
                            color: weekdayColor,
                          ),
                        ),
                        Text(
                          '${date.day}',
                          style: TextStyle(
                            fontSize: StaffReservationsSizes.dayNumberFontSize,
                            fontWeight: FontWeight.w700,
                            color: foreground,
                            height: StaffReservationsSizes.dayNumberLineHeight,
                          ),
                        ),
                        Text(
                          caption,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: StaffReservationsSizes.dayCountFontSize,
                            color: selected ? AppColors.onp : AppColors.sub,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 選んだ日の、状態での絞り込み・件数と空きの枠数・予約のカード。
class _DayReservations extends StatelessWidget {
  const _DayReservations({
    required this.date,
    required this.day,
    required this.openSlotCount,
    required this.onRetrySlots,
    required this.filter,
    required this.onFilter,
    required this.cancellingId,
    required this.onCancel,
  });

  final JstDate date;

  /// 選んだ日の予約と件数。
  final StaffDayReservations day;

  /// 選んだ日の空きの枠数。
  final AsyncValue<int> openSlotCount;
  final VoidCallback onRetrySlots;
  final ReservationDisplayStatus? filter;
  final ValueChanged<ReservationDisplayStatus?> onFilter;

  /// キャンセルの処理中の予約の ID。その「キャンセル」に進行表示を出す。
  /// 処理中（`null` でない）は、どの「キャンセル」も押せない。
  final String? cancellingId;
  final ValueChanged<Reservation> onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    int countOf(ReservationDisplayStatus status) =>
        day.statusCounts[status] ?? 0;
    final shown = day.shown;
    const gap = SizedBox(height: StaffReservationsSizes.sectionGap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FilterBar(
          selected: filter,
          onSelect: onFilter,
          labels: {
            null: l10n.staffFilterAll(day.allCount),
            ReservationDisplayStatus.upcoming: l10n.staffFilterUpcoming(
              countOf(ReservationDisplayStatus.upcoming),
            ),
            ReservationDisplayStatus.visited: l10n.staffFilterVisited(
              countOf(ReservationDisplayStatus.visited),
            ),
            ReservationDisplayStatus.cancelled: l10n.staffFilterCancelled(
              countOf(ReservationDisplayStatus.cancelled),
            ),
          },
        ),
        gap,
        _DaySummary(
          date: date,
          bookedCount: day.bookedCount,
          openSlotCount: openSlotCount,
          onRetrySlots: onRetrySlots,
        ),
        gap,
        if (shown.isEmpty)
          _Empty(filter: filter)
        else
          AppCard(
            key: StaffReservationsKeys.list,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (index, item) in shown.indexed) ...[
                  if (index > 0)
                    const Divider(
                      height: AppSizes.dividerThickness,
                      thickness: AppSizes.dividerThickness,
                      indent: StaffReservationsSizes.rowDividerIndent,
                      color: AppColors.line,
                    ),
                  StaffReservationRow(
                    key: StaffReservationsKeys.row(item.reservation.id),
                    reservation: item.reservation,
                    status: item.status,
                    statusKey: StaffReservationsKeys.status(
                      item.reservation.id,
                    ),
                    // 「キャンセル」はこれからの予約だけ（デザイン案の電話のボタンの場所）。
                    action: item.canCancel
                        ? _CancelButton(
                            reservationId: item.reservation.id,
                            busy: cancellingId != null,
                            cancelling: cancellingId == item.reservation.id,
                            onCancel: () => onCancel(item.reservation),
                          )
                        : null,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// 状態での絞り込みの札（すべて / 予約確定 / 来店済み / キャンセル）と、その件数。
class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.selected,
    required this.onSelect,
    required this.labels,
  });

  final ReservationDisplayStatus? selected;
  final ValueChanged<ReservationDisplayStatus?> onSelect;

  /// 札の文言（件数を含む）。キーの `null` は「すべて」。
  final Map<ReservationDisplayStatus?, String> labels;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    // 本文の左右の余白の外（画面の端）まで横に動かせるようにする（デザイン案の
    // `margin:0 -16px;padding:0 16px`）。
    clipBehavior: Clip.none,
    child: Row(
      spacing: StaffReservationsSizes.filterGap,
      children: [
        for (final MapEntry(key: status, value: label) in labels.entries)
          _FilterChip(
            key: StaffReservationsKeys.filter(status),
            label: label,
            selected: status == selected,
            onTap: () => onSelect(status),
          ),
      ],
    ),
  );
}

/// 状態での絞り込みの 1 つの札。選んでいる札は ink の地に surface の文字。
class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    // 見た目の札はデザイン案の高さ 40 のまま、上下の余白も押せるようにして、
    // 押せる範囲を 44 以上にする（#87 要件 5）。
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: StaffReservationsSizes.filterTapPadding,
        ),
        child: Material(
          color: selected ? AppColors.ink : AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(
              Radius.circular(StaffReservationsSizes.filterRadius),
            ),
            side: BorderSide(color: selected ? AppColors.ink : AppColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: StaffReservationsSizes.filterHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: StaffReservationsSizes.filterHorizontalPadding,
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: StaffReservationsSizes.filterFontSize,
                      fontWeight: FontWeight.w700,
                      color: selected ? AppColors.surface : AppColors.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 選んだ日の予約の件数と空きの枠数「11月20日（金）予約 5件・空き 9枠」。
///
/// 件数は予約済みの予約（来店済みを含み、キャンセル済みは数えない、#87 要件 29）。
/// 空きの枠数は `openSlotStartsOn` の数（要件 27）。空きの枠数を読み込む前は件数だけを
/// 出し、読み込めなかったときは、その旨と「再試行」を出す（予約のカードは出したまま）。
class _DaySummary extends StatelessWidget {
  const _DaySummary({
    required this.date,
    required this.bookedCount,
    required this.openSlotCount,
    required this.onRetrySlots,
  });

  final JstDate date;
  final int bookedCount;
  final AsyncValue<int> openSlotCount;
  final VoidCallback onRetrySlots;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final day = l10n.monthDayWeekdayOf(date);
    final failed = openSlotCount.hasError && !openSlotCount.isLoading;
    final text = switch (openSlotCount) {
      AsyncValue(:final value?) when !failed => l10n.staffDaySummary(
        day,
        bookedCount,
        value,
      ),
      _ => l10n.staffDaySummaryWithoutSlots(day, bookedCount),
    };
    const style = TextStyle(
      fontSize: StaffReservationsSizes.summaryFontSize,
      color: AppColors.ink,
    );
    return DecoratedBox(
      key: StaffReservationsKeys.summary,
      decoration: const BoxDecoration(
        color: AppColors.soft,
        borderRadius: BorderRadius.all(
          Radius.circular(StaffReservationsSizes.summaryRadius),
        ),
      ),
      child: Padding(
        padding: StaffReservationsSizes.summaryPadding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: StaffReservationsSizes.summaryGap,
          children: [
            const AppIcon(
              AppIconGlyph.info,
              size: StaffReservationsSizes.summaryIconSize,
              color: AppColors.pd,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: style),
                  if (failed)
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(l10n.staffSlotsLoadFailed, style: style),
                        TextButton(
                          key: StaffReservationsKeys.slotsRetry,
                          onPressed: onRetrySlots,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.pd,
                            minimumSize: const Size(0, AppSizes.tapTarget),
                          ),
                          child: Text(l10n.retry),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// その日に予約がないときの「この日の予約はありません」（要件 45）と、絞り込んだ
/// 予約がないときの「この日の「来店済み」の予約はありません」。
class _Empty extends StatelessWidget {
  const _Empty({required this.filter});

  final ReservationDisplayStatus? filter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final filter = this.filter;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: StaffReservationsSizes.emptyVerticalPadding,
      ),
      child: Text(
        filter == null
            ? l10n.staffNoReservations
            : l10n.staffNoFilteredReservations(
                reservationDisplayStatusLabelOf(l10n, filter),
              ),
        key: StaffReservationsKeys.empty,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: StaffReservationsSizes.emptyFontSize,
          color: AppColors.sub,
        ),
      ),
    );
  }
}

/// 予約の行の「キャンセル」。デザイン案の電話のボタンと同じ枠線・角丸で、文字は danger。
class _CancelButton extends StatelessWidget {
  const _CancelButton({
    required this.reservationId,
    required this.busy,
    required this.cancelling,
    required this.onCancel,
  });

  final String reservationId;
  final bool busy;
  final bool cancelling;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    key: StaffReservationsKeys.cancel(reservationId),
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.danger,
      disabledForegroundColor: AppColors.sub,
      side: const BorderSide(color: AppColors.line),
      minimumSize: const Size(0, AppSizes.tapTarget),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(
        horizontal: StaffReservationsSizes.cancelHorizontalPadding,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(StaffReservationsSizes.cancelRadius),
        ),
      ),
      textStyle: const TextStyle(
        fontFamily: AppFonts.body,
        fontSize: StaffReservationsSizes.cancelFontSize,
        fontWeight: StaffReservationsSizes.cancelFontWeight,
      ),
    ),
    // 処理中は押せない状態にして、進行表示を出す（要件 60）。
    onPressed: busy ? null : onCancel,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSizes.buttonIconGap,
      children: [
        if (cancelling)
          SizedBox.square(
            key: StaffReservationsKeys.cancelling(reservationId),
            dimension: StaffReservationsSizes.cancelProgressSize,
            child: const CircularProgressIndicator(
              strokeWidth: AppSizes.buttonProgressStrokeWidth,
            ),
          ),
        Text(AppLocalizations.of(context).cancelReservationButton),
      ],
    ),
  );
}

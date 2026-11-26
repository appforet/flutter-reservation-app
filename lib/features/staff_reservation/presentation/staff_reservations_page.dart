import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_timer.dart';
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
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/reservation/application/day_slot_sources_provider.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/open_slots.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_counts.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_display_status_badge.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservation_cancel_controller.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservations_providers.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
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
/// 見返せるように前にも広く取る（予約できるのは 30 日先までなので、後ろは十分）。
const staffDatePickerRangeDays = 365;

/// スタッフの予約一覧（`/staff/reservations`、要件 44〜47・62、#100）。
///
/// デザイン案: docs/design/AdminReservations.dc.html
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

class _StaffReservationsPageState extends ConsumerState<StaffReservationsPage>
    with RefreshTimer {
  /// 状態での絞り込み。`null` なら「すべて」。画面を閉じると「すべて」に戻る。
  ReservationDisplayStatus? _filter;

  /// キャンセルの処理中の予約の ID。
  String? _cancellingId;

  /// 確認のダイアログを開いてから、キャンセルの処理が終わるまでの間か。
  /// この間は、次の「キャンセル」を受け付けない（ダイアログが 2 つ開かないようにする）。
  bool _cancelInProgress = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final now = ref.read(clockProvider).now();
    final today = JstDate.fromInstant(now);
    final date = ref.watch(staffSelectedDateProvider);
    final provider = staffReservationsOnProvider(date);
    final busy = ref.watch(staffReservationCancelControllerProvider).isLoading;
    final reservations = ref.watch(provider);
    final sources = ref.watch(daySlotSourcesProvider(date));
    final openSlots = sources.whenData(
      (sources) => openSlotStartsOn(
        date: date,
        // 絞り込み・件数・カードと同じ時刻で数える。
        now: now,
        hours: sources.hours,
        closedDates: sources.closedDates,
        occupiedSlotStarts: sources.occupiedSlotStarts,
      ),
    );
    // 開いたまま時間がたったときに描き直す。次のうち、いちばん早いもの:
    // - 出ている予約のうち、いちばん近い「これからの予約」の開始時刻（その予約を
    //   「来店済み」にして「キャンセル」を消す、要件 46）
    // - 今日のいちばん近い空きの予約枠の開始時刻（空きの枠数を減らす）
    // - 次の日本時間の 0:00（今日の印を付け替える。読み込み中・失敗のときも要る
    //   ので、データを読めたときだけでなく、描くたびに求める）
    final deadlines = [
      ?_nextCancelDeadline(reservations.value ?? const [], now),
      ?openSlots.value?.firstOrNull,
    ]..sort();
    scheduleRefresh(now: now, deadline: deadlines.firstOrNull);
    const gap = SizedBox(height: StaffReservationsSizes.sectionGap);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppTopBar(
        title: l10n.staffReservationsTitle,
        badge: l10n.adminBadge,
      ),
      body: ListView(
        // 下は、MediaQuery の下の余白（下のタブの中では 0）を足す。
        padding: StaffReservationsSizes.bodyPadding.add(
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        ),
        children: [
          _MonthHeader(
            date: date,
            onPick: () => unawaited(_pickDate(date: date, today: today)),
            onMoveWeek: (weeks) => ref
                .read(staffSelectedDateProvider.notifier)
                .move(weeks * DateTime.daysPerWeek),
          ),
          gap,
          _WeekStrip(
            selected: date,
            today: today,
            onSelect: ref.read(staffSelectedDateProvider.notifier).select,
          ),
          gap,
          AsyncSection(
            value: reservations,
            onRetry: () => _retryWeek(date),
            data: (reservations) => _DayReservations(
              date: date,
              reservations: reservations,
              openSlots: openSlots,
              onRetrySlots: () => _retrySlotSources(date),
              now: now,
              filter: _filter,
              onFilter: (filter) => setState(() => _filter = filter),
              busy: busy,
              cancellingId: busy ? _cancellingId : null,
              onCancel: (reservation) => unawaited(_cancel(reservation)),
            ),
          ),
          // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
          const SnackBarInsetSpacer(),
        ],
      ),
    );
  }

  /// 選んだ日を含む週の予約と、空きの枠数に使うもの（「休」に使う営業時間・休業日を
  /// 含む）を読み直す（予約の「再試行」）。週の日付の札の件数も同じ購読から出すので、
  /// 7 日とも読み直す。通信できないときは空きの枠数も読めていないので、1 回で両方を
  /// 読み直す。
  void _retryWeek(JstDate date) {
    for (final day in reservationWeekOf(date)) {
      ref.invalidate(staffReservationsOnProvider(day));
    }
    _retrySlotSources(date);
  }

  /// 空きの枠数に使うものを読み直す（「再試行」）。
  void _retrySlotSources(JstDate date) => ref
    ..invalidate(businessHoursProvider)
    ..invalidate(weekClosedDatesSource(date))
    ..invalidate(assignedStaffMemberProvider)
    ..invalidate(occupiedSlotsOnProvider(date));

  /// [reservations] のうち、いちばん近い「これからの予約」の開始時刻。なければ `null`。
  DateTime? _nextCancelDeadline(List<Reservation> reservations, DateTime now) {
    DateTime? next;
    for (final reservation in reservations) {
      if (canStaffCancel(reservation, now: now) &&
          (next == null || reservation.startAt.isBefore(next))) {
        next = reservation.startAt;
      }
    }
    return next;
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
        .read(staffSelectedDateProvider.notifier)
        .select(JstDate(picked.year, picked.month, picked.day));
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
    final canceller = ref.read(
      staffReservationCancelControllerProvider.notifier,
    );
    // 認証の失効は、ダイアログ（D-11）を出してからログイン画面へ（要件 63、#87
    // 要件 36）。それ以外は、画面を移動せずに「保存できませんでした。…」を出す
    // （要件 59）。キャンセルの間に画面を離れても知らせられるよう、先に取り出しておく。
    final onFailure = WriteFailureHandler.of(
      context,
      ref,
      signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
    );
    setState(() => _cancellingId = reservation.id);
    final result = await canceller.cancel(reservation);
    // 確認の間に開始時刻を過ぎていたとき（結果が null）は、何も書いていない。
    // 描き直して、「キャンセル」を消す。
    if (mounted) setState(() => _cancellingId = null);
    switch (result) {
      case AsyncData() when mounted:
        // 元の画面のまま、画面下部に出す（要件 62）。
        showWriteSucceeded(context, l10n.reservationCancelled);
      case AsyncError(:final error):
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
class _WeekStrip extends ConsumerWidget {
  const _WeekStrip({
    required this.selected,
    required this.today,
    required this.onSelect,
  });

  final JstDate selected;
  final JstDate today;
  final ValueChanged<JstDate> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final week = reservationWeekOf(selected);
    final hours = ref.watch(businessHoursProvider).value;
    final closedDates = ref.watch(weekClosedDatesSource(selected)).value;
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
              for (final date in week)
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth:
                          StaffReservationsSizes.dayMaxWidth +
                          StaffReservationsSizes.dayGap,
                    ),
                    child: _DayButton(
                      key: StaffReservationsKeys.day(date),
                      date: date,
                      selected: date == selected,
                      isToday: date == today,
                      count: switch (ref.watch(
                        staffReservationsOnProvider(date),
                      )) {
                        AsyncValue(:final value?, hasError: false) =>
                          bookedReservationCount(value),
                        _ => null,
                      },
                      closed: _isClosed(date, hours, closedDates),
                      onTap: () => onSelect(date),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// [date] が定休日・休業日か。読み込む前は `false`（「休」を出さない）。
  static bool _isClosed(
    JstDate date,
    BusinessHours? hours,
    Set<JstDate>? closedDates,
  ) =>
      (closedDates?.contains(date) ?? false) ||
      (hours != null && hours.of(date) == null);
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
    required this.reservations,
    required this.openSlots,
    required this.onRetrySlots,
    required this.now,
    required this.filter,
    required this.onFilter,
    required this.busy,
    required this.cancellingId,
    required this.onCancel,
  });

  final JstDate date;

  /// 選んだ日の予約（開始時刻の順。並べ替えはリポジトリが行う）。
  final List<Reservation> reservations;

  /// 選んだ日の空きの予約枠の開始時刻。
  final AsyncValue<List<DateTime>> openSlots;
  final VoidCallback onRetrySlots;
  final DateTime now;
  final ReservationDisplayStatus? filter;
  final ValueChanged<ReservationDisplayStatus?> onFilter;

  /// キャンセルの処理中か。処理中は、どの「キャンセル」も押せない。
  final bool busy;

  /// キャンセルの処理中の予約の ID。その「キャンセル」に進行表示を出す。
  final String? cancellingId;
  final ValueChanged<Reservation> onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // 絞り込み・件数・カードは、同じ時刻（now）で決めた表示を使う。
    final statuses = {
      for (final reservation in reservations)
        reservation.id: reservationDisplayStatusOf(reservation, now: now),
    };
    int countOf(ReservationDisplayStatus status) =>
        statuses.values.where((s) => s == status).length;
    final shown = [
      for (final reservation in reservations)
        if (filter == null || statuses[reservation.id] == filter) reservation,
    ];
    const gap = SizedBox(height: StaffReservationsSizes.sectionGap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FilterBar(
          selected: filter,
          onSelect: onFilter,
          labels: {
            null: l10n.staffFilterAll(reservations.length),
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
          bookedCount: bookedReservationCount(reservations),
          openSlots: openSlots,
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
                for (final (index, reservation) in shown.indexed) ...[
                  if (index > 0)
                    const Divider(
                      height: 1,
                      thickness: 1,
                      indent: StaffReservationsSizes.rowDividerIndent,
                      color: AppColors.line,
                    ),
                  _Row(
                    key: StaffReservationsKeys.row(reservation.id),
                    reservation: reservation,
                    status: statuses[reservation.id]!,
                    canCancel: canStaffCancel(reservation, now: now),
                    busy: busy,
                    cancelling: cancellingId == reservation.id,
                    onCancel: () => onCancel(reservation),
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
/// 空きの枠数は [openSlotStartsOn] の数（要件 27）。空きの枠数を読み込む前は件数だけを
/// 出し、読み込めなかったときは、その旨と「再試行」を出す（予約のカードは出したまま）。
class _DaySummary extends StatelessWidget {
  const _DaySummary({
    required this.date,
    required this.bookedCount,
    required this.openSlots,
    required this.onRetrySlots,
  });

  final JstDate date;
  final int bookedCount;
  final AsyncValue<List<DateTime>> openSlots;
  final VoidCallback onRetrySlots;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final day = l10n.monthDayWeekdayOf(date);
    final failed = openSlots.hasError && !openSlots.isLoading;
    final text = switch (openSlots) {
      AsyncValue(:final value?) when !failed => l10n.staffDaySummary(
        day,
        bookedCount,
        value.length,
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

/// 予約のカードの 1 行。開始時刻と終了時刻、縦の線、お名前とメニュー、状態の印、
/// 「キャンセル」（デザイン案の電話のボタンの場所。これからの予約だけ）。
///
/// 予約確定（これからの予約）は縦の線を primary に、キャンセル済みは開始時刻と
/// お名前に取り消し線を引く（デザイン案）。
class _Row extends StatelessWidget {
  const _Row({
    required this.reservation,
    required this.status,
    required this.canCancel,
    required this.busy,
    required this.cancelling,
    required this.onCancel,
    super.key,
  });

  final Reservation reservation;
  final ReservationDisplayStatus status;

  /// スタッフがキャンセルできるか（これからの予約）。「キャンセル」を出す。
  final bool canCancel;
  final bool busy;
  final bool cancelling;
  final VoidCallback onCancel;

  /// キャンセル済みの予約の、誰がキャンセルしたか。予約済み・分からないときは `null`。
  String? _cancelledByLabel(AppLocalizations l10n) =>
      switch ((reservation.status, reservation.cancelledBy)) {
        (ReservationStatus.cancelled, CancelledBy.customer) =>
          l10n.staffCancelledByCustomer,
        (ReservationStatus.cancelled, CancelledBy.staff) =>
          l10n.staffCancelledByStaff,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final id = reservation.id;
    final cancelled = status == ReservationDisplayStatus.cancelled;
    final struck = cancelled
        ? const TextStyle(
            decoration: TextDecoration.lineThrough,
            decorationColor: AppColors.sub,
            color: AppColors.sub,
          )
        : const TextStyle(color: AppColors.ink);
    return Padding(
      padding: StaffReservationsSizes.rowPadding,
      child: IntrinsicHeight(
        child: Row(
          spacing: StaffReservationsSizes.rowGap,
          children: [
            SizedBox(
              width: StaffReservationsSizes.timeColumnWidth,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    formatTime(JstTime.fromInstant(reservation.startAt)),
                    style: struck.copyWith(
                      fontSize: StaffReservationsSizes.startTimeFontSize,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    l10n.staffReservationEnd(
                      formatTime(JstTime.fromInstant(reservation.endAt)),
                    ),
                    style: const TextStyle(
                      fontSize: StaffReservationsSizes.endTimeFontSize,
                      color: AppColors.sub,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: StaffReservationsSizes.barWidth,
              decoration: BoxDecoration(
                color: status == ReservationDisplayStatus.upcoming
                    ? AppColors.primary
                    : AppColors.line,
                borderRadius: const BorderRadius.all(
                  Radius.circular(StaffReservationsSizes.barRadius),
                ),
              ),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: StaffReservationsSizes.textGap,
                children: [
                  if (reservation.customerName.isNotEmpty)
                    Text(
                      l10n.staffReservationCustomerName(
                        reservation.customerName,
                      ),
                      style: struck.copyWith(
                        fontSize: StaffReservationsSizes.customerNameFontSize,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  Text(
                    l10n.staffReservationMenu(
                      reservation.menuName,
                      reservation.durationMinutes,
                    ),
                    style: const TextStyle(
                      fontSize: StaffReservationsSizes.menuFontSize,
                      color: AppColors.sub,
                    ),
                  ),
                  // 誰がキャンセルしたか（今の画面の「キャンセル済み（お客さん）」
                  // などの代わり、#87 要件 11）。分からないときは出さない。
                  if (_cancelledByLabel(l10n) case final cancelledBy?)
                    Text(
                      cancelledBy,
                      style: const TextStyle(
                        fontSize: StaffReservationsSizes.menuFontSize,
                        color: AppColors.sub,
                      ),
                    ),
                ],
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: StaffReservationsSizes.textGap,
              children: [
                ReservationDisplayStatusBadge(
                  key: StaffReservationsKeys.status(id),
                  status: status,
                ),
                if (canCancel)
                  _CancelButton(
                    reservationId: id,
                    busy: busy,
                    cancelling: cancelling,
                    onCancel: onCancel,
                  ),
              ],
            ),
          ],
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
        fontWeight: FontWeight.w700,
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

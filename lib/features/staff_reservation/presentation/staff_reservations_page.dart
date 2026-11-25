import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_timer.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_canceller.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_status_label.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservations_providers.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// スタッフの予約一覧の Key（文言の変更で壊れないもの）。
abstract final class StaffReservationsKeys {
  static const previousDay = Key('staffReservations.previousDay');
  static const nextDay = Key('staffReservations.nextDay');

  /// 日付の切り替えの真ん中（押すと日付を選べる）。
  static const date = Key('staffReservations.date');
  static const todayBadge = Key('staffReservations.todayBadge');
  static const list = Key('staffReservations.list');
  static const empty = Key('staffReservations.empty');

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

/// スタッフの予約一覧（`/staff/reservations`、要件 44〜47・62）。
///
/// 日付の切り替え「‹ 11月12日（木） ›」で選んだ日の予約を、開始時刻の順に行で並べる
/// （構成案の「スタッフの予約一覧」）。キャンセル済みの予約も残して出す（要件 41）。
class StaffReservationsPage extends ConsumerStatefulWidget {
  const StaffReservationsPage({super.key});

  @override
  ConsumerState<StaffReservationsPage> createState() =>
      _StaffReservationsPageState();
}

class _StaffReservationsPageState extends ConsumerState<StaffReservationsPage>
    with RefreshTimer {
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
    final busy = ref
        .watch(reservationCancellerProvider(CancelledBy.staff))
        .isLoading;
    final reservations = ref.watch(provider);
    // 開いたまま時間がたったときに描き直す。次の 2 つのうち早いほう:
    // - 出ている予約のうち、いちばん近い「これからの予約」の開始時刻（その予約の
    //   「キャンセル」を消す、要件 46）
    // - 次の日本時間の 0:00（「今日」の印を付け替える。読み込み中・失敗のときも要る
    //   ので、データを読めたときだけでなく、描くたびに求める）
    scheduleRefresh(
      now: now,
      deadline: _nextCancelDeadline(reservations.value ?? const [], now),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.reservationsTitle),
        actions: const [AccountMenuButton()],
      ),
      body: Column(
        children: [
          _DateSwitcher(
            date: date,
            isToday: date == today,
            onMove: (days) =>
                ref.read(staffSelectedDateProvider.notifier).move(days),
            onPick: () => unawaited(_pickDate(date: date, today: today)),
          ),
          Expanded(
            child: AsyncSection(
              value: reservations,
              onRetry: () => ref.invalidate(provider),
              data: (reservations) {
                if (reservations.isEmpty) return const _Empty();
                return _ReservationList(
                  reservations: reservations,
                  now: now,
                  busy: busy,
                  cancellingId: busy ? _cancellingId : null,
                  onCancel: (reservation) => unawaited(_cancel(reservation)),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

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

  /// 日付を選ぶ（構成案: 日付の切り替えの真ん中を押す）。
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
      // カレンダーの「今日」の丸を、日付の切り替えの「今日」の印と同じ日
      // （時計の日本時間の今日）に付ける。渡さないと端末の今日になる。
      currentDate: local(today),
      // 「‹」「›」で範囲の外に出ていても、選んでいる日を開けるようにする。
      firstDate: local(date.isBefore(first) ? date : first),
      lastDate: local(date.isAfter(last) ? date : last),
    );
    if (picked == null || !mounted) return;
    ref
        .read(staffSelectedDateProvider.notifier)
        .select(JstDate(picked.year, picked.month, picked.day));
  }

  /// 確認のダイアログを出し、「キャンセルする」ならキャンセルする（要件 46・59・62）。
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
    final confirmed = await showCancelReservationDialog(context);
    if (!confirmed || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final canceller = ref.read(
      reservationCancellerProvider(CancelledBy.staff).notifier,
    );
    setState(() => _cancellingId = reservation.id);
    final result = await canceller.cancel(reservation);
    if (!mounted) return;
    // 確認の間に開始時刻を過ぎていたとき（結果が null）は、何も書いていない。
    // 描き直して、「キャンセル」を消す。
    setState(() => _cancellingId = null);
    switch (result) {
      case AsyncData():
        // 元の画面のまま、画面下部に出す（要件 62）。
        showWriteSucceeded(context, l10n.reservationCancelled);
      case AsyncError(:final error):
        // 認証の失効はログイン画面へ（要件 63）。それ以外は、画面を移動せずに
        // 「保存できませんでした。…」を出す（要件 59）。
        await handleWriteFailure(
          context,
          ref,
          error,
          signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
        );
      case AsyncLoading() || null:
        break;
    }
  }
}

/// 日付の切り替え「‹ 11月12日（木） ›」。今日なら「今日」の印を出す。
class _DateSwitcher extends StatelessWidget {
  const _DateSwitcher({
    required this.date,
    required this.isToday,
    required this.onMove,
    required this.onPick,
  });

  final JstDate date;
  final bool isToday;
  final ValueChanged<int> onMove;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Row(
        spacing: 4,
        children: [
          IconButton(
            key: StaffReservationsKeys.previousDay,
            tooltip: l10n.previousDay,
            onPressed: () => onMove(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: OutlinedButton(
              key: StaffReservationsKeys.date,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: colors.onSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: onPick,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                  Flexible(
                    child: Text(
                      l10n.monthDayWeekdayOf(date),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (isToday)
                    DecoratedBox(
                      key: StaffReservationsKeys.todayBadge,
                      decoration: BoxDecoration(
                        color: AppTheme.todayBadge,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 1,
                        ),
                        child: Text(
                          l10n.todayBadge,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.onTodayBadge,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            key: StaffReservationsKeys.nextDay,
            tooltip: l10n.nextDay,
            onPressed: () => onMove(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

/// その日に予約がないときの「この日の予約はありません」（要件 45）。
class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      // 下は、浮いたタブバーのぶんの余白（外枠が渡す）を足す。
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Text(
          AppLocalizations.of(context).staffNoReservations,
          key: StaffReservationsKeys.empty,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15, color: colors.onSurfaceVariant),
        ),
        // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
        const SnackBarInsetSpacer(),
      ],
    );
  }
}

/// その日の予約の行の並び（開始時刻の順。並べ替えはリポジトリが行う）。
class _ReservationList extends StatelessWidget {
  const _ReservationList({
    required this.reservations,
    required this.now,
    required this.busy,
    required this.cancellingId,
    required this.onCancel,
  });

  final List<Reservation> reservations;
  final DateTime now;

  /// キャンセルの処理中か。処理中は、どの「キャンセル」も押せない。
  final bool busy;

  /// キャンセルの処理中の予約の ID。その「キャンセル」に進行表示を出す。
  final String? cancellingId;

  final ValueChanged<Reservation> onCancel;

  @override
  Widget build(BuildContext context) => ListView(
    key: StaffReservationsKeys.list,
    // 下は、浮いたタブバーのぶんの余白（外枠が渡す）を足す。
    padding: EdgeInsets.fromLTRB(
      16,
      0,
      16,
      16 + MediaQuery.paddingOf(context).bottom,
    ),
    children: [
      for (final reservation in reservations)
        _Row(
          key: StaffReservationsKeys.row(reservation.id),
          reservation: reservation,
          canCancel: canStaffCancel(reservation, now: now),
          busy: busy,
          cancelling: cancellingId == reservation.id,
          onCancel: () => onCancel(reservation),
        ),
      // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
      const SnackBarInsetSpacer(),
    ],
  );
}

/// 予約の 1 行。開始時刻と終了時刻、メニュー名、お名前、状態の印、「キャンセル」
/// （構成案の「スタッフの予約一覧」）。
class _Row extends StatelessWidget {
  const _Row({
    required this.reservation,
    required this.canCancel,
    required this.busy,
    required this.cancelling,
    required this.onCancel,
    super.key,
  });

  final Reservation reservation;

  /// これからの予約済みの予約か（「キャンセル」を出し、開始時刻を濃く出す）。
  final bool canCancel;
  final bool busy;
  final bool cancelling;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final id = reservation.id;
    final booked = reservation.status == ReservationStatus.booked;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            SizedBox(
              width: 64,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatTime(JstTime.fromInstant(reservation.startAt)),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: canCancel
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    l10n.staffReservationEnd(
                      formatTime(JstTime.fromInstant(reservation.endAt)),
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Text(
                    reservation.menuName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (reservation.customerName.isNotEmpty)
                    Text(
                      reservation.customerName,
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  Row(
                    spacing: 8,
                    children: [
                      // 印は空いた幅いっぱいまで広がれるようにし、左に寄せる
                      // （Spacer と分け合うと、スマホの幅で折り返す）。
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: DecoratedBox(
                            key: StaffReservationsKeys.status(id),
                            decoration: BoxDecoration(
                              color: booked
                                  ? colors.secondaryContainer
                                  : colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ),
                              child: Text(
                                statusLabelOf(l10n, reservation),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: booked
                                      ? colors.onSecondaryContainer
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (canCancel)
                        OutlinedButton(
                          key: StaffReservationsKeys.cancel(id),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.error,
                            side: BorderSide(color: colors.outline),
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          // 処理中は押せない状態にして、進行表示を出す（要件 60）。
                          onPressed: busy ? null : onCancel,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 8,
                            children: [
                              if (cancelling)
                                SizedBox.square(
                                  key: StaffReservationsKeys.cancelling(id),
                                  dimension: 16,
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              Text(l10n.cancelReservationButton),
                            ],
                          ),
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

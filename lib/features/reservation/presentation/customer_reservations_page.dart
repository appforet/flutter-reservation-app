import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/customer_reservation_list.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/customer_reservations_providers.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// お客さんの予約一覧の Key（文言の変更で壊れないもの）。
abstract final class CustomerReservationsKeys {
  static const list = Key('customerReservations.list');
  static const upcomingHeading = Key('customerReservations.upcomingHeading');
  static const pastHeading = Key('customerReservations.pastHeading');
  static const empty = Key('customerReservations.empty');
  static const reserveButton = Key('customerReservations.reserve');

  /// [reservationId] の予約の行。
  static Key row(String reservationId) =>
      ValueKey('customerReservations.row:$reservationId');

  /// [reservationId] の予約の状態の印。
  static Key status(String reservationId) =>
      ValueKey('customerReservations.status:$reservationId');

  /// [reservationId] の予約の「キャンセル」。
  static Key cancel(String reservationId) =>
      ValueKey('customerReservations.cancel:$reservationId');

  /// [reservationId] の予約のキャンセルの処理中の進行表示。
  static Key cancelling(String reservationId) =>
      ValueKey('customerReservations.cancelling:$reservationId');

  /// [reservationId] の予約の「当日のキャンセルは店舗へお電話ください」。
  static Key sameDayNotice(String reservationId) =>
      ValueKey('customerReservations.sameDayNotice:$reservationId');
}

/// お客さんの予約一覧（`/reservations`、要件 32〜36・41・62、#33 要件 4・5・24）。
///
/// 「これからの予約」（日時の近い順）と「過去の予約・キャンセル済み」（新しい順）に
/// 分けて、カードを並べる。予約の詳細画面はなく、カードに「キャンセル」を直接置く。
/// 浮いた「予約する」ボタンとメニューの画像は置かない（#33 要件 4・24）。
class CustomerReservationsPage extends ConsumerStatefulWidget {
  const CustomerReservationsPage({super.key});

  @override
  ConsumerState<CustomerReservationsPage> createState() =>
      _CustomerReservationsPageState();
}

class _CustomerReservationsPageState
    extends ConsumerState<CustomerReservationsPage>
    with SingleNavigation {
  /// 開いている間に、表示を分け直す時刻に描き直すためのタイマー。
  Timer? _refreshTimer;

  /// [_refreshTimer] を、どの時刻のために仕掛けたか。
  DateTime? _refreshAt;

  /// キャンセルの処理中の予約の ID。
  String? _cancellingId;

  /// 確認のダイアログを開いてから、キャンセルの処理が終わるまでの間か。
  /// この間は、次の「キャンセル」を受け付けない（ダイアログが 2 つ開かないようにする）。
  bool _cancelInProgress = false;

  /// アプリが前面に戻ったことを知るためのもの。
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Android では、端末のスリープ中に Timer が進まない。前面に戻ったら、その時点の
    // 時刻で分け直し、タイマーも仕掛け直す。
    _lifecycle = AppLifecycleListener(onResume: _refreshNow);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  /// いまの時刻で描き直し、次に描き直す時刻を求め直させる。
  void _refreshNow() {
    if (!mounted) return;
    setState(() => _refreshAt = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final busy = ref.watch(customerReservationCancellerProvider).isLoading;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.reservationsTitle),
        actions: const [AccountMenuButton()],
      ),
      body: AsyncSection(
        value: ref.watch(customerReservationsProvider),
        onRetry: () => ref.invalidate(customerReservationsProvider),
        data: (reservations) {
          final now = ref.read(clockProvider).now();
          final list = CustomerReservationList.split(reservations, now: now);
          _scheduleRefresh(now, list);
          if (list.isEmpty) return _Empty(onReserve: _startReservation);
          return _ReservationList(
            list: list,
            now: now,
            busy: busy,
            cancellingId: busy ? _cancellingId : null,
            onCancel: (reservation) => unawaited(_cancel(reservation)),
          );
        },
      ),
    );
  }

  /// 開いたまま時間がたったときに、表示を分け直す。
  ///
  /// 次の 2 つのうち早いほうで描き直す。
  /// - いちばん近い「これからの予約」の開始時刻（過去の予約に移る、要件 32）
  /// - 次の日本時間の 0:00（予約日になった予約の「キャンセル」を、
  ///   「当日のキャンセルは店舗へお電話ください」に替える、要件 35）
  void _scheduleRefresh(DateTime now, CustomerReservationList list) {
    final nextDay = JstDate.fromInstant(
      now,
    ).addDays(1).at(const JstTime(0, 0));
    final nextStartAt = list.nextStartAt;
    final at = nextStartAt != null && nextStartAt.isBefore(nextDay)
        ? nextStartAt
        : nextDay;
    if (_refreshAt == at) return;
    _refreshTimer?.cancel();
    _refreshAt = at;
    // 開始時刻ちょうどは、まだ「これからの予約」ではない（現在時刻より後ではない）ので、
    // 描き直す時刻に入る。
    //
    // 鳴ったら、仕掛けた時刻を忘れてから描き直す。Timer は端末の時刻合わせの影響を
    // 受けない時計で動くので、時計（clockProvider）ではまだ [at] の少し前のことがある。
    // そのときも同じ [at] にタイマーを仕掛け直し、描き直しが止まらないようにする。
    _refreshTimer = Timer(at.difference(now), _refreshNow);
  }

  /// 「予約する」タブのメニュー選択に、最初から進む（#33 要件 5、要件 29）。
  void _startReservation() => navigateOnce(() {
    ref.invalidate(reservationFlowProvider);
    context.go(AppRoutes.reserve);
  });

  /// 確認のダイアログを出し、「キャンセルする」ならキャンセルする（要件 36・59・62）。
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
    final canceller = ref.read(customerReservationCancellerProvider.notifier);
    setState(() => _cancellingId = reservation.id);
    final result = await canceller.cancel(reservation);
    if (!mounted) return;
    // 確認の間に予約日になっていたとき（結果が null）は、何も書いていない。描き直して、
    // 「当日のキャンセルは店舗へお電話ください」に替える。
    setState(() => _cancellingId = null);
    switch (result) {
      case AsyncData():
        // 元の画面のまま、画面下部に出す（要件 62）。
        showWriteSucceeded(context, l10n.reservationCancelled);
      case AsyncError(:final error):
        // 認証の失効はログイン画面へ（要件 63）。それ以外は、画面を移動せずに
        // 「保存できませんでした。…」を出す（要件 59）。
        await handleWriteFailure(context, ref, error);
      case AsyncLoading() || null:
        break;
    }
  }
}

/// 予約が 1 件もないときの「予約はまだありません」と「予約する」（要件 33）。
class _Empty extends StatelessWidget {
  const _Empty({required this.onReserve});

  final VoidCallback onReserve;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DecoratedBox(
          key: CustomerReservationsKeys.empty,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              spacing: 12,
              children: [
                Text(l10n.noReservations, style: const TextStyle(fontSize: 15)),
                FilledButton(
                  key: CustomerReservationsKeys.reserveButton,
                  onPressed: onReserve,
                  child: Text(l10n.reserveTitle),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 「これからの予約」と「過去の予約・キャンセル済み」のカードの並び。
/// 予約のない部分は、見出しごと出さない。
class _ReservationList extends StatelessWidget {
  const _ReservationList({
    required this.list,
    required this.now,
    required this.busy,
    required this.cancellingId,
    required this.onCancel,
  });

  final CustomerReservationList list;
  final DateTime now;

  /// キャンセルの処理中か。処理中は、どの「キャンセル」も押せない。
  final bool busy;

  /// キャンセルの処理中の予約の ID。その「キャンセル」に進行表示を出す。
  final String? cancellingId;

  final ValueChanged<Reservation> onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    // 通知が出ている間も、いちばん下のカードを通知の上まで出せる（#56）。
    return SnackBarInsetBuilder(
      builder: (context, inset) => ListView(
        key: CustomerReservationsKeys.list,
        padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + inset),
        children: [
          if (list.upcoming.isNotEmpty) ...[
            _Heading(
              key: CustomerReservationsKeys.upcomingHeading,
              text: l10n.upcomingReservationsHeading,
              color: colors.primary,
            ),
            for (final reservation in list.upcoming)
              _UpcomingCard(
                key: CustomerReservationsKeys.row(reservation.id),
                reservation: reservation,
                canCancel: canCustomerCancel(reservation, now: now),
                busy: busy,
                cancelling: cancellingId == reservation.id,
                onCancel: () => onCancel(reservation),
              ),
          ],
          if (list.past.isNotEmpty) ...[
            _Heading(
              key: CustomerReservationsKeys.pastHeading,
              text: l10n.pastReservationsHeading,
              color: colors.onSurfaceVariant,
            ),
            for (final reservation in list.past)
              _PastCard(
                key: CustomerReservationsKeys.row(reservation.id),
                reservation: reservation,
              ),
          ],
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.text, required this.color, super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );
}

/// 「これからの予約」のカード。前日までなら「キャンセル」、予約日の当日なら
/// 「当日のキャンセルは店舗へお電話ください」を出す（要件 35）。
class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({
    required this.reservation,
    required this.canCancel,
    required this.busy,
    required this.cancelling,
    required this.onCancel,
    super.key,
  });

  final Reservation reservation;
  final bool canCancel;
  final bool busy;
  final bool cancelling;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final id = reservation.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              _WhenAndStatus(reservation: reservation, emphasized: true),
              _MenuAndPrice(reservation: reservation),
              if (canCancel)
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                    key: CustomerReservationsKeys.cancel(id),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.error,
                      side: BorderSide(color: colors.outline),
                    ),
                    // 処理中は押せない状態にして、進行表示を出す（要件 60）。
                    onPressed: busy ? null : onCancel,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        if (cancelling)
                          SizedBox.square(
                            key: CustomerReservationsKeys.cancelling(id),
                            dimension: 16,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          ),
                        Text(l10n.cancelReservationButton),
                      ],
                    ),
                  ),
                )
              else
                Text(
                  l10n.sameDayCancelNotice,
                  key: CustomerReservationsKeys.sameDayNotice(id),
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 「過去の予約・キャンセル済み」のカード（枠線だけで、文字を薄くする）。
class _PastCard extends StatelessWidget {
  const _PastCard({required this.reservation, super.key});

  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(16),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: colors.onSurfaceVariant),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                _WhenAndStatus(reservation: reservation, emphasized: false),
                _MenuAndPrice(reservation: reservation),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// カードの 1 行目。日時（開始〜終了）と状態の印。
class _WhenAndStatus extends StatelessWidget {
  const _WhenAndStatus({required this.reservation, required this.emphasized});

  final Reservation reservation;

  /// 「これからの予約」のカードなら `true`（日時を太く大きく、印をミントにする）。
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final booked = reservation.status == ReservationStatus.booked;
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: Text(
            l10n.reservationWhen(
              l10n.monthDayWeekdayOf(JstDate.fromInstant(reservation.startAt)),
              l10n.timeRangeOf(
                reservation.startAt,
                reservation.durationMinutes,
              ),
            ),
            style: TextStyle(
              fontSize: emphasized ? 16 : 15,
              fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        DecoratedBox(
          key: CustomerReservationsKeys.status(reservation.id),
          decoration: BoxDecoration(
            color: booked && emphasized
                ? colors.secondaryContainer
                : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: Text(
              statusLabelOf(l10n, reservation),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: booked && emphasized
                    ? colors.onSecondaryContainer
                    : colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// カードの 2 行目。メニュー名と料金。
class _MenuAndPrice extends StatelessWidget {
  const _MenuAndPrice({required this.reservation});

  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DefaultTextStyle.merge(
      style: TextStyle(
        fontSize: 14,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      child: Wrap(
        spacing: 12,
        children: [
          Text(reservation.menuName),
          Text(l10n.reservationListPrice(reservation.priceYen)),
        ],
      ),
    );
  }
}

/// 予約の状態の印の文言（要件 41）。「予約済み」「キャンセル済み（お客さん）」
/// 「キャンセル済み（スタッフ）」。誰がキャンセルしたかが分からないときは「キャンセル済み」。
String statusLabelOf(AppLocalizations l10n, Reservation reservation) =>
    switch ((reservation.status, reservation.cancelledBy)) {
      (ReservationStatus.booked, _) => l10n.bookedBadge,
      (ReservationStatus.cancelled, CancelledBy.customer) =>
        l10n.cancelledByCustomerBadge,
      (ReservationStatus.cancelled, CancelledBy.staff) =>
        l10n.cancelledByStaffBadge,
      (ReservationStatus.cancelled, null) => l10n.cancelledBadge,
    };

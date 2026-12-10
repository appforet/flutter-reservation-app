import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_scheduler.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/reservation/application/day_slot_sources_provider.dart';
import 'package:reservation_app/features/reservation/application/reservation_service.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/open_slots.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_counts.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'staff_reservations_view_model.freezed.dart';
part 'staff_reservations_view_model.g.dart';

/// スタッフの予約一覧の画面（`StaffReservationsPage`）に出す値。
@freezed
abstract class StaffReservationsUiState with _$StaffReservationsUiState {
  const factory StaffReservationsUiState({
    /// 時計の日本時間の今日（週の日付の切り替えの今日の印・日付を選ぶときの範囲）。
    required JstDate today,

    /// 選んでいる日付。最初は今日で、画面を閉じると今日に戻る（要件 44）。
    required JstDate selectedDate,

    /// 選んだ日を含む週（月曜〜日曜、L13）の日付の札。
    required List<StaffWeekDay> week,

    /// 状態での絞り込み。`null` なら「すべて」。画面を閉じると「すべて」に戻る。
    required ReservationDisplayStatus? filter,

    /// 選んだ日の予約。
    required AsyncValue<StaffDayReservations> day,

    /// 選んだ日の空きの枠数（[openSlotStartsOn] の数、要件 27）。
    required AsyncValue<int> openSlotCount,

    /// キャンセルの処理中の予約の ID。処理中でなければ `null`。処理中は、どの
    /// 「キャンセル」も押せない（要件 60）。
    String? cancellingId,
  }) = _StaffReservationsUiState;
}

/// 週の日付の切り替えの 1 日の札。
@freezed
abstract class StaffWeekDay with _$StaffWeekDay {
  const factory StaffWeekDay({
    required JstDate date,

    /// その日の予約済みの予約の件数（キャンセル済みは数えない、#87 要件 29）。
    /// 読み込む前・読み込めなかったときは `null`。
    required int? count,

    /// 定休日・休業日か。読み込む前は `false`（「休」を出さない）。
    required bool closed,
  }) = _StaffWeekDay;
}

/// 選んだ日の予約と件数。絞り込み・件数・カードは、同じ時刻で決めた表示を使う。
@freezed
abstract class StaffDayReservations with _$StaffDayReservations {
  const factory StaffDayReservations({
    /// その日のすべての予約の件数（絞り込みの「すべて」）。
    required int allCount,

    /// 状態ごとの件数（絞り込みの札）。
    required Map<ReservationDisplayStatus, int> statusCounts,

    /// 予約済みの予約の件数（来店済みを含み、キャンセル済みは数えない、#87 要件 29）。
    required int bookedCount,

    /// 絞り込んだ予約（開始時刻の順。並べ替えはリポジトリが行う）。
    required List<StaffReservationItem> shown,
  }) = _StaffDayReservations;
}

/// 予約のカードの 1 行。
@freezed
abstract class StaffReservationItem with _$StaffReservationItem {
  const factory StaffReservationItem({
    required Reservation reservation,

    /// 今の時刻での表示（「予約確定」・「来店済み」・「キャンセル」）。
    required ReservationDisplayStatus status,

    /// 「キャンセル」を出すか（これからの予約だけ、要件 46）。
    required bool canCancel,
  }) = _StaffReservationItem;
}

/// 「キャンセル」の結果（#202 要件 14）。画面は、これを見て、通知を決める。
@freezed
sealed class StaffReservationsCancelResult
    with _$StaffReservationsCancelResult {
  /// キャンセルできた。
  const factory StaffReservationsCancelResult.succeeded() =
      StaffReservationsCancelSucceeded;

  /// 書き込みに失敗した。[error] は `WriteException`（認証の失効を含む）。
  const factory StaffReservationsCancelResult.failed(Object error) =
      StaffReservationsCancelFailed;
}

/// スタッフの予約一覧の ViewModel（#202 要件 1〜3・23）。表示する値
/// （[StaffReservationsUiState]）と、画面から呼ぶ操作を持つ。
///
/// 選んでいる日付と、キャンセルの処理も、ここに持つ。
///
/// [page] は、開いた画面ごとに違う値（画面の `State` が作る）。閉じるアニメーションの
/// 間にもう一度開いても、前の画面で選んだ日付・絞り込みと、キャンセルの処理中を
/// 引き継がないようにするため（#278。`ProfileEditViewModel` と同じ形）。
///
/// 時刻で変わる表示（「予約確定」と「来店済み」、「キャンセル」を出すか、空きの枠数、
/// 今日の印）は、ここで時計を読んで決め、開いたまま次の時刻になったら求め直す
/// （#202 要件 18）。
@riverpod
class StaffReservationsViewModel extends _$StaffReservationsViewModel {
  // 操作で変わる値は、フィールドに持ち、build が走り直すたびに表示する値に入れ直す
  // （#202 技術的な決定 7）。読むもの（日付ごとの予約など）は選んでいる日付で変わるので、
  // 日付を変えたときだけ build を走り直させて（invalidateSelf）、読むものを替える。

  /// 選んでいる日付。最初の build で今日にする。
  JstDate? _selectedDate;

  /// 状態での絞り込み。`null` なら「すべて」。
  ReservationDisplayStatus? _filter;

  /// キャンセルの処理中の予約の ID。一度に 1 件だけキャンセルする（要件 60、
  /// 技術的な決定 26）。
  String? _cancellingId;

  /// 開いたまま、表示を求め直す時刻に求め直すためのタイマー。
  late final _refresh = RefreshScheduler(onRefresh: refresh);

  /// 認証のサービスと記録。画面を閉じたあと（ViewModel が破棄されたあと）に
  /// [signOutAfterSessionExpired] が呼ばれても動くよう、build で先に取り出しておく。
  late AuthService _authService;
  late AppLogger _logger;

  /// 時計。購読が戻ったとき（`ref` を使えない）にも読めるよう、build で取り出しておく。
  late Clock _clock;

  @override
  StaffReservationsUiState build(Object page) {
    _authService = ref.read(authServiceProvider);
    _logger = ref.read(appLoggerProvider);
    _clock = ref.read(clockProvider);
    ref
      // 破棄のときと、build が走り直すとき。走り直した build で仕掛け直す。
      ..onDispose(_refresh.cancel)
      // 画面を閉じて（最後の購読がなくなって）から自動で破棄されるまでの間も、
      // タイマーを残さない。破棄の前にまた購読されたら、仕掛け直す。
      ..onCancel(_refresh.pause)
      ..onResume(() => _refresh.resume(now: _clock.now()));
    _selectedDate ??= JstDate.fromInstant(_clock.now());
    return _compute(ref.watch);
  }

  /// 選んでいる日付の予約・空きの枠数に使うものを [read] で読み、いまの時刻で表示する
  /// 値を求め、次に求め直す時刻を仕掛ける。build では `ref.watch` を、build の外
  /// （[refresh]）では `ref.read` を渡す（読むものは同じなので、build の購読が続く）。
  StaffReservationsUiState _compute(
    T Function<T>(ProviderListenable<T> provider) read,
  ) {
    // 週の札・絞り込み・件数・カード・空きの枠数は、同じ時刻で求める。
    final now = _clock.now();
    final today = JstDate.fromInstant(now);
    final date = _selectedDate!;
    final week = reservationWeekOf(date);
    // 週の札の件数も、選んだ日の予約も、日付ごとの同じ購読から出す。
    final days = [
      for (final day in week) read(staffReservationsOnProvider(day)),
    ];
    final reservations = days[week.indexOf(date)];
    final hours = read(businessHoursProvider).value;
    final closedDates = read(weekClosedDatesSource(date)).value;
    final openSlots = read(daySlotSourcesProvider(date)).whenData(
      (sources) => openSlotStartsOn(
        date: date,
        now: now,
        hours: sources.hours,
        closedDates: sources.closedDates,
        occupiedSlotStarts: sources.occupiedSlotStarts,
        // スタッフの予約一覧の「空き N枠」は、当日予約の締切によらず、今より後の
        // 空いた予約枠を数える（#112 要件 18 の対象は、ホームと管理者のホームだけ）。
        sameDayCutoffHours: null,
        // 予約枠の間隔によらず、占有の記録の 30 分ごとに数える（#112 要件 18 で
        // 間隔で数えるのは、ホームと管理者のホームだけ。当日予約の締切と同じく、
        // ここは担当者の時間がどれだけ空いているかを表すため）。
        slotIntervalMinutes: slotMinutes,
      ),
    );
    // 開いたまま時間がたったときに求め直す。次のうち、いちばん早いもの:
    // - 出ている予約のうち、いちばん近い「これからの予約」の開始時刻（その予約を
    //   「来店済み」にして「キャンセル」を消す、要件 46）
    // - 今日のいちばん近い空きの予約枠の開始時刻（空きの枠数を減らす）
    // - 次の日本時間の 0:00（今日の印を付け替える。読み込み中・失敗のときも要る
    //   ので、データを読めたときだけでなく、求めるたびに仕掛ける）
    final deadlines = [
      ?_nextCancelDeadline(reservations.value ?? const [], now),
      ?openSlots.value?.firstOrNull,
    ]..sort();
    _refresh.schedule(now: now, deadline: deadlines.firstOrNull);
    return StaffReservationsUiState(
      today: today,
      selectedDate: date,
      week: [
        for (final (index, day) in week.indexed)
          StaffWeekDay(
            date: day,
            count: switch (days[index]) {
              AsyncValue(:final value?, hasError: false) =>
                bookedReservationCount(value),
              _ => null,
            },
            closed: _isClosed(day, hours, closedDates),
          ),
      ],
      filter: _filter,
      day: reservations.whenData(
        (reservations) => _dayReservationsOf(reservations, now: now),
      ),
      openSlotCount: openSlots.whenData((slots) => slots.length),
      cancellingId: _cancellingId,
    );
  }

  StaffDayReservations _dayReservationsOf(
    List<Reservation> reservations, {
    required DateTime now,
  }) {
    final items = [
      for (final reservation in reservations)
        StaffReservationItem(
          reservation: reservation,
          status: reservationDisplayStatusOf(reservation, now: now),
          // 「キャンセル」はこれからの予約だけ（デザイン案の電話のボタンの場所）。
          canCancel: canStaffCancel(reservation, now: now),
        ),
    ];
    return StaffDayReservations(
      allCount: items.length,
      statusCounts: {
        for (final status in ReservationDisplayStatus.values)
          status: items.where((item) => item.status == status).length,
      },
      bookedCount: bookedReservationCount(reservations),
      shown: [
        for (final item in items)
          if (_filter == null || item.status == _filter) item,
      ],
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

  /// [reservations] のうち、いちばん近い「これからの予約」の開始時刻。なければ `null`。
  static DateTime? _nextCancelDeadline(
    List<Reservation> reservations,
    DateTime now,
  ) {
    DateTime? next;
    for (final reservation in reservations) {
      if (canStaffCancel(reservation, now: now) &&
          (next == null || reservation.startAt.isBefore(next))) {
        next = reservation.startAt;
      }
    }
    return next;
  }

  /// いまの時刻で表示を求め直し、次に求め直す時刻を仕掛け直す。表示を求め直す時刻に
  /// タイマーが呼ぶほか、アプリが前面に戻ったときに、画面が呼ぶ（Android では、端末の
  /// スリープ中に Timer が進まない）。
  void refresh() {
    if (!ref.mounted) return;
    // 仕掛けた時刻を忘れてから求め直す（同じ時刻でも、タイマーを仕掛け直す）。
    _refresh.cancel();
    state = _compute(ref.read);
  }

  /// [date] の日に切り替える。読むもの（その週の予約など）が替わるので、build を
  /// 走り直させる。
  void selectDate(JstDate date) {
    if (!ref.mounted) return;
    _selectedDate = date;
    ref.invalidateSelf();
  }

  /// 前の週に切り替える（選んでいる日の 7 日前）。
  void previousWeek() => _moveDays(-DateTime.daysPerWeek);

  /// 次の週に切り替える（選んでいる日の 7 日後）。
  void nextWeek() => _moveDays(DateTime.daysPerWeek);

  void _moveDays(int days) => selectDate(_selectedDate!.addDays(days));

  /// 状態で絞り込む。[filter] が `null` なら「すべて」。
  void selectFilter(ReservationDisplayStatus? filter) {
    _filter = filter;
    refresh();
  }

  /// 選んだ日を含む週の予約と、空きの枠数に使うもの（「休」に使う営業時間・休業日を
  /// 含む）を読み直す（予約の「再試行」）。週の日付の札の件数も同じ購読から出すので、
  /// 7 日とも読み直す。通信できないときは空きの枠数も読めていないので、1 回で両方を
  /// 読み直す。
  void retry() {
    final date = _selectedDate!;
    for (final day in reservationWeekOf(date)) {
      ref.invalidate(staffReservationsOnProvider(day));
    }
    retrySlots();
  }

  /// 空きの枠数に使うものを読み直す（空きの枠数の「再試行」）。
  void retrySlots() {
    final date = _selectedDate!;
    ref
      ..invalidate(businessHoursProvider)
      ..invalidate(weekClosedDatesSource(date))
      ..invalidate(assignedStaffMemberProvider)
      ..invalidate(occupiedSlotsOnProvider(date));
  }

  /// [reservation] をスタッフとしてキャンセルし、その結果を返す（要件 46・47）。
  /// 期限の確かめと書き込みは [ReservationService] が行う。
  ///
  /// 何もしなかったときは `null` を返す（処理中の二度目と、確認のダイアログを開いている
  /// 間に開始時刻を過ぎたとき）。開始時刻を過ぎていたときは、表示も求め直す
  /// （「キャンセル」を消す）。キャンセルの間に画面が閉じて ViewModel が破棄されても、
  /// 書き込みは続け、結果を返す。
  Future<StaffReservationsCancelResult?> cancel(Reservation reservation) async {
    // 二度押しは、ここで止める（#202 要件 15）。
    if (_cancellingId != null) return null;
    // 書き込みの間に画面が閉じて、ViewModel が破棄されることがあるので、先に取り出しておく。
    final service = ref.read(reservationServiceProvider);
    _setCancelling(reservation.id);
    StaffReservationsCancelResult? result;
    try {
      final cancelled = await service.cancelReservation(
        reservation,
        by: CancelledBy.staff,
      );
      // false は、開始時刻を過ぎていて、何も書いていない。
      result = cancelled ? const StaffReservationsCancelSucceeded() : null;
    } on Object catch (error) {
      // 失敗の記録は、サービスが行う。
      result = StaffReservationsCancelFailed(error);
    }
    if (ref.mounted) _setCancelling(null);
    return result;
  }

  /// 処理中の予約を変え、いまの時刻で表示を求め直す。
  void _setCancelling(String? reservationId) {
    _cancellingId = reservationId;
    refresh();
  }

  /// 書き込みで認証の失効が分かったあとに、ログアウトする（D-11 を閉じたあと。
  /// 画面が `WriteFailureHandler` に渡す。#202 要件 13）。
  ///
  /// 書き込みの間に画面を閉じても呼べる（`ref` を使わない）。失敗は記録して、そのまま
  /// 投げる（`WriteFailureHandler` が保存できなかったことを知らせる）。
  Future<void> signOutAfterSessionExpired() async {
    try {
      await _authService.signOutAfterSessionExpired();
    } on Object catch (error, stackTrace) {
      _logger.error(
        '認証の失効のあと、ログアウトできませんでした',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}

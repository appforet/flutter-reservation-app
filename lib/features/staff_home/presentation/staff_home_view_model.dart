import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_scheduler.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/reservation/application/day_slot_sources_provider.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/open_slots.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_counts.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'staff_home_view_model.freezed.dart';
part 'staff_home_view_model.g.dart';

/// 管理者のホームの画面（`StaffHomePage`）に出す値。
@freezed
abstract class StaffHomeUiState with _$StaffHomeUiState {
  const factory StaffHomeUiState({
    /// 本日の日付（日本時間）。
    required JstDate today,

    /// 本日の予約の件数。まだ読み込んでいない・読み込めなかったときは `null`（「-」）。
    required int? todayCount,

    /// 今週の予約の件数。まだ読み込んでいない・読み込めなかったときは `null`（「-」）。
    required int? weekCount,

    /// 本日の空きの枠数。まだ読み込んでいない・読み込めなかったときは `null`（「-」）。
    required int? openSlotCount,

    /// 本日の予約は読めていて、今週の予約の件数を読み込めなかったか。
    required bool weekFailed,

    /// 本日の予約は読めていて、空きの枠数を読み込めなかったか。
    required bool slotsFailed,

    /// 本日のスケジュール（本日の予約済みの予約。来店済みを含み、開始時刻の順）。
    /// 本日の予約を読めないときは、ここだけを失敗にする（通信できないときに、失敗と
    /// 再試行を 2 か所に出さない）。
    required AsyncValue<List<StaffHomeScheduleItem>> schedule,

    /// ログアウトの処理中か（#202 要件 15。今の画面では出していない）。
    @Default(false) bool loggingOut,
  }) = _StaffHomeUiState;
}

/// 本日のスケジュールの 1 行。
@freezed
abstract class StaffHomeScheduleItem with _$StaffHomeScheduleItem {
  const factory StaffHomeScheduleItem({
    required Reservation reservation,

    /// 今の時刻での表示（「予約確定」・「来店済み」）。
    required ReservationDisplayStatus status,
  }) = _StaffHomeScheduleItem;
}

/// 管理者のホームの ViewModel（#202 要件 1〜3）。表示する値（[StaffHomeUiState]）と、
/// 画面から呼ぶ操作を持つ。
///
/// 今週の予約は、スタッフの予約一覧と同じ日付ごとの読み込みを 7 日ぶん使う。本日の
/// 件数とスケジュールは本日の分だけを見て、ほかの日の読み込みを待たない。
///
/// 時刻で変わる表示（件数・状態の印・空きの枠数・本日の日付）は、ここで時計を読んで
/// 決め、開いたまま次の時刻になったら求め直す（#202 要件 18）。
@riverpod
class StaffHomeViewModel extends _$StaffHomeViewModel {
  /// 開いたまま、表示を求め直す時刻に求め直すためのタイマー。
  late final _refresh = RefreshScheduler(onRefresh: refresh);

  /// 認証のサービス。画面を閉じたあと（ViewModel が破棄されたあと）に [logout] が
  /// 呼ばれても動くよう、build で先に取り出しておく（このサービスは破棄されない）。
  late AuthService _authService;

  /// ログアウトの処理中か。二度押しは、ここで止める（#202 要件 15）。
  bool _loggingOut = false;

  /// 時計。購読が戻ったとき（`ref` を使えない）にも読めるよう、build で取り出しておく。
  late Clock _clock;

  /// build で読むものを決めた本日の日付。日が変わったら、読むもの（本日・今週の予約
  /// など）が替わるので、build を走り直させる。
  late JstDate _today;

  @override
  StaffHomeUiState build() {
    _authService = ref.read(authServiceProvider);
    _clock = ref.read(clockProvider);
    ref
      // 破棄のときと、build が走り直すとき。走り直した build で仕掛け直す。
      ..onDispose(_refresh.cancel)
      // 画面を閉じて（最後の購読がなくなって）から自動で破棄されるまでの間も、
      // タイマーを残さない。破棄の前にまた購読されたら、仕掛け直す。
      ..onCancel(_refresh.pause)
      ..onResume(() => _refresh.resume(now: _clock.now()));
    return _compute(ref.watch);
  }

  /// 本日・今週の予約と空きの枠数に使うものを [read] で読み、いまの時刻で表示する値を
  /// 求め、次に求め直す時刻を仕掛ける。build では `ref.watch` を、build の外
  /// （[refresh]）では `ref.read` を渡す（読むものは同じなので、build の購読が続く）。
  StaffHomeUiState _compute(
    T Function<T>(ProviderListenable<T> provider) read,
  ) {
    // 件数・状態の印・空きの枠数は、同じ時刻で求める（時計は 1 回だけ読む）。
    final now = _clock.now();
    final today = _today = JstDate.fromInstant(now);
    final week = reservationWeekOf(today);
    final days = [
      for (final date in week) read(staffReservationsOnProvider(date)),
    ];
    final todayReservations = days[week.indexOf(today)];
    final weekReservations = combineAsync(
      days,
      () => [for (final day in days) ...day.requireValue],
    );
    final sources = read(todaySlotSourcesProvider(today));
    // 予約枠は設定の間隔で並べて数え、当日予約を受け付けるときは、締切を過ぎた
    // 予約枠を数えない（#112 要件 18）。
    // 設定を読めないときは、既定の値で数えず、空きの枠数の失敗にする（#112 要件 20）。
    final rules = read(bookingRulesProvider);
    final cutoffHours = rules.value?.sameDayCutoffHours;
    final openSlots = combineAsync(
      [sources, rules],
      () => openSlotStartsOn(
        date: today,
        now: now,
        hours: sources.requireValue.hours,
        closedDates: sources.requireValue.closedDates,
        occupiedSlotStarts: sources.requireValue.occupiedSlotStarts,
        sameDayCutoffHours: rules.requireValue.sameDayCutoffHours,
        slotIntervalMinutes: rules.requireValue.slotIntervalMinutes,
      ),
    );
    // 開いたまま時間がたったときに求め直す。次のうち、いちばん早いもの:
    // - 本日のいちばん近いこれからの予約の開始時刻（「予約確定」を「来店済み」にする）
    // - 本日のいちばん近い空きの予約枠が数えられなくなる時刻（開始時刻。当日予約を
    //   受け付けるときは、その締切。空きの枠数を減らす）
    // - 次の日本時間の 0:00（本日の日付と件数を求め直す）
    final deadlines = [
      ?_nextStartAt(todayReservations.value ?? const [], now),
      ?openSlots.value?.firstOrNull?.subtract(
        Duration(hours: cutoffHours ?? 0),
      ),
    ]..sort();
    _refresh.schedule(now: now, deadline: deadlines.firstOrNull);
    bool failed(AsyncValue<Object?> value) =>
        value.hasError && !value.isLoading;
    bool showsData(AsyncValue<Object?> value) =>
        value.hasValue && !value.hasError;
    // 本日の予約を読めないときは、スケジュールの場所の失敗と再試行だけを出す
    // （通信できないときに、失敗と再試行を 2 か所に出さない）。本日の予約を読めて
    // いるときだけ、今週の件数・空きの枠数の失敗を件数の下に出す。
    final todayShown = showsData(todayReservations);
    return StaffHomeUiState(
      today: today,
      todayCount: todayShown
          ? todayBookedReservationCount(
              now: now,
              reservations: todayReservations.requireValue,
            )
          : null,
      weekCount: showsData(weekReservations)
          ? thisWeekBookedReservationCount(
              now: now,
              reservations: weekReservations.requireValue,
            )
          : null,
      openSlotCount: showsData(openSlots)
          ? openSlots.requireValue.length
          : null,
      weekFailed: todayShown && failed(weekReservations),
      slotsFailed: todayShown && failed(openSlots),
      loggingOut: _loggingOut,
      schedule: todayReservations.whenData(
        // 本日の予約済みの予約（来店済みを含む）。件数の「本日の予約」と同じものを、
        // 開始時刻の順に並べる（並べ替えはリポジトリが行う）。
        (reservations) => [
          for (final reservation in reservations)
            if (reservation.status == ReservationStatus.booked)
              StaffHomeScheduleItem(
                reservation: reservation,
                status: reservationDisplayStatusOf(reservation, now: now),
              ),
        ],
      ),
    );
  }

  /// [reservations] のうち、いちばん近い「これからの予約」の開始時刻。なければ `null`。
  static DateTime? _nextStartAt(List<Reservation> reservations, DateTime now) {
    DateTime? next;
    for (final reservation in reservations) {
      if (reservationDisplayStatusOf(reservation, now: now) ==
              ReservationDisplayStatus.upcoming &&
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
    if (JstDate.fromInstant(_clock.now()) != _today) {
      // 日が変わった。読むもの（本日・今週の予約など）が替わるので、build を
      // 走り直させる（onDispose でタイマーも仕掛け直す）。
      ref.invalidateSelf();
      return;
    }
    // 仕掛けた時刻を忘れてから求め直す（同じ時刻でも、タイマーを仕掛け直す）。
    _refresh.cancel();
    state = _compute(ref.read);
  }

  /// 今週の予約と、空きの枠数に使うものを読み直す（どちらの「再試行」も）。
  /// 通信できないときはどれも読めていないので、1 回ですべてを読み直す。
  void retry() {
    final today = _today;
    for (final date in reservationWeekOf(today)) {
      ref.invalidate(staffReservationsOnProvider(date));
    }
    ref
      ..invalidate(bookingRulesProvider)
      ..invalidate(businessHoursProvider)
      ..invalidate(todayClosedDatesSource(today))
      ..invalidate(assignedStaffMemberProvider)
      ..invalidate(occupiedSlotsOnProvider(today));
  }

  /// ログアウトの確認の本文を、匿名のアカウント向けにするか（確認は画面が出す）。
  bool get isAnonymousOrUnknown => _authService.isAnonymousOrUnknown;

  /// ログアウトする（「ログアウト」の確認で「ログアウト」を選んだあと。#202 要件 9）。
  /// ログアウトしたあとの画面の移動は、行き先の振り分けに任せる。
  ///
  /// 失敗は記録して、`false` を返す（投げない）。処理中に呼んだときは、何もしないで
  /// `null` を返す（#202 要件 14・15）。画面を閉じたあとも動く（`ref` を使わない）。
  Future<bool?> logout() async {
    if (_loggingOut) return null;
    _setLoggingOut(true);
    try {
      return await _authService.logout();
    } finally {
      _setLoggingOut(false);
    }
  }

  /// ログアウトの処理中を変え、表示する値に入れる。ログアウトのあとは、行き先の
  /// 振り分けで画面が閉じて、ViewModel が破棄されていることがある。
  void _setLoggingOut(bool loggingOut) {
    _loggingOut = loggingOut;
    if (ref.mounted) state = state.copyWith(loggingOut: loggingOut);
  }
}

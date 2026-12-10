import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/async/section_async.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_scheduler.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/url/phone_call.dart';
import 'package:reservation_app/core/url/url_opener.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/application/slot_availability_providers.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'datetime_selection_view_model.freezed.dart';
part 'datetime_selection_view_model.g.dart';

/// 日時選択の画面（`DatetimeSelectionPage`）に出す値。
@freezed
abstract class DatetimeSelectionUiState with _$DatetimeSelectionUiState {
  const factory DatetimeSelectionUiState({
    /// 選んだメニュー。
    required Menu menu,

    /// 予約できる期間（#112 要件 9・10）。予約の決まりの設定を読めないときは、既定の
    /// 値で表を作らず、本文の場所に読み込みの失敗と再試行を出す（#112 要件 20）。
    required AsyncValue<BookingPeriod> period,

    /// 選んだメニューの空き枠の判定（#33 要件 38-1）。
    required AsyncValue<SlotAvailability> availability,

    /// 予約の流れで選んでいる日時（今も予約できるかは問わない）。最初に開く週を
    /// 決めるために使う。
    required DateTime? startAt,

    /// 選んでいる日時のうち、今も予約できるもの（◎ の枠）。
    ///
    /// 確定の時点で埋まっていて日時選択に戻されたとき（#33 要件 40）や、選んだあとに
    /// 枠が埋まったときは、選んでいないことにする（埋まった日時で先に進ませない）。
    /// 表が失敗・読み込み中の表示のとき（前の値が残っていても）も、選んでいないことにする。
    required DateTime? selected,
  }) = _DatetimeSelectionUiState;

  const DatetimeSelectionUiState._();

  /// 当日予約の締切（`null` は受け付けない）。当日の案内の文言を切り替える。
  /// 予約できる期間が分からないときも `null`。
  int? get sameDayCutoffHours => period.value?.sameDayCutoffHours;
}

/// 日時選択の ViewModel（#202 要件 1〜3・18）。予約の流れ（画面をまたぐ状態の
/// [ReservationFlow]）で選んだメニューの、予約できる期間と空き枠を持つ。
///
/// 表に出す週（前の週・次の週）は、画面が持つ（スクロールの位置と同じく、画面の中だけの
/// 状態。内容の確認から戻されたとき（#33 要件 40）は、画面が受け取る日で週を決める）。
///
/// 開いたまま、次のときに予約できる期間を求め直させる（#202 要件 18）。
/// - 日本時間の日付が変わったとき（要件 18。当日になった日を ◎ のまま残さない）
/// - 今日の予約枠の印が「−」に変わる次の時刻（当日予約を受け付けるときは締切、受け付け
///   ないときは電話の印の開始時刻。#112 要件 15、PR #130 のレビュー）
///
/// アプリが前面に戻ったときも、日付が変わっていれば求め直させる
/// （[refreshIfDayChanged]、#274）。
///
/// メニューを選んでいないときは `null`（経路の redirect でメニュー選択に戻す）。
@riverpod
class DatetimeSelectionViewModel extends _$DatetimeSelectionViewModel {
  /// 予約できる期間を求め直させるタイマー。
  late final _refresh = RefreshScheduler(onRefresh: _refreshBookingPeriod);

  /// 時計。タイマーを仕掛け直すとき（`ref` を使えない）にも読めるよう、build で
  /// 取り出しておく。
  late Clock _clock;

  @override
  DatetimeSelectionUiState? build() {
    _clock = ref.read(clockProvider);
    ref
      // 破棄のときと、build が走り直すとき。走り直した build で仕掛け直す。
      ..onDispose(_refresh.cancel)
      // 画面を閉じて（最後の購読がなくなって）から自動で破棄されるまでの間も、
      // タイマーを残さない。破棄の前にまた購読されたら、仕掛け直す。
      ..onCancel(_refresh.pause)
      ..onResume(() => _refresh.resume(now: _clock.now()));
    final draft = ref.watch(reservationFlowProvider);
    final menu = draft.menu;
    // メニューを選ばずに開いたときは、経路の redirect でメニュー選択に戻す。
    if (menu == null) return null;
    final period = ref.watch(bookingPeriodProvider);
    // 空き枠の購読は、表に出す週を替えても、つなぎ直さない。
    final availability = ref.watch(
      slotAvailabilityProvider(menu.durationMinutes),
    );
    if (sectionShowsData(period)) {
      _scheduleRefresh(period.requireValue, availability.value);
    }
    return DatetimeSelectionUiState(
      menu: menu,
      period: period,
      availability: availability,
      startAt: draft.startAt,
      selected: _bookableSelection(draft.startAt, availability),
    );
  }

  /// [startAt] のうち、今も予約できるもの（◎ の枠）。
  static DateTime? _bookableSelection(
    DateTime? startAt,
    AsyncValue<SlotAvailability> availability,
  ) {
    if (startAt == null || !sectionShowsData(availability)) return null;
    final mark = availability.requireValue.markAt(
      JstDate.fromInstant(startAt),
      JstTime.fromInstant(startAt),
    );
    return mark == SlotMark.available ? startAt : null;
  }

  /// 次の日本時間の 0:00（[period] の今日の次の日）と、今日の予約枠の印が「−」に
  /// 変わるいちばん早い時刻（[SlotAvailability.nextTodayChangeAt]）の早いほうに、
  /// 予約できる期間を求め直させる。
  ///
  /// 待ち時間は、期間を求めた時刻ではなく今の時計から数える（期間を求めたあとで、
  /// 空き枠の判定が届いたなどで締切の時刻だけが変わったときに、遅れて鳴らないように）。
  /// 期間を求めたあとで日が変わっていたら、すぐ求め直させる。
  void _scheduleRefresh(BookingPeriod period, SlotAvailability? availability) {
    final nextDay = period.today.addDays(1).at(const JstTime(0, 0));
    final cutoff = availability?.nextTodayChangeAt();
    _refresh.schedule(
      now: _clock.now(),
      deadline: cutoff != null && cutoff.isBefore(nextDay) ? cutoff : nextDay,
    );
  }

  /// アプリが前面に戻ったときに、画面が呼ぶ（Android では、端末のスリープ中に Timer が
  /// 進まない。#274。お店の画面の #229 と同じ形）。
  ///
  /// 日本時間の日付が、予約できる期間を求めた日から変わっていたら、タイマーを待たずに
  /// 求め直させる。変わっていなければ、期間はそのままにし、タイマーだけを今の時刻で
  /// 仕掛け直す（スリープの間の遅れを残さない。今日の予約枠の印が変わる時刻をスリープの
  /// 間に過ぎていたら、すぐに求め直させる）。期間をまだ読めていないときは、何もしない
  /// （タイマーも仕掛けていない）。メニューを選んでいないとき（`null`）も、何もしない。
  void refreshIfDayChanged() {
    if (!ref.mounted) return;
    final current = state;
    if (current == null) return;
    final period = ref.read(bookingPeriodProvider);
    if (!sectionShowsData(period)) return;
    final value = period.requireValue;
    if (JstDate.fromInstant(_clock.now()) != value.today) {
      _refreshBookingPeriod();
      return;
    }
    _refresh.cancel();
    _scheduleRefresh(value, current.availability.value);
  }

  /// 予約できる期間を求め直させる（タイマーが鳴ったとき）。
  void _refreshBookingPeriod() {
    if (!ref.mounted) return;
    ref.invalidate(bookingPeriodProvider);
  }

  /// [date] の [time] の予約枠を選ぶ。
  void selectSlot(JstDate date, JstTime time) =>
      ref.read(reservationFlowProvider.notifier).selectStartAt(date.at(time));

  /// 予約の決まりの設定を読み直す（予約できる期間の「再試行」）。
  void retryBookingRules() => ref.invalidate(bookingRulesProvider);

  /// 空き枠の判定に使うものを、すべて読み直す（表の「再試行」）。
  void retryAvailability() {
    // 期間の範囲は、設定を読み直させる前に取り出しておく。
    final range = ref.read(bookingPeriodProvider).value?.shownRange;
    ref
      ..invalidate(bookingRulesProvider)
      ..invalidate(businessHoursProvider)
      ..invalidate(assignedStaffMemberProvider);
    if (range == null) return;
    ref
      ..invalidate(closedDatesProvider(range))
      ..invalidate(occupiedSlotsProvider(range));
  }

  /// 電話番号 [phoneNumber] に電話をかける処理を作る。ダイアログを待つ間に画面の部分が
  /// なくなることがあるので、待ったあとに電話をかけるときは、待つ前に作っておく。
  Future<void> Function() phoneCaller(String phoneNumber) => phoneCallerUsing(
    phoneNumber,
    opener: ref.read(urlOpenerProvider),
    logger: ref.read(appLoggerProvider),
  );
}

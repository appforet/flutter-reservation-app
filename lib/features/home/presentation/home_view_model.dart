import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_scheduler.dart';
import 'package:reservation_app/features/home/domain/weekly_hours.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/profile/application/signed_in_customer_profile_provider.dart';
import 'package:reservation_app/features/reservation/application/signed_in_customer_reservations_provider.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/customer_reservation_list.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_view_model.freezed.dart';
part 'home_view_model.g.dart';

/// ホームの画面（`HomePage`）に出す値。
///
/// 次回のご予約・メニュー・お店の情報の営業時間は、部分ごとに読み込み中・失敗・再試行を
/// 出すので、それぞれの `AsyncValue` を持つ（#202 要件 2）。
@freezed
abstract class HomeUiState with _$HomeUiState {
  const factory HomeUiState({
    /// ログイン中のお客さんのお名前（プロフィールの姓と名）。読めないときは `null`
    /// （画面は「お客様」と出す。#134 要件 4・31）。
    required String? customerName,

    /// 次回のご予約（これからの予約のうち、いちばん近いもの）。これからの予約が
    /// なければ `null`。
    required AsyncValue<Reservation?> nextReservation,

    /// 公開中のメニュー（メニュー選択と同じ順）。
    required AsyncValue<List<Menu>> menus,

    /// お店の情報のカードの営業時間・定休日の要約に使う、毎週の営業時間。要約に要るのは
    /// 毎週の営業時間だけなので、休業日は待たない。
    required AsyncValue<WeeklyHours> hours,
  }) = _HomeUiState;
}

/// ホームの ViewModel（#202 要件 1〜3）。表示する値（[HomeUiState]）と、画面から呼ぶ
/// 操作を持つ。
///
/// 次回のご予約（これからの予約か）は、ここで時計を読んで決め、開いたまま次回のご予約の
/// 開始時刻を過ぎたら求め直す（過ぎた予約を出し続けない。#202 要件 18）。
@riverpod
class HomeViewModel extends _$HomeViewModel {
  /// 開いたまま、表示を求め直す時刻に求め直すためのタイマー。
  late final _refresh = RefreshScheduler(onRefresh: refresh);

  /// 時計。購読が戻ったとき（`ref` を使えない）にも読めるよう、build で取り出しておく。
  late Clock _clock;

  @override
  HomeUiState build() {
    _clock = ref.read(clockProvider);
    ref
      // 破棄のときと、build が走り直すとき。走り直した build で仕掛け直す。
      ..onDispose(_refresh.cancel)
      // 画面を閉じて（最後の購読がなくなって）から自動で破棄されるまでの間も、
      // タイマーを残さない。破棄の前にまた購読されたら、仕掛け直す。
      ..onCancel(_refresh.pause)
      ..onResume(() => _refresh.resume(now: _clock.now()))
      ..watch(signedInCustomerNameProvider)
      ..watch(signedInCustomerReservationsProvider)
      ..watch(publishedMenusProvider)
      ..watch(businessHoursProvider);
    return _compute();
  }

  /// いまの時刻で表示する値を求め、次に求め直す時刻を仕掛ける。
  HomeUiState _compute() {
    final now = _clock.now();
    final nextReservation = ref
        .read(signedInCustomerReservationsProvider)
        .whenData(
          (reservations) => CustomerReservationList.split(
            reservations,
            now: now,
          ).upcoming.firstOrNull,
        );
    // 開いたまま、次回のご予約の開始時刻を過ぎたら求め直す（過ぎた予約を出し続けない）。
    _refresh.schedule(now: now, deadline: nextReservation.value?.startAt);
    return HomeUiState(
      // お名前はプロフィールから出す。読めないときは出さない（#134 要件 4・31）。
      customerName: ref.read(signedInCustomerNameProvider),
      nextReservation: nextReservation,
      menus: ref.read(publishedMenusProvider),
      hours: ref.read(businessHoursProvider).whenData(WeeklyHours.of),
    );
  }

  /// いまの時刻で表示を求め直し、次に求め直す時刻を仕掛け直す。表示を求め直す時刻に
  /// タイマーが呼ぶほか、アプリが前面に戻ったときに、画面が呼ぶ（Android では、端末の
  /// スリープ中に Timer が進まない）。
  void refresh() {
    if (!ref.mounted) return;
    // 仕掛けた時刻を忘れてから求め直す（同じ時刻でも、タイマーを仕掛け直す）。
    _refresh.cancel();
    state = _compute();
  }

  /// 次回のご予約の部分を読み直す（「再試行」）。
  void retryNextReservation() => ref.invalidate(customerReservationsProvider);

  /// メニューの部分を読み直す（「再試行」）。
  void retryMenus() => ref.invalidate(publishedMenusProvider);

  /// お店の情報の営業時間を読み直す（「再試行」）。
  void retryHours() => ref.invalidate(businessHoursProvider);

  /// 予約の流れに、最初から入る（「予約する」のカード・メニューの「一覧」。マイページの
  /// 「予約する」と同じ）。前に選んでいたメニュー・日時を外す。画面は、このあと
  /// 「予約する」タブのメニュー選択に進む（#202 要件 22）。
  ///
  /// メニューのカードからは呼ばない。ホームは予約の流れの状態をさわらず、メニューの ID
  /// を URL で渡す（#33 要件 11・66、技術的な決定 25）。
  void startReservation() => ref.invalidate(reservationFlowProvider);
}

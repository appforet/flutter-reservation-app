import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_scheduler.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/profile/application/signed_in_customer_profile_provider.dart';
import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/reservation/application/signed_in_customer_reservations_provider.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/customer_reservation_list.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/domain/visit_count.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'my_view_model.freezed.dart';
part 'my_view_model.g.dart';

/// マイページ（`MyPage`）に出す値。
///
/// プロフィールと予約は、部分ごとに読み込み中・失敗・再試行を出す（要件 27。今の
/// `AsyncSection` の分け方のまま）。
@freezed
abstract class MyUiState with _$MyUiState {
  const factory MyUiState({
    /// お名前のカードの部分（お名前と会員番号）。
    required AsyncValue<CustomerProfile> profile,

    /// 「ご予約中」と「予約履歴」の部分。
    required AsyncValue<MyReservations> reservations,

    /// 来店の回数（#134 要件 33）。予約が読めない間（読み込み中・失敗）は `null` で、
    /// 会員番号だけを出す（#134 要件 34）。
    int? visitCount,

    /// ログアウトの処理中か。
    @Default(false) bool loggingOut,
  }) = _MyUiState;
}

/// 「ご予約中」（[upcoming]）と「予約履歴」（[past]）。
@freezed
abstract class MyReservations with _$MyReservations {
  const factory MyReservations({
    /// これからの予約（日時の近い順）。
    required List<Reservation> upcoming,

    /// 来店済みとキャンセル済み（新しい順）。
    required List<MyPastReservation> past,
  }) = _MyReservations;
}

/// 予約履歴の 1 行。
@freezed
abstract class MyPastReservation with _$MyPastReservation {
  const factory MyPastReservation({
    required Reservation reservation,

    /// 今の時刻での状態の印（「来店済み」・「キャンセル」）。
    required ReservationDisplayStatus status,
  }) = _MyPastReservation;
}

/// マイページの ViewModel（#202 要件 1〜3）。表示する値（[MyUiState]）と、画面から
/// 呼ぶ操作を持つ。
///
/// これからの予約か（「ご予約中」と「予約履歴」の分け方）と来店の回数は、ここで時計を
/// 読んで決め、開いたまま、いちばん近いご予約の開始時刻や次の日本時間の 0:00 になったら
/// 求め直す（#202 要件 18、要件 21）。
@riverpod
class MyViewModel extends _$MyViewModel {
  // 操作で変わる値は、フィールドに持ち、build が走り直すたびに表示する値に入れ直す
  // （#202 技術的な決定 7）。build が watch しているデータが更新されても、
  // ログアウトの処理中が消えないようにするため。

  /// ログアウトの処理中か。
  bool _loggingOut = false;

  /// 開いたまま、表示を求め直す時刻に求め直すためのタイマー。
  late final _refresh = RefreshScheduler(onRefresh: refresh);

  /// 認証のサービス。ログアウトの確認を待つ間やログアウトの間に画面がなくなって
  /// （ViewModel が破棄されて）も動くよう、build で先に取り出しておく。
  late AuthService _authService;

  /// 時計。購読が戻ったとき（`ref` を使えない）にも読めるよう、build で取り出しておく。
  late Clock _clock;

  @override
  MyUiState build() {
    _authService = ref.read(authServiceProvider);
    _clock = ref.read(clockProvider);
    ref
      // 破棄のときと、build が走り直すとき。走り直した build で仕掛け直す。
      ..onDispose(_refresh.cancel)
      // 画面を閉じて（最後の購読がなくなって）から自動で破棄されるまでの間も、
      // タイマーを残さない。破棄の前にまた購読されたら、仕掛け直す。
      ..onCancel(_refresh.pause)
      ..onResume(() => _refresh.resume(now: _clock.now()))
      ..watch(signedInCustomerProfileProvider)
      ..watch(signedInCustomerReservationsProvider);
    return _compute();
  }

  /// プロフィールと予約から、いまの時刻で表示する値を求め、次に求め直す時刻を仕掛ける。
  MyUiState _compute() {
    final reservationsValue = ref.read(signedInCustomerReservationsProvider);
    // 求め直すたびに今の時刻で求めるので、開いたまま予約の時刻を過ぎると、
    // 予約履歴の「来店済み」と同じ時に回数が増える（#134 要件 33）。
    final now = _clock.now();
    final reservations = _section(reservationsValue, (reservations) {
      final list = CustomerReservationList.split(reservations, now: now);
      // 開いたまま、いちばん近いご予約の開始時刻を過ぎたら、予約履歴に移して
      // 「来店済み」にする（要件 21。開始時刻ちょうどは来店済み）。
      _refresh.schedule(now: now, deadline: list.nextStartAt);
      return MyReservations(
        upcoming: list.upcoming,
        past: [
          for (final reservation in list.past)
            MyPastReservation(
              reservation: reservation,
              status: reservationDisplayStatusOf(reservation, now: now),
            ),
        ],
      );
    });
    return MyUiState(
      profile: _section(
        ref.read(signedInCustomerProfileProvider),
        (profile) => profile,
      ),
      reservations: reservations,
      // 予約が読めない間（読み込み中・失敗）は、回数を出さない（#134 要件 34）。
      visitCount: reservations.hasValue
          ? visitCountOf(reservationsValue.requireValue, now: now)
          : null,
      loggingOut: _loggingOut,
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

  /// プロフィールを読み直す（お名前のカードの「再試行」）。
  void retryProfile() => ref.invalidate(customerProfileProvider);

  /// 予約を読み直す（予約の部分の「再試行」）。
  void retryReservations() => ref.invalidate(customerReservationsProvider);

  /// 予約の流れを、最初（メニュー選択）から始め直す（#33 要件 5、要件 29）。
  /// 「予約する」タブへの移動は、画面が行う。
  void startReservation() => ref.invalidate(reservationFlowProvider);

  /// ログアウトの確認の本文を、匿名のアカウント向けにするか。押したときに読む。
  bool get isAnonymousOrUnknown => _authService.isAnonymousOrUnknown;

  /// ログアウトする（確認で「ログアウト」を選んだあと。要件 14）。ログアウトしたあとの
  /// 画面の移動は、行き先の振り分けに任せる。
  ///
  /// ログアウトできたら `true`、失敗したら `false`（失敗の記録はサービスが行う）。
  /// 処理中に呼んだときは、何もせず `null` を返す。確認を待つ間やログアウトの間に
  /// 画面がなくなって ViewModel が破棄されても、ログアウトは続ける。
  Future<bool?> logout() async {
    // 二度押しは、ここで止める（#202 要件 15）。
    if (_loggingOut) return null;
    _setLoggingOut(true);
    try {
      return await _authService.logout();
    } finally {
      // 今の AuthService.logout は投げないが、投げても処理中を残さない（残ると、破棄される
      // までログアウトの行が効かなくなる）。
      _setLoggingOut(false);
    }
  }

  /// 処理中を変え、表示する値に入れる（破棄されたあとは、フィールドだけを変える）。
  void _setLoggingOut(bool loggingOut) {
    _loggingOut = loggingOut;
    if (ref.mounted) state = state.copyWith(loggingOut: loggingOut);
  }
}

/// 画面の 1 つの部分（`AsyncSection`）に出す値にする。`AsyncSection` と同じく、
/// 失敗（読み直している途中を除く）は失敗、値があって失敗でなければ [data] で求めた値、
/// それ以外（読み込み中・失敗のあとの読み直しの途中）は読み込み中にする。
AsyncValue<R> _section<T, R>(AsyncValue<T> value, R Function(T value) data) {
  if (value.hasError && !value.isLoading) {
    return AsyncError(value.error!, value.stackTrace ?? StackTrace.empty);
  }
  if (value.hasValue && !value.hasError) {
    return AsyncData(data(value.requireValue));
  }
  return AsyncLoading<R>();
}

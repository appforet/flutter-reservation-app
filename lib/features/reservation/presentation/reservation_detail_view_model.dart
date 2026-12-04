import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_scheduler.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/reservation/application/reservation_service.dart';
import 'package:reservation_app/features/reservation/application/signed_in_customer_reservations_provider.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_detail_view_model.freezed.dart';
part 'reservation_detail_view_model.g.dart';

/// 予約詳細の画面（`ReservationDetailPage`）に出す値。
@freezed
sealed class ReservationDetailUiState with _$ReservationDetailUiState {
  /// 予約が見つかった。
  const factory ReservationDetailUiState.found({
    required Reservation reservation,

    /// 今の時刻での表示（「予約確定」・「来店済み」・「キャンセル」）。
    required ReservationDisplayStatus status,

    /// 変更・キャンセルの期限の案内に出す、キャンセルできる最後の分。キャンセル受付期限の
    /// 直前の時刻（前日18時なら前日 17:59。#112 要件 16・21）。
    required DateTime cancelLastMinute,

    /// キャンセル受付期限より前で、お客さんがキャンセルできるか（#112 要件 12）。
    required bool canCancel,

    /// キャンセルの処理中か。処理中は「予約をキャンセルする」を押せず、進行表示を出す。
    @Default(false) bool cancelling,
  }) = ReservationDetailFound;

  /// 予約が見つからない（ない ID・ほかの人の予約の ID）。
  const factory ReservationDetailUiState.notFound() = ReservationDetailNotFound;
}

/// 「キャンセルする」の結果（#202 要件 14）。画面は、これを見て、通知を決める。
@freezed
sealed class ReservationDetailCancelResult
    with _$ReservationDetailCancelResult {
  /// キャンセルできた。
  const factory ReservationDetailCancelResult.succeeded() =
      ReservationDetailCancelSucceeded;

  /// 書き込みに失敗した。[error] は [WriteException]（認証の失効を含む）。
  const factory ReservationDetailCancelResult.failed(Object error) =
      ReservationDetailCancelFailed;
}

/// 予約詳細の ViewModel（#202 要件 1〜3）。予約の ID（ルートの引数）ごとに、表示する値
/// （[ReservationDetailUiState]）と、画面から呼ぶ操作を持つ。
///
/// 予約は、ログイン中のお客さんの予約の購読から ID で探す。予約の決まりの設定を
/// 読めないときは、既定の値では動かず、予約と同じ読み込みの失敗（再試行）にする
/// （#112 要件 20）。
///
/// 時刻で変わる表示（「予約確定」と「来店済み」、キャンセルできるか）は、ここで時計を
/// 読んで決め、開いたまま次の時刻になったら求め直す（#202 要件 18）。
@riverpod
class ReservationDetailViewModel extends _$ReservationDetailViewModel {
  // 操作で変わる値は、フィールドに持ち、build が走り直すたびに表示する値に入れ直す
  // （#202 技術的な決定 7）。build が watch している予約が更新されても、キャンセルの
  // 処理中が消えないようにするため。

  /// キャンセルの処理中か。一度に 1 件だけキャンセルする（要件 60、技術的な決定 26）。
  bool _cancelling = false;

  /// 開いたまま、表示を求め直す時刻に求め直すためのタイマー。
  late final _refresh = RefreshScheduler(onRefresh: refresh);

  /// 認証のサービスと記録。画面を閉じたあと（ViewModel が破棄されたあと）に
  /// [signOutAfterSessionExpired] が呼ばれても動くよう、build で先に取り出しておく。
  late AuthService _authService;
  late AppLogger _logger;

  /// 時計。購読が戻ったとき（`ref` を使えない）にも読めるよう、build で取り出しておく。
  late Clock _clock;

  @override
  AsyncValue<ReservationDetailUiState> build(String reservationId) {
    _authService = ref.read(authServiceProvider);
    _logger = ref.read(appLoggerProvider);
    _clock = ref.read(clockProvider);
    ref
      // 破棄のときと、build が走り直すとき。走り直した build で仕掛け直す。
      ..onDispose(_refresh.cancel)
      // 画面を閉じて（最後の購読がなくなって）から自動で破棄されるまでの間も、
      // タイマーを残さない。破棄の前にまた購読されたら、仕掛け直す。
      ..onCancel(_refresh.pause)
      ..onResume(() => _refresh.resume(now: _clock.now()))
      ..watch(signedInCustomerReservationsProvider)
      ..watch(bookingRulesProvider);
    return _compute();
  }

  /// 予約と予約の決まりの設定から、いまの時刻で表示する値を求め、次に求め直す時刻を
  /// 仕掛ける。
  AsyncValue<ReservationDetailUiState> _compute() {
    final reservations = ref.read(signedInCustomerReservationsProvider);
    final rules = ref.read(bookingRulesProvider);
    return combineAsync(
      [reservations, rules],
      () => _uiStateOf(reservations.requireValue, rules.requireValue),
    );
  }

  ReservationDetailUiState _uiStateOf(
    List<Reservation> reservations,
    BookingRules rules,
  ) {
    final reservation = reservations
        .where((reservation) => reservation.id == reservationId)
        .firstOrNull;
    if (reservation == null) return const ReservationDetailUiState.notFound();
    final deadlineHour = rules.customerCancelDeadlineHour;
    final now = _clock.now();
    final status = reservationDisplayStatusOf(reservation, now: now);
    final cancelDeadline = customerCancelDeadlineOf(
      reservation.startAt,
      deadlineHour: deadlineHour,
    );
    // 開いたまま次の時刻になったら、求め直す。
    // - キャンセル受付期限（「予約をキャンセルする」を期限を過ぎた案内に替える、
    //   #112 要件 16）
    // - 開始時刻（「予約確定」から「来店済み」に替わる、要件 21）
    // - 次の日本時間の 0:00
    final deadline = status != ReservationDisplayStatus.upcoming
        ? null
        : now.isBefore(cancelDeadline)
        ? cancelDeadline
        : reservation.startAt;
    _refresh.schedule(now: now, deadline: deadline);
    return ReservationDetailUiState.found(
      reservation: reservation,
      status: status,
      cancelLastMinute: customerCancelLastMinuteOf(
        reservation.startAt,
        deadlineHour: deadlineHour,
      ),
      canCancel: canCustomerCancel(
        reservation,
        now: now,
        deadlineHour: deadlineHour,
      ),
      cancelling: _cancelling,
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

  /// 予約と予約の決まりの設定を読み直す（「再試行」）。
  void retry() => ref
    ..invalidate(customerReservationsProvider)
    ..invalidate(bookingRulesProvider);

  /// [reservation] をお客さんとしてキャンセルし、その結果を返す（要件 35・36）。
  /// 期限の確かめと書き込みは [ReservationService] が行う。
  ///
  /// 何もしなかったときは `null` を返す（処理中の二度目と、確認のダイアログを開いている
  /// 間に期限を過ぎたとき）。期限を過ぎていたときは、表示も求め直す（期限を過ぎた案内に
  /// 替える）。キャンセルの間に画面が閉じて ViewModel が破棄されても、書き込みは続け、
  /// 結果を返す。
  Future<ReservationDetailCancelResult?> cancel(Reservation reservation) async {
    // 二度押しは、ここで止める（#202 要件 15）。
    if (_cancelling) return null;
    // 書き込みの間に画面が閉じて、ViewModel が破棄されることがあるので、先に取り出しておく。
    final service = ref.read(reservationServiceProvider);
    _setCancelling(true);
    ReservationDetailCancelResult? result;
    try {
      final cancelled = await service.cancelReservation(
        reservation,
        by: CancelledBy.customer,
      );
      // false は、期限を過ぎていて、何も書いていない。
      result = cancelled ? const ReservationDetailCancelSucceeded() : null;
    } on Object catch (error) {
      // 失敗の記録は、サービスが行う。
      result = ReservationDetailCancelFailed(error);
    }
    if (ref.mounted) _setCancelling(false);
    return result;
  }

  /// 処理中を変え、いまの時刻で表示を求め直す。
  void _setCancelling(bool cancelling) {
    _cancelling = cancelling;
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

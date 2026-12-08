import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/profile/application/signed_in_customer_profile_provider.dart';
import 'package:reservation_app/features/reservation/application/slot_availability_providers.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/reservation_rejection.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirmation.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_confirm_view_model.freezed.dart';
part 'reservation_confirm_view_model.g.dart';

/// 内容の確認の画面（`ReservationConfirmPage`）に出す値。
@freezed
abstract class ReservationConfirmUiState with _$ReservationConfirmUiState {
  const factory ReservationConfirmUiState({
    /// 選んだメニュー。
    required Menu menu,

    /// 選んだ開始時刻（UTC）。
    required DateTime startAt,

    /// 予約の内容の日時に年を付けるか（予約日の年が今年と違うとき。#33 要件 26）。
    required bool showsYear,

    /// 予約に写すお名前と同じもの（プロフィールのお名前、#134 要件 4）。分からない
    /// （プロフィールが読めない）ときは `null` で、確定させない（#134 要件 31）。
    required String? customerName,

    /// キャンセル受付期限の 1 行に出す、キャンセルできる最後の分。予約の決まりの設定を
    /// 読めないときは失敗で、この場所だけに再試行を出す（既定の値の時刻は出さない。
    /// #112 要件 20）。
    required AsyncValue<DateTime> cancelLastMinute,

    /// 「予約を確定する」の処理中か。処理中は押せない状態にして進行表示を出し、
    /// 「戻る」で閉じない（要件 30・60）。
    required bool confirming,

    /// 選んでいるメニューと日時での、最後の確定の結果。まだ確定していないときは `null`。
    /// 画面は、処理中から処理中でなくなったときに、これを見て移動・ダイアログ・通知を
    /// 決める（#202 要件 16）。
    required ReservationConfirmResult? result,
  }) = _ReservationConfirmUiState;
}

/// 「予約を確定する」の結果（#202 要件 14）。画面は、これを見て、移動するか・どの
/// ダイアログや通知を出すかを決める。
@freezed
sealed class ReservationConfirmResult with _$ReservationConfirmResult {
  /// 予約できた（予約の流れは完了になっている）。
  const factory ReservationConfirmResult.succeeded() =
      ReservationConfirmSucceeded;

  /// 確定の時点で、その予約枠が埋まっていた（予約を受け付ける担当者がいなくなった
  /// ときを含む。要件 31）。
  const factory ReservationConfirmResult.slotTaken() =
      ReservationConfirmSlotTaken;

  /// アプリが確かめて、予約を作らなかった（予約できる期間の外・メニューの変更・
  /// 予約の数の上限）。
  const factory ReservationConfirmResult.rejected(
    ReservationRejection rejection,
  ) = ReservationConfirmRejected;

  /// ログインが無効になっていた（要件 63、#87 要件 36）。
  const factory ReservationConfirmResult.sessionExpired(
    WriteSessionExpiredException error,
  ) = ReservationConfirmSessionExpired;

  /// 書き込みに失敗した（要件 59）。
  const factory ReservationConfirmResult.failed(Object error) =
      ReservationConfirmFailed;
}

/// 内容の確認の ViewModel（#202 要件 1〜3・16）。
///
/// 選んだメニューと日時は、予約の流れ（画面をまたぐ状態の [ReservationFlow]）から読み、
/// その分の確定の状態（画面をまたぐ状態の [ReservationConfirmation]）を読んで、処理中と
/// 最後の結果を表示する値に入れる。確定の処理は、選んだメニューと日時ごとに分かれて
/// いるので、前の流れ（処理中にタブで離れたものなど）の結果は、選び直した内容には
/// 届かない。
///
/// 予約の流れに日時までないときは `null`（経路の redirect でメニュー選択に戻す）。
///
/// 自動で破棄される。確定の処理は [ReservationConfirmation] が持つので、画面を離れて
/// この ViewModel が破棄されても続く。
@riverpod
class ReservationConfirmViewModel extends _$ReservationConfirmViewModel {
  /// 認証のサービスと記録。画面を閉じたあと（ViewModel が破棄されたあと）に
  /// [signOutAfterSessionExpired] が呼ばれても動くよう、build で先に取り出しておく。
  late AuthService _authService;
  late AppLogger _logger;

  // 操作で変わる値は、フィールドに持ち、build が走り直すたびに表示する値に入れ直す
  // （#202 技術的な決定 7）。

  /// [confirm] で確定している、メニューの ID と開始時刻。確定の状態の処理中は、
  /// この ViewModel が求め直す前に終わることがある（Riverpod は、読んでいるものの
  /// 更新をまとめて求め直す）ので、処理中と結果の変わり目を画面に必ず届けるために持つ。
  (String, DateTime)? _confirmingFor;

  @override
  ReservationConfirmUiState? build() {
    _authService = ref.read(authServiceProvider);
    _logger = ref.read(appLoggerProvider);
    final draft = ref.watch(reservationFlowProvider);
    final menu = draft.menu;
    final startAt = draft.startAt;
    // 日時まで選ばずに開いたときは、経路の redirect でメニュー選択に戻す。
    if (menu == null || startAt == null) return null;
    ref
      ..watch(reservationConfirmationProvider(menu.id, startAt))
      ..watch(clockProvider)
      ..watch(signedInCustomerNameProvider)
      ..watch(bookingRulesProvider);
    return _compute();
  }

  /// 予約の流れ・確定の状態・お名前・予約の決まりの設定から、表示する値を求める。
  ReservationConfirmUiState? _compute() {
    final draft = ref.read(reservationFlowProvider);
    final menu = draft.menu;
    final startAt = draft.startAt;
    if (menu == null || startAt == null) return null;
    final confirmation = ref.read(
      reservationConfirmationProvider(menu.id, startAt),
    );
    final thisYear = JstDate.fromInstant(ref.read(clockProvider).now()).year;
    return ReservationConfirmUiState(
      menu: menu,
      startAt: startAt,
      showsYear: JstDate.fromInstant(startAt).year != thisYear,
      customerName: ref.read(signedInCustomerNameProvider),
      cancelLastMinute: ref
          .read(bookingRulesProvider)
          .whenData(
            (rules) => customerCancelLastMinuteOf(
              startAt,
              deadlineHour: rules.customerCancelDeadlineHour,
            ),
          ),
      confirming:
          _confirmingFor == (menu.id, startAt) || confirmation.isLoading,
      // 確定の状態は、まだ確定していなくても `AsyncData` なので、成功は予約の流れが
      // 完了したかで見分ける。
      result: switch (confirmation) {
        AsyncLoading() => null,
        AsyncError(:final error) => _resultOf(error),
        AsyncData() =>
          draft.completed ? const ReservationConfirmResult.succeeded() : null,
      },
    );
  }

  /// 確定の失敗 [error] を、結果の型にする。
  static ReservationConfirmResult _resultOf(Object error) => switch (error) {
    WriteConflictException() => const ReservationConfirmResult.slotTaken(),
    final ReservationRejection rejection => ReservationConfirmResult.rejected(
      rejection,
    ),
    final WriteSessionExpiredException error =>
      ReservationConfirmResult.sessionExpired(error),
    _ => ReservationConfirmResult.failed(error),
  };

  /// 選んだメニューと日時で予約を作り、その結果を返す（要件 30）。確かめと書き込み、
  /// 失敗の記録、成功したら予約の流れを完了にすることは、[ReservationConfirmation] が
  /// 行う。
  ///
  /// 処理中や、完了のあとに呼んだときなど、何もしなかったときは `null` を返す
  /// （表示する値も変えない）。画面に残っていれば、
  /// 画面は表示する値で結果を受け取る。返す結果は、処理中に画面を離れたときに、
  /// 認証の失効を知らせるために使う（#87 要件 36）。
  Future<ReservationConfirmResult?> confirm() async {
    final current = state;
    // 二度押しは、ここで止める（#202 要件 15）。
    if (current == null || current.confirming) return null;
    // 完了のあとは、確定の状態（ReservationConfirmation）も何もしない。ここで処理中に
    // すると、結果が成功のまま処理中から処理中でなくなり、画面がもう一度完了に移して
    // しまうので、表示する値を変える前に止める（完了のあとにブラウザの「戻る」で
    // この画面に戻れることがある。#243）。
    if (ref.read(reservationFlowProvider).completed) return null;
    // 書き込みの間に画面を閉じて、ViewModel が破棄されることがあるので、先に取り出し、
    // 待ったあとは、破棄されていなければ表示する値を求め直すだけにする。
    final selection = (current.menu.id, current.startAt);
    final confirmation = ref.read(
      reservationConfirmationProvider(selection.$1, selection.$2).notifier,
    );
    _confirmingFor = selection;
    state = _compute();
    final result = await confirmation.confirm();
    if (ref.mounted) {
      _confirmingFor = null;
      state = _compute();
    }
    return switch (result) {
      null => null,
      AsyncError(:final error) => _resultOf(error),
      _ => const ReservationConfirmResult.succeeded(),
    };
  }

  /// 予約の決まりの設定を読み直す（キャンセル受付期限の 1 行の「再試行」）。
  void retryBookingRules() => ref.invalidate(bookingRulesProvider);

  /// 予約できる期間を求め直させる。日時選択に戻す前に、画面が呼ぶ（開いたまま日付が
  /// 変わっていたら、予約できる期間を求め直す。占有の記録と担当者は購読しているので、
  /// 競合の元になった記録はもう届いている）。
  void refreshBookingPeriod() => ref.invalidate(bookingPeriodProvider);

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

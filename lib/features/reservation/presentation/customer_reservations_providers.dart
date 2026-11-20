import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/write_state.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/features/auth/presentation/app_session_provider.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'customer_reservations_providers.g.dart';

/// ログイン中のお客さんの予約（キャンセル済み・過去のものも含む。要件 32・37）。
///
/// 並べ替えと「これからの予約」との分け方は、画面が現在時刻で行う
/// （`CustomerReservationList`）。ログイン中でなければ読み込み中のまま
/// （ログイン画面への移動は、行き先の振り分けに任せる）。
@Riverpod(retry: noRetry)
Stream<List<Reservation>> customerReservations(Ref ref) {
  final uid = ref.watch(signedInUidProvider);
  if (uid == null) return const Stream.empty();
  return ref
      .watch(reservationRepositoryProvider)
      .watchCustomerReservations(
        storeId: ref.watch(storeIdProvider),
        customerUid: uid,
      );
}

/// ログイン中のアカウントの ID。ログイン中でなければ `null`。
///
/// お名前や役割の読み直しでログイン状態が変わっても、ID が同じなら値は変わらないので、
/// これを見る provider（予約の購読）は作り直さない。
@riverpod
String? signedInUid(Ref ref) => switch (ref.watch(appSessionProvider)) {
  SignedIn(:final user) => user.uid,
  _ => null,
};

/// お客さんのキャンセルの状態（技術的な決定 26）。処理中は [AsyncLoading]、失敗は
/// [WriteException] の [AsyncError]。予約一覧の画面で、一度に 1 件だけキャンセルする。
@riverpod
class CustomerReservationCanceller extends _$CustomerReservationCanceller {
  @override
  FutureOr<void> build() {}

  /// [reservation] をお客さんとしてキャンセルし、その結果を返す。
  ///
  /// 成功は [AsyncData]、失敗は [WriteException] の [AsyncError]。何もしなかったときは
  /// `null` を返す（処理中の二度目と、確認のダイアログを開いている間に予約日の 0:00
  /// （日本時間）を過ぎたとき。後者はルールにも拒否される）。
  ///
  /// 画面は、[state] を読み直さずに、返した結果で表示を決める。何もしなかったときに、
  /// 前のキャンセルの失敗が [state] に残っていても、それを出さないため。
  Future<AsyncValue<void>?> cancel(Reservation reservation) async {
    if (state.isLoading) return null;
    if (!canCustomerCancel(reservation, now: ref.read(clockProvider).now())) {
      return null;
    }
    state = const AsyncLoading();
    // 書き込みの間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
    final repository = ref.read(reservationRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    final result = await runWriteForState(
      logger: ref.read(appLoggerProvider),
      failureMessage: '予約 ${reservation.id} をキャンセルできませんでした',
      write: () => repository.cancelReservation(
        storeId: storeId,
        reservationId: reservation.id,
        cancelledBy: CancelledBy.customer,
      ),
    );
    if (ref.mounted) state = result;
    return result;
  }
}

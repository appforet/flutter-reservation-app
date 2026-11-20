import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/features/auth/presentation/app_session_provider.dart';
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

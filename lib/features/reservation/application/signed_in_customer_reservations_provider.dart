import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'signed_in_customer_reservations_provider.g.dart';

/// ログイン中のお客さんの予約（キャンセル済み・過去のものも含む。要件 32・37）。
///
/// ログイン状態（`auth`）と予約の読み込み（`reservation/data` の
/// [customerReservationsProvider]）を組み合わせる。ログイン中でなければ読み込み中の
/// まま（ログイン画面への移動は、行き先の振り分けに任せる）。読み直すときは
/// [customerReservationsProvider] を無効にする。
@riverpod
AsyncValue<List<Reservation>> signedInCustomerReservations(Ref ref) {
  final uid = ref.watch(signedInUidProvider);
  if (uid == null) return const AsyncLoading();
  return ref.watch(customerReservationsProvider(uid));
}

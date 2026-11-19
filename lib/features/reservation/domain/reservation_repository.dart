import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_repository.g.dart';

/// 予約の読み書き。
///
/// 失敗は `WriteException` の各クラスで投げる（技術的な決定 52）。
abstract interface class ReservationRepository {
  /// [customerUid] のお客さんの予約を、キャンセル済み・過去のものも含めて読む。
  ///
  /// 予約の確定の前に、同時 3 件の上限（要件 21）を確かめるために使う。
  /// 確定の一部なので、失敗は書き込みの失敗と同じく `WriteException` で投げる。
  Future<List<Reservation>> fetchCustomerReservations({
    required String storeId,
    required String customerUid,
  });

  /// 予約本体と、所要時間ぶんの占有の記録を、1 回のトランザクションで書く
  /// （技術的な決定 4・56）。作った予約の ID を返す。
  ///
  /// 占有の記録がすでにあれば、何も書かずに `SlotConflictException` を投げる。
  /// 15 秒で完了しなかったときの扱いは、呼び出す側（確定の処理全体）で区切る。
  Future<String> createReservation({
    required String storeId,
    required NewReservation reservation,
  });
}

/// 予約のリポジトリ。`main.dart` で Firestore の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
ReservationRepository reservationRepository(Ref ref) =>
    throw UnimplementedError('main.dart またはテストで差し替える');

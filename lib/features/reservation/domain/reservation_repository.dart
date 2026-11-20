import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_repository.g.dart';

/// 予約の読み書き。
///
/// 失敗は `WriteException` の各クラスで投げる（技術的な決定 52）。
abstract interface class ReservationRepository {
  /// [customerUid] のお客さんの予約を、キャンセル済み・過去のものも含めてすべて購読する
  /// （お客さんの予約一覧、要件 32）。並び順は決めない（画面の側で分ける）。
  Stream<List<Reservation>> watchCustomerReservations({
    required String storeId,
    required String customerUid,
  });

  /// 開始時刻が [date]（日本時間）の日の予約を、担当者・お客さんをまたいで、
  /// キャンセル済みのものも含めて購読する（スタッフの予約一覧、要件 44・45）。
  /// 開始時刻の早い順に並べて流す。
  Stream<List<Reservation>> watchReservationsOn({
    required String storeId,
    required JstDate date,
  });

  /// [customerUid] のお客さんの「これからの予約」（予約済みで、開始時刻が [now] より後）を、
  /// 開始時刻の早い順に [limit] 件まで読む。
  ///
  /// 予約の確定の前に、同時 3 件の上限（要件 21）を確かめるために使う。
  /// 確定の一部なので、失敗は書き込みの失敗と同じく `WriteException` で投げる。
  Future<List<Reservation>> fetchUpcomingReservations({
    required String storeId,
    required String customerUid,
    required DateTime now,
    required int limit,
  });

  /// 店舗の予約済みの予約のうち、終了時刻が [after] より後（[before] があれば、
  /// [before] より前）のもの（担当者をまたいで）を、サーバーから読む。
  ///
  /// スタッフが営業時間・休業日を保存する前に、変更にかかる予約を数えるために使う
  /// （要件 53）。保存の一部なので、失敗は書き込みの失敗と同じく `WriteException` で投げる。
  Future<List<Reservation>> fetchBookedReservationsEndingAfter({
    required String storeId,
    required DateTime after,
    DateTime? before,
  });

  /// 新しい予約の ID を決める（`doc().id`、技術的な決定 56）。通信はしない。
  String newReservationId({required String storeId});

  /// 予約本体と、所要時間ぶんの占有の記録を、1 回のトランザクションで書く
  /// （技術的な決定 4・56）。ID は [newReservationId] で決めたものを渡す。
  ///
  /// 占有の記録がすでにあれば、何も書かずに `WriteConflictException` を投げる。
  /// ただし、占有の記録がすべて [reservationId] を指しているときは、同じ予約が
  /// すでにできている（前の確定がタイムアウトのあとに成立していた）ので、
  /// 何も書かずに成功とする。同じ ID で送り直しても、予約は 2 件にならない。
  Future<void> createReservation({
    required String storeId,
    required String reservationId,
    required NewReservation reservation,
  });

  /// [reservationId] の予約をキャンセルする（技術的な決定 4・51）。
  ///
  /// 1 回のトランザクションで、予約の `status` を `cancelled` にし、`cancelledAt`
  /// （サーバーの時刻）と `cancelledBy`（[cancelledBy]）を書き、この予約を指す占有の
  /// 記録を削除する。15 秒で完了しなければ `WriteNetworkException` を投げる。
  ///
  /// すでに [cancelledBy] と同じ役割でキャンセル済みなら、何も書かずに成功とする
  /// （前のキャンセルがタイムアウトのあとに成立していた場合）。別の役割でキャンセル済み
  /// のときと、予約がない・読めないときは、何も書かずに `WriteNetworkException` を投げる。
  /// お客さんのキャンセルとスタッフのキャンセルの両方で使う。いつまでキャンセルできるかは、
  /// 呼び出す側が確かめる。
  Future<void> cancelReservation({
    required String storeId,
    required String reservationId,
    required CancelledBy cancelledBy,
  });
}

/// 予約のリポジトリ。`app_container.dart` で Firestore の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
ReservationRepository reservationRepository(Ref ref) =>
    throw UnimplementedError('app_container.dart またはテストで差し替える');

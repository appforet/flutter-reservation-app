import 'dart:async';

import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_rejection.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';
import 'package:reservation_app/features/reservation/domain/upcoming_limit.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_service.g.dart';

/// 予約の確定とキャンセルの書き込みの手順（技術的な決定 25・26）。
///
/// 確定は、認証・メニュー・空き枠・予約の 4 つのリポジトリを組み合わせる。
/// キャンセルは、お客さんとスタッフで共通の、期限の確かめと書き込みを行う。
/// 画面の状態（処理中・結果・送り直す予約の ID）は、各画面のコントローラーが持つ。
///
/// 状態を持たないが、プロバイダーは破棄しない（keepAlive、`AuthService` と同じ）。
/// 書き込みの間に画面が閉じても、[ref] が使えなくならないようにするため。
class ReservationService {
  ReservationService(this.ref);

  final Ref ref;

  /// これから作る予約の ID を決める（技術的な決定 56）。通信はしない。
  ///
  /// 失敗（15 秒のタイムアウトなど）のあとにもう一度確定するときは、同じ ID で
  /// [confirmReservation] を呼ぶ。前の確定があとから成立していても、予約は
  /// 2 件にならない。失敗は、[confirmReservation] と同じく、書き込みの失敗
  /// （[WriteNetworkException]）にして投げる。
  String newReservationId() {
    try {
      return ref
          .read(reservationRepositoryProvider)
          .newReservationId(storeId: ref.read(storeIdProvider));
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(WriteNetworkException(error), stackTrace);
    }
  }

  /// [menu] を [startAt] から、ID [reservationId] で予約する（要件 30・31）。
  ///
  /// 直前に、予約できる期間・ログイン中であること・メニューが選んだときのままで
  /// 公開中であること・「これからの予約」の上限・予約を受け付ける担当者を確かめ、
  /// どれかに当たれば予約を作らない。
  ///
  /// 失敗は、[ReservationRejection]（アプリが確かめて作らなかった）か
  /// [WriteException]（書き込みの失敗。担当者がいないときは枠の競合）を投げる。
  /// 15 秒で完了しなければ失敗として扱う（要件 59）。タイムアウトの後に書き込みが
  /// 成立していたときは、空き枠や予約一覧の更新で反映される（技術的な決定 9）。
  Future<void> confirmReservation({
    required String reservationId,
    required Menu menu,
    required DateTime startAt,
  }) async {
    try {
      await _confirm(
        reservationId: reservationId,
        menu: menu,
        startAt: startAt,
      ).timeout(firestoreWriteTimeout);
    } on ReservationRejection {
      rethrow;
    } on WriteException {
      rethrow;
    } on Object catch (error, stackTrace) {
      // リポジトリの外（担当者やメニューの読み込み、タイムアウトなど）の失敗も、
      // 書き込みの失敗として扱う。
      Error.throwWithStackTrace(WriteNetworkException(error), stackTrace);
    }
  }

  Future<void> _confirm({
    required String reservationId,
    required Menu menu,
    required DateTime startAt,
  }) async {
    final now = ref.read(clockProvider).now();
    // 開いたまま日付が変わって、当日や期間の外になった日は予約させない（要件 18）。
    if (!BookingPeriod.at(now).contains(JstDate.fromInstant(startAt))) {
      throw const OutsideBookingPeriodRejection();
    }
    final storeId = ref.read(storeIdProvider);
    final user = ref.read(authRepositoryProvider).currentUser;
    if (user == null) throw const WriteSessionExpiredException();
    final reservations = ref.read(reservationRepositoryProvider);
    final menus = ref.read(menuRepositoryProvider);
    final availability = ref.read(availabilityRepositoryProvider);

    // 互いに関係しない読み込みなので、同時に読む。
    final results = await Future.wait<Object?>([
      menus.fetchMenu(storeId: storeId, menuId: menu.id),
      // 送り直しで、前の確定の予約がすでにできていても数えられるよう、1 件多く読む。
      reservations.fetchUpcomingReservations(
        storeId: storeId,
        customerUid: user.uid,
        now: now,
        limit: maxUpcomingReservations + 1,
      ),
      availability.watchAssignedStaffMember(storeId: storeId).first,
    ]);
    final latestMenu = results[0] as Menu?;
    final upcoming = results[1]! as List<Reservation>;
    final staff = results[2] as StaffMember?;

    // 選んでいる間に、スタッフがメニューを変えたり非公開にしたりした（要件 42・55）。
    if (!_isSameMenu(menu, latestMenu)) throw const MenuChangedRejection();
    final others = [
      for (final reservation in upcoming)
        if (reservation.id != reservationId) reservation,
    ];
    if (hasReachedUpcomingLimit(others, now: now)) {
      throw const UpcomingLimitRejection();
    }
    // 予約を受け付ける担当者がいなくなった。その時間は予約できないので、
    // 枠の競合と同じく日時を選び直してもらう。
    if (staff == null) throw const WriteConflictException();
    await reservations.createReservation(
      storeId: storeId,
      reservationId: reservationId,
      reservation: NewReservation(
        customerUid: user.uid,
        customerName: customerNameOf(user.displayName),
        staffMemberId: staff.id,
        menu: menu,
        startAt: startAt,
      ),
    );
  }

  /// 予約に写す内容（名前・所要時間・料金）と公開中であることが、選んだときと同じか。
  /// セキュリティルールも同じことを確かめる。
  static bool _isSameMenu(Menu selected, Menu? latest) =>
      latest != null &&
      latest.isPublished &&
      latest.name == selected.name &&
      latest.durationMinutes == selected.durationMinutes &&
      latest.priceYen == selected.priceYen;

  /// [reservation] を [by] の役割でキャンセルする（`cancelledBy` に [by] を書く）。
  /// スタッフがキャンセルしても、お客さんへの通知は送らない（要件 47）。
  ///
  /// キャンセルしたら `true`。期限を過ぎていて何もしなかったときは `false` を返す
  /// （確認のダイアログを開いている間に期限を過ぎたとき。期限はお客さんが予約日の
  /// 0:00、スタッフが開始時刻で、ルールも同じ時刻で拒否する）。
  ///
  /// 失敗は記録して、[WriteException] を投げる。期限の近くでルールに拒否された
  /// （permission-denied で、認証の失効に変えられた）ときは、書き込みが届いた時点で
  /// 期限を過ぎていたためとみなし、通信の失敗にして投げる。画面はログイン画面に
  /// 戻さず、「保存できませんでした。…」を出す（要件 59・63）。
  Future<bool> cancelReservation(
    Reservation reservation, {
    required CancelledBy by,
  }) async {
    final clock = ref.read(clockProvider);
    if (!canCancel(reservation, by: by, now: clock.now())) return false;
    final repository = ref.read(reservationRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    final logger = ref.read(appLoggerProvider);
    try {
      await repository.cancelReservation(
        storeId: storeId,
        reservationId: reservation.id,
        cancelledBy: by,
      );
      return true;
    } on Object catch (error, stackTrace) {
      // リポジトリは WriteException に変えて投げるが、それ以外の失敗でも、
      // ドメインのエラーにする（通信の失敗として扱う）。
      final writeError = mapFirestoreWriteError(error);
      logger.error(
        '予約 ${reservation.id} を ${by.name} としてキャンセルできませんでした',
        error: writeError.cause ?? writeError,
        stackTrace: stackTrace,
      );
      if (writeError case WriteSessionExpiredException(
        :final cause,
      ) when isNearCancelDeadline(reservation, by: by, now: clock.now())) {
        Error.throwWithStackTrace(WriteNetworkException(cause), stackTrace);
      }
      Error.throwWithStackTrace(writeError, stackTrace);
    }
  }
}

/// 予約の確定とキャンセルのサービス。
@Riverpod(keepAlive: true)
ReservationService reservationService(Ref ref) => ReservationService(ref);

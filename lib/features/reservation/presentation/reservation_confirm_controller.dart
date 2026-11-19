import 'dart:async';

import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_repository.dart';
import 'package:reservation_app/features/reservation/domain/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_rejection.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';
import 'package:reservation_app/features/reservation/domain/upcoming_limit.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_confirm_controller.g.dart';

/// 内容の確認の「予約を確定する」の処理（書き込みを伴う画面の状態、技術的な決定 26）。
///
/// 処理中は `AsyncLoading`。失敗は `AsyncError` で、エラーは
/// [ReservationRejection]（アプリが確かめて作らなかった）か
/// [WriteException]（書き込みの失敗）のどちらか。成功すると、予約の流れを
/// 完了にする（完了画面への移動は画面が行う）。
///
/// 選んだメニュー（[menuId]）と日時（[startAt]）ごとに状態を分ける。前の流れの
/// 確定の結果が、あとで選び直した内容の確認の画面に届かないようにするため。
///
/// 画面を閉じても破棄しない（keepAlive）。処理中に「予約する」タブなどで画面を
/// 離れても、成功したら予約の流れを完了にし、失敗したら記録する。
@Riverpod(keepAlive: true)
class ReservationConfirmController extends _$ReservationConfirmController {
  /// 確定しようとしている予約の ID。
  ///
  /// 失敗（15 秒のタイムアウトなど）のあとにもう一度確定するときは、同じ ID で
  /// 送り直す。前の確定があとから成立していても、予約は 2 件にならない。
  String? _pendingId;

  @override
  FutureOr<void> build(String menuId, DateTime startAt) {}

  /// 選んだメニューと日時で予約を作る。処理中に呼んでも何もしない（要件 30）。
  Future<void> confirm() async {
    if (state.isLoading) return;
    final draft = ref.read(reservationFlowProvider);
    final menu = draft.menu;
    if (menu == null ||
        menu.id != menuId ||
        draft.startAt != startAt ||
        draft.completed) {
      return;
    }
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      try {
        // 15 秒で完了しなければ失敗として扱う（要件 59）。タイムアウトの後に
        // 書き込みが成立していたときは、空き枠や予約一覧の更新で反映される
        // （技術的な決定 9）。もう一度押したときは、同じ ID で送り直す。
        await _create(
          menu: menu,
          startAt: startAt,
        ).timeout(firestoreWriteTimeout);
      } on ReservationRejection {
        rethrow;
      } on WriteException {
        rethrow;
      } on Object catch (error) {
        // リポジトリの外（担当者やメニューの読み込みなど）の失敗も、書き込みの失敗として扱う。
        throw WriteNetworkException(error);
      }
    });
    if (!ref.mounted) return;
    if (result case AsyncError(:final error, :final stackTrace)) {
      ref
          .read(appLoggerProvider)
          .error('予約を確定できませんでした', error: error, stackTrace: stackTrace);
    } else {
      _pendingId = null;
      // 処理中に「予約する」タブで流れをやり直していたら、新しい流れは完了にしない。
      final current = ref.read(reservationFlowProvider);
      if (current.menu?.id == menu.id && current.startAt == startAt) {
        ref.read(reservationFlowProvider.notifier).complete();
      }
    }
    state = result;
  }

  Future<void> _create({required Menu menu, required DateTime startAt}) async {
    final now = ref.read(clockProvider).now();
    // 開いたまま日付が変わって、当日や期間の外になった日は予約させない（要件 18）。
    if (!BookingPeriod.at(now).contains(JstDate.fromInstant(startAt))) {
      throw const OutsideBookingPeriodRejection();
    }
    final storeId = ref.read(storeIdProvider);
    final user = ref.read(authRepositoryProvider).currentUser;
    if (user == null) throw const WriteSessionExpiredException();
    final repository = ref.read(reservationRepositoryProvider);
    final reservationId = _pendingId ??= repository.newReservationId(
      storeId: storeId,
    );

    // 互いに関係しない読み込みなので、同時に読む。
    final results = await Future.wait<Object?>([
      ref
          .read(menuRepositoryProvider)
          .fetchMenu(storeId: storeId, menuId: menu.id),
      // 送り直しで、前の確定の予約がすでにできていても数えられるよう、1 件多く読む。
      repository.fetchUpcomingReservations(
        storeId: storeId,
        customerUid: user.uid,
        now: now,
        limit: maxUpcomingReservations + 1,
      ),
      ref
          .read(availabilityRepositoryProvider)
          .watchAssignedStaffMember(storeId: storeId)
          .first,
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
    await repository.createReservation(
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
}

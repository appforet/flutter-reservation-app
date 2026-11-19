import 'dart:async';

import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/domain/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_rejection.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';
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
@riverpod
class ReservationConfirmController extends _$ReservationConfirmController {
  @override
  FutureOr<void> build() {}

  /// 選んだメニューと日時で予約を作る。処理中に呼んでも何もしない（要件 30）。
  Future<void> confirm() async {
    if (state.isLoading) return;
    final draft = ref.read(reservationFlowProvider);
    final menu = draft.menu;
    final startAt = draft.startAt;
    if (menu == null || startAt == null || draft.completed) return;
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      try {
        // 15 秒で完了しなければ失敗として扱う（要件 59）。タイムアウトの後に
        // 書き込みが成立していたときは、空き枠や予約一覧の更新で反映される
        // （技術的な決定 9）。
        await _create(menu: menu, startAt: startAt).timeout(writeTimeout);
      } on ReservationRejection {
        rethrow;
      } on WriteException {
        rethrow;
      } on Object catch (error) {
        // リポジトリの外（担当者の読み込みなど）の失敗も、書き込みの失敗として扱う。
        throw WriteFailedException(error);
      }
    });
    if (!ref.mounted) return;
    if (result case AsyncError(:final error, :final stackTrace)) {
      ref
          .read(appLoggerProvider)
          .error('予約を確定できませんでした', error: error, stackTrace: stackTrace);
    } else {
      ref.read(reservationFlowProvider.notifier).complete();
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
    final reservations = await repository.fetchCustomerReservations(
      storeId: storeId,
      customerUid: user.uid,
    );
    if (hasReachedUpcomingLimit(reservations, now: now)) {
      throw const UpcomingLimitRejection();
    }
    final staff = await ref
        .read(availabilityRepositoryProvider)
        .watchAssignedStaffMember(storeId: storeId)
        .first;
    // 予約を受け付ける担当者がいなくなった。その時間は予約できないので、
    // 枠の競合と同じく日時を選び直してもらう。
    if (staff == null) throw const SlotConflictException();
    await repository.createReservation(
      storeId: storeId,
      reservation: NewReservation(
        customerUid: user.uid,
        customerName: user.displayName ?? '',
        staffMemberId: staff.id,
        menu: menu,
        startAt: startAt,
      ),
    );
  }
}

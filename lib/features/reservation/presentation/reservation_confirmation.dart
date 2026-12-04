import 'dart:async';

import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/reservation/application/reservation_service.dart';
import 'package:reservation_app/features/reservation/domain/reservation_rejection.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_confirmation.g.dart';

/// 内容の確認の「予約を確定する」の状態（技術的な決定 26）。画面をまたぐ状態
/// （#202 要件 16・22）で、読むのは `ReservationConfirmViewModel` だけ。確かめと
/// 書き込みは [ReservationService] が行う。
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
class ReservationConfirmation extends _$ReservationConfirmation {
  /// 確定しようとしている予約の ID。
  ///
  /// 失敗（15 秒のタイムアウトなど）のあとにもう一度確定するときは、同じ ID で
  /// 送り直す。前の確定があとから成立していても、予約は 2 件にならない。
  String? _pendingId;

  @override
  FutureOr<void> build(String menuId, DateTime startAt) {}

  /// 選んだメニューと日時で予約を作り、その結果を返す（成功は `AsyncData`、失敗は
  /// `AsyncError`）。処理中に呼んだときなど、何もしなかったときは `null`（要件 30）。
  ///
  /// 画面に残っていれば、ViewModel が [state] で結果を受け取る。返す結果は、処理中に
  /// 画面を離れたときに、認証の失効を知らせるために使う（#87 要件 36）。
  Future<AsyncValue<void>?> confirm() async {
    if (state.isLoading) return null;
    final draft = ref.read(reservationFlowProvider);
    final menu = draft.menu;
    if (menu == null ||
        menu.id != menuId ||
        draft.startAt != startAt ||
        draft.completed) {
      return null;
    }
    final service = ref.read(reservationServiceProvider);
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => service.confirmReservation(
        // 予約の ID は、確定を始める前に決めておく。タイムアウトのあとに押し直した
        // ときは、同じ ID で送り直す。
        reservationId: _pendingId ??= service.newReservationId(),
        menu: menu,
        startAt: startAt,
      ),
    );
    if (!ref.mounted) return result;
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
    return result;
  }
}

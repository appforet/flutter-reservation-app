import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/schedule_changes.dart';
import 'package:reservation_app/features/store_settings/domain/settings_impact.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'settings_impact_service.g.dart';

/// 店舗設定の変更にかかる予約の数え上げ（要件 52・53、技術的な決定 47）。
///
/// 「保存する」で営業時間・休業日の変更を保存する前に、いま保存されている設定（営業時間と、
/// 今日以降の休業日）と、変更にかかりうる予約済みの予約を読み、変更によって新しく
/// 営業時間の外・定休日・休業日にかかる予約を数える（#281 要件 11）。予約は自動ではキャンセルも
/// 変更もしない。
///
/// 予約はサーバーから読む（届かなければ失敗にする）。設定は購読の最初の値を使うので、
/// キャッシュから届くことがある（画面が同じ設定を購読し続けているので、最新に近い）。
class SettingsImpactService {
  SettingsImpactService(this.ref);

  final Ref ref;

  /// 保存済みの設定に、変えた営業時間（[ScheduleChanges.days]）と、足した・外した
  /// 休業日（[ScheduleChanges.addedClosedDates]・
  /// [ScheduleChanges.removedClosedDates]）をまとめて当てると、新しくかかる予約の
  /// 件数（#281 要件 11、技術的な決定 5）。
  /// 同じ予約は 1 件と数える。予約の決まりの変更は数えない。
  ///
  /// 読むのは、終了時刻が今より後の予約。読み込みに失敗したら、記録して
  /// [WriteException] を投げる（読み込みは保存の一部なので、保存の失敗として扱う）。
  Future<int> countAffectedBySchedule(ScheduleChanges changes) async {
    // このサービスのプロバイダーは自動で破棄されるので、ViewModel が `ref.read`
    // したあと、すぐに破棄される（画面が開いていても）。await のあとに [ref] を
    // 使わないよう、使うものは await より前にすべて取り出しておく。
    final settingsRepository = ref.read(storeSettingsRepositoryProvider);
    final reservationRepository = ref.read(reservationRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    final logger = ref.read(appLoggerProvider);
    final now = ref.read(clockProvider).now();
    try {
      // 編集している画面の値ではなく、いま保存されている設定と比べる（ほかのスタッフが
      // 保存していれば、その内容からの変更として数える）。購読の最初の値なので、
      // キャッシュから届くことがある（サーバーからは読み直さない）。
      final hours = await runFirestoreWrite(
        () => settingsRepository.watchBusinessHours(storeId: storeId).first,
      );
      final closedDates = await runFirestoreWrite(
        () => settingsRepository
            .watchClosedDatesFrom(
              storeId: storeId,
              from: JstDate.fromInstant(now),
            )
            .first,
      );
      final reservations = await reservationRepository
          .fetchBookedReservationsEndingAfter(
            storeId: storeId,
            after: now,
          );
      return countNewlyAffected(
        reservations,
        before: (hours: hours, closedDates: closedDates),
        after: (
          hours: changes.applyToBusinessHours(hours),
          closedDates: {...closedDates, ...changes.addedClosedDates}
            ..removeAll(changes.removedClosedDates),
        ),
        now: now,
      );
    } on Object catch (error, stackTrace) {
      final writeError = mapFirestoreWriteError(error);
      logger.error(
        '設定の変更にかかる予約を数えられませんでした',
        error: writeError.cause ?? writeError,
        stackTrace: stackTrace,
      );
      Error.throwWithStackTrace(writeError, stackTrace);
    }
  }
}

/// 店舗設定の変更にかかる予約の数え上げ。
@riverpod
SettingsImpactService settingsImpactService(Ref ref) =>
    SettingsImpactService(ref);

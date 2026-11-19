import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/closed_days.dart';
import 'package:reservation_app/features/store_settings/domain/store_settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'store_settings_providers.g.dart';

/// スタッフが編集する営業時間。
@Riverpod(retry: noRetry)
Stream<BusinessHours> editingBusinessHours(Ref ref) => ref
    .watch(storeSettingsRepositoryProvider)
    .watchBusinessHours(storeId: ref.watch(storeIdProvider));

/// 休業日の画面の「今日」（日本時間）。これより前の日付は追加できない（要件 50）。
///
/// 開いたまま日本時間の日付が変わったときは、休業日の画面がこれを読み直させる
/// （過ぎた日を一覧と日付の選択に残さない）。
@riverpod
JstDate closedDaysToday(Ref ref) =>
    JstDate.fromInstant(ref.watch(clockProvider).now());

/// 今日以降の休業日（早い順）。過ぎた休業日は一覧に出さない。
@Riverpod(retry: noRetry)
Stream<List<JstDate>> upcomingClosedDates(Ref ref) => ref
    .watch(storeSettingsRepositoryProvider)
    .watchClosedDatesFrom(
      storeId: ref.watch(storeIdProvider),
      from: ref.watch(closedDaysTodayProvider),
    )
    .map(sortedClosedDates);

/// 営業時間の保存の状態（技術的な決定 26）。保存の処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。
@riverpod
class BusinessHoursSaver extends _$BusinessHoursSaver {
  @override
  FutureOr<void> build() {}

  /// [hours] を保存する。保存できない内容（[BusinessHours.canSave] が `false`）や、
  /// 処理中の二度目は何もしない。
  Future<void> save(BusinessHours hours) async {
    if (state.isLoading || !hours.canSave) return;
    state = const AsyncLoading();
    final result = await _write(
      ref,
      '営業時間を保存できませんでした',
      (repository, storeId) =>
          repository.saveBusinessHours(storeId: storeId, hours: hours),
    );
    if (ref.mounted) state = result;
  }
}

/// 休業日の追加・削除の状態（技術的な決定 26）。処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。
@riverpod
class ClosedDaysEditor extends _$ClosedDaysEditor {
  @override
  FutureOr<void> build() {}

  /// [date] を休業日に追加する。過去の日付（要件 50）や、処理中の二度目は何もしない。
  ///
  /// 「今日」は、画面を開いたときではなく、追加する時点の時計から求める
  /// （開いたまま 0 時をまたいでも、前日を追加しない）。
  Future<void> add(JstDate date) async {
    if (state.isLoading) return;
    final today = JstDate.fromInstant(ref.read(clockProvider).now());
    if (!canAddClosedDate(date, today: today)) return;
    state = const AsyncLoading();
    final result = await _write(
      ref,
      '休業日を追加できませんでした',
      (repository, storeId) =>
          repository.addClosedDate(storeId: storeId, date: date),
    );
    if (ref.mounted) state = result;
  }

  /// [date] を休業日から外す。処理中の二度目は何もしない。
  Future<void> remove(JstDate date) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    final result = await _write(
      ref,
      '休業日を削除できませんでした',
      (repository, storeId) =>
          repository.removeClosedDate(storeId: storeId, date: date),
    );
    if (ref.mounted) state = result;
  }
}

/// 書き込みを行い、結果（成功は [AsyncData]、失敗は [WriteException] の [AsyncError]）を返す。
/// 失敗は記録する。
Future<AsyncValue<void>> _write(
  Ref ref,
  String failureMessage,
  Future<void> Function(StoreSettingsRepository repository, String storeId)
  write,
) async {
  // 書き込みの間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
  final repository = ref.read(storeSettingsRepositoryProvider);
  final storeId = ref.read(storeIdProvider);
  final logger = ref.read(appLoggerProvider);
  try {
    await write(repository, storeId);
    return const AsyncData(null);
  } on Object catch (error, stackTrace) {
    // リポジトリは WriteException に変えて投げるが、それ以外の失敗でも処理中のまま
    // 止まらないよう、すべて捕まえてドメインのエラーにする（通信の失敗として扱う）。
    final writeError = mapFirestoreWriteError(error);
    logger.error(
      failureMessage,
      error: writeError.cause ?? writeError,
      stackTrace: stackTrace,
    );
    return AsyncError(writeError, stackTrace);
  }
}

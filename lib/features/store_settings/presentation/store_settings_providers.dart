import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/closed_days.dart';
import 'package:reservation_app/features/store_settings/domain/settings_impact.dart';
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

/// 設定の書き込みの進み具合。状態の値（[AsyncData]）に入れ、画面が表示を決めるのに使う。
enum SettingsWriteStep {
  /// 変更にかかる予約があり、確認を出している（要件 53）。
  confirming,

  /// 保存した。画面下部に「保存しました」を出す。
  saved,

  /// 確認で「戻る」を選び、保存しなかった。
  kept,
}

/// 変更にかかる予約が [count] 件あるときに、保存するかを確かめる（要件 53）。
/// 保存するなら `true`。
typedef ConfirmSettingsImpact = Future<bool> Function(int count);

/// 営業時間の保存の状態（技術的な決定 26）。件数の数え上げと保存の処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。
@riverpod
class BusinessHoursSaver extends _$BusinessHoursSaver {
  @override
  FutureOr<SettingsWriteStep?> build() => null;

  /// [hours] を保存する。保存できない内容（[BusinessHours.canSave] が `false`）や、
  /// 処理中・確認中の二度目は何もしない。
  ///
  /// 保存の前に、保存済みの [before] から変えることで新しく営業時間の外・定休日に
  /// かかる予約済みの予約を数え、1 件以上なら [confirm] で確かめる（要件 53）。
  Future<void> save(
    BusinessHours hours, {
    required BusinessHours before,
    required ConfirmSettingsImpact confirm,
  }) async {
    if (_isBusy(state) || !hours.canSave) return;
    await _writeAfterImpactCheck(
      ref,
      setState: (value) => state = value,
      countAffected: (reservations, now) => countAffectedByBusinessHoursChange(
        reservations,
        before: before,
        after: hours,
        now: now,
      ),
      confirm: confirm,
      failureMessage: '営業時間を保存できませんでした',
      write: (repository, storeId) =>
          repository.saveBusinessHours(storeId: storeId, hours: hours),
    );
  }
}

/// 休業日の追加・削除の状態（技術的な決定 26）。処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。
@riverpod
class ClosedDaysEditor extends _$ClosedDaysEditor {
  @override
  FutureOr<SettingsWriteStep?> build() => null;

  /// [date] を休業日に追加する。過去の日付（要件 50）や、処理中・確認中の二度目は何もしない。
  ///
  /// 「今日」は、画面を開いたときではなく、追加する時点の時計から求める
  /// （開いたまま 0 時をまたいでも、前日を追加しない）。
  ///
  /// 追加の前に、その日にかかる予約済みの予約を数え、1 件以上なら [confirm] で
  /// 確かめる（要件 53）。
  Future<void> add(
    JstDate date, {
    required ConfirmSettingsImpact confirm,
  }) async {
    if (_isBusy(state)) return;
    final today = JstDate.fromInstant(ref.read(clockProvider).now());
    if (!canAddClosedDate(date, today: today)) return;
    await _writeAfterImpactCheck(
      ref,
      setState: (value) => state = value,
      countAffected: (reservations, now) =>
          countAffectedByClosedDate(reservations, date: date, now: now),
      confirm: confirm,
      failureMessage: '休業日を追加できませんでした',
      write: (repository, storeId) =>
          repository.addClosedDate(storeId: storeId, date: date),
    );
  }

  /// [date] を休業日から外す。処理中・確認中の二度目は何もしない。
  /// 休業日を外しても予約にはかからないので、確認は出さない。
  Future<void> remove(JstDate date) async {
    if (_isBusy(state)) return;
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

/// 処理中か、確認を出している間か。
bool _isBusy(AsyncValue<SettingsWriteStep?> state) =>
    state.isLoading || state.value == SettingsWriteStep.confirming;

/// 変更にかかる予約を数え、1 件以上なら [confirm] で確かめてから、[write] で書き込む
/// （要件 52・53）。状態は [setState] で変える。
///
/// 数え上げは保存の一部なので、失敗したら書き込みの失敗（[WriteException] の
/// [AsyncError]）にして、保存しない。予約は自動ではキャンセルも変更もしない。
Future<void> _writeAfterImpactCheck(
  Ref ref, {
  required void Function(AsyncValue<SettingsWriteStep?> value) setState,
  required int Function(List<Reservation> reservations, DateTime now)
  countAffected,
  required ConfirmSettingsImpact confirm,
  required String failureMessage,
  required Future<void> Function(
    StoreSettingsRepository repository,
    String storeId,
  )
  write,
}) async {
  setState(const AsyncLoading());
  // 数える間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
  final reservationRepository = ref.read(reservationRepositoryProvider);
  final storeId = ref.read(storeIdProvider);
  final logger = ref.read(appLoggerProvider);
  final now = ref.read(clockProvider).now();
  final int affected;
  try {
    final reservations = await reservationRepository
        .fetchBookedReservationsEndingAfter(storeId: storeId, after: now);
    affected = countAffected(reservations, now);
  } on Object catch (error, stackTrace) {
    final writeError = mapFirestoreWriteError(error);
    logger.error(
      '設定の変更にかかる予約を数えられませんでした',
      error: writeError.cause ?? writeError,
      stackTrace: stackTrace,
    );
    if (ref.mounted) setState(AsyncError(writeError, stackTrace));
    return;
  }
  if (!ref.mounted) return;
  if (affected > 0) {
    setState(const AsyncData(SettingsWriteStep.confirming));
    final confirmed = await confirm(affected);
    if (!ref.mounted) return;
    if (!confirmed) {
      setState(const AsyncData(SettingsWriteStep.kept));
      return;
    }
    setState(const AsyncLoading());
  }
  final result = await _write(ref, failureMessage, write);
  if (ref.mounted) setState(result);
}

/// 書き込みを行い、結果（成功は [SettingsWriteStep.saved] の [AsyncData]、失敗は
/// [WriteException] の [AsyncError]）を返す。失敗は記録する。
Future<AsyncValue<SettingsWriteStep?>> _write(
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
    return const AsyncData(SettingsWriteStep.saved);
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

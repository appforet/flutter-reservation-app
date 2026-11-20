import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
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

/// 変更にかかる予約が [count] 件あるときに、保存するかを確かめる（要件 53）。
/// 保存するなら `true`。
typedef ConfirmSettingsImpact = Future<bool> Function(int count);

/// 営業時間の保存の状態（技術的な決定 26）。件数の数え上げと保存の処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。値は、直前の書き込みで保存したか
/// （`true` なら画面下部に「保存しました」を出す。確認で「戻る」を選んだときは `false`）。
@riverpod
class BusinessHoursSaver extends _$BusinessHoursSaver {
  /// 確認を出している間か。二度押しを防ぐ（状態の値には入れない。AsyncLoading・AsyncError
  /// に前の値が引き継がれて、確認を閉じたあとも残ってしまうため）。
  bool _confirming = false;

  @override
  FutureOr<bool> build() => false;

  /// [hours] を保存する。保存できない内容（[BusinessHours.canSave] が `false`）や、
  /// 処理中・確認中の二度目は何もしない。
  ///
  /// 保存の前に、いま保存されている設定から [hours] に変えることで、新しく営業時間の外・
  /// 定休日にかかる予約済みの予約を数え、1 件以上なら [confirm] で確かめる（要件 53）。
  Future<void> save(
    BusinessHours hours, {
    required ConfirmSettingsImpact confirm,
  }) async {
    if (state.isLoading || _confirming || !hours.canSave) return;
    await _writeAfterImpactCheck(
      ref,
      setState: (value) => state = value,
      readRange: (now) => (after: now, before: null),
      applyChange: (current) =>
          (hours: hours, closedDates: current.closedDates),
      confirm: (count) => _confirmOnce(confirm, count),
      failureMessage: '営業時間を保存できませんでした',
      write: (repository, storeId) =>
          repository.saveBusinessHours(storeId: storeId, hours: hours),
    );
  }

  Future<bool> _confirmOnce(ConfirmSettingsImpact confirm, int count) async {
    _confirming = true;
    try {
      return await confirm(count);
    } finally {
      _confirming = false;
    }
  }
}

/// 休業日の追加・削除の状態（技術的な決定 26）。処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。値は、直前の書き込みで保存したか。
@riverpod
class ClosedDaysEditor extends _$ClosedDaysEditor {
  /// 確認を出している間か（[BusinessHoursSaver] と同じ）。
  bool _confirming = false;

  @override
  FutureOr<bool> build() => false;

  /// [date] を休業日に追加する。過去の日付（要件 50）や、処理中・確認中の二度目は何もしない。
  ///
  /// 「今日」は、画面を開いたときではなく、追加する時点の時計から求める
  /// （開いたまま 0 時をまたいでも、前日を追加しない）。
  ///
  /// 追加の前に、その日に新しくかかる予約済みの予約を数え、1 件以上なら [confirm] で
  /// 確かめる（要件 53）。
  Future<void> add(
    JstDate date, {
    required ConfirmSettingsImpact confirm,
  }) async {
    if (state.isLoading || _confirming) return;
    final today = JstDate.fromInstant(ref.read(clockProvider).now());
    if (!canAddClosedDate(date, today: today)) return;
    const midnight = JstTime(0, 0);
    final dayStart = date.at(midnight);
    await _writeAfterImpactCheck(
      ref,
      setState: (value) => state = value,
      // その日にかかる予約は、終了時刻がその日の 0:00 より後で、翌々日の 0:00 より前
      // （24 時間より短い予約なら、前の日に始まってまたぐものも含む）。
      readRange: (now) => (
        after: now.isAfter(dayStart) ? now : dayStart,
        before: date.addDays(2).at(midnight),
      ),
      applyChange: (current) => (
        hours: current.hours,
        closedDates: {...current.closedDates, date},
      ),
      confirm: (count) => _confirmOnce(confirm, count),
      failureMessage: '休業日を追加できませんでした',
      write: (repository, storeId) =>
          repository.addClosedDate(storeId: storeId, date: date),
    );
  }

  /// [date] を休業日から外す。処理中・確認中の二度目は何もしない。
  /// 休業日を外しても予約にはかからないので、確認は出さない。
  Future<void> remove(JstDate date) async {
    if (state.isLoading || _confirming) return;
    state = const AsyncLoading();
    final result = await _write(
      ref,
      '休業日を削除できませんでした',
      (repository, storeId) =>
          repository.removeClosedDate(storeId: storeId, date: date),
    );
    if (ref.mounted) state = result;
  }

  Future<bool> _confirmOnce(ConfirmSettingsImpact confirm, int count) async {
    _confirming = true;
    try {
      return await confirm(count);
    } finally {
      _confirming = false;
    }
  }
}

/// いま保存されている設定（営業時間と、今日以降の休業日）と、変更にかかりうる予約を
/// 読み、変更によって新しくかかる予約を数える。1 件以上なら [confirm] で確かめてから、
/// [write] で書き込む（要件 52・53）。状態は [setState] で変える。
///
/// 予約はサーバーから読む（届かなければ失敗にして保存しない）。設定は購読の最初の値を
/// 使うので、キャッシュから届くことがある（画面が同じ設定を購読し続けているので、
/// 最新に近い）。
///
/// - [readRange]: 読む予約の終了時刻の範囲（今の時刻を受け取る）
/// - [applyChange]: いまの設定に、この変更を当てたもの
///
/// 読み込みは保存の一部なので、失敗したら書き込みの失敗（[WriteException] の
/// [AsyncError]）にして、保存しない。予約は自動ではキャンセルも変更もしない。
Future<void> _writeAfterImpactCheck(
  Ref ref, {
  required void Function(AsyncValue<bool> value) setState,
  required ({DateTime after, DateTime? before}) Function(DateTime now)
  readRange,
  required StoreSchedule Function(StoreSchedule current) applyChange,
  required ConfirmSettingsImpact confirm,
  required String failureMessage,
  required Future<void> Function(
    StoreSettingsRepository repository,
    String storeId,
  )
  write,
}) async {
  setState(const AsyncLoading());
  // 読む間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
  final settingsRepository = ref.read(storeSettingsRepositoryProvider);
  final reservationRepository = ref.read(reservationRepositoryProvider);
  final storeId = ref.read(storeIdProvider);
  final logger = ref.read(appLoggerProvider);
  final now = ref.read(clockProvider).now();
  final range = readRange(now);
  final int affected;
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
          after: range.after,
          before: range.before,
        );
    final current = (hours: hours, closedDates: closedDates);
    affected = countNewlyAffected(
      reservations,
      before: current,
      after: applyChange(current),
      now: now,
    );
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
    // 確認を出している間は、処理中にしない（ボタンの進行表示を出さない）。
    setState(const AsyncData(false));
    bool confirmed;
    try {
      confirmed = await confirm(affected);
    } on Object catch (error, stackTrace) {
      // 確認を出せなかったときは、保存しない（確認なしに保存しない）。
      logger.error('設定の変更の確認を出せませんでした', error: error, stackTrace: stackTrace);
      confirmed = false;
    }
    if (!ref.mounted || !confirmed) return;
    setState(const AsyncLoading());
  }
  final result = await _write(ref, failureMessage, write);
  if (ref.mounted) setState(result);
}

/// 書き込みを行い、結果（成功は `true` の [AsyncData]、失敗は [WriteException] の
/// [AsyncError]）を返す。失敗は記録する。
Future<AsyncValue<bool>> _write(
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
    return const AsyncData(true);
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

import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/write_state.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/application/settings_impact_service.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/closed_days.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'store_settings_providers.g.dart';

/// 休業日の画面の「今日」（日本時間）。これより前の日付は追加できない（要件 50）。
/// 一覧には、この日以降の休業日を出す（[upcomingClosedDatesProvider] に渡す）。
///
/// 開いたまま日本時間の日付が変わったときは、休業日の画面がこれを読み直させる
/// （過ぎた日を一覧と日付の選択に残さない）。
@riverpod
JstDate closedDaysToday(Ref ref) =>
    JstDate.fromInstant(ref.watch(clockProvider).now());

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
  /// 定休日にかかる予約済みの予約を [SettingsImpactService] で数え、1 件以上なら
  /// [confirm] で確かめる（要件 53）。
  ///
  /// 結果（[_writeAfterImpactCheck]）を返す。保存の間に画面を離れると、この provider は
  /// 破棄されて状態は残らないので、失敗の表示は、呼び出し元が返した結果で行う（#87 要件 36）。
  /// 何もしなかったときは `null`。
  Future<AsyncValue<bool>?> save(
    BusinessHours hours, {
    required ConfirmSettingsImpact confirm,
  }) async {
    if (state.isLoading || _confirming || !hours.canSave) return null;
    return _writeAfterImpactCheck(
      ref,
      setState: (value) => state = value,
      count: (service) => service.countAffectedByBusinessHours(hours),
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
  /// 追加の前に、その日に新しくかかる予約済みの予約を [SettingsImpactService] で数え、
  /// 1 件以上なら [confirm] で確かめる（要件 53）。
  ///
  /// 結果は [BusinessHoursSaver.save] と同じく返す。何もしなかったときは `null`。
  Future<AsyncValue<bool>?> add(
    JstDate date, {
    required ConfirmSettingsImpact confirm,
  }) async {
    if (state.isLoading || _confirming) return null;
    final today = JstDate.fromInstant(ref.read(clockProvider).now());
    if (!canAddClosedDate(date, today: today)) return null;
    return _writeAfterImpactCheck(
      ref,
      setState: (value) => state = value,
      count: (service) => service.countAffectedByClosedDate(date),
      confirm: (count) => _confirmOnce(confirm, count),
      failureMessage: '休業日を追加できませんでした',
      write: (repository, storeId) =>
          repository.addClosedDate(storeId: storeId, date: date),
    );
  }

  /// [date] を休業日から外す。処理中・確認中の二度目は何もしない。
  /// 休業日を外しても予約にはかからないので、確認は出さない。
  ///
  /// 結果は [BusinessHoursSaver.save] と同じく返す。何もしなかったときは `null`。
  Future<AsyncValue<bool>?> remove(JstDate date) async {
    if (state.isLoading || _confirming) return null;
    state = const AsyncLoading();
    final result = await _write(
      ref,
      '休業日を削除できませんでした',
      (repository, storeId) =>
          repository.removeClosedDate(storeId: storeId, date: date),
    );
    if (ref.mounted) state = result;
    return result;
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

/// 予約の決まりの設定の保存の状態（技術的な決定 26）。処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。値は、直前の書き込みで保存したか。
///
/// 選んだときにすぐ保存する（休業日の削除と同じ。#112 要件 4）。入っている予約を
/// 消したり動かしたりしないので、予約にかかるかの確認は出さない（#112 要件 5）。
@riverpod
class BookingRulesEditor extends _$BookingRulesEditor {
  @override
  FutureOr<bool> build() => false;

  /// [rules] を保存する（4 つのフィールドをまとめて書く）。処理中の二度目は何もしない。
  ///
  /// 結果は [BusinessHoursSaver.save] と同じく返す。何もしなかったときは `null`。
  Future<AsyncValue<bool>?> save(BookingRules rules) async {
    if (state.isLoading) return null;
    state = const AsyncLoading();
    final result = await _write(
      ref,
      '予約の決まりの設定を保存できませんでした',
      (repository, storeId) =>
          repository.saveBookingRules(storeId: storeId, rules: rules),
    );
    if (ref.mounted) state = result;
    return result;
  }
}

/// 変更にかかる予約を [count] で数え、1 件以上なら [confirm] で確かめてから、
/// [write] で書き込む（要件 52・53）。状態は [setState] で変える。
///
/// 数え上げは保存の一部なので、失敗したら書き込みの失敗（[WriteException] の
/// [AsyncError]）にして、保存しない（失敗の記録はサービスが行う）。
///
/// 結果を返す: 書き込んだら `true` の [AsyncData]、確認で「戻る」を選んだら `false` の
/// [AsyncData]、数え上げか書き込みの失敗は [AsyncError]。数え上げや確認の間に画面が
/// 閉じて書き込まなかったときは `null`。
Future<AsyncValue<bool>?> _writeAfterImpactCheck(
  Ref ref, {
  required void Function(AsyncValue<bool> value) setState,
  required Future<int> Function(SettingsImpactService service) count,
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
  final service = ref.read(settingsImpactServiceProvider);
  final logger = ref.read(appLoggerProvider);
  final int affected;
  try {
    affected = await count(service);
  } on WriteException catch (error, stackTrace) {
    final failed = AsyncError<bool>(error, stackTrace);
    if (ref.mounted) setState(failed);
    return failed;
  }
  if (!ref.mounted) return null;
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
    if (!ref.mounted) return null;
    if (!confirmed) return const AsyncData(false);
    setState(const AsyncLoading());
  }
  final result = await _write(ref, failureMessage, write);
  if (ref.mounted) setState(result);
  return result;
}

/// 書き込みを行い、結果（成功は `true` の [AsyncData]、失敗は [WriteException] の
/// [AsyncError]）を返す。失敗は記録する。
Future<AsyncValue<bool>> _write(
  Ref ref,
  String failureMessage,
  Future<void> Function(StoreSettingsRepository repository, String storeId)
  write,
) {
  // 書き込みの間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
  final repository = ref.read(storeSettingsRepositoryProvider);
  final storeId = ref.read(storeIdProvider);
  return runWriteForState(
    logger: ref.read(appLoggerProvider),
    failureMessage: failureMessage,
    write: () async {
      await write(repository, storeId);
      return true;
    },
  );
}

import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'store_settings_repository.g.dart';

/// 店舗設定（営業時間・休業日）の読み書き。
///
/// 書き込みは `runTransaction` で行い（技術的な決定 9）、失敗は
/// `WriteException`（`lib/core/errors/write_exception.dart`）に変えて投げる（技術的な決定 52）。
abstract interface class StoreSettingsRepository {
  /// 営業時間を購読する。まだ決まっていなければ [BusinessHours.allClosed]。
  Stream<BusinessHours> watchBusinessHours({required String storeId});

  /// [from]〜[to]（両端を含む）の休業日を購読する。
  Stream<Set<JstDate>> watchClosedDates({
    required String storeId,
    required JstDate from,
    required JstDate to,
  });

  /// [from] 以降（[from] を含む）の休業日を購読する。スタッフの休業日の一覧に使う。
  Stream<Set<JstDate>> watchClosedDatesFrom({
    required String storeId,
    required JstDate from,
  });

  /// 営業時間を保存する。月〜日のすべてを書き換える。
  Future<void> saveBusinessHours({
    required String storeId,
    required BusinessHours hours,
  });

  /// [date] を休業日に追加する。すでに休業日なら、そのままにする。
  Future<void> addClosedDate({required String storeId, required JstDate date});

  /// [date] を休業日から外す。
  Future<void> removeClosedDate({
    required String storeId,
    required JstDate date,
  });
}

/// 店舗設定のリポジトリ。`app_container.dart` で Firestore の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
StoreSettingsRepository storeSettingsRepository(Ref ref) =>
    throw UnimplementedError('app_container.dart またはテストで差し替える');

import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'store_settings_repository.g.dart';

/// 店舗設定（営業時間・休業日）の読み込み。書き込みは営業時間と休業日の設定（#13）で足す。
abstract interface class StoreSettingsRepository {
  /// 営業時間を購読する。まだ決まっていなければ [BusinessHours.allClosed]。
  Stream<BusinessHours> watchBusinessHours({required String storeId});

  /// [from]〜[to]（両端を含む）の休業日を購読する。
  Stream<Set<JstDate>> watchClosedDates({
    required String storeId,
    required JstDate from,
    required JstDate to,
  });
}

/// 店舗設定のリポジトリ。`main.dart` で Firestore の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
StoreSettingsRepository storeSettingsRepository(Ref ref) =>
    throw UnimplementedError('main.dart またはテストで差し替える');

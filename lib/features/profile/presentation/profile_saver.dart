import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/write_state.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/profile/application/profile_service.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_saver.g.dart';

/// プロフィール編集の保存の状態（技術的な決定 26）。保存の処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。
@riverpod
class ProfileSaver extends _$ProfileSaver {
  @override
  FutureOr<void> build() {}

  /// [uid] のプロフィールを [fields] で保存し、その結果を返す（成功は [AsyncData]、
  /// 失敗は [WriteException] の [AsyncError]）。処理中の二度目は、何もせず `null` を返す。
  ///
  /// 保存の間に画面がなくなる（ログアウトなど）と、この provider は破棄されて状態は
  /// 残らない。そのため、結果の表示は、呼び出し元が返した結果で行う。
  Future<AsyncValue<void>?> save({
    required String uid,
    required ProfileFields fields,
  }) async {
    if (state.isLoading) return null;
    state = const AsyncLoading();
    // 書き込みの間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
    final service = ref.read(profileServiceProvider);
    final result = await runWriteForState(
      logger: ref.read(appLoggerProvider),
      failureMessage: 'プロフィールを保存できませんでした',
      write: () => service.saveProfile(uid: uid, fields: fields),
    );
    if (ref.mounted) state = result;
    return result;
  }
}

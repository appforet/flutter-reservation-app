import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_environment.g.dart';

/// `--dart-define-from-file` で読んだビルド時の設定。
///
/// 設定の項目が増えたときは `config/dev.json` とこのクラスに足す。
class AppEnvironment {
  const AppEnvironment({required this.useEmulator});

  /// ビルド時に渡された値から作る。指定がない項目は本番向けの値になる。
  const AppEnvironment.fromDartDefines()
    : useEmulator = const bool.fromEnvironment('USE_EMULATOR');

  /// `true` のときは Firebase のエミュレータ（Auth と Firestore）に接続する。
  final bool useEmulator;
}

/// アプリの環境の設定。テストでは `overrideWithValue` で差し替える。
@Riverpod(keepAlive: true)
AppEnvironment appEnvironment(Ref ref) =>
    const AppEnvironment.fromDartDefines();

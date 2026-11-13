import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'firebase_emulator_settings.g.dart';

/// Firebase のエミュレータの接続先。ポートは `firebase.json` と合わせる。
///
/// Android のエミュレータでは、Firebase の SDK が `localhost` を `10.0.2.2` に
/// 読み替えるので、ここではどのプラットフォームでも `localhost` を使う。
class FirebaseEmulatorSettings {
  const FirebaseEmulatorSettings({
    this.host = 'localhost',
    this.authPort = 9099,
    this.firestorePort = 8080,
  });

  final String host;
  final int authPort;
  final int firestorePort;
}

/// エミュレータに接続するときの接続先。本物の Firebase に接続するときは `null`。
@Riverpod(keepAlive: true)
FirebaseEmulatorSettings? firebaseEmulatorSettings(Ref ref) {
  if (!ref.watch(appEnvironmentProvider).useEmulator) {
    return null;
  }
  return const FirebaseEmulatorSettings();
}

import 'package:flutter/foundation.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'firebase_emulator_settings.g.dart';

/// Firebase のエミュレータの接続先。ポートは `firebase.json` と合わせる。
class FirebaseEmulatorSettings {
  const FirebaseEmulatorSettings({
    required this.host,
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
  // Android のエミュレータからは、開発機の localhost が 10.0.2.2 に見える。
  final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  return FirebaseEmulatorSettings(host: isAndroid ? '10.0.2.2' : 'localhost');
}

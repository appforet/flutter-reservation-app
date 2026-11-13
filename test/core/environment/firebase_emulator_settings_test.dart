import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/environment/firebase_emulator_settings.dart';

void main() {
  group('firebaseEmulatorSettingsProvider', () {
    test('USE_EMULATOR が true のときは Auth と Firestore のエミュレータの接続先を返す', () {
      final container = ProviderContainer.test(
        overrides: [
          appEnvironmentProvider.overrideWithValue(
            const AppEnvironment(useEmulator: true),
          ),
        ],
      );

      final settings = container.read(firebaseEmulatorSettingsProvider);

      expect(settings, isNotNull);
      // Android の 10.0.2.2 への読み替えは Firebase の SDK が行う。
      expect(settings!.host, 'localhost');
      expect(settings.authPort, 9099);
      expect(settings.firestorePort, 8080);
    });

    test('USE_EMULATOR が false のときは接続先を返さない（本物の Firebase に接続する）', () {
      final container = ProviderContainer.test(
        overrides: [
          appEnvironmentProvider.overrideWithValue(
            const AppEnvironment(useEmulator: false),
          ),
        ],
      );

      expect(container.read(firebaseEmulatorSettingsProvider), isNull);
    });
  });

  test('指定なしのビルドでは USE_EMULATOR は false になる', () {
    final container = ProviderContainer.test();

    expect(container.read(appEnvironmentProvider).useEmulator, isFalse);
  });
}

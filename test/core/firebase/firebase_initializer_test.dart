import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/environment/firebase_emulator_settings.dart';
import 'package:reservation_app/core/firebase/firebase_initializer.dart';

/// Firestore に対して呼ばれた操作を、呼ばれた順に記録する偽物。
class _FakeFirestore extends Fake implements FirebaseFirestore {
  _FakeFirestore(this.calls);

  final List<String> calls;
  Settings? appliedSettings;

  @override
  set settings(Settings settings) {
    appliedSettings = settings;
    calls.add('firestore.settings');
  }

  @override
  void useFirestoreEmulator(
    String host,
    int port, {
    bool sslEnabled = false,
    bool automaticHostMapping = true,
  }) {
    calls.add('firestore.useEmulator $host:$port');
  }
}

/// Auth に対して呼ばれた操作を記録する偽物。
class _FakeAuth extends Fake implements FirebaseAuth {
  _FakeAuth(this.calls);

  final List<String> calls;

  @override
  Future<void> useAuthEmulator(
    String host,
    int port, {
    bool automaticHostMapping = true,
  }) async {
    calls.add('auth.useEmulator $host:$port');
  }
}

void main() {
  late List<String> calls;
  late _FakeFirestore firestore;
  late _FakeAuth auth;

  setUp(() {
    calls = [];
    firestore = _FakeFirestore(calls);
    auth = _FakeAuth(calls);
  });

  test('Firestore の端末内キャッシュ（オフライン保存）を無効にする', () async {
    await configureFirebaseServices(
      firestore: firestore,
      auth: auth,
      emulator: null,
    );

    expect(firestore.appliedSettings?.persistenceEnabled, isFalse);
  });

  test('エミュレータの接続先がなければ、エミュレータに接続しない', () async {
    await configureFirebaseServices(
      firestore: firestore,
      auth: auth,
      emulator: null,
    );

    expect(calls, ['firestore.settings']);
  });

  test('エミュレータの接続先があれば、設定を入れてから Firestore と Auth をエミュレータに接続する', () async {
    await configureFirebaseServices(
      firestore: firestore,
      auth: auth,
      emulator: const FirebaseEmulatorSettings(),
    );

    expect(calls, [
      'firestore.settings',
      'firestore.useEmulator localhost:8080',
      'auth.useEmulator localhost:9099',
    ]);
  });
}

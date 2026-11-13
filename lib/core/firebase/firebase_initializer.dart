import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:reservation_app/core/environment/firebase_emulator_settings.dart';
import 'package:reservation_app/firebase_options.dart';

/// Firestore の設定。端末内キャッシュ（オフライン保存）は使わない。
///
/// キャッシュを無効にしても `set`・`update`・`WriteBatch` はメモリ上で保留され、
/// 通信が戻ると送られる。そのため、書き込みはすべて `runTransaction` で行う。
const firestoreSettings = Settings(persistenceEnabled: false);

/// Firebase を初期化し、Firestore と Auth を設定する。
Future<void> initializeFirebase({
  required FirebaseEmulatorSettings? emulator,
}) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await configureFirebaseServices(
    firestore: FirebaseFirestore.instance,
    auth: FirebaseAuth.instance,
    emulator: emulator,
  );
}

/// Firestore の設定を入れ、[emulator] があれば Firestore と Auth をエミュレータに接続する。
///
/// Firestore の設定は、ほかの操作より先に入れる必要がある。
Future<void> configureFirebaseServices({
  required FirebaseFirestore firestore,
  required FirebaseAuth auth,
  required FirebaseEmulatorSettings? emulator,
}) async {
  firestore.settings = firestoreSettings;
  if (emulator == null) return;

  firestore.useFirestoreEmulator(emulator.host, emulator.firestorePort);
  await auth.useAuthEmulator(emulator.host, emulator.authPort);
}

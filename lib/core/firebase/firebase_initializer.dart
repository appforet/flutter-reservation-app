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

/// Firebase を初期化する。[emulator] があれば、Auth と Firestore をエミュレータに接続する。
Future<void> initializeFirebase({
  required FirebaseEmulatorSettings? emulator,
}) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  final firestore = FirebaseFirestore.instance..settings = firestoreSettings;
  if (emulator == null) return;

  firestore.useFirestoreEmulator(emulator.host, emulator.firestorePort);
  await FirebaseAuth.instance.useAuthEmulator(
    emulator.host,
    emulator.authPort,
  );
}

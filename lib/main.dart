import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/core/environment/firebase_emulator_settings.dart';
import 'package:reservation_app/core/firebase/firebase_initializer.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/data/firebase_auth_repository.dart';
import 'package:reservation_app/features/auth/data/firestore_member_repository.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/features/auth/domain/member_repository.dart';
import 'package:reservation_app/features/menu/data/firestore_menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu_repository.dart';
import 'package:reservation_app/features/reservation/data/firestore_availability_repository.dart';
import 'package:reservation_app/features/reservation/data/firestore_reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';
import 'package:reservation_app/features/store_settings/data/firestore_store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/store_settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web で URL に `#` を付けない。
  usePathUrlStrategy();

  // リポジトリのインターフェース（domain）に、Firebase の実装（data）をつなぐ。
  // 初めて使われるときに作られるので、Firebase の初期化より後になる。
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWith(
        (ref) => FirebaseAuthRepository(
          auth: FirebaseAuth.instance,
          logger: ref.watch(appLoggerProvider),
        ),
      ),
      memberRepositoryProvider.overrideWith(
        (ref) =>
            FirestoreMemberRepository(firestore: FirebaseFirestore.instance),
      ),
      menuRepositoryProvider.overrideWith(
        (ref) => FirestoreMenuRepository(
          firestore: FirebaseFirestore.instance,
          logger: ref.watch(appLoggerProvider),
        ),
      ),
      storeSettingsRepositoryProvider.overrideWith(
        (ref) => FirestoreStoreSettingsRepository(
          firestore: FirebaseFirestore.instance,
          logger: ref.watch(appLoggerProvider),
        ),
      ),
      availabilityRepositoryProvider.overrideWith(
        (ref) => FirestoreAvailabilityRepository(
          firestore: FirebaseFirestore.instance,
          logger: ref.watch(appLoggerProvider),
        ),
      ),
      reservationRepositoryProvider.overrideWith(
        (ref) => FirestoreReservationRepository(
          firestore: FirebaseFirestore.instance,
          logger: ref.watch(appLoggerProvider),
        ),
      ),
    ],
  );
  final logger = container.read(appLoggerProvider);
  final emulator = container.read(firebaseEmulatorSettingsProvider);
  try {
    await initializeFirebase(emulator: emulator);
  } catch (error, stackTrace) {
    // 起動に失敗したときの画面は仕様で決まっていないので、記録して止める。
    logger.error(
      'Firebase の初期化に失敗しました',
      error: error,
      stackTrace: stackTrace,
    );
    rethrow;
  }
  logger.info(
    emulator == null
        ? 'Firebase に接続しました'
        : 'Firebase のエミュレータ（${emulator.host}）に接続しました',
  );

  runApp(UncontrolledProviderScope(container: container, child: const App()));
}

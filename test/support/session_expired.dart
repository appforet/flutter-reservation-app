import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';

import 'app_harness.dart';

/// 書き込みで認証の失効が分かったあと、ログインの有効期限切れのダイアログ（D-11）が
/// 出ていて、まだログアウトしていない（ようこそに移っていない）ことを確かめてから、
/// 「ログイン画面へ」を押す（#87 要件 36）。
Future<void> acceptSessionExpired(AppHarness app) async {
  expect(find.byType(SessionExpiredDialog), findsOneWidget);
  expect(app.auth.calls, isNot(contains('signOut')));
  expect(app.location, isNot(AppRoutes.welcome));
  await app.tap(SessionExpiredDialog.confirmKey);
  expect(find.byType(SessionExpiredDialog), findsNothing);
}

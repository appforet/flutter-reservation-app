import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

import '../../support/recording_logger.dart';

/// [handleWriteFailure] を呼べる画面を出し、その context と ref を返す。
Future<({BuildContext context, WidgetRef ref})> _pump(
  WidgetTester tester,
  RecordingLogger logger,
) async {
  late BuildContext pageContext;
  late WidgetRef pageRef;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appLoggerProvider.overrideWithValue(logger)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              pageContext = context;
              pageRef = ref;
              return const SizedBox();
            },
          ),
        ),
      ),
    ),
  );
  return (context: pageContext, ref: pageRef);
}

void main() {
  testWidgets('認証の失効のときは、受け取ったログアウトの処理を呼び、失敗は出さない', (tester) async {
    final logger = RecordingLogger();
    final page = await _pump(tester, logger);
    var signOutCalls = 0;

    await handleWriteFailure(
      page.context,
      page.ref,
      const WriteSessionExpiredException(),
      signOut: () async => signOutCalls++,
    );
    await tester.pump();

    expect(signOutCalls, 1);
    expect(find.byKey(WriteFeedbackKeys.failed), findsNothing);
  });

  testWidgets('認証の失効のあとログアウトできなかったときは、記録して失敗を出す', (tester) async {
    final logger = RecordingLogger();
    final page = await _pump(tester, logger);

    await handleWriteFailure(
      page.context,
      page.ref,
      const WriteSessionExpiredException(),
      signOut: () async => throw StateError('ログアウトできない'),
    );
    await tester.pump();

    expect(logger.errors, contains('認証の失効のあと、ログアウトできませんでした'));
    expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
  });

  testWidgets('認証の失効でなければ、ログアウトせずに失敗を出す', (tester) async {
    final logger = RecordingLogger();
    final page = await _pump(tester, logger);
    var signOutCalls = 0;

    await handleWriteFailure(
      page.context,
      page.ref,
      const WriteNetworkException(),
      signOut: () async => signOutCalls++,
    );
    await tester.pump();

    expect(signOutCalls, 0);
    expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
  });

  testWidgets('失敗の文は、既定の「保存できませんでした。…」を、渡した文に替えられる', (tester) async {
    final logger = RecordingLogger();
    final page = await _pump(tester, logger);

    await handleWriteFailure(
      page.context,
      page.ref,
      const WriteNetworkException(),
      signOut: () async {},
      failedMessage: '削除できませんでした',
    );
    await tester.pump();

    expect(
      find.descendant(
        of: find.byKey(WriteFeedbackKeys.failed),
        matching: find.text('削除できませんでした'),
        matchRoot: true,
      ),
      findsOneWidget,
    );
  });

  testWidgets('成功は成功の通知、失敗は失敗の通知（danger の地）で出す', (tester) async {
    final page = await _pump(tester, RecordingLogger());

    showWriteSucceeded(page.context, '保存しました');
    await tester.pump();
    expect(
      tester.widget<AppToastContent>(find.byType(AppToastContent)).kind,
      AppToastKind.success,
    );

    showWriteFailed(page.context);
    await tester.pumpAndSettle();
    expect(
      tester.widget<AppToastContent>(find.byType(AppToastContent)).kind,
      AppToastKind.error,
    );
    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
      AppColors.danger,
    );
  });
}

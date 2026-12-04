import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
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
  group('認証の失効（#87 要件 36）', () {
    testWidgets('D-11 のダイアログを出し、ボタンを押すまでログアウトしない。押すとログアウトし、失敗は出さない', (
      tester,
    ) async {
      final page = await _pump(tester, RecordingLogger());
      var signOutCalls = 0;

      final done = handleWriteFailure(
        page.context,
        page.ref,
        const WriteSessionExpiredException(),
        signOut: () async => signOutCalls++,
      );
      await tester.pumpAndSettle();

      expect(find.byType(SessionExpiredDialog), findsOneWidget);
      expect(find.text('もう一度ログインしてください'), findsOneWidget);
      expect(
        find.text('ログインの情報が無効になりました。もう一度ログインしてください。'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(SessionExpiredDialog.confirmKey),
          matching: find.text('ログイン画面へ'),
        ),
        findsOneWidget,
      );
      expect(find.byType(OutlinedButton), findsNothing);
      expect(signOutCalls, 0);

      await tester.tap(find.byKey(SessionExpiredDialog.confirmKey));
      await tester.pumpAndSettle();
      await done;

      expect(find.byType(SessionExpiredDialog), findsNothing);
      expect(signOutCalls, 1);
      expect(find.byKey(WriteFeedbackKeys.failed), findsNothing);
    });

    testWidgets('アイコンは鍵（soft の丸）、後ろの幕はデザイン案の色', (tester) async {
      final page = await _pump(tester, RecordingLogger());

      unawaited(
        handleWriteFailure(
          page.context,
          page.ref,
          const WriteSessionExpiredException(),
          signOut: () async {},
        ),
      );
      await tester.pumpAndSettle();

      final dialog = tester.widget<AppDialog>(find.byType(AppDialog));
      expect(dialog.icon, AppIconGlyph.lock);
      expect(dialog.tone, AppDialogTone.normal);
      expect(
        tester.widget<ModalBarrier>(find.byType(ModalBarrier).last).color,
        AppColors.scrim,
      );
    });

    testWidgets('ダイアログの外を押しても閉じず、ログアウトしない', (tester) async {
      final page = await _pump(tester, RecordingLogger());
      var signOutCalls = 0;

      unawaited(
        handleWriteFailure(
          page.context,
          page.ref,
          const WriteSessionExpiredException(),
          signOut: () async => signOutCalls++,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byType(SessionExpiredDialog), findsOneWidget);
      expect(signOutCalls, 0);
    });

    testWidgets('端末の戻るは、ボタンと同じくログアウトする', (tester) async {
      final page = await _pump(tester, RecordingLogger());
      var signOutCalls = 0;

      final done = handleWriteFailure(
        page.context,
        page.ref,
        const WriteSessionExpiredException(),
        signOut: () async => signOutCalls++,
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await done;

      expect(find.byType(SessionExpiredDialog), findsNothing);
      expect(signOutCalls, 1);
    });

    testWidgets('書き込みの前に取り出しておけば、画面を離れたあとでもダイアログを出す', (tester) async {
      final page = await _pump(tester, RecordingLogger());
      var signOutCalls = 0;
      final handler = WriteFailureHandler.of(
        page.context,
        page.ref,
        signOut: () async => signOutCalls++,
      );
      // 書き込みの間に、別の画面に移った。
      Navigator.of(page.context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      );
      await tester.pumpAndSettle();
      expect(page.context.mounted, isFalse);

      final done = handler(const WriteSessionExpiredException());
      await tester.pumpAndSettle();
      expect(find.byType(SessionExpiredDialog), findsOneWidget);
      expect(signOutCalls, 0);

      await tester.tap(find.byKey(SessionExpiredDialog.confirmKey));
      await tester.pumpAndSettle();
      await done;
      expect(signOutCalls, 1);
    });

    testWidgets('ダイアログの出し先がもうないときは、すぐログアウトする', (tester) async {
      final page = await _pump(tester, RecordingLogger());
      var signOutCalls = 0;
      final handler = WriteFailureHandler.of(
        page.context,
        page.ref,
        signOut: () async => signOutCalls++,
      );
      // アプリの Navigator ごとなくなった。
      await tester.pumpWidget(const SizedBox());

      await handler(const WriteSessionExpiredException());

      expect(signOutCalls, 1);
    });

    testWidgets('2 つの書き込みで同時に失効が分かっても、ダイアログは 1 枚、ログアウトは 1 回', (
      tester,
    ) async {
      final page = await _pump(tester, RecordingLogger());
      var signOutCalls = 0;
      Future<void> signOut() async => signOutCalls++;
      final first = WriteFailureHandler.of(
        page.context,
        page.ref,
        signOut: signOut,
      );
      final second = WriteFailureHandler.of(
        page.context,
        page.ref,
        signOut: signOut,
      );

      final firstDone = first(const WriteSessionExpiredException());
      await tester.pumpAndSettle();
      final secondDone = second(const WriteSessionExpiredException());
      await tester.pumpAndSettle();

      expect(find.byType(SessionExpiredDialog), findsOneWidget);
      expect(find.byType(ModalBarrier), findsNWidgets(2)); // 画面の分と D-11 の幕 1 枚
      expect(signOutCalls, 0);

      await tester.tap(find.byKey(SessionExpiredDialog.confirmKey));
      await tester.pumpAndSettle();
      await firstDone;
      await secondDone;
      expect(find.byType(SessionExpiredDialog), findsNothing);
      expect(signOutCalls, 1);

      // 終わったあとにまた失効が分かれば、もう一度出す。
      final thirdDone = second(const WriteSessionExpiredException());
      await tester.pumpAndSettle();
      expect(find.byType(SessionExpiredDialog), findsOneWidget);
      await tester.tap(find.byKey(SessionExpiredDialog.confirmKey));
      await tester.pumpAndSettle();
      await thirdDone;
      expect(signOutCalls, 2);
    });

    testWidgets('同時に分かったあとでログアウトできなかったときも、ログアウトと記録は 1 回で、失敗を出す', (
      tester,
    ) async {
      final logger = RecordingLogger();
      final page = await _pump(tester, logger);
      var signOutCalls = 0;
      Future<void> signOut() async {
        signOutCalls++;
        throw StateError('ログアウトできない');
      }

      final first = WriteFailureHandler.of(
        page.context,
        page.ref,
        signOut: signOut,
      );
      final second = WriteFailureHandler.of(
        page.context,
        page.ref,
        signOut: signOut,
        failedMessage: '削除できませんでした',
      );
      final firstDone = first(const WriteSessionExpiredException());
      final secondDone = second(const WriteSessionExpiredException());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(SessionExpiredDialog.confirmKey));
      await tester.pumpAndSettle();
      await firstDone;
      await secondDone;
      await tester.pump();

      expect(signOutCalls, 1);
      expect(logger.errors, hasLength(1));
      // 通知は後のものに置き換わる（画面下部には 1 つずつ出る）。
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
    });

    testWidgets('ログアウトできなかったときは、記録して失敗を出す', (tester) async {
      final logger = RecordingLogger();
      final page = await _pump(tester, logger);

      final done = handleWriteFailure(
        page.context,
        page.ref,
        const WriteSessionExpiredException(),
        signOut: () async => throw StateError('ログアウトできない'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(SessionExpiredDialog.confirmKey));
      await tester.pumpAndSettle();
      await done;
      await tester.pump();

      expect(logger.errors, contains('認証の失効のあと、ログアウトできませんでした'));
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
    });
  });

  group('WidgetRef を受け取らない形（#202 要件 9）', () {
    testWidgets('認証の失効は、D-11 を出し、閉じたら渡したログアウトを呼ぶ', (tester) async {
      final page = await _pump(tester, RecordingLogger());
      var signOutCalls = 0;

      final done = showWriteFailure(
        page.context,
        const WriteSessionExpiredException(),
        signOut: () async => signOutCalls++,
      );
      await tester.pumpAndSettle();
      expect(find.byType(SessionExpiredDialog), findsOneWidget);
      expect(signOutCalls, 0);

      await tester.tap(find.byKey(SessionExpiredDialog.confirmKey));
      await tester.pumpAndSettle();
      await done;

      expect(signOutCalls, 1);
      expect(find.byKey(WriteFeedbackKeys.failed), findsNothing);
    });

    testWidgets('書き込みの前に作っておけば、画面を離れたあとでもダイアログを出す', (tester) async {
      final page = await _pump(tester, RecordingLogger());
      var signOutCalls = 0;
      final handler = WriteFailureHandler(
        page.context,
        signOut: () async => signOutCalls++,
      );
      Navigator.of(page.context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      );
      await tester.pumpAndSettle();
      expect(page.context.mounted, isFalse);

      final done = handler(const WriteSessionExpiredException());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(SessionExpiredDialog.confirmKey));
      await tester.pumpAndSettle();
      await done;

      expect(signOutCalls, 1);
    });

    testWidgets('ログアウトできなかったときは、失敗を出す（記録は、渡したログアウトの側で行う）', (
      tester,
    ) async {
      final logger = RecordingLogger();
      final page = await _pump(tester, logger);

      final done = showWriteFailure(
        page.context,
        const WriteSessionExpiredException(),
        signOut: () async => throw StateError('ログアウトできない'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(SessionExpiredDialog.confirmKey));
      await tester.pumpAndSettle();
      await done;
      await tester.pump();

      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(logger.errors, isEmpty);
    });

    testWidgets('認証の失効でなければ、ログアウトせずに、渡した文で失敗を出す', (tester) async {
      final page = await _pump(tester, RecordingLogger());
      var signOutCalls = 0;

      await showWriteFailure(
        page.context,
        const WriteNetworkException(),
        signOut: () async => signOutCalls++,
        failedMessage: '削除できませんでした',
      );
      await tester.pump();

      expect(signOutCalls, 0);
      expect(
        find.descendant(
          of: find.byKey(WriteFeedbackKeys.failed),
          matching: find.text('削除できませんでした'),
          matchRoot: true,
        ),
        findsOneWidget,
      );
    });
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

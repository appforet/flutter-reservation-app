// ロボットテスト（#134 テスト方針 6）: お試しのお客さんとして入る → マイページで
// 「ゲスト　A1B2 様」と会員番号 000001 を見る → プロフィール編集で姓・名などを直して
// 保存する → マイページとホームのお名前が変わる → 予約を確定すると、予約に新しい
// お名前が残る。
//
// 偽物のリポジトリと固定の時計で、アプリ全体を `flutter test` で動かす。操作の対象は
// 文言の変更で壊れない Key で探す。自動のお名前の 4 桁は、決まった順の乱数で「A1B2」に
// 固定する。お試しのお客さんのプロフィールは、セイ・メイ・電話番号が空なので、
// それらも入れてから保存する（必須の欄が埋まるまで「保存する」は押せない）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/presentation/profile_edit_page.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';

import '../support/app_harness.dart';
import '../support/sequence_random.dart';

// 既定の今日は 2026-11-12（木）9:00。11 月 13 日（金）10:00 の全身整体（60 分）を予約する。
const _date = JstDate(2026, 11, 13);
const _time = JstTime(10, 0);

/// 自動のお名前の 4 桁を「A1B2」にする乱数（英大文字 26 文字のあとに数字が続く）。
SequenceRandom _guestA1B2() => SequenceRandom([0, 27, 1, 28]);

String? _textOf(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data;

void main() {
  testWidgets('お試しのお客さんがプロフィール編集でお名前を直すと、マイページ・ホーム・新しい予約のお名前が変わる', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester, random: _guestA1B2());

    // お客さんとして試すと、ホームが開く。
    await app.openLogin();
    await app.tap(LoginPage.tryAsCustomerKey);
    expect(app.location, AppRoutes.home);

    // マイページに、自動のお名前と会員番号が出る。
    await app.tap(AppTabKeys.customerMypage);
    expect(_textOf(tester, MyPageKeys.name), 'ゲスト　A1B2 様');
    expect(_textOf(tester, MyPageKeys.memberLine), contains('会員番号 000001'));

    // プロフィール編集で、姓・名・セイ・メイ・電話番号を入れて保存する。
    await app.tap(MyPageKeys.profileEdit);
    expect(app.location, AppRoutes.mypageProfile);
    Future<void> enter(ProfileDraftField field, String text) async {
      await tester.ensureVisible(find.byKey(ProfileEditKeys.field(field)));
      await app.enterText(ProfileEditKeys.field(field), text);
    }

    await enter(ProfileDraftField.lastName, '山田');
    await enter(ProfileDraftField.firstName, '花子');
    await enter(ProfileDraftField.lastNameKana, 'やまだ');
    await enter(ProfileDraftField.firstNameKana, 'はなこ');
    await enter(ProfileDraftField.phoneNumber, '090-1234-5678');
    await app.tap(ProfileEditKeys.save);

    // マイページに戻って「保存しました」。お名前が変わり、会員番号は変わらない。
    expect(app.location, AppRoutes.mypage);
    expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    expect(_textOf(tester, MyPageKeys.name), '山田　花子 様');
    expect(_textOf(tester, MyPageKeys.memberLine), contains('会員番号 000001'));

    // ホームのあいさつも新しいお名前になる。
    await app.tap(AppTabKeys.customerHome);
    expect(_textOf(tester, HomeKeys.customerName), contains('山田　花子'));

    // 予約を確定すると、予約に新しいお名前が残る。
    await app.tap(AppTabKeys.customerReserve);
    await app.tap(MenuSelectionKeys.card('zenshin-60'));
    await app.tap(MenuSelectionKeys.next);
    await app.tap(WeekTableKeys.cell(_date, _time));
    await app.tap(DatetimeSelectionKeys.next);
    expect(app.location, AppRoutes.reserveConfirm);
    await app.tap(ReservationConfirmKeys.confirmButton);
    expect(app.location, AppRoutes.reserveComplete);
    final reservationId = app.reservations.createdIds.single;
    expect(app.reservations.created[reservationId]!.customerName, '山田　花子');
  });
}

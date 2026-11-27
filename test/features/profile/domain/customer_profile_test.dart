import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';

void main() {
  group('お名前（要件 4）', () {
    test('姓と名を全角スペースでつなぐ', () {
      expect(customerFullNameOf(lastName: '山田', firstName: '花子'), '山田　花子');
    });

    test('名が空のときは、姓だけ（前後の空白を除く）', () {
      expect(customerFullNameOf(lastName: ' 山田　', firstName: ''), '山田');
    });

    test('プロフィールのお名前は、姓と名から作る', () {
      const profile = CustomerProfile(
        memberNumber: 1,
        fields: ProfileFields(lastName: 'ゲスト', firstName: 'A1B2'),
      );

      expect(profile.fullName, 'ゲスト　A1B2');
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/profile/domain/member_number.dart';

void main() {
  group('会員番号の表示（要件 7）', () {
    test('6 桁に満たない番号は 0 で埋める', () {
      expect(formatMemberNumber(1), '000001');
      expect(formatMemberNumber(123), '000123');
    });

    test('6 桁の番号はそのまま', () {
      expect(formatMemberNumber(999999), '999999');
    });
  });
}

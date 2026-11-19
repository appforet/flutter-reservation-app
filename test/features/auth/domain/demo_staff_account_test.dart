import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/domain/demo_staff_account.dart';

void main() {
  test('デモ用スタッフアカウントは、開発者用のスクリプトと同じ値である', () {
    final json =
        jsonDecode(
              File('tool/firebase/demo_staff_account.json').readAsStringSync(),
            )
            as Map<String, dynamic>;

    expect(DemoStaffAccount.email, json['email']);
    expect(DemoStaffAccount.password, json['password']);
  });
}

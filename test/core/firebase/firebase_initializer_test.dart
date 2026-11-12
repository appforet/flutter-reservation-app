import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/firebase/firebase_initializer.dart';

void main() {
  test('Firestore の端末内キャッシュ（オフライン保存）を無効にする', () {
    expect(firestoreSettings.persistenceEnabled, isFalse);
  });
}

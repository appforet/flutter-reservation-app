import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';

// プロフィール（`stores/{storeId}/customers/{uid}`）と次の会員番号
// （`stores/{storeId}/counters/memberNumber`）の読み書きの形（技術的な決定 1・2）。
const _document = <String, Object?>{
  'memberNumber': 12,
  'lastName': '山田',
  'firstName': '花子',
  'lastNameKana': 'ヤマダ',
  'firstNameKana': 'ハナコ',
  'phoneNumber': '09012345678',
  'birthDate': '1980-04-12',
  'bodyNote': '腰痛あり',
};

const _profile = CustomerProfile(
  memberNumber: 12,
  fields: ProfileFields(
    lastName: '山田',
    firstName: '花子',
    lastNameKana: 'ヤマダ',
    firstNameKana: 'ハナコ',
    phoneNumber: '09012345678',
    birthDate: JstDate(1980, 4, 12),
    bodyNote: '腰痛あり',
  ),
);

void main() {
  group('読み込み', () {
    test('項目を写す', () {
      expect(customerProfileFromFirestore(_document), _profile);
    });

    test('生年月日が null なら、生年月日なし', () {
      expect(
        customerProfileFromFirestore({..._document, 'birthDate': null}),
        _profile.copyWith.fields(birthDate: null),
      );
    });

    test('会員番号や姓がない・型が違うドキュメントは、読めないものとして投げる', () {
      for (final data in [
        {..._document}..remove('memberNumber'),
        {..._document, 'lastName': 1},
        {..._document, 'birthDate': '1980/04/12'},
      ]) {
        expect(
          () => customerProfileFromFirestore(data),
          throwsA(isA<FormatException>()),
        );
      }
    });
  });

  group('作るときの書き込み（要件 8・10・27）', () {
    test('会員番号と項目に加え、作った時刻・保存した時刻をサーバーの時刻で書く', () {
      final data = newCustomerToFirestore(
        const ProfileFields(lastName: 'ゲスト', firstName: 'A1B2'),
        memberNumber: 1,
      );

      expect(data, {
        'memberNumber': 1,
        'lastName': 'ゲスト',
        'firstName': 'A1B2',
        'lastNameKana': '',
        'firstNameKana': '',
        'phoneNumber': '',
        'birthDate': null,
        'bodyNote': '',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    test('生年月日は yyyy-MM-dd の文字列で書く', () {
      final data = newCustomerToFirestore(_profile.fields, memberNumber: 12);

      expect(data['birthDate'], '1980-04-12');
    });

    test('付ける会員番号は、次の会員番号の next。ドキュメントがなければ 1', () {
      expect(memberNumberToAssign({'next': 7}), 7);
      expect(memberNumberToAssign(null), 1);
    });
  });

  group('保存するときの書き込み（#134 要件 39、技術的な決定 3）', () {
    test('項目と保存した時刻（サーバーの時刻）だけを書き、会員番号と作った時刻は書かない', () {
      expect(customerUpdateToFirestore(_profile.fields), {
        'lastName': '山田',
        'firstName': '花子',
        'lastNameKana': 'ヤマダ',
        'firstNameKana': 'ハナコ',
        'phoneNumber': '09012345678',
        'birthDate': '1980-04-12',
        'bodyNote': '腰痛あり',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  });

  group('購読（要件 31）', () {
    late StreamController<ProfileSnapshot> snapshots;
    late List<Object> events;

    setUp(() {
      snapshots = StreamController<ProfileSnapshot>();
      events = [];
      profileFromSnapshots(
        snapshots.stream,
      ).listen(events.add, onError: events.add);
    });

    tearDown(() => snapshots.close());

    test('ドキュメントがあれば、キャッシュの結果もサーバーの結果も流す', () async {
      snapshots
        ..add((isFromCache: true, data: _document))
        ..add((isFromCache: false, data: {..._document, 'firstName': '花'}));
      await pumpEventQueue();

      expect(events, [
        _profile,
        _profile.copyWith.fields(firstName: '花'),
      ]);
    });

    test('キャッシュから流れた「ドキュメントなし」は、使わない', () async {
      snapshots.add((isFromCache: true, data: null));
      await pumpEventQueue();

      expect(events, isEmpty);
    });

    test('サーバーでドキュメントがなくなったら、読み込みの失敗を流し、購読は続ける', () async {
      snapshots
        ..add((isFromCache: false, data: _document))
        ..add((isFromCache: false, data: null))
        ..add((isFromCache: false, data: _document));
      await pumpEventQueue();

      expect(events, [_profile, isA<ProfileNotFoundException>(), _profile]);
    });
  });
}

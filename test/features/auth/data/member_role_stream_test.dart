import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/data/firestore_member_repository.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';

const _staffDoc = <String, Object?>{'role': 'staff'};

void main() {
  late StreamController<MemberSnapshot> snapshots;
  late List<Object> events;

  void listen({Duration firstReadTimeout = const Duration(seconds: 15)}) {
    roleFromMemberSnapshots(
      snapshots.stream,
      firstReadTimeout: firstReadTimeout,
    ).listen(events.add, onError: events.add);
  }

  setUp(() {
    snapshots = StreamController<MemberSnapshot>();
    events = [];
  });

  tearDown(() => snapshots.close());

  test('サーバーから読んだドキュメントの role が staff ならスタッフ、なければお客さん', () async {
    listen();

    snapshots
      ..add((isFromCache: false, data: _staffDoc))
      ..add((isFromCache: false, data: null))
      ..add((isFromCache: false, data: {'role': 'owner'}));
    await pumpEventQueue();

    expect(events, [UserRole.staff, UserRole.customer]);
  });

  test('オフラインのときにキャッシュから流れるスナップショットでは、役割を決めない', () async {
    listen();

    snapshots.add((isFromCache: true, data: null));
    await pumpEventQueue();
    expect(events, isEmpty);

    snapshots.add((isFromCache: false, data: _staffDoc));
    await pumpEventQueue();
    expect(events, [UserRole.staff]);
  });

  test('同じ役割が続けて流れても、1 回だけ伝える', () async {
    listen();

    snapshots
      ..add((isFromCache: false, data: _staffDoc))
      ..add((isFromCache: true, data: _staffDoc))
      ..add((isFromCache: false, data: _staffDoc));
    await pumpEventQueue();

    expect(events, [UserRole.staff]);
  });

  test('最初の役割が時間内にサーバーから読めなければ、通信の失敗にする', () async {
    listen(firstReadTimeout: const Duration(milliseconds: 20));

    snapshots.add((isFromCache: true, data: null));
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(events, [isA<AuthNetworkException>()]);
  });

  test('一度読めたあとは、役割が変わらない間が長くても失敗にしない', () async {
    listen(firstReadTimeout: const Duration(milliseconds: 20));

    snapshots.add((isFromCache: false, data: _staffDoc));
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(events, [UserRole.staff]);
  });

  test('読み込みのエラーは、ドメインのエラーに変える', () async {
    listen();

    snapshots.addError(StateError('x'));
    await pumpEventQueue();

    expect(events, [isA<AuthNetworkException>()]);
  });
}

import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'signed_in_customer_profile_provider.g.dart';

/// ログイン中のお客さんのプロフィール（#134 要件 31）。
///
/// ログイン状態（`auth`）とプロフィールの購読（`profile/data` の
/// [customerProfileProvider]）を組み合わせる。ログイン中でなければ読み込み中のまま。
/// 作ったあとにドキュメントがなくなったときは、読み込みの失敗になる（作り直さない）。
/// 読み直すときは [customerProfileProvider] を無効にする。
///
/// ホームとマイページを行き来するたびに購読し直して、お名前が一度消えないよう、
/// ログインしている間は購読を続ける（ログアウトすると uid が `null` になり、購読をやめる）。
@Riverpod(keepAlive: true)
AsyncValue<CustomerProfile> signedInCustomerProfile(Ref ref) {
  final uid = ref.watch(signedInUidProvider);
  if (uid == null) return const AsyncLoading();
  return ref.watch(customerProfileProvider(uid));
}

/// ログイン中のお客さんのお名前。プロフィールが読めているときだけ返し、読み込み中・
/// 読めないとき（ドキュメントがなくなったときを含む）は `null`（#134 要件 4・31）。
@riverpod
String? signedInCustomerName(Ref ref) =>
    switch (ref.watch(signedInCustomerProfileProvider)) {
      AsyncData(:final value) => value.fullName,
      _ => null,
    };

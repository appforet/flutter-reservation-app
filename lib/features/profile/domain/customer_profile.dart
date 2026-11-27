import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/time/jst.dart';

part 'customer_profile.freezed.dart';

/// お名前の姓と名のあいだに入れる全角スペース（要件 4）。
const _nameSeparator = '　';

/// お名前。姓と名を全角スペースでつなぐ。名が空のときは姓だけにする（要件 4）。
/// 前後の空白は除く。
String customerFullNameOf({
  required String lastName,
  required String firstName,
}) {
  final last = lastName.trim();
  final first = firstName.trim();
  return first.isEmpty ? last : '$last$_nameSeparator$first';
}

/// プロフィールの、お客さんが入れる項目（会員番号と時刻を除く）。
///
/// 初めて作るときの値（`profileSeedOf` で作る）と、保存した値の両方に使う。
@freezed
abstract class ProfileFields with _$ProfileFields {
  const factory ProfileFields({
    /// 姓（1〜20 文字）。
    required String lastName,

    /// 名（0〜20 文字。入力が手元にないときに作ったものは空）。
    @Default('') String firstName,

    /// セイ（全角カタカナか空）。
    @Default('') String lastNameKana,

    /// メイ（全角カタカナか空）。
    @Default('') String firstNameKana,

    /// 電話番号（数字だけの 0 で始まる 10・11 桁か空）。
    @Default('') String phoneNumber,

    /// 生年月日。
    JstDate? birthDate,

    /// お身体について（500 文字まで。空もある）。
    @Default('') String bodyNote,
  }) = _ProfileFields;
  const ProfileFields._();

  /// お名前（[customerFullNameOf]）。
  String get fullName =>
      customerFullNameOf(lastName: lastName, firstName: firstName);
}

/// お客さんのプロフィール（`stores/{storeId}/customers/{uid}`、技術的な決定 1）。
@freezed
abstract class CustomerProfile with _$CustomerProfile {
  const factory CustomerProfile({
    /// 会員番号（店舗の中で 1 から順に付く。要件 7）。
    required int memberNumber,

    /// お客さんが入れる項目。
    required ProfileFields fields,
  }) = _CustomerProfile;
  const CustomerProfile._();

  /// お名前（[customerFullNameOf]）。
  String get fullName => fields.fullName;
}

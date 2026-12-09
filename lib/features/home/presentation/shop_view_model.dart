import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_scheduler.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/url/phone_call.dart';
import 'package:reservation_app/core/url/url_opener.dart';
import 'package:reservation_app/features/home/domain/last_reception.dart';
import 'package:reservation_app/features/home/domain/upcoming_closed_days.dart';
import 'package:reservation_app/features/home/domain/weekly_hours.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'shop_view_model.freezed.dart';
part 'shop_view_model.g.dart';

/// お店の画面の営業時間・臨時休業の部分に出すもの（曜日ごとの営業時間と、今日〜今日の
/// 30 日後の休業日を早い順に並べたもの）。
typedef ShopHours = ({WeeklyHours hours, List<JstDate> closedDays});

/// お店の画面を、だれが開いているか。2 つの画面（ルート）で、同じ [ShopViewModel] を使う
/// （#202 要件 8）。
enum ShopAudience {
  /// お客さんのお店のタブ（`/shop`、`ShopPage`）。
  customer,

  /// ログインしていない人のお店の画面（`/welcome/shop`、`WelcomeShopPage`）。
  /// ログインしていない人はメニューを読めないので、最終受付の注記は求めない。
  signedOut,
}

/// お店の画面（`ShopPage`・`WelcomeShopPage`）に出す値。
@freezed
abstract class ShopUiState with _$ShopUiState {
  const factory ShopUiState({
    /// 営業時間・臨時休業の部分。2 つを 1 つの部分として、まとめて読み込み中・失敗に
    /// する（#33 要件 15）。どちらかが更新されると、表示も変わる（#33 要件 13）。
    ///
    /// 休業日は範囲ごとに別の購読になるので、開いたまま 0 時をまたいで範囲が変わった
    /// ときは、新しい範囲の休業日が届くまで、いったん読み込み中になる。
    required AsyncValue<ShopHours> hours,

    /// 最後に読めた営業時間・休業日。ログインしていない人のお店の画面は、一度読めた
    /// あとに購読が失敗したときに、固定の文言ではなく、これを出し続ける（実際の営業時間
    /// を、初期データの目安で上書きしない）。日付が変わったら忘れる（前の日の範囲の
    /// 休業日は、出し続けない）。
    ShopHours? lastHours,

    /// 最終受付が営業時間の終了の何分前か（[lastReceptionMinutesBeforeClose]）。
    /// 注記を出さないときは `null`。
    int? lastReceptionMinutes,
  }) = _ShopUiState;
}

/// お店の画面の ViewModel（#202 要件 1〜3）。お客さんのお店のタブとログインしていない人の
/// お店の画面（[ShopAudience]）で、表示する値（[ShopUiState]）と、画面から呼ぶ操作を持つ。
///
/// 臨時休業に出す休業日の範囲（今日〜今日の 30 日後）は、今日を時計から得る
/// （#33 技術的な決定 6）。開いている間は同じ範囲を使い、開いたまま日本時間の日付が
/// 変わったら、求め直す（昨日の休業日を出し続けない。#202 要件 18）。アプリが前面に
/// 戻ったときも、日付が変わっていれば求め直す（[refreshIfDayChanged]、#229）。
///
/// 最終受付の注記（お客さんのお店のタブだけ）は、公開中のメニュー（ホームと同じ
/// [publishedMenusProvider]）のいちばん短い所要時間から求め、メニューが読めるまでは
/// 出さない。予約枠の間隔（[bookingRulesProvider]、#126）が 60 分のときと、予約の
/// 決まりが読めるまでも出さない（[lastReceptionMinutesBeforeClose]、#132。誤った
/// 最終受付を出さない）。
@riverpod
class ShopViewModel extends _$ShopViewModel {
  // 操作で変わる値は、フィールドに持ち、build が走り直すたびに表示する値に入れ直す
  // （#202 技術的な決定 7）。

  /// 休業日の範囲。開いている間は同じ値を使い、日付が変わったら求め直す。
  UpcomingClosedDays? _range;

  /// 最後に読めた営業時間・休業日（[ShopUiState.lastHours]）。
  ShopHours? _lastHours;

  /// 開いたまま日付が変わったときに、休業日の範囲を求め直すためのタイマー。
  late final _dayChange = RefreshScheduler(onRefresh: refresh);

  /// 時計。購読が戻ったとき（`ref` を使えない）にも読めるよう、build で取り出しておく。
  late Clock _clock;

  @override
  ShopUiState build(ShopAudience audience) {
    _clock = ref.read(clockProvider);
    ref
      // 破棄のときと、build が走り直すとき。走り直した build で仕掛け直す。
      ..onDispose(_dayChange.cancel)
      // 画面を閉じて（最後の購読がなくなって）から自動で破棄されるまでの間も、
      // タイマーを残さない。破棄の前にまた購読されたら、仕掛け直す。
      ..onCancel(_dayChange.pause)
      ..onResume(() => _dayChange.resume(now: _clock.now()));
    final now = _clock.now();
    final range = _range ??= UpcomingClosedDays.at(now);
    // 開いたまま日付が変わったら（範囲の最初の日の次の 0:00 に）、範囲を求め直す。
    _dayChange.schedule(now: now, deadline: _nextDayStart(range));

    final hours = ref.watch(businessHoursProvider);
    final closedDates = ref.watch(
      closedDatesBetweenProvider(range.from, range.to),
    );
    final shopHours = combineAsync<ShopHours>(
      [hours, closedDates],
      () => (
        hours: WeeklyHours.of(hours.requireValue),
        closedDays: range.pick(closedDates.requireValue),
      ),
    );
    if (shopHours case AsyncData(:final value)) _lastHours = value;
    return ShopUiState(
      hours: shopHours,
      lastHours: _lastHours,
      lastReceptionMinutes: switch (audience) {
        ShopAudience.customer => _lastReceptionMinutes(),
        // ログインしていない人はメニューを読めないので、メニューも予約の決まりも読まない。
        ShopAudience.signedOut => null,
      },
    );
  }

  /// 最終受付の注記の分。メニューと予約の決まりがそろうまでは `null`。
  int? _lastReceptionMinutes() => switch ((
    ref.watch(publishedMenusProvider),
    ref.watch(bookingRulesProvider),
  )) {
    (AsyncData(value: final menus), AsyncData(value: final rules)) =>
      lastReceptionMinutesBeforeClose(
        menus,
        slotIntervalMinutes: rules.slotIntervalMinutes,
      ),
    _ => null,
  };

  /// アプリが前面に戻ったときに、画面が呼ぶ（Android では、端末のスリープ中に Timer が
  /// 進まない。#229）。
  ///
  /// 日本時間の日付が変わっていたら、タイマーを待たずに、休業日の範囲を求め直す
  /// （[refresh]）。変わっていなければ、範囲も最後に読めた営業時間もそのままにし、
  /// 次の 0:00 のタイマーだけを今の時刻で仕掛け直す（スリープの間の遅れを残さない）。
  void refreshIfDayChanged() {
    if (!ref.mounted) return;
    final range = _range;
    final now = _clock.now();
    if (range == null || UpcomingClosedDays.at(now).from != range.from) {
      refresh();
      return;
    }
    _dayChange
      ..cancel()
      ..schedule(now: now, deadline: _nextDayStart(range));
  }

  /// [range] の最初の日の次の 0:00（範囲を求め直す時刻）。
  static DateTime _nextDayStart(UpcomingClosedDays range) =>
      range.from.addDays(1).at(const JstTime(0, 0));

  /// 日付が変わったときに、休業日の範囲を今日から求め直す（タイマーが呼ぶ）。前の日に
  /// 読めた営業時間・休業日は忘れる。
  void refresh() {
    if (!ref.mounted) return;
    _dayChange.cancel();
    _range = null;
    _lastHours = null;
    ref.invalidateSelf();
  }

  /// 営業時間・臨時休業の部分を読み直す（「再試行」）。最終受付の注記に使う予約の決まりの
  /// 設定（予約枠の間隔）も読み直す。
  void retryHours() {
    final range = _range;
    ref
      ..invalidate(bookingRulesProvider)
      ..invalidate(businessHoursProvider);
    if (range != null) {
      ref.invalidate(closedDatesBetweenProvider(range.from, range.to));
    }
  }

  /// 電話番号 [phoneNumber]（文言の店舗の電話番号。画面が渡す）に電話をかける
  /// （`tel:` のリンクを開く）。開けるアプリがないときや失敗したときは、記録だけをする。
  Future<void> callPhone(String phoneNumber) => phoneCallerUsing(
    phoneNumber,
    opener: ref.read(urlOpenerProvider),
    logger: ref.read(appLoggerProvider),
  )();
}

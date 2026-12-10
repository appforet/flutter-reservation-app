import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/leave_guard.dart';
import 'package:reservation_app/core/widgets/save_button.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/store_settings/presentation/booking_rules_section.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_section.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_list_card.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_view_model.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_impact_dialog.dart';
import 'package:reservation_app/features/store_settings/presentation/unsaved_changes_dialog.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 営業時間・予約枠の画面の Key（文言の変更で壊れないもの）。
///
/// 曜日ごとの営業時間の欄は [BusinessHoursKeys]、臨時休業の欄は [ClosedDaysKeys]。
abstract final class ScheduleKeys {
  /// 同時に受け付ける人数を減らすボタン（準備中）。
  static const capacityDecrease = Key('schedule.capacity.decrease');

  /// 同時に受け付ける人数を増やすボタン（準備中）。
  static const capacityIncrease = Key('schedule.capacity.increase');

  /// 同時に受け付ける人数の値。
  static const capacityValue = Key('schedule.capacity.value');

  /// 準備中の表示（画面下部の通知の文言）。
  static const comingSoon = Key('schedule.comingSoon');

  /// 予約の決まりの行のカード（読み込み中・失敗もここに出す。#112）。
  static const bookingRules = Key('schedule.bookingRules');

  /// 予約枠の間隔の行（#126。読み込み中・失敗は [bookingRules] に出す）。
  static const slotInterval = Key('schedule.slotInterval');

  /// 予約枠の間隔の切り替えのボタン（[minutes] は 30・60）。
  static Key slotIntervalOption(int minutes) =>
      ValueKey('schedule.slotInterval.option:$minutes');

  /// 予約を受け付ける期間の行。
  static const bookingDaysAhead = Key('schedule.bookingDaysAhead');

  /// 予約を受け付ける期間の行の今の値。
  static const bookingDaysAheadValue = Key('schedule.bookingDaysAhead.value');

  /// 予約を受け付ける期間の選択肢の行（[days] は 14・30・60・90）。
  static Key bookingDaysAheadOption(int days) =>
      ValueKey('schedule.bookingDaysAhead.option:$days');

  /// 当日予約の締切の行。
  static const sameDayCutoff = Key('schedule.sameDayCutoff');

  /// 当日予約の締切の行の今の値。
  static const sameDayCutoffValue = Key('schedule.sameDayCutoff.value');

  /// 当日予約の締切の選択肢の行（[hours] は `null`（受け付けない）・1・2・3・6）。
  static Key sameDayCutoffOption(int? hours) =>
      ValueKey('schedule.sameDayCutoff.option:${hours ?? 'none'}');

  /// キャンセル受付期限の行。
  static const cancelDeadline = Key('schedule.cancelDeadline');

  /// キャンセル受付期限の行の今の値。
  static const cancelDeadlineValue = Key('schedule.cancelDeadline.value');

  /// キャンセル受付期限の選択肢の行（[hour] は 12・15・18・21・24）。
  static Key cancelDeadlineOption(int hour) =>
      ValueKey('schedule.cancelDeadline.option:$hour');
}

/// 同時に受け付ける人数。準備中なので 1 名で固定する（#87 の L3）。
const scheduleCapacity = 1;

/// 営業時間・予約枠（`/staff/schedule`、要件 48〜50・53、#87 の要件 12）。
///
/// 上から「曜日ごとの営業時間」「予約枠の設定」（予約枠の間隔と同時に受け付ける人数（準備中）、
/// 予約の決まりの行。#112）「臨時休業」（休業日の一覧・追加・削除）を並べ、画面下部に
/// 「保存する」を置く。営業時間・予約の決まり・休業日は、編集しても画面の値を変えるだけで、
/// 「保存する」で 1 回でまとめて保存する（#281 要件 1・2）。「保存する」は、押せないときも
/// 出す（#281 要件 3）。
///
/// 保存していない変更があるまま、上部のバーの戻る・端末の戻る・下のタブで離れようと
/// したら、A-07「未保存の変更」を出す（#281 要件 16・17）。保存の処理中は離れない。
/// Web 版のブラウザの戻るなどでは出さない（要件 18）。
///
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html
class SchedulePage extends ConsumerStatefulWidget {
  const SchedulePage({super.key});

  @override
  ConsumerState<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends ConsumerState<SchedulePage> {
  /// この画面の ViewModel を、ほかの画面（閉じている途中の、同じルートの画面）と
  /// 分けるための値（#271）。
  final _page = Object();

  ScheduleViewModelProvider get _provider => scheduleViewModelProvider(_page);

  ScheduleViewModel get _viewModel => ref.read(_provider.notifier);

  late final AppLifecycleListener _lifecycle;

  /// 離れてよいと決まり、移っているところか（もう確かめずに離れる）。
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    // Android では、端末のスリープ中に Timer が進まない。前面に戻ったら、日付が
    // 変わっていれば、休業日の欄の「今日」を求め直させる（#274）。
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (mounted) _viewModel.refreshIfDayChanged();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// 予約への影響の確認（要件 53）。画面を離れていたら、保存しない。
  Future<bool> _confirmImpact(int count) async =>
      mounted && await showSettingsImpactDialog(context, count: count);

  /// 営業時間・予約の決まり・休業日の変更をまとめて保存し、結果を知らせる。営業時間の
  /// 変更と休業日の追加が予約済みの予約にかかるときは、先に 1 回だけ確認を出す
  /// （要件 53、#281 要件 11）。「戻る」なら保存せず、編集はそのまま残す。保存できたら
  /// `true`。
  ///
  /// 書き込みの間に画面を離れても失敗を知らせられるよう（認証の失効ならダイアログを
  /// 出してログアウトする。#87 要件 36）、失敗の表示に要るものは先に取り出しておく。
  /// 「保存しました」は、先に取り出しておいた通知の出し先（下のタブの外枠のもの）に
  /// 出すので、A-07 から保存して移ったときは、移った先に残る（#281 要件 17）。
  Future<bool> _save() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final viewModel = _viewModel;
    final onFailure = WriteFailureHandler(
      context,
      signOut: viewModel.signOutAfterSessionExpired,
    );
    switch (await viewModel.save(confirm: _confirmImpact)) {
      case ScheduleWriteFailed(:final error):
        await onFailure(error);
        return false;
      case ScheduleWriteSucceeded():
        // A-07 から保存したときも、保存が終わった時点ではまだこの画面にいる（移るのは
        // このあと）。ブラウザの戻るなどで離れていたら、今と同じく出さない。
        if (mounted) {
          showAppSnackBarOn(
            messenger,
            l10n.saved,
            kind: AppToastKind.success,
            messageKey: WriteFeedbackKeys.succeeded,
          );
        }
        return true;
      case ScheduleWriteDeclined() || null:
        return false;
    }
  }

  /// 離れてよいかを確かめている途中か（A-07 を出している間と、A-07 から保存している間）。
  bool _confirming = false;

  /// 離れてよいか（#281 要件 16・17）。保存の処理中は離れない（A-07 も出さない）。
  /// 変えた項目があれば A-07 を出し、「保存する」なら保存できたとき、「保存せずに
  /// 移動」なら離れてよい。
  ///
  /// - 確かめている途中に呼ばれたら（端末の戻るを続けて押したときなど）、何もしない
  ///   （A-07 を重ねない）。
  /// - この画面が、下のタブの中の今の画面でなければ（ブラウザの戻るなどで閉じる途中）、
  ///   確かめずに離れてよい。[LeaveGuard] は閉じ終わるまで残るので、見えていない画面の
  ///   A-07 をほかの画面の上に出したり、タブで移れなくしたりしないため。A-07 は
  ///   アプリの一番上の Navigator に出るので、出している間も、この画面は今の画面のまま。
  Future<bool> _confirmLeave() async {
    if (_confirming) return false;
    if (_leaving) return true;
    if (ModalRoute.of(context)?.isCurrent == false) return true;
    final state = ref.read(_provider);
    if (state.saving) return false;
    if (!state.hasChanges) return true;
    _confirming = true;
    try {
      final choice = await showUnsavedChangesDialog(
        context,
        canSave: state.canSave,
      );
      if (!mounted) return false;
      final leave = switch (choice) {
        UnsavedChangesChoice.save => await _save(),
        UnsavedChangesChoice.discard => true,
        UnsavedChangesChoice.cancel => false,
      };
      // 下のタブでは、このあと外枠が移す。
      if (leave) _leaving = true;
      return leave;
    } finally {
      _confirming = false;
    }
  }

  /// 上部のバーの戻る・端末の戻るで、確かめてから管理者のホームに戻る（デザイン案の
  /// 戻るの行き先）。端末の戻るがここに来るのは、変えた項目があるときと保存の処理中
  /// だけ。変えていなければ、今と同じく端末に任せる（この画面は下のタブの最初の画面で
  /// 戻る先がないので、ほかのタブの最初の画面と同じく、アプリの中では移らない。
  /// #281 要件 16）。
  Future<void> _leave() async {
    if (!await _confirmLeave() || !mounted) return;
    _leaving = true;
    context.go(AppRoutes.staffHome);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_provider);
    final saving = state.saving;
    return LeaveGuard(
      check: _confirmLeave,
      child: PopScope(
        // 変えていないときは、今と同じく、そのまま戻す。変えているとき・保存の処理中は、
        // 確かめてから戻す（保存の処理中は戻さない）。
        canPop: !saving && !state.hasChanges,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_leave());
        },
        child: _scaffold(l10n, state),
      ),
    );
  }

  Widget _scaffold(AppLocalizations l10n, ScheduleUiState state) {
    final viewModel = _viewModel;
    // 処理中は、編集の操作をすべて押せなくする（#281 要件 15）。
    final saving = state.saving;
    final hours = state.businessHours;
    // 読み込み中・失敗の間は、編集の欄を出さない。
    final draft = AsyncSection.showsData(hours)
        ? state.businessHoursDraft
        : null;
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.scheduleTitle,
        badge: l10n.staffBadge,
        // デザイン案の戻るは、管理者のホームに戻る。
        onBack: () => unawaited(_leave()),
      ),
      // 下は、MediaQuery の下の余白（下のタブの中では 0）を空ける。「保存する」が
      // あるので、Scaffold が本文からその余白を除き、ここでは 0 になる。
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: AppSizes.pagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSizes.groupSpacing,
            children: [
              _Group(
                label: l10n.scheduleBusinessHoursHeading,
                child: AsyncSection(
                  value: hours,
                  onRetry: viewModel.retryBusinessHours,
                  data: (_) => draft == null
                      ? const LoadingSection()
                      : BusinessHoursCard(
                          hours: draft,
                          enabled: !saving,
                          onChanged: viewModel.editDay,
                        ),
                ),
              ),
              _Group(
                label: l10n.scheduleSlotsHeading,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSizes.groupGap,
                  children: [
                    ScheduleListCard(
                      children: [
                        SlotIntervalRow(
                          rules: state.bookingRules,
                          busy: saving,
                          onChanged: viewModel.editBookingRules,
                        ),
                        const _CapacityRow(),
                      ],
                    ),
                    BookingRulesSection(
                      rules: state.bookingRules,
                      busy: saving,
                      onRetry: viewModel.retryBookingRules,
                      onChanged: viewModel.editBookingRules,
                    ),
                  ],
                ),
              ),
              _Group(
                label: l10n.scheduleClosedDaysHeading,
                child: ClosedDaysSection(
                  today: state.today,
                  dates: state.closedDates,
                  busy: saving,
                  onRetry: viewModel.retryClosedDates,
                  firstSelectableDay: viewModel.closedDayFirstSelectable,
                  onAdd: viewModel.addClosedDate,
                  onRemove: viewModel.removeClosedDate,
                ),
              ),
              // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
              const SnackBarInsetSpacer(),
            ],
          ),
        ),
      ),
      // 画面下部の通知は、bottomNavigationBar の上に出る（「保存する」に重ならない、#53）。
      // 押せないときも出す（#281 要件 3）。
      bottomNavigationBar: SaveButton(
        buttonKey: BusinessHoursKeys.save,
        savingKey: BusinessHoursKeys.saving,
        saving: saving,
        onPressed: state.canSave && !saving ? () => unawaited(_save()) : null,
      ),
    );
  }
}

/// 欄。小さな見出しの下に、中身（カードなど）を置く。
///
/// デザイン案: h2 `margin:0 4px;font-size:13px;font-weight:700;color:sub` と、
/// 見出しと中身の間の `gap:8px`
class _Group extends StatelessWidget {
  const _Group({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.groupGap,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSizes.groupLabelHorizontalPadding,
          ),
          child: Semantics(
            header: true,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: AppSizes.groupLabelFontSize,
                fontWeight: FontWeight.w700,
                color: AppColors.sub,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// 同時に受け付ける人数の行（準備中、#87 の要件 12・L3）。
///
/// 見た目はデザイン案のまま（−・「1名」・＋）にし、−・＋を押すと「準備中です」を
/// 出す。人数は変えず、何も保存しない。
class _CapacityRow extends StatelessWidget {
  const _CapacityRow();

  void _showComingSoon(BuildContext context) {
    showAppSnackBarOn(
      ScaffoldMessenger.of(context),
      AppLocalizations.of(context).placeholderMessage,
      kind: AppToastKind.info,
      messageKey: ScheduleKeys.comingSoon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: AppSizes.scheduleCapacityRowMinHeight,
      ),
      child: Padding(
        padding: AppSizes.listRowPadding,
        child: Row(
          spacing: AppSizes.scheduleRowGap,
          children: [
            Expanded(
              child: Text(
                l10n.scheduleCapacityLabel,
                style: const TextStyle(
                  fontSize: AppSizes.listRowFontSize,
                  color: AppColors.ink,
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSizes.stepperGap,
              children: [
                _StepperButton(
                  key: ScheduleKeys.capacityDecrease,
                  glyph: AppIconGlyph.minus,
                  tooltip: l10n.scheduleCapacityDecrease,
                  onPressed: () => _showComingSoon(context),
                ),
                SizedBox(
                  width: AppSizes.stepperValueWidth,
                  child: Text(
                    l10n.scheduleCapacityValue(scheduleCapacity),
                    key: ScheduleKeys.capacityValue,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: AppSizes.stepperValueFontSize,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                _StepperButton(
                  key: ScheduleKeys.capacityIncrease,
                  glyph: AppIconGlyph.plus,
                  tooltip: l10n.scheduleCapacityIncrease,
                  onPressed: () => _showComingSoon(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 人数の −・＋ のボタン（44×44、角丸 12、line の枠線、surface の地。記号は 20 の大きさ）。
class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final AppIconGlyph glyph;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // 読み上げの名前は、アイコンに付けてボタンにまとめる（ボタンの押す操作と同じところで読む）。
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.ink,
          fixedSize: const Size.square(AppSizes.tapTarget),
          minimumSize: const Size.square(AppSizes.tapTarget),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: const BorderSide(color: AppColors.line),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AppSizes.stepperButtonRadius),
            ),
          ),
        ),
        child: AppIcon(
          glyph,
          size: AppSizes.stepperButtonIconSize,
          semanticLabel: tooltip,
        ),
      ),
    );
  }
}

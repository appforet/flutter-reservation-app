import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/save_button.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/presentation/booking_rules_section.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_section.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_list_card.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_view_model.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_impact_dialog.dart';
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

  /// 予約の決まりの保存中の進行表示（保存している行の矢印の場所、予約枠の間隔では
  /// 押したボタンの文字の場所に出す）。
  static const bookingRulesSaving = Key('schedule.bookingRules.saving');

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
/// 「保存する」を置く。「保存する」で保存するのは、曜日ごとの営業時間だけ。予約の決まりと
/// 休業日の追加・削除は、選んだとき・押したときにすぐ保存する。
///
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html
class SchedulePage extends ConsumerStatefulWidget {
  const SchedulePage({super.key});

  @override
  ConsumerState<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends ConsumerState<SchedulePage> {
  /// 画面で編集している営業時間。最初の読み込みまでは `null`。
  BusinessHours? _draft;

  /// [_draft] の元にした、保存済みの営業時間。
  BusinessHours? _saved;

  ScheduleViewModel get _viewModel =>
      ref.read(scheduleViewModelProvider.notifier);

  @override
  void initState() {
    super.initState();
    // 届いた値の反映は、描画（build）ではなく、届いたときに行う。
    ref.listenManual(
      scheduleViewModelProvider.select((state) => state.businessHours),
      (_, next) {
        if (next case AsyncData(:final value)) _receive(value);
      },
      fireImmediately: true,
    );
  }

  /// 保存済みの営業時間 [hours] が届いたら、編集の元にする。
  ///
  /// 編集していなければ、届いた値をそのまま出す（他の方が変えた設定も反映する）。
  /// 編集の途中なら、入力した内容を消さない。
  void _receive(BusinessHours hours) {
    final saved = BusinessHours.editable(hours);
    setState(() {
      if (_draft == null || _draft == _saved) _draft = saved;
      _saved = saved;
    });
  }

  /// 予約への影響の確認（要件 53）。画面を離れていたら、保存しない。
  Future<bool> _confirmImpact(int count) async =>
      mounted && await showSettingsImpactDialog(context, count: count);

  /// 営業時間・休業日・予約の決まりの書き込み [write] を行い、結果を知らせる。
  ///
  /// 書き込みの間に画面を離れても失敗を知らせられるよう（認証の失効ならダイアログを
  /// 出してログアウトする。#87 要件 36）、失敗の表示に要るものは先に取り出しておく。
  Future<void> _write(
    Future<ScheduleWriteResult?> Function(ScheduleViewModel viewModel) write,
  ) async {
    final l10n = AppLocalizations.of(context);
    final viewModel = _viewModel;
    final onFailure = WriteFailureHandler(
      context,
      signOut: viewModel.signOutAfterSessionExpired,
    );
    switch (await write(viewModel)) {
      case ScheduleWriteFailed(:final error):
        await onFailure(error);
      case ScheduleWriteSucceeded() when mounted:
        showWriteSucceeded(context, l10n.saved);
      case _:
        break;
    }
  }

  /// [draft] を保存する。予約済みの予約にかかるときは、先に確認を出す（要件 53）。
  /// 「戻る」なら保存せず、入力した内容はそのまま残す。
  Future<void> _save(BusinessHours draft) => _write(
    (viewModel) => viewModel.saveBusinessHours(draft, confirm: _confirmImpact),
  );

  /// 予約の決まりを保存する（[BookingRulesSection]・[SlotIntervalRow] の
  /// `onSave`）。
  Future<void> _saveBookingRules(
    BookingRules current,
    BookingRules Function(BookingRules latest) change,
  ) => _write((viewModel) => viewModel.saveBookingRules(current, change));

  /// [date] を休業日に追加する。予約済みの予約にかかるときは、追加の前に確認を出す
  /// （要件 53）。
  Future<void> _addClosedDate(JstDate date) => _write(
    (viewModel) => viewModel.addClosedDate(date, confirm: _confirmImpact),
  );

  Future<void> _removeClosedDate(JstDate date) =>
      _write((viewModel) => viewModel.removeClosedDate(date));

  void _update(int weekday, DayHours hours) =>
      setState(() => _draft = _draft!.withDay(weekday, hours));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(scheduleViewModelProvider);
    final viewModel = _viewModel;
    final saving = state.savingBusinessHours;

    final hours = state.businessHours;
    // 値が届いた直後で、まだ反映していない間は、読み込み中のままにする。
    final draft = AsyncSection.showsData(hours) ? _draft : null;
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.scheduleTitle,
        badge: l10n.staffBadge,
        // デザイン案の戻るは、管理者のホームに戻る。
        onBack: () => context.go(AppRoutes.staffHome),
      ),
      // 下は、MediaQuery の下の余白（下のタブの中では 0）を空ける。「保存する」が
      // あるときは、Scaffold が本文からその余白を除くので、ここでは 0 になる。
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
                          onChanged: _update,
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
                          busy: state.savingBookingRules,
                          onSave: _saveBookingRules,
                        ),
                        const _CapacityRow(),
                      ],
                    ),
                    BookingRulesSection(
                      rules: state.bookingRules,
                      busy: state.savingBookingRules,
                      onRetry: viewModel.retryBookingRules,
                      onSave: _saveBookingRules,
                    ),
                  ],
                ),
              ),
              _Group(
                label: l10n.scheduleClosedDaysHeading,
                child: ClosedDaysSection(
                  today: state.today,
                  dates: state.closedDates,
                  busy: state.savingClosedDays,
                  onRetry: viewModel.retryClosedDates,
                  firstSelectableDay: viewModel.closedDayFirstSelectable,
                  onAdd: _addClosedDate,
                  onRemove: _removeClosedDate,
                ),
              ),
              // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
              const SnackBarInsetSpacer(),
            ],
          ),
        ),
      ),
      // 画面下部の通知は、bottomNavigationBar の上に出る（「保存する」に重ならない、#53）。
      bottomNavigationBar: draft == null
          ? null
          : SaveButton(
              buttonKey: BusinessHoursKeys.save,
              savingKey: BusinessHoursKeys.saving,
              saving: saving,
              onPressed: draft.canSave ? () => unawaited(_save(draft)) : null,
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

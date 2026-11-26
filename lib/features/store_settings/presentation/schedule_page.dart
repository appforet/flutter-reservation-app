import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/save_button.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_section.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_list_card.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_impact_dialog.dart';
import 'package:reservation_app/features/store_settings/presentation/store_settings_providers.dart';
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
}

/// 同時に受け付ける人数。準備中なので 1 名で固定する（#87 の L3）。
const scheduleCapacity = 1;

/// 営業時間・予約枠（`/staff/schedule`、要件 48〜50・53、#87 の要件 12）。
///
/// 上から「曜日ごとの営業時間」「予約枠の設定」（同時に受け付ける人数。準備中）
/// 「臨時休業」（休業日の一覧・追加・削除）を並べ、画面下部に「保存する」を置く。
/// 「保存する」で保存するのは、曜日ごとの営業時間だけ。休業日の追加・削除は、
/// 押したときにすぐ保存する。
///
/// デザイン案: docs/design/AdminSchedule.dc.html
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

  @override
  void initState() {
    super.initState();
    // 届いた値の反映は、描画（build）ではなく、届いたときに行う。
    ref.listenManual(businessHoursProvider, (_, next) {
      if (next case AsyncData(:final value)) _receive(value);
    }, fireImmediately: true);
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

  /// [draft] を保存する。予約済みの予約にかかるときは、先に確認を出す（要件 53）。
  /// 「戻る」なら保存せず、入力した内容はそのまま残す。
  Future<void> _save(BusinessHours draft) => ref
      .read(businessHoursSaverProvider.notifier)
      .save(
        draft,
        confirm: (count) async =>
            mounted && await showSettingsImpactDialog(context, count: count),
      );

  void _update(int weekday, DayHours hours) =>
      setState(() => _draft = _draft!.withDay(weekday, hours));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saving = ref.watch(businessHoursSaverProvider).isLoading;

    ref.listen(businessHoursSaverProvider, (previous, next) {
      if (previous?.isLoading != true || next.isLoading) return;
      switch (next) {
        case AsyncError(:final error):
          unawaited(
            handleWriteFailure(
              context,
              ref,
              error,
              signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
            ),
          );
        case AsyncData(value: true):
          showWriteSucceeded(context, l10n.saved);
        case AsyncData() || AsyncLoading():
          break;
      }
    });

    final hours = ref.watch(businessHoursProvider);
    // 値が届いた直後で、まだ反映していない間は、読み込み中のままにする。
    final draft = AsyncSection.showsData(hours) ? _draft : null;
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.scheduleTitle,
        badge: l10n.staffBadge,
        // 設定の項目一覧から開く（管理者のホームと「店舗」のタブは #101 で作る）。
        onBack: () => context.go(AppRoutes.staffSettings),
      ),
      // 下は、MediaQuery の下の余白（下のタブの中では 0）を空ける。「保存する」が
      // あるときは、Scaffold が本文からその余白を除くので、ここでは 0 になる。
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: AppSizes.schedulePagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSizes.groupSpacing,
            children: [
              _Group(
                label: l10n.scheduleBusinessHoursHeading,
                child: AsyncSection(
                  value: hours,
                  onRetry: () => ref.invalidate(businessHoursProvider),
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
                child: const ScheduleListCard(children: [_CapacityRow()]),
              ),
              _Group(
                label: l10n.scheduleClosedDaysHeading,
                child: const ClosedDaysSection(),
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
                  icon: Icons.remove_rounded,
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
                  icon: Icons.add_rounded,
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
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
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
        child: Icon(
          icon,
          size: AppSizes.stepperButtonIconSize,
          semanticLabel: tooltip,
        ),
      ),
    );
  }
}

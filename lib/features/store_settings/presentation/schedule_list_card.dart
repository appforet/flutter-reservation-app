import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_card.dart';

/// 営業時間・予約枠の画面の、行を並べたカード。行の間を線で区切る。
///
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html の各欄のカード
/// （`background:surface;border:1px solid line;border-radius:16px` と、行の間の
/// `height:1px;background:line;margin-left:16px`）
class ScheduleListCard extends StatelessWidget {
  const ScheduleListCard({
    required this.children,
    this.dividers = true,
    super.key,
  });

  final List<Widget> children;

  /// 行の間に線を引くか（デザイン案の臨時休業の一覧は線を引かない）。
  final bool dividers;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (dividers && index > 0)
              const Divider(
                height: AppSizes.dividerThickness,
                thickness: AppSizes.dividerThickness,
                indent: AppSizes.listDividerIndent,
                color: AppColors.line,
              ),
            child,
          ],
        ],
      ),
    );
  }
}

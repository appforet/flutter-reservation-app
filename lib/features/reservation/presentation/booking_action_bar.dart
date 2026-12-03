import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';

/// 予約の流れの画面の下に置く、ボタンの欄（白の地に上の線）。
///
/// 上に「選択中」などの項目（[label] と [value]）、下にボタン（[button]）を置く。
/// 画面の `Scaffold.bottomNavigationBar` に置く。画面下部の通知はこの欄の上に出る
/// （ボタンに重ならない、#53）。下の余白には、端末の下の安全な領域と下のタブの
/// ぶん（外枠が `MediaQuery` の `padding` で渡す）を足す。
///
/// デザイン案: docs/2-basic-design/design/BookMenu.dc.html・BookDate.dc.html・BookConfirm.dc.html の
/// 下の欄（`padding:14px 16px 30px;background:surface;border-top:1px solid line;`
/// `gap:10px`）
class BookingActionBar extends StatelessWidget {
  const BookingActionBar({
    required this.button,
    this.label,
    this.value,
    super.key,
  }) : assert(
         (label == null) == (value == null),
         '項目の名前と値は、両方渡すか、両方渡さない',
       );

  /// 項目の名前（「選択中」「選択中の日時」）。
  final String? label;

  /// 項目の値（選んでいるメニュー・日時）。
  final Widget? value;

  /// 欄の下のボタン。
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final label = this.label;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: AppSizes.bookingActionBarPadding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSizes.bookingActionBarGap,
            children: [
              if (label != null)
                Row(
                  spacing: AppSizes.bookingActionBarGap,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: AppSizes.bookingActionBarFontSize,
                        color: AppColors.sub,
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: value,
                      ),
                    ),
                  ],
                ),
              button,
            ],
          ),
        ),
      ),
    );
  }
}

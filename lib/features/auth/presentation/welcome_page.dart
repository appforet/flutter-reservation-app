import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/welcome_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_logo.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/welcome_view_model.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_placeholder.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ようこその画面の Key（文言の変更で壊れないもの）。
abstract final class WelcomeKeys {
  /// 「アカウントを作成」。
  static const signup = Key('welcome.signup');

  /// 「ログイン」。
  static const login = Key('welcome.login');

  /// 「登録せずにお店の情報を見る」。
  static const shop = Key('welcome.shop');
}

/// ようこそ（`/welcome`）。ログインしていない人の最初の画面（#87 要件 15）。
///
/// 写真の場所は、写真を持たないので、ほかの画面と同じ置き場の表示
/// （[MenuImagePlaceholder]）にする。「アカウントを作成」は、公開デモのビルドでも
/// 新規登録の画面に進む（#87 要件 26）。ログイン・新規登録は上に重ねて開き、
/// 戻るでこの画面に戻る。
///
/// ログイン・新規登録の画面の操作（「お客さんとして試す」など）の処理中に戻ると、
/// その画面はもう失敗を出せないので、この画面がいちばん上にあるときは、ここで出す。
///
/// デザイン案: docs/2-basic-design/design/Welcome.dc.html
class WelcomePage extends ConsumerStatefulWidget {
  const WelcomePage({super.key});

  @override
  ConsumerState<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends ConsumerState<WelcomePage>
    with SingleNavigation {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    ref.listen(welcomeViewModelProvider, (previous, next) {
      final error = next.loginError;
      // 失敗が新しく届いたときだけ出す（次の操作を始めると、前の失敗は消える）。
      if (error == null || error == previous?.loginError) return;
      // ログイン・新規登録の画面が上にあるときは、その画面が出す（同じ通知を 2 回
      // 出さない。ログイン・新規登録の画面の listen と同じ条件）。
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      showAppSnackBar(
        context,
        loginFailureMessage(l10n, error),
        kind: AppToastKind.error,
      );
    });
    return Scaffold(
      backgroundColor: AppColors.bg,
      // 写真の場所とボタンが画面に収まらないとき（背の低い画面・大きい文字）は、
      // 全体を縦に動かせるようにする。収まるときは、ボタンを下に寄せる。
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Hero(placeholderLabel: l10n.welcomeHeroPlaceholder),
                  Expanded(
                    child: Padding(
                      padding: WelcomeSizes.bodyPadding.copyWith(
                        // デザイン案の下の余白（40）は、ホームインジケータの分を含む
                        // （844 の画面の下端から 40）。足すと 390×844 の画面から
                        // はみ出すので、ホームインジケータのほうが大きいときだけ広げる。
                        bottom: math.max(
                          WelcomeSizes.bodyPadding.bottom,
                          MediaQuery.paddingOf(context).bottom,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: WelcomeSizes.bodyGap,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.welcomeTitle(l10n.storeName),
                              style: const TextStyle(
                                fontFamily: AppFonts.heading,
                                fontFamilyFallback: AppFonts.headingFallback,
                                fontSize: WelcomeSizes.titleFontSize,
                                height: WelcomeSizes.titleLineHeight,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          Text(
                            l10n.welcomeLead,
                            style: const TextStyle(
                              fontSize: WelcomeSizes.leadFontSize,
                              height: WelcomeSizes.leadLineHeight,
                              color: AppColors.sub,
                            ),
                          ),
                          const Spacer(),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: WelcomeSizes.buttonGap,
                            children: [
                              AppPrimaryButton(
                                key: WelcomeKeys.signup,
                                label: l10n.welcomeSignupButton,
                                onPressed: () => navigateOnce(
                                  () => context.push(AppRoutes.signup),
                                ),
                              ),
                              AppOutlinedButton(
                                key: WelcomeKeys.login,
                                label: l10n.welcomeLoginButton,
                                onPressed: () => navigateOnce(
                                  () => context.push(AppRoutes.login),
                                ),
                              ),
                              TextButton(
                                key: WelcomeKeys.shop,
                                onPressed: () => navigateOnce(
                                  () => context.go(AppRoutes.welcomeShop),
                                ),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.pd,
                                  minimumSize: const Size(
                                    0,
                                    AppSizes.tapTarget,
                                  ),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  textStyle: const TextStyle(
                                    fontFamily: AppFonts.body,
                                    fontSize: WelcomeSizes.shopLinkFontSize,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                child: Text(
                                  l10n.welcomeShopLink,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 写真の場所と、その左下に重なるロゴ。
class _Hero extends StatelessWidget {
  const _Hero({required this.placeholderLabel});

  final String placeholderLabel;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      MenuImagePlaceholder(
        width: double.infinity,
        height: WelcomeSizes.heroHeight,
        borderRadius: BorderRadius.zero,
        size: MenuImagePlaceholderSize.large,
        label: placeholderLabel,
      ),
      Positioned(
        left: WelcomeSizes.logoBoxLeft,
        bottom: -WelcomeSizes.logoBoxOverhang,
        child: Container(
          width: WelcomeSizes.logoBoxSize,
          height: WelcomeSizes.logoBoxSize,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.all(
              Radius.circular(WelcomeSizes.logoBoxRadius),
            ),
            boxShadow: [WelcomeSizes.logoBoxShadow],
          ),
          child: const AppLogo(size: WelcomeSizes.logoSize),
        ),
      ),
    ],
  );
}

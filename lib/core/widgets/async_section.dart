import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/async/section_async.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/retry_button.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 読み込み中・失敗の表示の Key（文言の変更で壊れないもの）。
abstract final class AsyncSectionKeys {
  static const loading = Key('asyncSection.loading');
  static const failed = Key('asyncSection.failed');
  static const retry = Key('asyncSection.retry');
}

/// 一覧や空き枠の部分だけに出す、読み込み中の進行表示（要件 57）。
class LoadingSection extends StatelessWidget {
  const LoadingSection({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    key: AsyncSectionKeys.loading,
    child: Padding(
      padding: AppSizes.asyncSectionPadding,
      child: CircularProgressIndicator(),
    ),
  );
}

/// その部分だけに出す「読み込めませんでした」と「再試行」（要件 58）。
/// 画面全体は別のエラー画面に切り替えない。
class LoadFailedSection extends StatelessWidget {
  const LoadFailedSection({required this.onRetry, super.key});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      key: AsyncSectionKeys.failed,
      child: Padding(
        padding: AppSizes.asyncSectionPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSizes.loadFailedGap,
          children: [
            Text(l10n.loadFailed, textAlign: TextAlign.center),
            RetryButton(buttonKey: AsyncSectionKeys.retry, onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}

/// [value] に合わせて、読み込み中・失敗・成功（[data]）の表示を切り替える部品。
///
/// 再試行で読み直している間（失敗のあとの読み込み中）は、進行表示を出す。
/// 成功のあとの更新（リアルタイムの更新）では、進行表示を出さずに前の値を出し続ける。
class AsyncSection<T> extends StatelessWidget {
  const AsyncSection({
    required this.value,
    required this.data,
    required this.onRetry,
    super.key,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback onRetry;

  /// [value] のとき、成功（`data`）の表示を出すか。画面下部のボタンなど、
  /// この部品の外に置くものを、成功の表示と一緒に出し入れするときに使う
  /// （判定は [sectionShowsData]。ViewModel と同じ決まりにする）。
  static bool showsData(AsyncValue<Object?> value) => sectionShowsData(value);

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    if (sectionFailed(value)) {
      return LoadFailedSection(onRetry: onRetry);
    }
    if (showsData(value)) {
      return data(value.requireValue);
    }
    return const LoadingSection();
  }
}

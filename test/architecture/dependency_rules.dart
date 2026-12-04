// 依存の向きの決まり（技術的な決定 24・25、テスト方針 12）を、ソースの import から確かめる。
import 'dart:io';

/// 機能の中の層。上（画面に近いほう）から順に並べる。
const _layers = ['presentation', 'application', 'data', 'domain'];

/// `domain` が import してはいけないもの（Flutter・Firebase・Riverpod）。
///
/// 見るのは、`domain` のファイルが直接書いた import の URI の先頭だけである（テスト方針 12 の
/// 「import している」）。Flutter に依存するほかのパッケージ（`go_router` など）や、
/// Flutter・Riverpod を使う `lib/core/` のファイルを経由した依存は、ここでは見ない。
const _forbiddenInDomain = [
  'package:flutter/',
  'dart:ui',
  'package:firebase_',
  'package:cloud_firestore/',
  'package:riverpod/',
  'package:flutter_riverpod/',
  'package:riverpod_annotation/',
];

const _packagePrefix = 'package:reservation_app/';

/// [lib] の下の Dart のファイルを、`lib/` から始まるパスとその中身にして読む。
///
/// 生成されたファイル（`*.g.dart`・`*.freezed.dart`）は対象から外す。
Map<String, String> readLibSources(Directory lib) {
  final sources = <String, String>{};
  for (final entity in lib.listSync(recursive: true)) {
    if (entity is! File) continue;
    final path = entity.path.replaceAll(r'\', '/');
    if (!path.endsWith('.dart') ||
        path.endsWith('.g.dart') ||
        path.endsWith('.freezed.dart')) {
      continue;
    }
    sources[path] = entity.readAsStringSync();
  }
  return sources;
}

/// [sources]（`lib/` から始まるパスとその中身）の import・export のうち、
/// 依存の向きの決まりに違反するものを、1 件 1 行の説明にして返す。
List<String> findDependencyViolations(Map<String, String> sources) {
  final violations = <String>[];
  for (final MapEntry(key: path, value: source) in sources.entries) {
    final from = _Location.of(path);
    if (from.isFeature && from.layer == null) {
      violations.add('$path: 機能の中の 4 つの層（${_layers.join('・')}）のどれにも入っていない');
    }
    for (final uri in _directiveUris(source)) {
      final reason = _violation(from, uri, _resolve(path, uri));
      if (reason != null) violations.add('$path: $uri を参照している（$reason）');
    }
  }
  return violations;
}

String? _violation(_Location from, String uri, String? targetPath) {
  if (from.layer == 'domain' &&
      _forbiddenInDomain.any((prefix) => uri.startsWith(prefix))) {
    return 'domain は Flutter・Firebase・Riverpod に依存しない';
  }
  if (targetPath == null) return null;
  final to = _Location.of(targetPath);

  final fromRank = from.layer == null ? null : _layers.indexOf(from.layer!);
  final toRank = to.layer == null ? null : _layers.indexOf(to.layer!);
  if (fromRank != null && toRank != null && toRank < fromRank) {
    return '${from.layer} から上の層の ${to.layer} を参照している';
  }

  if (from.isCore && !from.isRouting && to.isFeature) {
    return 'lib/core/ は routing のほかは機能を参照しない';
  }
  return null;
}

/// import・export の文（`;` まで）。
Iterable<String> _directives(String source) => RegExp(
  r'^\s*(?:import|export)\s[^;]*;',
  multiLine: true,
).allMatches(source).map((match) => match.group(0)!.trim());

/// import・export の URI。条件付きの import（`if (...) '...'`）の URI も含める。
Iterable<String> _directiveUris(String source) sync* {
  final quoted = RegExp('''['"]([^'"]+)['"]''');
  for (final directive in _directives(source)) {
    for (final uri in quoted.allMatches(directive)) {
      yield uri.group(1)!;
    }
  }
}

/// このアプリのファイルを指す [uri] を、`lib/` から始まるパスにする。
/// ほかのパッケージや `dart:` なら null。
String? _resolve(String fromPath, String uri) {
  if (uri.startsWith(_packagePrefix)) {
    return 'lib/${uri.substring(_packagePrefix.length)}';
  }
  if (uri.contains(':')) return null;
  final segments = fromPath.split('/')..removeLast();
  for (final part in uri.split('/')) {
    if (part == '..') {
      segments.removeLast();
    } else if (part != '.') {
      segments.add(part);
    }
  }
  return segments.join('/');
}

/// `lib/` の下のファイルの場所（機能・層・core のどこか）。
class _Location {
  _Location._(this._segments);

  factory _Location.of(String path) => _Location._(path.split('/'));

  final List<String> _segments;

  /// `lib/features/` の下のファイル（機能のフォルダに入っていない、直下のファイルも含む）。
  bool get isFeature => _segments.length > 2 && _segments[1] == 'features';

  bool get isCore => _segments.length > 2 && _segments[1] == 'core';

  bool get isRouting => isCore && _segments[2] == 'routing';

  /// `lib/core/` の直下のフォルダ。`lib/core/` の外なら null。
  String? get coreFolder => isCore ? _segments[2] : null;

  /// 機能の中の層。機能の外のファイルや、層に入っていないファイルなら null。
  String? get layer {
    if (!isFeature || _segments.length < 5) return null;
    final layer = _segments[3];
    return _layers.contains(layer) ? layer : null;
  }
}

/// 画面のファイルが import しない `lib/core/` のフォルダ（プロバイダーがあるもの）。
/// 時計・環境の設定・店舗の ID などは、ViewModel の中で読む（#202 要件 3）。
const _coreProviderFolders = [
  'clock',
  'environment',
  'store',
  'logging',
  'random',
  'url',
  'firebase',
];

/// 画面のファイルが import しない `lib/core/routing/` のファイル（プロバイダーがあるもの）。
/// 行き先の名前の `app_routes.dart` は、画面が使うので入れない。
const _routingProviderFiles = {
  'lib/core/routing/app_router.dart',
  'lib/core/routing/signed_out_landing.dart',
};

/// MVVM の決まりの対象外のファイル。画面ではない `app.dart` の中で出す、デモ用スタッフの
/// 注意書き（#202 要件 11）。
const _outOfMvvmScope = {
  'lib/features/auth/presentation/demo_staff_notice.dart',
};

/// 「画面をまたぐ状態」のファイル（#202 要件 22）。画面は直接読まない。
const crossScreenStateFiles = {
  'lib/features/reservation/presentation/reservation_flow.dart',
  'lib/features/reservation/presentation/reservation_confirmation.dart',
};

/// [sources] の `lib/features/*/presentation/` のファイルのうち、MVVM の決まり
/// （#202 テストの方針 5）に違反するものを、1 件 1 行の説明にして返す。
///
/// [exceptions] は、まだ作り直していないファイル（#202 技術的な決定 3）。その違反は
/// 出さない。一覧にあるのに決まりを守っているファイルと、一覧にあるのにないファイルは、
/// 消し忘れとして違反にする。
List<String> findPresentationViolations(
  Map<String, String> sources, {
  Set<String> exceptions = const {},
}) {
  final violations = <String>[];
  for (final MapEntry(key: path, value: source) in sources.entries) {
    if (!_isMvvmTarget(path)) {
      if (exceptions.contains(path)) {
        violations.add('$path: 例外の一覧にあるが、MVVM の決まりの対象ではない');
      }
      continue;
    }
    final found = _presentationViolations(path, source, sources).toList();
    if (exceptions.contains(path)) {
      if (found.isEmpty) {
        violations.add('$path: 決まりを守っているので、例外の一覧から消す');
      }
      continue;
    }
    for (final reason in found) {
      violations.add('$path: $reason');
    }
  }
  for (final path in exceptions) {
    if (!sources.containsKey(path)) {
      violations.add('$path: 例外の一覧にあるが、ファイルがない');
    }
  }
  return violations;
}

bool _isMvvmTarget(String path) =>
    _Location.of(path).layer == 'presentation' &&
    !_outOfMvvmScope.contains(path);

Iterable<String> _presentationViolations(
  String path,
  String source,
  Map<String, String> sources,
) sync* {
  if (_isPage(path)) {
    final viewModel = _viewModelOf(path);
    if (!sources.containsKey(viewModel)) {
      yield '$viewModel がない（画面ごとに ViewModel を作る）';
    }
    yield* _pageViolations(path, source);
  } else if (_isViewModel(path)) {
    yield* _viewModelViolations(path, source, sources);
  } else if (!crossScreenStateFiles.contains(path)) {
    yield* _partViolations(source);
  }
}

/// Flutter の部品（`BuildContext` を含む）のライブラリ。ViewModel は import しない。
const _flutterWidgetLibraries = [
  'package:flutter/material.dart',
  'package:flutter/widgets.dart',
  'package:flutter/cupertino.dart',
];

/// ViewModel は、ほかの ViewModel・画面・部品・go_router・文言を読まない
/// （#202 要件 13・17・20）。
///
/// 部品は、名前では見分けられないので、[_flutterWidgetLibraries] を import している
/// presentation のファイルと、`lib/core/widgets/` のファイルとして見分ける。
Iterable<String> _viewModelViolations(
  String path,
  String source,
  Map<String, String> sources,
) sync* {
  for (final uri in _directiveUris(source)) {
    final target = _resolve(path, uri);
    final reason = switch (target) {
      _
          when _flutterWidgetLibraries.contains(uri) ||
              uri.startsWith('package:go_router/') =>
        'ViewModel は BuildContext・画面の部品・go_router を使わない',
      final t? when _isViewModel(t) => 'ViewModel は、ほかの ViewModel を読まない',
      final t? when _isPage(t) => 'ViewModel は画面を読まない',
      final t?
          when t.startsWith('lib/core/widgets/') ||
              (_Location.of(t).layer == 'presentation' &&
                  _importsFlutterWidgets(sources[t])) =>
        'ViewModel は画面の部品を読まない',
      final t? when t.startsWith('lib/l10n/') => 'ViewModel は文言を持たない',
      _ => null,
    };
    if (reason != null) yield '$uri を参照している（$reason）';
  }
}

bool _importsFlutterWidgets(String? source) =>
    source != null &&
    _directiveUris(source).any(_flutterWidgetLibraries.contains);

/// `flutter_riverpod` の import のうち、部品に許すもの（`AsyncValue` を引数で受け取る）。
final _riverpodAsyncValueOnly = RegExp(
  r'''^import\s+['"]package:flutter_riverpod/flutter_riverpod\.dart['"]\s+'''
  r'show\s+AsyncValue\s*;$',
);

/// 部品のファイルは、プロバイダーを読まない。値とコールバックを引数で受け取る
/// （#202 要件 9・10）。
Iterable<String> _partViolations(String source) sync* {
  for (final directive in _directives(source)) {
    final text = directive.replaceAll(RegExp(r'\s+'), ' ');
    if (!text.contains("'package:flutter_riverpod/") &&
        !text.contains('"package:flutter_riverpod/')) {
      continue;
    }
    if (_riverpodAsyncValueOnly.hasMatch(text)) continue;
    yield '$text（部品は flutter_riverpod を import しない。AsyncValue を'
        ' 受け取るときは show AsyncValue を付ける）';
  }
}

bool _isPage(String path) => path.endsWith('_page.dart');

bool _isViewModel(String path) => path.endsWith('_view_model.dart');

/// 画面のファイル [pagePath] と同じ名前の ViewModel のファイル。
String _viewModelOf(String pagePath) =>
    pagePath.replaceFirst(RegExp(r'_page\.dart$'), '_view_model.dart');

/// 画面のファイルが読んでよいのは、自分の ViewModel だけ（#202 要件 3）。
Iterable<String> _pageViolations(String path, String source) sync* {
  for (final uri in _directiveUris(source)) {
    final target = _resolve(path, uri);
    if (target == null) continue;
    final to = _Location.of(target);
    final reason = switch (to) {
      _ when to.layer == 'data' || to.layer == 'application' =>
        '画面は ${to.layer} を読まない。ViewModel の中で読む',
      _ when to.isCore && _coreProviderFolders.contains(to.coreFolder) =>
        '画面は lib/core/${to.coreFolder}/ のプロバイダーを読まない。ViewModel の中で読む',
      _ when _routingProviderFiles.contains(target) =>
        '画面は $target のプロバイダーを読まない。ViewModel の中で読む',
      _ when _isViewModel(target) && target != _viewModelOf(path) =>
        '画面は自分のもの以外の ViewModel を読まない',
      _ when crossScreenStateFiles.contains(target) =>
        '画面は「画面をまたぐ状態」を直接読まない。ViewModel の中で読む',
      _ when target.endsWith('_providers.dart') =>
        '画面は *_providers.dart を読まない。ViewModel の中で読む',
      _ => null,
    };
    if (reason != null) yield '$uri を参照している（$reason）';
  }
}

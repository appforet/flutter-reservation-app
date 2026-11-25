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

/// import・export の URI。条件付きの import（`if (...) '...'`）の URI も含める。
Iterable<String> _directiveUris(String source) sync* {
  final directive = RegExp(r'^\s*(?:import|export)\s[^;]*;', multiLine: true);
  final quoted = RegExp('''['"]([^'"]+)['"]''');
  for (final match in directive.allMatches(source)) {
    for (final uri in quoted.allMatches(match.group(0)!)) {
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

  /// 機能の中の層。機能の外のファイルや、層に入っていないファイルなら null。
  String? get layer {
    if (!isFeature || _segments.length < 5) return null;
    final layer = _segments[3];
    return _layers.contains(layer) ? layer : null;
  }
}

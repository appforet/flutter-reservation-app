// 依存の向きの決まり（技術的な決定 24・25）と、presentation の MVVM の決まり
// （#202 テストの方針 5）を、lib/ の import を読んで確かめる（テスト方針 12）。
//
// ほかの機能の presentation から、画面の部品（widget）以外（ViewModel・画面の状態）を
// 使っていないかは、ファイルからは見分けにくいので、ここでは確かめず、レビューで見る。
// ただし、画面のファイルがほかの ViewModel を読んでいないかは、MVVM の決まりで確かめる。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'dependency_rules.dart';

void main() {
  _mvvmRules();

  group('今のコード（lib/）', () {
    test('依存の向きの決まりに違反する import がない', () {
      final sources = readLibSources(Directory('lib'));

      // 読み込みに失敗して 0 件のまま通ることがないように、数も確かめる。
      expect(sources.keys, contains('lib/main.dart'));
      expect(
        sources.keys.where((path) => path.startsWith('lib/features/')),
        isNotEmpty,
      );
      expect(findDependencyViolations(sources), isEmpty);
    });

    test('presentation の MVVM の決まりに違反する import がない', () {
      final sources = readLibSources(Directory('lib'));

      expect(
        sources.keys.where((path) => path.contains('/presentation/')),
        isNotEmpty,
      );
      expect(findPresentationViolations(sources), isEmpty);
    });

    test('生成されたファイルは読まない', () {
      final sources = readLibSources(Directory('lib'));

      expect(
        sources.keys.where(
          (path) => path.endsWith('.g.dart') || path.endsWith('.freezed.dart'),
        ),
        isEmpty,
      );
    });
  });

  group('domain が Flutter・Firebase・Riverpod を import している', () {
    for (final uri in [
      'package:flutter/foundation.dart',
      'dart:ui',
      'package:cloud_firestore/cloud_firestore.dart',
      'package:firebase_auth/firebase_auth.dart',
      'package:firebase_core/firebase_core.dart',
      'package:flutter_riverpod/flutter_riverpod.dart',
      'package:riverpod_annotation/riverpod_annotation.dart',
    ]) {
      test('$uri は違反になる', () {
        final violations = findDependencyViolations({
          'lib/features/menu/domain/menu.dart': "import '$uri';",
        });

        expect(violations, [
          contains('lib/features/menu/domain/menu.dart'),
        ]);
      });
    }

    test('freezed の注釈・dart:math・core・domain どうしは違反にならない', () {
      final violations = findDependencyViolations({
        'lib/features/reservation/domain/reservation.dart': '''
import 'dart:math' as math;

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
''',
      });

      expect(violations, isEmpty);
    });

    test('domain 以外の層は Flutter・Firebase・Riverpod を import してよい', () {
      final violations = findDependencyViolations({
        'lib/features/menu/data/menu_repository.dart': '''
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
''',
      });

      expect(violations, isEmpty);
    });
  });

  group('ある層が、上の層を import している', () {
    const layers = ['presentation', 'application', 'data', 'domain'];

    for (var from = 0; from < layers.length; from++) {
      for (var to = 0; to < layers.length; to++) {
        final fromLayer = layers[from];
        final toLayer = layers[to];
        // to が from より上（presentation に近い）なら違反。
        final violates = to < from;

        for (final toFeature in ['reservation', 'menu']) {
          final sameFeature = toFeature == 'reservation';
          test(
            '$fromLayer → ${sameFeature ? '同じ機能' : 'ほかの機能'}の $toLayer は'
            '${violates ? '違反になる' : '違反にならない'}',
            () {
              final violations = findDependencyViolations({
                'lib/features/reservation/$fromLayer/a.dart':
                    "import 'package:reservation_app/features/$toFeature/"
                    "$toLayer/b.dart';",
              });

              expect(violations, hasLength(violates ? 1 : 0));
            },
          );
        }
      }
    }

    test('相対パスの import も読む', () {
      final violations = findDependencyViolations({
        'lib/features/reservation/data/a.dart':
            "import '../application/b.dart';",
      });

      expect(violations, hasLength(1));
    });

    test('export も読む', () {
      final violations = findDependencyViolations({
        'lib/features/reservation/domain/a.dart':
            "export 'package:reservation_app/features/menu/data/b.dart';",
      });

      // export でも合うように、「参照している」と説明する。
      expect(violations, [contains('menu/data/b.dart を参照している')]);
    });

    test('条件付きの import の、if のあとの URI も読む', () {
      final violations = findDependencyViolations({
        'lib/features/reservation/domain/a.dart': '''
import 'package:reservation_app/features/reservation/domain/b.dart'
    if (dart.library.io) 'package:reservation_app/features/menu/data/c.dart';
''',
      });

      expect(violations, [contains('features/menu/data/c.dart')]);
    });
  });

  group('lib/core/ の routing 以外が、機能を import している', () {
    test('core の routing 以外から機能への import は違反になる', () {
      final violations = findDependencyViolations({
        'lib/core/widgets/a.dart':
            "import 'package:reservation_app/features/auth/domain/user_role.dart';",
      });

      expect(violations, [contains('lib/core/widgets/a.dart')]);
    });

    test('core の routing から機能への import は違反にならない', () {
      final violations = findDependencyViolations({
        'lib/core/routing/app_router.dart': '''
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
''',
      });

      expect(violations, isEmpty);
    });

    test('起動のファイル（lib/ の直下）は、すべての機能を参照してよい', () {
      final violations = findDependencyViolations({
        'lib/app_container.dart':
            "import 'package:reservation_app/features/auth/data/auth_repository.dart';",
        'lib/main.dart':
            "import 'package:reservation_app/features/home/presentation/home_page.dart';",
      });

      expect(violations, isEmpty);
    });
  });

  test('機能の中で、4 つの層のどれにも入っていないファイルは違反になる', () {
    // 層の外に置くと、上の 2 つの決まりで確かめられなくなるため。
    final violations = findDependencyViolations({
      'lib/features/reservation/helpers/a.dart': '',
    });

    expect(violations, [contains('lib/features/reservation/helpers/a.dart')]);
  });

  test('lib/features/ の直下の、機能のフォルダに入っていないファイルは違反になる', () {
    final violations = findDependencyViolations({
      'lib/features/a.dart': '',
    });

    expect(violations, [contains('lib/features/a.dart')]);
  });
}

void _mvvmRules() {
  group('MVVM の決まり（#202 テストの方針 5）', () {
    group('画面のファイル', () {
      for (final layer in ['data', 'application']) {
        test('$layer を import すると違反になる', () {
          final violations = findPresentationViolations({
            'lib/features/menu/presentation/menu_edit_page.dart':
                "import 'package:reservation_app/features/menu/$layer/a.dart';",
            'lib/features/menu/presentation/menu_edit_view_model.dart': '',
          });

          expect(violations, [contains('menu_edit_page.dart')]);
        });
      }

      for (final folder in [
        'clock',
        'environment',
        'store',
        'logging',
        'random',
        'url',
        'firebase',
      ]) {
        test('lib/core/$folder/ を import すると違反になる', () {
          final violations = findPresentationViolations({
            'lib/features/menu/presentation/menu_edit_page.dart':
                "import 'package:reservation_app/core/$folder/a.dart';",
            'lib/features/menu/presentation/menu_edit_view_model.dart': '',
          });

          expect(violations, [contains('core/$folder/a.dart')]);
        });
      }

      for (final (name, target) in [
        ('ほかの画面の ViewModel', 'menu/presentation/staff_menus_view_model.dart'),
        ('ほかの機能の ViewModel', 'home/presentation/home_view_model.dart'),
        ('画面をまたぐ状態（予約の流れ）', 'reservation/presentation/reservation_flow.dart'),
        (
          '画面をまたぐ状態（予約の確定）',
          'reservation/presentation/reservation_confirmation.dart',
        ),
        ('*_providers.dart', 'menu/presentation/menu_admin_providers.dart'),
      ]) {
        test('$name を import すると違反になる', () {
          final violations = findPresentationViolations({
            'lib/features/menu/presentation/menu_edit_page.dart':
                "import 'package:reservation_app/features/$target';",
            'lib/features/menu/presentation/menu_edit_view_model.dart': '',
          });

          expect(violations, [contains(target)]);
        });
      }

      for (final file in ['app_router.dart', 'signed_out_landing.dart']) {
        test('lib/core/routing/ のプロバイダーの $file を import すると違反になる', () {
          final violations = findPresentationViolations({
            'lib/features/menu/presentation/menu_edit_page.dart':
                "import 'package:reservation_app/core/routing/$file';",
            'lib/features/menu/presentation/menu_edit_view_model.dart': '',
          });

          expect(violations, [contains('core/routing/$file')]);
        });
      }

      test('自分の ViewModel・domain・lib/core/ の部品・ほかの部品は違反にならない', () {
        final violations = findPresentationViolations({
          'lib/features/menu/presentation/menu_edit_page.dart': '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_edit_view_model.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_placeholder.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_format.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';
''',
          'lib/features/menu/presentation/menu_edit_view_model.dart': '',
        });

        expect(violations, isEmpty);
      });

      test('同じ名前の ViewModel のファイルがなければ違反になる', () {
        final violations = findPresentationViolations({
          'lib/features/menu/presentation/menu_edit_page.dart': '',
          // 名前が違う ViewModel では足りない。
          'lib/features/menu/presentation/menu_view_model.dart': '',
        });

        expect(violations, [contains('menu_edit_view_model.dart がない')]);
      });

      test('presentation の外の画面（lib/core/ の placeholder_page.dart）は対象外', () {
        final violations = findPresentationViolations({
          'lib/core/widgets/placeholder_page.dart':
              "import 'package:reservation_app/core/clock/clock.dart';",
        });

        expect(violations, isEmpty);
      });
    });

    group('ViewModel のファイル', () {
      const viewModel =
          'lib/features/menu/presentation/menu_edit_view_model.dart';

      for (final uri in [
        'package:reservation_app/features/menu/presentation/staff_menus_view_model.dart',
        'package:reservation_app/features/home/presentation/home_view_model.dart',
        'package:flutter/material.dart',
        'package:flutter/widgets.dart',
        'package:go_router/go_router.dart',
        'package:reservation_app/l10n/gen/app_localizations.dart',
        'package:flutter/cupertino.dart',
        'package:reservation_app/features/menu/presentation/menu_edit_page.dart',
        'package:reservation_app/core/widgets/write_feedback.dart',
        'package:reservation_app/features/menu/presentation/menu_image_placeholder.dart',
      ]) {
        test('$uri を import すると違反になる', () {
          final violations = findPresentationViolations({
            viewModel: "import '$uri';",
            // 部品は、Flutter の部品を import しているファイルとして見分ける。
            'lib/features/menu/presentation/menu_image_placeholder.dart':
                "import 'package:flutter/material.dart';",
          });

          expect(violations, [contains(uri)]);
        });
      }

      test(
        'data・application・lib/core/・domain・画面をまたぐ状態・部品ではない presentation のファイル・Riverpod は違反にならない',
        () {
          final violations = findPresentationViolations({
            viewModel: '''
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/features/menu/application/a.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_admin_providers.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_format.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
''',
            // 部品ではない presentation のファイル（Flutter の部品を import しない）。
            'lib/features/menu/presentation/menu_admin_providers.dart':
                "import 'package:reservation_app/features/menu/domain/menu.dart';",
            'lib/features/reservation/presentation/reservation_format.dart':
                "import 'package:reservation_app/core/time/jst.dart';",
          });

          expect(violations, isEmpty);
        },
      );
    });

    group('部品のファイル', () {
      const part = 'lib/features/reservation/presentation/week_table.dart';

      for (final directive in [
        "import 'package:flutter_riverpod/flutter_riverpod.dart';",
        "import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncValue, WidgetRef;",
        "import 'package:flutter_riverpod/flutter_riverpod.dart' hide WidgetRef;",
        "import 'package:flutter_riverpod/misc.dart' show AsyncValue;",
        // flutter_riverpod を import しなくても、プロバイダーは作れる（#215）。
        "import 'package:riverpod_annotation/riverpod_annotation.dart';",
        "import 'package:riverpod/riverpod.dart';",
        "import 'package:riverpod/misc.dart';",
      ]) {
        test('$directive は違反になる', () {
          final violations = findPresentationViolations({part: directive});

          expect(violations, [contains('week_table.dart')]);
        });
      }

      test('presentation に残った、ViewModel ではない名前の Notifier は違反になる（#215）', () {
        const path = 'lib/features/auth/presentation/login_controller.dart';
        final violations = findPresentationViolations({
          path: r'''
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'login_controller.g.dart';

@riverpod
class LoginController extends _$LoginController {
  @override
  void build() {}
}
''',
        });

        expect(violations, [contains('login_controller.dart')]);
      });

      test(
        'presentation の *_providers.dart も、Riverpod を import すると違反になる（#215）',
        () {
          // ViewModel と画面をまたぐ状態のほかに、presentation にプロバイダーを残さない。
          final violations = findPresentationViolations({
            'lib/features/menu/presentation/menu_admin_providers.dart':
                "import 'package:riverpod_annotation/riverpod_annotation.dart';",
          });

          expect(violations, [contains('menu_admin_providers.dart')]);
        },
      );

      test('show AsyncValue だけを付けた import は違反にならない', () {
        final violations = findPresentationViolations({
          part: '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncValue;
''',
        });

        expect(violations, isEmpty);
      });

      for (final riverpod in [
        "import 'package:flutter_riverpod/flutter_riverpod.dart';",
        "import 'package:riverpod_annotation/riverpod_annotation.dart';",
      ]) {
        test('画面・ViewModel・画面をまたぐ状態は、$riverpod してよい', () {
          final violations = findPresentationViolations({
            'lib/features/menu/presentation/menu_edit_page.dart': riverpod,
            'lib/features/menu/presentation/menu_edit_view_model.dart':
                riverpod,
            'lib/features/reservation/presentation/reservation_flow.dart':
                riverpod,
            'lib/features/reservation/presentation/reservation_confirmation.dart':
                riverpod,
          });

          expect(violations, isEmpty);
        });
      }

      test('デモ用スタッフの注意書き（demo_staff_notice）は、対象外（#202 要件 11）', () {
        final violations = findPresentationViolations({
          'lib/features/auth/presentation/demo_staff_notice.dart':
              "import 'package:flutter_riverpod/flutter_riverpod.dart';",
        });

        expect(violations, isEmpty);
      });
    });
  });
}

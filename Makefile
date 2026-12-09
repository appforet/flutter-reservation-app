# 開発でよく使うコマンドをまとめたもの。`make` または `make help` で一覧を表示する。
#
# 手元での確認は、ターミナルを 2 つ使う。
#   1. make emulators   （Firebase のエミュレータを起動したままにする）
#   2. make dev         （エミュレータに接続してアプリを Chrome で起動する）

# Firebase のプロジェクト。別のプロジェクトを使うときは `make emulators FIREBASE_PROJECT=...` のように指定する。
FIREBASE_PROJECT ?= flutter-reservation-app-cfe3b
# エミュレータのデータを保存するフォルダ（.gitignore 済み）。
EMULATOR_DATA := .emulator-data
# アプリを起動する端末。例: make dev DEVICE=macos
DEVICE ?= chrome
# 開発者用のスクリプト（make seed・make staff-role）の実行先。本番に実行するときは TARGET=production を指定する
# （実行の前に、確認としてプロジェクト ID の入力を求める）。
# TARGET と ARGS は ?= にしない。?= だと、シェルや CI に残った環境変数（TARGET=production など）で、
# 引数なしの make seed が本番を向く。コマンドラインの指定（make seed TARGET=production）だけを受け付ける。
TARGET = emulator
# スクリプトに足す引数。例: make staff-role ARGS="grant --email someone@example.com"、make seed TARGET=production ARGS=--yes
# 実行先とプロジェクトは TARGET・FIREBASE_PROJECT で指定する。ARGS にも --target・--project を書くと、
# スクリプトが「2 回指定されています」のエラーで止まる。
ARGS =
# ルールとスクリプトのテストで使うプロジェクト。demo- で始まる名前は本物の Firebase に接続されず、
# 開発用のエミュレータのデータ（FIREBASE_PROJECT）とも混ざらない。
TEST_FIREBASE_PROJECT := demo-reservation-app
# テスト用のエミュレータの設定。開発用（firebase.json）とポートを分けてある。
TEST_FIREBASE_CONFIG := firebase.test.json
# 開発者用のスクリプトとルールのテスト（Node.js）のフォルダ。
FIREBASE_TOOLS_DIR := tool/firebase
# make setup-node の npm ci に足すオプション。毎日のリセット（.github/workflows/reset-demo.yml）は、
# スクリプトの依存だけを入れるため NPM_CI_FLAGS=--omit=dev を付ける（Firebase CLI とテスト用のパッケージは入らない）。
NPM_CI_FLAGS ?=
# Firebase CLI。版を package-lock.json で固定するため、tool/firebase の依存パッケージとして入れたものを使う。
# 別に入れた CLI を使うときは `make emulators FIREBASE=firebase` のように指定する。
FIREBASE_LOCAL := $(FIREBASE_TOOLS_DIR)/node_modules/.bin/firebase
FIREBASE ?= $(FIREBASE_LOCAL)
# 入れてある依存パッケージが、どの package-lock.json のものかの記録（中身のチェックサム）。
NODE_MODULES_STAMP := $(FIREBASE_TOOLS_DIR)/node_modules/.package-lock.cksum
# Firebase CLI だけを使うターゲットの前提。依存パッケージの照合だけを行う（スクリプト用の Node.js の版は確かめない。
# Flutter だけの作業をする人が、古い Node.js でも make emulators を使えるようにするため）。
# 別に入れた CLI を指定したときは、何も確かめない。
FIREBASE_CLI := $(if $(filter $(FIREBASE_LOCAL),$(FIREBASE)),node-deps)
# Flutter の版は .fvmrc で固定しているので、fvm を通して実行する。
# fvm を使わない環境では `make test FLUTTER=flutter DART=dart` のように指定する
# （CI は環境変数の FLUTTER・DART で指定している。.github/workflows/ci.yml）。
FLUTTER ?= fvm flutter
DART ?= fvm dart
# flutter test に足すオプション。例: make test TEST_FLAGS=--coverage（coverage/lcov.info にカバー率を出す）
TEST_FLAGS ?=

.DEFAULT_GOAL := help
.PHONY: help setup setup-node node-modules node-version node-deps check-firebase gen watch emulators emulators-reset seed staff-role dev run-prod analyze test typecheck-node test-rules test-firebase check check-design check-web-fonts capture-design screenshots test-integration build-web deploy-web deploy-rules preview preview-list preview-close

help: ## コマンドの一覧を表示する
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  make %-16s %s\n", $$1, $$2}'

setup: ## 初回やパッケージを変えたあとに実行する（パッケージの取得とコード生成）
	$(FLUTTER) pub get
	$(DART) run build_runner build -d

# 入れ直すと node_modules がいったん消える。エミュレータやテストが動いているときは、止めてから実行する。
# Node.js の版が古くても、ここでは止めない（Firebase CLI だけなら古い版でも動くので、make emulators は使える）。
# スクリプト・型の検査・テストは、実行のときに node-version で止まる。
setup-node: ## Firebase CLI と、開発者用のスクリプト・ルールのテスト（Node.js）の依存パッケージを入れる（エミュレータは止めておく）
	@node $(FIREBASE_TOOLS_DIR)/check_node_version.cjs \
		|| echo "（依存パッケージは入れます。Firebase CLI だけを使うコマンド（make emulators など）は、この版でも使えます）"
	npm --prefix $(FIREBASE_TOOLS_DIR) ci $(NPM_CI_FLAGS)
	@cksum < $(FIREBASE_TOOLS_DIR)/package-lock.json > $(NODE_MODULES_STAMP)

# スクリプト・型の検査・テスト（.ts を Node.js で実行するもの）の前提。Node.js の版と、依存パッケージを確かめる。
node-modules: node-version node-deps

# Node.js の版を確かめる（古い版では、あとで「.ts を実行できない」という分かりにくいエラーになる）。
node-version:
	@node $(FIREBASE_TOOLS_DIR)/check_node_version.cjs

# 入れてある依存パッケージが、今の package-lock.json のものかを確かめる（中身のチェックサムで比べる）。
# 自動では入れ直さない。入れ直しは node_modules を消すので、動いているエミュレータや、
# 別のターミナルで進んでいるインストールを壊さないよう、make setup-node を実行する人に任せる。
node-deps:
	@if [ "$$(cksum < $(FIREBASE_TOOLS_DIR)/package-lock.json)" != "$$(cat $(NODE_MODULES_STAMP) 2>/dev/null)" ]; then \
		echo "Node.js の依存パッケージが入っていないか、package-lock.json と合っていません。"; \
		echo "エミュレータを止めてから、make setup-node を実行してください。"; \
		echo "（別に入れた Firebase CLI を使うときは、make emulators FIREBASE=firebase のように指定できます）"; \
		exit 1; \
	fi

gen: ## コード生成（*.g.dart・*.freezed.dart）を 1 回実行する
	$(DART) run build_runner build -d

watch: ## ファイルの保存のたびにコード生成を実行し続ける
	$(DART) run build_runner watch -d

emulators: $(FIREBASE_CLI) ## Firebase のエミュレータ（Auth と Firestore）を起動する。終了時にデータを保存し、次回読み込む
	@if [ -f $(EMULATOR_DATA)/firebase-export-metadata.json ]; then \
		$(FIREBASE) emulators:start --only auth,firestore --project $(FIREBASE_PROJECT) --import=$(EMULATOR_DATA) --export-on-exit=$(EMULATOR_DATA); \
	else \
		$(FIREBASE) emulators:start --only auth,firestore --project $(FIREBASE_PROJECT) --export-on-exit=$(EMULATOR_DATA); \
	fi

emulators-reset: ## 保存してあるエミュレータのデータを消す（エミュレータを止めてから実行する）
	rm -rf $(EMULATOR_DATA)

# スクリプトは make から実行する。node を直接実行すると、Node.js の版と依存パッケージの確認（node-modules）を通らない。
seed: node-modules ## エミュレータを初期状態に戻す（アカウントの整理・初期データの入れ直し）。TARGET=production を付けると【本番】の全アカウントと店舗のデータを消して作り直す
	node $(FIREBASE_TOOLS_DIR)/src/seed.ts $(ARGS) --target $(TARGET) --project $(FIREBASE_PROJECT)

staff-role: node-modules ## スタッフの役割を付与・解除する。例: make staff-role ARGS="grant --email someone@example.com"（TARGET=production で【本番】）
	node $(FIREBASE_TOOLS_DIR)/src/staff_role.ts $(ARGS) --target $(TARGET) --project $(FIREBASE_PROJECT)

dev: ## エミュレータに接続してアプリを起動する（先に make emulators を実行しておく）
	$(FLUTTER) run -d $(DEVICE) --dart-define-from-file=config/dev.json

run-prod: ## 本物の Firebase に接続してアプリを起動する
	$(FLUTTER) run -d $(DEVICE)

analyze: ## 静的解析を実行する
	$(FLUTTER) analyze

test: ## テストを実行する
	$(FLUTTER) test $(TEST_FLAGS)

typecheck-node: node-modules ## 開発者用のスクリプトとルールのテスト（TypeScript）の型を検査する
	npm --prefix $(FIREBASE_TOOLS_DIR) run typecheck

# エミュレータをテスト用に起動して実行し、終わったら止める。
# ポートを開発用（firebase.json）と分けてあるので（firebase.test.json）、make emulators を起動したままでも実行できる。
test-rules: node-modules ## セキュリティルールのテストを実行する
	$(FIREBASE) emulators:exec --config $(TEST_FIREBASE_CONFIG) --only firestore --project $(TEST_FIREBASE_PROJECT) "npm --prefix $(FIREBASE_TOOLS_DIR) run test:rules"

test-firebase: node-modules ## セキュリティルールと開発者用のスクリプトのテストをまとめて実行する
	$(FIREBASE) emulators:exec --config $(TEST_FIREBASE_CONFIG) --only auth,firestore --project $(TEST_FIREBASE_PROJECT) "npm --prefix $(FIREBASE_TOOLS_DIR) test"

# E2E テスト（Web とエミュレータ、integration_test/）。先に ChromeDriver をポート 4444 で起動しておく（docs/development/development.md）。
# エミュレータを使い捨てで起動し、初期データを入れてから実行して、終わったら止める。開発用のエミュレータ
# （make emulators）とポートが同じなので、make emulators は止めてから実行する。保存してある開発用のデータ
# （.emulator-data）は読み書きしない。
# プロジェクトは開発用と同じ（FIREBASE_PROJECT）にする。アプリの接続先のプロジェクト ID（lib/firebase_options.dart）と
# 合わせるため。エミュレータだけに接続するので、本物の Firebase には書き込まない。
# make check には入れない（Node.js・Java・Chrome・ChromeDriver が要るため）。CI では integration ジョブで実行する。
# テストのファイルごとに、新しいページでアプリを起動する（ブラウザの履歴や前のテストの画面を引き継がない）。
# integration_test/ の *_test.dart を、名前の順にすべて動かす（ファイルを足したときに、ここへの書き忘れで
# 動かないままにならないように）。1 つだけ動かすときは INTEGRATION_TESTS=integration_test/browser_back_test.dart。
INTEGRATION_TESTS := $(sort $(wildcard integration_test/*_test.dart))
# プロファイルのビルドで動かすテスト（ブラウザが記録するファイルの数に収めるため。理由は各ファイルの先頭）。
INTEGRATION_PROFILE_TESTS := integration_test/fonts_test.dart
# HEADLESS=no を付けると、Chrome の窓を出して、動いている様子を見られる（既定は、窓を出さない）。
# ?= にしない（シェルに残った環境変数で、CI や手元の動かし方が変わらないように）。
HEADLESS = yes
DRIVE_HEADLESS_FLAG := $(if $(filter no,$(HEADLESS)),--no-headless,--headless)
test-integration: node-modules ## E2E テスト（Web とエミュレータ）を実行する（ChromeDriver をポート 4444 で起動し、make emulators は止めておく。HEADLESS=no で Chrome の窓を出す）
	$(FIREBASE) emulators:exec --only auth,firestore --project $(FIREBASE_PROJECT) \
		"$(MAKE) seed && for target in $(INTEGRATION_TESTS); do mode=; case \" $(INTEGRATION_PROFILE_TESTS) \" in *\" \$$target \"*) mode=--profile;; esac; $(FLUTTER) drive \$$mode --driver=test_driver/integration_test.dart --target=\$$target -d web-server $(DRIVE_HEADLESS_FLAG) --dart-define-from-file=config/dev.json || exit 1; done"

# check に新しいターゲットを足したときは、.github/workflows/ci.yml にも手順を足す（CI は gen・analyze・test を個別に呼んでいる。gen は .github/actions/setup-flutter の中）。
check: gen analyze test ## コード生成・静的解析・テストをまとめて実行する（PR を出す前に。ルールやスクリプトを変えたときは check-firebase も）

# Node.js だけを使う（Flutter や依存パッケージは不要）。make check には入れない（Flutter だけの作業に Node.js を求めないため）。
check-design: ## 画面のデザイン案と画面遷移図（docs/2-basic-design/client/・docs/2-basic-design/screen-flow.md）の生成結果が元データと一致しているか確かめる（CI の check ジョブでも実行する）
	node tool/design_preview/build.mjs --check

# Node.js だけを使う。先に make build-web でビルドしておく（build/web を読む）。
check-web-fonts: ## ビルドした Web 版（build/web）が、起動のときにフォントを外のサーバーから読まない形になっているか確かめる（CI の check ジョブでも実行する）
	node tool/fonts/check_web_build.mjs

# Google Chrome とネットの接続が要るので、CI では実行しない（check-design は、画像がそろっているかだけを見る）。
capture-design: ## 画面遷移図の画像（docs/2-basic-design/screen-flow/ の PNG）を、ヘッドレスの Chrome で撮り直す（先に node tool/design_preview/build.mjs で生成する）
	node tool/design_preview/capture.mjs

# 画像は Mac で撮る（Linux では文字の描かれ方が違う）。画面の確かめではないので、make test・CI には入れない。
screenshots: ## README のスクリーンショット（docs/screenshots/ の PNG）を、テストの偽物のデータで撮り直す
	$(FLUTTER) test --update-goldens tool/screenshots/readme_screenshots_test.dart

check-firebase: typecheck-node test-firebase ## ルールと開発者用のスクリプトの型の検査・テストをまとめて実行する（CI の firebase ジョブと同じ）

# main を取り込んだあとにコード生成を忘れると、生成ファイル（*.g.dart・*.freezed.dart）が足りずに
# ビルドが失敗するので、先にパッケージの取得とコード生成を行う。言葉のファイル（lib/l10n/gen/）は、
# flutter build が自分で生成し直す。
# 本番に公開するビルド（deploy-web）にも使うので、パッケージの取得は CI と同じく --enforce-lockfile にする。
# pubspec.lock と pubspec.yaml が食い違っていたら、黙って解決し直さず（ロックと違う版で公開せず）に止まる。
build-web: ## 本物の Firebase に接続する Web 版をビルドする（build/web）。先にパッケージの取得（ロックどおり）とコード生成を行う
	$(FLUTTER) pub get --enforce-lockfile
	$(DART) run build_runner build -d
	$(FLUTTER) build web

# 本番への反映は、開発者が手元で実行する（CI からは実行しない）。
# `firebase deploy` に --only を付けないと、Web 版・ルール・インデックスがまとめて反映されるので、
# 対象を絞ったコマンドをここに固定する。
deploy-web: $(FIREBASE_CLI) build-web ## 【本番】Web 版をビルドして、公開中のデモを置き換える（ルールとインデックスは反映しない）
	$(FIREBASE) deploy --only hosting --project $(FIREBASE_PROJECT)

deploy-rules: $(FIREBASE_CLI) ## 【本番】Firestore のセキュリティルールとインデックスを反映する（Web 版は公開しない）
	$(FIREBASE) deploy --only firestore --project $(FIREBASE_PROJECT)

preview: $(FIREBASE_CLI) build-web ## Web 版を Hosting のプレビュー用 URL（7 日間有効）に公開する。公開中のデモは置き換えない
	$(FIREBASE) hosting:channel:deploy preview --expires 7d --project $(FIREBASE_PROJECT)

preview-list: $(FIREBASE_CLI) ## 公開中のプレビュー用 URL と有効期限の一覧を表示する
	$(FIREBASE) hosting:channel:list --project $(FIREBASE_PROJECT)

preview-close: $(FIREBASE_CLI) ## プレビュー用 URL を期限前に閉じる（確認のあと削除する。公開中のデモには影響しない）
	$(FIREBASE) hosting:channel:delete preview --project $(FIREBASE_PROJECT)

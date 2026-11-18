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
# ルールとスクリプトのテストで使うプロジェクト。demo- で始まる名前は本物の Firebase に接続されず、
# 開発用のエミュレータのデータ（FIREBASE_PROJECT）とも混ざらない。
TEST_FIREBASE_PROJECT := demo-reservation-app
# 開発者用のスクリプトとルールのテスト（Node.js）のフォルダ。
FIREBASE_TOOLS_DIR := tool/firebase
# Firebase CLI。版を package-lock.json で固定するため、tool/firebase の依存パッケージとして入れたものを使う
# （make setup か make setup-node で入る）。別に入れた CLI を使うときは `make emulators FIREBASE=firebase` のように指定する。
FIREBASE ?= $(FIREBASE_TOOLS_DIR)/node_modules/.bin/firebase
# npm がインストールのたびに書くファイル。package-lock.json より古ければ、依存パッケージを入れ直す。
NODE_MODULES_STAMP := $(FIREBASE_TOOLS_DIR)/node_modules/.package-lock.json
# Flutter の版は .fvmrc で固定しているので、fvm を通して実行する。
# fvm を使わない環境では `make test FLUTTER=flutter DART=dart` のように指定する
# （CI は環境変数の FLUTTER・DART で指定している。.github/workflows/ci.yml）。
FLUTTER ?= fvm flutter
DART ?= fvm dart
# flutter test に足すオプション。例: make test TEST_FLAGS=--coverage（coverage/lcov.info にカバー率を出す）
TEST_FLAGS ?=

.DEFAULT_GOAL := help
.PHONY: help setup setup-node gen watch emulators emulators-reset seed dev run-prod analyze test typecheck-node test-rules test-firebase check build-web preview preview-list preview-close

help: ## コマンドの一覧を表示する
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  make %-16s %s\n", $$1, $$2}'

# emulators・preview などが使う Firebase CLI も入るよう、Node.js の依存パッケージを先に入れる。
# 入れ直すのは、まだ入っていないときと、package-lock.json が変わったときだけ（下の $(NODE_MODULES_STAMP)）。
setup: $(NODE_MODULES_STAMP) ## 初回やパッケージを変えたあとに実行する（パッケージの取得・コード生成・Node.js の依存パッケージ）
	$(FLUTTER) pub get
	$(DART) run build_runner build -d

setup-node: ## Firebase CLI と、開発者用のスクリプト・ルールのテスト（Node.js）の依存パッケージを入れ直す
	npm --prefix $(FIREBASE_TOOLS_DIR) ci
	@touch $(NODE_MODULES_STAMP)

$(NODE_MODULES_STAMP): $(FIREBASE_TOOLS_DIR)/package-lock.json
	npm --prefix $(FIREBASE_TOOLS_DIR) ci
	@touch $@

gen: ## コード生成（*.g.dart・*.freezed.dart）を 1 回実行する
	$(DART) run build_runner build -d

watch: ## ファイルの保存のたびにコード生成を実行し続ける
	$(DART) run build_runner watch -d

emulators: ## Firebase のエミュレータ（Auth と Firestore）を起動する。終了時にデータを保存し、次回読み込む
	@if [ -f $(EMULATOR_DATA)/firebase-export-metadata.json ]; then \
		$(FIREBASE) emulators:start --only auth,firestore --project $(FIREBASE_PROJECT) --import=$(EMULATOR_DATA) --export-on-exit=$(EMULATOR_DATA); \
	else \
		$(FIREBASE) emulators:start --only auth,firestore --project $(FIREBASE_PROJECT) --export-on-exit=$(EMULATOR_DATA); \
	fi

emulators-reset: ## 保存してあるエミュレータのデータを消す（エミュレータを止めてから実行する）
	rm -rf $(EMULATOR_DATA)

seed: ## 起動中のエミュレータを初期状態に戻す（アカウントの整理・初期データとサンプル予約の入れ直し）
	node $(FIREBASE_TOOLS_DIR)/src/seed.ts --target emulator --project $(FIREBASE_PROJECT)

dev: ## エミュレータに接続してアプリを起動する（先に make emulators を実行しておく）
	$(FLUTTER) run -d $(DEVICE) --dart-define-from-file=config/dev.json

run-prod: ## 本物の Firebase に接続してアプリを起動する
	$(FLUTTER) run -d $(DEVICE)

analyze: ## 静的解析を実行する
	$(FLUTTER) analyze

test: ## テストを実行する
	$(FLUTTER) test $(TEST_FLAGS)

typecheck-node: ## 開発者用のスクリプトとルールのテスト（TypeScript）の型を検査する
	npm --prefix $(FIREBASE_TOOLS_DIR) run typecheck

# エミュレータをテスト用に起動して実行し、終わったら止める。make emulators を起動したままだとポートが重なって失敗する。
test-rules: ## セキュリティルールのテストを実行する（make emulators は止めておく）
	$(FIREBASE) emulators:exec --only firestore --project $(TEST_FIREBASE_PROJECT) "npm --prefix $(FIREBASE_TOOLS_DIR) run test:rules"

test-firebase: ## セキュリティルールと開発者用のスクリプトのテストをまとめて実行する（make emulators は止めておく）
	$(FIREBASE) emulators:exec --only auth,firestore --project $(TEST_FIREBASE_PROJECT) "npm --prefix $(FIREBASE_TOOLS_DIR) test"

# check に新しいターゲットを足したときは、.github/workflows/ci.yml にも手順を足す（CI は gen・analyze・test を個別に呼んでいる）。
check: gen analyze test ## コード生成・静的解析・テストをまとめて実行する（PR を出す前に）

build-web: ## 本物の Firebase に接続する Web 版をビルドする（build/web）
	$(FLUTTER) build web

preview: build-web ## Web 版を Hosting のプレビュー用 URL（7 日間有効）に公開する。公開中のデモは置き換えない
	$(FIREBASE) hosting:channel:deploy preview --expires 7d --project $(FIREBASE_PROJECT)

preview-list: ## 公開中のプレビュー用 URL と有効期限の一覧を表示する
	$(FIREBASE) hosting:channel:list --project $(FIREBASE_PROJECT)

preview-close: ## プレビュー用 URL を期限前に閉じる（確認のあと削除する。公開中のデモには影響しない）
	$(FIREBASE) hosting:channel:delete preview --project $(FIREBASE_PROJECT)

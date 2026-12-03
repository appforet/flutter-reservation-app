# セキュリティポリシー

このリポジトリは、架空の整体院の予約アプリを題材にしたポートフォリオです。公開デモ（Web 版）も、本物のお店の予約には使っていません。

## 弱点を見つけたときの知らせ方

公開の Issue や PR には書かず、このリポジトリの **Security** タブの **Report a vulnerability** から、非公開で知らせてください（GitHub の非公開の報告）。

次のことを書いていただけると、確かめやすくなります。

- どこに問題があるか（ファイル・画面・API など）
- 再現の手順
- 起こりうる影響

1 人で運営しているので、返事や修正に時間がかかることがあります。

## 対象

- `main` ブランチのコード（アプリ・Firestore のセキュリティルール・開発者用のスクリプト・GitHub Actions のワークフロー）
- 公開デモ: https://flutter-reservation-app-cfe3b.web.app/

## 弱点として扱わないもの

次のものは、わざと公開しています。理由は [docs/development/tradeoffs.md](docs/development/tradeoffs.md) に書いています。

- `lib/firebase_options.dart` などに入っている Firebase の API キーとプロジェクト ID（[説明](docs/development/tradeoffs.md#firebase_optionsdart)）
- 「スタッフとして試す」で使う、デモ用スタッフアカウントのメールアドレスとパスワード（[説明](docs/development/tradeoffs.md#デモ用スタッフアカウントの値)）

公開デモのデータ（アカウント・予約・設定）は、毎日初期状態に戻ります。デモ用スタッフアカウントで設定やパスワードを変えられることは、想定のうえで割り切っています（[割り切った点](docs/development/tradeoffs.md#2-割り切った点)）。

公開デモへの負荷試験や、大量のリクエストを送ることはやめてください。

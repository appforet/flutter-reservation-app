<!-- 生成ファイル: tool/design_preview/build.mjs が docs/design/ と画面のつながりの定義（SCREEN_FLOW）から作成。直接編集しないこと。画像は tool/design_preview/capture.mjs で撮り直す。 -->

# 画面遷移図

お客さんとスタッフが、どのボタンを押してどの画面へ進むかを、画面のデザイン案で示します。
画面はデザイン案で、実際のアプリと細かい点が違うことがあります。

- 図の画像は、[web/client/screen-flow.html](../web/client/screen-flow.html)（ブラウザで見る版）を撮ったものです。
- 「つながり」の図（Mermaid）と「手順で見る」は、画像と同じ定義から作っているので、文字で追えます。
- 直し方は、[README の「デザインを更新する手順」](../README.md#デザインを更新する手順)を見てください。

## お客さんの画面のつながり

![お客さんの画面のつながりの図](screen-flow/customer.png)

### つながり

```mermaid
flowchart LR
  Welcome["ようこそ"]
  Login["ログイン"]
  Home["ホーム"]
  BookMenu["メニュー選択"]
  BookDate["日時選択"]
  BookConfirm["内容の確認"]
  BookDone["完了"]
  ReservationDetail["予約詳細"]
  ShopInfo["お店"]
  MyPage["マイページ"]
  ProfileEdit["プロフィール編集"]
  Welcome -->|"「ログイン」"| Login
  Login -->|"「お客さんとして試す」"| Home
  Home -->|"下のタブの「予約する」を押す"| BookMenu
  BookMenu -->|"メニューを選んで「日時を選ぶ」を押す"| BookDate
  BookDate -->|"空いている時間（◎）を選んで「確認画面へ」を押す"| BookConfirm
  BookConfirm -->|"「予約を確定する」"| BookDone
  BookDone -->|"「ホームに戻る」"| Home
  Home -->|"メニューのカードを押す"| BookDate
  Home -->|"「予約する」・今日の空き時間・メニューの「一覧」を押す"| BookMenu
  Home -->|"「予約内容を確認」"| ReservationDetail
  Home -->|"「お店の情報・アクセス」を押す"| ShopInfo
  Home -->|"下のタブの「お店」を押す"| ShopInfo
  ShopInfo -->|"「予約する」"| BookMenu
  Home -->|"下のタブの「マイページ」を押す"| MyPage
  MyPage -->|"予約を押す"| ReservationDetail
  MyPage -->|"「プロフィール編集」を押す"| ProfileEdit
  ProfileEdit -->|"「保存する」"| MyPage
```

### 画面

<table>
<tr>
<td valign="top" align="center">ようこそ<br><img src="screen-flow/screens/Welcome.png" alt="ようこその画面" width="180"></td>
<td valign="top" align="center">ログイン<br><img src="screen-flow/screens/Login.png" alt="ログインの画面" width="180"></td>
<td valign="top" align="center">ホーム<br><img src="screen-flow/screens/Home.png" alt="ホームの画面" width="180"></td>
<td valign="top" align="center">メニュー選択<br><img src="screen-flow/screens/BookMenu.png" alt="メニュー選択の画面" width="180"></td>
</tr>
<tr>
<td valign="top" align="center">日時選択<br><img src="screen-flow/screens/BookDate.png" alt="日時選択の画面" width="180"></td>
<td valign="top" align="center">内容の確認<br><img src="screen-flow/screens/BookConfirm.png" alt="内容の確認の画面" width="180"></td>
<td valign="top" align="center">完了<br><img src="screen-flow/screens/BookDone.png" alt="完了の画面" width="180"></td>
<td valign="top" align="center">予約詳細<br><img src="screen-flow/screens/ReservationDetail.png" alt="予約詳細の画面" width="180"></td>
</tr>
<tr>
<td valign="top" align="center">お店<br><img src="screen-flow/screens/ShopInfo.png" alt="お店の画面" width="180"></td>
<td valign="top" align="center">マイページ<br><img src="screen-flow/screens/MyPage.png" alt="マイページの画面" width="180"></td>
<td valign="top" align="center">プロフィール編集<br><img src="screen-flow/screens/ProfileEdit.png" alt="プロフィール編集の画面" width="180"></td>
</tr>
</table>

### 手順で見る

1. ようこその画面で、「ログイン」を押す → ログイン
2. ログインの画面で、「お客さんとして試す」を押す → ホーム
3. ホームの画面で、下のタブの「予約する」を押す → メニュー選択
4. メニュー選択の画面で、メニューを選んで「日時を選ぶ」を押す → 日時選択
5. 日時選択の画面で、空いている時間（◎）を選んで「確認画面へ」を押す → 内容の確認
6. 内容の確認の画面で、「予約を確定する」を押す → 完了
7. 完了の画面で、「ホームに戻る」を押す → ホーム
8. ホームの画面で、メニューのカードを押す → 日時選択
9. ホームの画面で、「予約する」・今日の空き時間・メニューの「一覧」を押す → メニュー選択
10. ホームの画面で、「予約内容を確認」を押す → 予約詳細
11. ホームの画面で、「お店の情報・アクセス」を押す → お店
12. ホームの画面で、下のタブの「お店」を押す → お店
13. お店の画面で、「予約する」を押す → メニュー選択
14. ホームの画面で、下のタブの「マイページ」を押す → マイページ
15. マイページの画面で、予約を押す → 予約詳細
16. マイページの画面で、「プロフィール編集」を押す → プロフィール編集
17. プロフィール編集の画面で、「保存する」を押す → マイページ

### 補足

- ホームのメニューを押すと、メニュー選択を飛ばして、そのメニューの日時選択が開きます。日時選択で「戻る」を押すと、メニュー選択に戻ります。
- ホームの「今日の空き時間」には、メニューを選ばずに数えた今日の空きの時刻が出ます。時刻と「すべて見る」はメニュー選択に進みます（日時選択はメニューを選んでから開くため）。
- 完了の画面からは、ホームに戻ることも、下のタブの「予約する」から続けて次の予約をすることもできます。
- 下のタブ（「ホーム」「予約する」「お店」「マイページ」）で、いつでも行き来できます。
- お店では、営業時間・定休日・電話番号を見られます。「電話する」でお店に電話をかけ、「予約する」でメニュー選択に進みます。
- お客さんはスタッフの画面を開けず、スタッフはお客さんの画面を開けません。
- マイページの予約を押すと、予約詳細が開きます。予約詳細で予約をキャンセルするときは、確認の表示が出ます（画面は移動しないので、矢印にはしていません）。
- マイページの「プロフィール編集」で、お名前・フリガナ・電話番号・生年月日・お身体についてを直せます。「保存する」でマイページに戻り、直したお名前がすぐに出ます。保存せずに戻ろうとしたときは、確認の表示が出ます（画面は移動しないので、矢印にはしていません）。
- ログアウトは、マイページの下にあります。ログアウトすると、ようこそに戻ります。

## スタッフの画面のつながり

![スタッフの画面のつながりの図](screen-flow/staff.png)

### つながり

```mermaid
flowchart LR
  Welcome["ようこそ"]
  Login["ログイン"]
  AdminDashboard["管理者のホーム"]
  AdminReservations["スタッフの予約一覧"]
  AdminSchedule["営業時間・予約枠"]
  AdminMenu["メニュー管理"]
  AdminMenuEdit["メニュー登録"]
  Welcome -->|"「ログイン」"| Login
  Login -->|"「スタッフとして試す」"| AdminDashboard
  AdminDashboard -->|"「予約一覧」か、下のタブの「予約」を押す"| AdminReservations
  AdminDashboard -->|"「営業時間・予約枠」か、下のタブの「店舗」を押す"| AdminSchedule
  AdminDashboard -->|"「メニューを登録」か、下のタブの「メニュー」を押す"| AdminMenu
  AdminMenu -->|"メニューを選ぶか、「新しいメニューを登録」を押す"| AdminMenuEdit
```

### 画面

<table>
<tr>
<td valign="top" align="center">ようこそ<br><img src="screen-flow/screens/Welcome.png" alt="ようこその画面" width="180"></td>
<td valign="top" align="center">ログイン<br><img src="screen-flow/screens/Login.png" alt="ログインの画面" width="180"></td>
<td valign="top" align="center">管理者のホーム<br><img src="screen-flow/screens/AdminDashboard.png" alt="管理者のホームの画面" width="180"></td>
<td valign="top" align="center">スタッフの予約一覧<br><img src="screen-flow/screens/AdminReservations.png" alt="スタッフの予約一覧の画面" width="180"></td>
</tr>
<tr>
<td valign="top" align="center">営業時間・予約枠<br><img src="screen-flow/screens/AdminSchedule.png" alt="営業時間・予約枠の画面" width="180"></td>
<td valign="top" align="center">メニュー管理<br><img src="screen-flow/screens/AdminMenu.png" alt="メニュー管理の画面" width="180"></td>
<td valign="top" align="center">メニュー登録<br><img src="screen-flow/screens/AdminMenuEdit.png" alt="メニュー登録の画面" width="180"></td>
</tr>
</table>

### 手順で見る

1. ようこその画面で、「ログイン」を押す → ログイン
2. ログインの画面で、「スタッフとして試す」を押す → 管理者のホーム
3. 管理者のホームの画面で、「予約一覧」か、下のタブの「予約」を押す → スタッフの予約一覧
4. 管理者のホームの画面で、「営業時間・予約枠」か、下のタブの「店舗」を押す → 営業時間・予約枠
5. 管理者のホームの画面で、「メニューを登録」か、下のタブの「メニュー」を押す → メニュー管理
6. メニュー管理の画面で、メニューを選ぶか、「新しいメニューを登録」を押す → メニュー登録

### 補足

- スタッフとしてログインすると、管理者のホームが開きます。本日・今週の予約の件数、本日の空きの枠数、本日のスケジュールを見られます。
- 下のタブ（「ホーム」「予約」「メニュー」「店舗」）で、いつでも行き来できます。「店舗」のタブでは、営業時間・予約枠が開きます。
- 図の画面はデザイン案なので、営業時間・予約枠とメニュー登録には下のタブがありません。アプリでは、これらの画面でも下のタブが出ます。
- 営業時間・予約枠の「戻る」で、管理者のホームに戻ります。
- ログアウトは、管理者のホームの右上にあります。ログアウトすると、ようこそに戻ります。
- スタッフはお客さんの画面を開けず、お客さんはスタッフの画面を開けません。

## ログインしていない人の画面のつながり

![ログインしていない人の画面のつながりの図](screen-flow/signup.png)

### つながり

```mermaid
flowchart LR
  Welcome["ようこそ"]
  SignUp["アカウント登録"]
  Home["ホーム"]
  Login["ログイン"]
  ShopInfo["お店"]
  Welcome -->|"「アカウントを作成」"| SignUp
  SignUp -->|"「お客さんとして試す」"| Home
  Welcome -->|"「ログイン」"| Login
  Login -->|"「新規登録」"| SignUp
  Welcome -->|"「登録せずにお店の情報を見る」"| ShopInfo
  ShopInfo -->|"「予約する」"| Login
```

### 画面

<table>
<tr>
<td valign="top" align="center">ようこそ<br><img src="screen-flow/screens/Welcome.png" alt="ようこその画面" width="180"></td>
<td valign="top" align="center">アカウント登録<br><img src="screen-flow/screens/SignUp.png" alt="アカウント登録の画面" width="180"></td>
<td valign="top" align="center">ホーム<br><img src="screen-flow/screens/Home.png" alt="ホームの画面" width="180"></td>
<td valign="top" align="center">ログイン<br><img src="screen-flow/screens/Login.png" alt="ログインの画面" width="180"></td>
</tr>
<tr>
<td valign="top" align="center">お店（下のタブなし）<br><img src="screen-flow/screens/ShopInfo-notabs.png" alt="お店（下のタブなし）の画面" width="180"></td>
</tr>
</table>

### 手順で見る

1. ようこその画面で、「アカウントを作成」を押す → アカウント登録
2. アカウント登録の画面で、「お客さんとして試す」を押す → ホーム
3. ようこその画面で、「ログイン」を押す → ログイン
4. ログインの画面で、「新規登録」を押す → アカウント登録
5. ようこその画面で、「登録せずにお店の情報を見る」を押す → お店
6. お店の画面で、「予約する」を押す → ログイン

### 補足

- アプリを開くと、ようこそが開きます。ログインしていない人がほかの画面の URL を開いたときも、ようこそに移ります。
- 「登録せずにお店の情報を見る」で、ログインしなくても、お店の営業時間・定休日・電話番号を見られます。下のタブはなく、「戻る」でようこそに戻ります。「電話する」はログインしなくても使え、「予約する」はログイン画面に進みます。
- ログイン画面とアカウント登録の画面の「戻る」で、ようこそに戻ります。
- 公開デモでは、アカウント登録の画面で入力はできますが、「登録する」は押せません。その下の「お客さんとして試す」から、ログイン画面と同じお客さんのお試しで入れます。
- 開発環境（Firebase のエミュレータに接続したもの）では、「登録する」で登録でき、そのままホームに進みます。
- ログイン画面の「Appleでサインイン」「Googleでログイン」は準備中で、押すと「準備中です」と出ます（画面は移動しないので、矢印にはしていません）。

## 載せていないデザイン案

| デザイン案 | 理由 |
| --- | --- |
| Main | 起動中に一瞬だけ出る画面で、ボタンで移る先ではないため |
| PasswordReset | 今のアプリにはない画面のため |
| Notifications | 今のアプリにはない画面のため |
| Settings | 今のアプリにはない画面のため |
| AdminShopEdit | 今のアプリにはない画面のため |
| AdminNotice | 今のアプリにはない画面のため |
| ColorPatterns | 画面ではなく、配色の候補の一覧のため |
| AppIcon | 画面ではなく、アプリのアイコンとロゴの案のため |
| DialogsUser | 画面ではなく、お客様の画面で出すダイアログの一覧のため |
| DialogsAdmin | 画面ではなく、管理者の画面で出すダイアログの一覧のため |
| SheetsToasts | 画面ではなく、ボトムシート・トースト・バナーの一覧のため |

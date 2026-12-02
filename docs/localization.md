# 日本語・英語のローカライズ

日本語を開発言語とし、英語は米国式を使います。iOSの優先言語とアプリ別の言語設定に従い、対応言語がない場合は日本語に戻ります。画面や処理は両言語で共有します。

## 文言の追加・修正

- iOS・iPadOSの標準機能を使います。共通UIには `Takupoke/Localizable.xcstrings`、アプリ名とOSの権限説明には `Takupoke/InfoPlist.xcstrings` を使用します。権限説明が必要な機能を追加するときは、対応する `Info.plist` のキーも更新します。
- SwiftUIリテラルには `LocalizedStringKey` を使う標準の初期化子を使います。動的な日本語の既定文言、UIKit、通知、画面用エラーには `String(localized:)`、遅延解決するリソースには `LocalizedStringResource` を使います。翻訳カタログの日本語・英語と文脈コメントを同じ変更で更新します。
- 変数を含む文言は文章全体を翻訳キーにします。語句を連結せず、引数をプレースホルダーに渡して翻訳側で並べ替えられるようにします。件数・日数にはString Catalogの複数形を使います。
- 科目・教員・教室・クラス識別子・学校行事名・備考・学校資料・配信されたリンクや分類・利用者の入力・外部サイトの本文は原文を渡します。固定の案内に埋め込む場合は値をプレースホルダーの引数にします。診断・API・保存形式・解析条件には翻訳済みの文字列を使わず、型や識別子で状態を判定します。
- 日付・曜日はApple標準のロケール書式を使い、時間割時刻は24時間表記、学校の日付と日付判定はAsia/Tokyoを維持します。
- タブ、タイトル、ボタン、メニュー、短い状態にはTitle Case、説明やエラー本文にはSentence caseを使います。処理中の状態は `…` で終えます。短いラベルやボタンの末尾にピリオドを付けません。既存の日本語の意味を保ち、英語の単複と動詞の選択を確認します。

## 配布前の確認

[ローカライズCI](../.github/workflows/ios-localization.yml)はSwiftの表示経路、日英カタログと配布アプリのリソースを照合し、架空データで各言語の実画面・復旧操作を確認します。配布の実行では `Localization checks` が両言語の検査完了を確認します。

- 同じ候補を日本語・英語・非対応言語で起動し、システムが選んだ言語、アプリ別言語の変更、OSに表示される名称を確認します。
- 通常画面、設定、エラー・復旧、ダイアログ、空状態、進行中の表示、操作付き通知を両言語で確認します。完全に架空の入力を用い、両言語の全画面と再現可能なエラー状態の撮影・直接レビューを記録します。
- iPhoneの複数サイズ、iPadの対象方向、Dynamic Type、VoiceOver、Xcodeの疑似言語で文言の切れ・重なり・折り返しと操作を確認します。時間割のグリッド、結合、スクロールにも同じ機能検査を行います。
- 通知は1件・複数件、バックグラウンド更新、言語変更前の未配信通知の再設定と重複防止を確認します。同じ資料の解析結果・保存データ・時間割変更結果が表示言語を切り替えても同じであることを確認します。
- 実施環境、コミット、撮影と結果を[検証記録](verification.md)に記載します。[配布手順](distribution.md)と[画面の公開判定](ui-warning-evidence.md#公開判定)も適用します。

## 英語統一用語集

### 基本画面・機能

| 日本語 | 英語 |
|---|---|
| たくポケ | Takupoke |
| ホーム | Home |
| 一覧 | Links |
| 時間割 | Timetable |
| 設定 | Settings |
| 初期設定 | Setup |
| 通知 | Notifications |
| アカウント | Account |
| データ | Data |
| 名称データ | Name Data |
| 名称対応表 | Name Mappings |
| ステータス | Status |
| 学校行事 | School Events |
| カウントダウン | Countdown |
| メインカラー | Main Color |
| デフォルトのブラウザ | Default Browser |
| 使い方 | Help |
| このアプリについて | About |
| 利用規約 | Terms of Use |
| プライバシーポリシー | Privacy Policy |
| オープンソースライセンス | Open Source Licenses |

### 時間割・学校関連

| 日本語 | 英語 |
|---|---|
| 通常時間割 | Regular Timetable |
| 試験時間割 | Exam Timetable |
| 試験返却時間割 | Exam Return Timetable |
| 時間割変更 | Timetable Changes |
| 時間割ファイル | Timetable Files |
| 通常 | Regular |
| 変更込み | With Changes |
| 変更 | Changed |
| 休講 | Canceled |
| 補講 | Make-up Lesson |
| 教室変更 | Room Change |
| 授業 | Lesson |
| 科目 | Subject |
| 教員 | Teacher |
| 教室 | Room |
| 時限 | Period |
| 授業時刻 | Lesson Times |
| クラス | Class |
| 学科 | Department |
| 学年 | Year |
| 専攻科 | Advanced Course |
| 留学生 | International Students |
| 留学生向けの授業も表示 | Also Show Lessons for International Students |
| 対象クラス | Target Classes |
| 表示クラス | Displayed Classes |
| 備考 | Notes |
| 変更理由 | Reason for Change |
| 変更前 | Before |
| 変更後 | After |
| 今日 | Today |
| 今週 | This Week |
| 前の週 | Previous Week |
| 次の週 | Next Week |
| 週を選ぶ | Select Week |

### 操作関連

| 日本語 | 英語 |
|---|---|
| 確認 | Check |
| 取得 | Download |
| 更新 | Update |
| 再読み込み | Reload |
| 解析 | Analyze |
| 再解析 | Reanalyze |
| 保存 | Save |
| 削除 | Delete |
| 選択 | Select |
| 適用 | Apply |
| 編集 | Edit |
| 追加 | Add |
| 再試行 | Retry |
| 閉じる | Close |
| 完了 | Done |
| キャンセル | Cancel |
| 次へ | Next |
| 戻る | Back |
| 続ける | Continue |
| 詳細 | Details |
| 非表示 | Hide |
| 再表示 | Show |
| 検索 | Search |
| 認証 | Authenticate |
| サインイン | Sign In |
| サインアウト | Sign Out |
| 更新を確認 | Check for Updates |
| ファイルを選択 | Select File |
| すべて選択 | Select All |
| すべて解除 | Deselect All |

### ステータス関連

| 日本語 | 英語 |
|---|---|
| 読み込み中 | Loading… |
| 取得中 | Downloading… |
| 確認中 | Checking… |
| 解析中 | Analyzing… |
| 更新中 | Updating… |
| 保存中 | Saving… |
| 検索中 | Searching… |
| 未取得 | Not Downloaded |
| 未確認 | Not Checked |
| 未解析 | Not Analyzed |
| 未選択 | Not Selected |
| 未公開 | Not Published |
| 未反映 | Not Applied |
| 更新あり | Update Available |
| 更新待ち | Awaiting Update |
| 更新確認済み（最新版確認済み） | Up to Date |
| 確認済み | Checked |
| 保存済み | Saved |
| 要確認 | Needs Attention |
| 確認待ち | Pending Review |
| 利用不可 | Unavailable |

### 用語の統一規則

同一の概念に対して複数の英単語を使用しない。

| 概念 | 統一する用語 | 同じ意味では使用しない用語 |
|---|---|---|
| 時間割 | Timetable | Schedule |
| 試験 | Exam | Test、Examination |
| 試験返却 | Exam Return | Exam Paper Return |
| 授業 | Lesson | Class、Lecture |
| 所属クラス | Class | Lesson、Group |
| 科目 | Subject | Course |
| 教員 | Teacher | Instructor、Lecturer |
| 教室 | Room | Classroom |
| 時限 | Period | Slot |
| 学校行事 | School Events | School Activities |
| 取得 | Download | Fetch、Retrieve |
| 解析 | Analyze | Analyse |
| 再試行 | Retry | Try Again |
| 色 | Color | Colour |

異なる概念に対してまで、機械的に単語を置換しない。

用語集をリポジトリ内に保存し、今後の機能追加・UI変更でも必ず使用する。

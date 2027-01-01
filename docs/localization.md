# 日本語・英語のローカライズ

日本語を開発言語とし、英語は米国式を使います。iOSの優先言語とアプリ別の言語設定に従い、対応言語がない場合は日本語に戻ります。画面や処理は両言語で共有します。

## 文言の追加・修正

- iOS・iPadOSの標準機能を使います。共通UIには `Takupoke/Localizable.xcstrings`、アプリ名とOSの権限説明には `Takupoke/InfoPlist.xcstrings` を使用します。権限説明が必要な機能を追加するときは、対応する `Info.plist` のキーも更新します。
- SwiftUIリテラルには `LocalizedStringKey` を使う標準の初期化子を使います。動的な日本語の既定文言、UIKit、通知、画面用エラーには `String(localized:)`、遅延解決するリソースには `LocalizedStringResource` を使います。翻訳カタログの日本語・英語と文脈コメントを同じ変更で更新します。
- 変数を含む文言は文章全体を翻訳キーにします。語句を連結せず、引数をプレースホルダーに渡して翻訳側で並べ替えられるようにします。件数・日数にはString Catalogの複数形を使います。
- 科目・教員・教室・クラス識別子・学校行事名・備考・学校資料・配信されたリンクや分類・利用者の入力・外部サイトの本文は原文を渡します。固定の案内に埋め込む場合は値をプレースホルダーの引数にします。診断・API・保存形式・解析条件には翻訳済みの文字列を使わず、型や識別子で状態を判定します。
- 日付・時刻は下の「日時の表記」に従い、`JapaneseDateDisplay` の共通書式だけを使います。学校の日付と日付判定はAsia/Tokyoを維持します。
- タブ、タイトル、ボタン、メニュー、短い状態にはTitle Case、説明やエラー本文にはSentence caseを使います。処理中の状態は `…` で終えます。短いラベルやボタンの末尾にピリオドを付けません。既存の日本語の意味を保ち、英語の単複と動詞の選択を確認します。

## 日時の表記（#262）

利用者向けの日付・時刻・期間・学校年度は、`Takupoke/JapaneseDateDisplay.swift` の共通書式で表示します。日本時間・西暦・24時間制です。時刻はゼロ埋めし、月日はゼロ埋めしません。通常の日時では秒を省略し、日付だけの情報に時刻を補いません。

| 用途 | 関数 | 日本語 | 英語（米国の例） |
| --- | --- | --- | --- |
| 日付 | `full` | 2026年12月1日 | Dec 1, 2026 |
| 曜日付き日付 | `fullWithWeekday` | 2026年12月1日（火） | Tue, Dec 1, 2026 |
| 月日 | `monthDay` | 12月1日 | Dec 1 |
| 曜日付き月日 | `monthDayWithWeekday` | 12月1日（火） | Tue, Dec 1 |
| 日時 | `timestamp`／`dateTime` | 2026年12月1日 21:34 | Dec 1, 2026 at 21:34 |
| 秒付き日時 | `timestampWithSeconds` | 2026年12月1日 21:34:05 | Dec 1, 2026 at 21:34:05 |
| 時刻 | `time`／`clock` | 08:50 | 08:50 |
| 時刻の範囲 | `timeRange` | 08:50〜09:35 | 08:50–09:35 |
| 同月の期間 | `period` | 2026年12月1日〜4日 | Dec 1, 2026 – Dec 4, 2026 |
| 月をまたぐ期間 | `period` | 2026年11月30日〜12月4日 | Nov 30, 2026 – Dec 4, 2026 |
| 年をまたぐ期間 | `period` | 2026年12月28日〜2027年1月5日 | Dec 28, 2026 – Jan 5, 2027 |
| 学校年度 | `schoolYear` | 2026年度 | School Year 2026 |
| 経過時間 | `duration` | 1時間11分47秒 | 1h 11m 47s |
| カウントダウン | 既存の文言 | あと30日 | 30 days left |

- 英語は #247 の方針を維持し、iOSの地域設定に従います（2026-12-21 利用者の決定）。用途の種類は共通で、並びと区切りは地域に合わせ、時刻は24時間制にします。
- 時間割表の中と週移動の短い日付表示（`numeric`・`weekRange`・`dayNumber`）は変えません。
- 保存済みの時間割変更の日時（「2032/04/02 08:05」）は `savedTimestamp` で表示し、保存した文字列は変えません。日付として読めない値はそのまま表示します。
- 学校行事APIの開始日・終了日（「2026-12-01」）は `period(iso8601:_:)` で期間として表示します（同じ日なら日付だけ）。学校行事の詳細画面で生の形のまま出ていた漏れを、照合で見つけて直しました（2026-12-21）。
- APIの日時形式・保存形式・日付計算・解析は変えません。
- `tools/check_date_formatting.py` が、共通書式以外での日時の整形（`DateFormatter`・`Date.FormatStyle`・`.dateTime`・`Text(_:style:)`・手組みの年月日、保存した日付（`startDate`・`endDate`）を文字列へそのまま埋め込む書き方など）を見つけます。解析・API・保存のための使用は、理由とともにファイル単位で許可しています。CIでは[ローカライズCI](../.github/workflows/ios-localization.yml)の準備ジョブと、Pythonテスト（`tests/test_date_formatting.py`）で実行します。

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
| 学習 | Learning |
| リンク | Links |
| 時間割 | Timetable |
| 設定 | Settings |
| 初期設定 | Setup |
| 通知 | Notifications |
| アカウント | Account |
| データ | Data |
| 公開リンク | Public Links |
| 学内限定のリンク | Campus-Only Links |
| 芸術の選択科目 | Art Elective |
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
| 変更（時間割の表示） | Changes |
| 個人予定 | Personal Events |
| 授業とぴったりの予定 | Events Exactly on a Lesson |
| 枠と名前・塗りつぶし | Frame and Name・Filled Box |
| 変更 | Changed |
| 休講 | Cancelled |
| 補講 | Make-up |
| 教室変更 | Room change |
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

### シラバスの項目

次の表の出典は[高専Webシラバス](https://syllabus.kosen-k.go.jp/)の英語表示です。別の訳に言い換えません。「学習」タブのシラバスだけで使い、ほかの画面の用語は変えません。下の「用語の統一規則」より、この表を優先します。

| 日本語 | 英語 |
|---|---|
| 科目番号 | Course Code |
| 単位 | Credits |
| 開設期 | Term |
| 週時間数 | Classes per Week |
| 授業形態 | Class Format |
| 担当教員 | Instructor |
| 概要 | Outline |
| 教科書 | Textbook and/or Teaching Materials |
| 授業計画 | Course Plan |
| 割合 | Evaluation Method and Weight (%) |
| 到達目標 | Course Objectives |
| ルーブリック | Rubric |
| 進め方 | Style |
| 注意点 | Notice |
| 専1 | Adv. 1st |
| 専2 | Adv. 2nd |

次の2つは、高専Webシラバスの英語表示にある語（Compulsory と Elective、Style と Notice）を `or`・`and` でつないだ形です。つないだ形は高専Webシラバスにはなく、2027-01-02 に利用者が承認しました。

| 日本語 | 英語 |
|---|---|
| 必修・選択 | Compulsory or Elective |
| 進め方・注意点 | Style and Notice |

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

時間割変更の種別名（休講＝Cancelled、補講＝Make-up、変更＝Changed、教室変更＝Room change）は、2026-12-21 の利用者の決定どおりの綴りと大文字小文字で使う（#258）。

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

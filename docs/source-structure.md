# コードの構成

表示・解析規則・保存形式を維持したリファクタリングの配置です。ファイル数や行数だけを基準にせず、処理が分かれる境界で既存コードを移動します。SwiftUIの型、状態の所有者、ViewBuilder、modifierの順序を維持し、再解析・DB移行・設定初期化は伴いません。

現行Strictの既定入口は`PDFKitReader.read`／`readSpecial`と`PDFSchoolParser.parse`／`SpecialScheduleParser.parse`で、
内部では`PDF239KitReader`・`PDF239SchoolParser`・`PDF239SpecialScheduleParser`を使います。
`readCertified`／`parseCertified`の追加検査は復旧用です。1年の所属移行は`PDFAnalysis`内の共通`PDFClassAssignment`で行い、
原本セルの検証用所属と有効授業の所属を分けます。返却の数値専用診断は`PDFReturnGeometryDiagnostic`です。
下の2026-09-29節は分割当時の履歴であり、現行の実行順は[開発環境](development.md#ui検証とビルドの並列実行)を参照してください。

## アプリ本体

| 領域 | 配置と役割 |
| --- | --- |
| タブ・ホーム・設定 | `ContentView` はタブ。`ApplicationData` は起動・半期切替・背景確認で共有するモデルの所有者。`HomeView`・`SettingsView` は各画面。`UsageHelpView`は目的別の使い方、`SetupView`は初期設定。クラス選択は設定と時間割で共有。 |
| 通知・背景確認 | `BackgroundRefresh` はiOSへの実行要求、`ScheduleNotifications` は通知許可・送信・比較基準の保存、`ScheduleNotificationSnapshot` は差分と正常結果の判定、`NotificationSettingsView` は種類別設定。 |
| 時間割画面 | `TimetableView` は状態と画面全体。`WeekSection` は週の操作と状態表示、`Grid` はグリッド全体、`GridHeaders` は日付・時限の測定、`DayColumns` は日別の授業・行事カード配置、`Layout` は配置・高さの計算、`Cards` はカード、`Times` は時刻、`Navigation` は週移動、`Changes` は変更一覧、`Details` は詳細。 |
| 時間割統合 | `TimetableSchedule` は授業枠とクラス規則。`Blocks` は連続授業と重なり、`Events` は行事による日別の扱い、`Weeks` は表示日と週移動範囲。 |
| ファイル選択・解析結果画面 | `MaterialsView` と `FileSummary`（ファイル状態・要約）、`MaterialDocumentPicker`（標準ピッカーの提示・選択）、`GuidedDocumentPicker`（案内領域とモーダル配置）、`MaterialPickerLayout`（領域計算）、`SpecialScheduleAnalysisView`、`PDFAnalysisView`、`PDFLessonDetail`、`SavedPDFView`、`ChangeAnalysisView`、`ChangePreviewView`。 |
| 学習 | `LearningView` はタブの画面と、科目・リンクの検索（最初に並べるボタンは `LearningEntries`）。`SyllabusView` はシラバスのページと科目詳細、`SyllabusScope` は学科と学年の決定、`SyllabusDepartmentData` は学科ごとのシラバスの検証・表示用の整形・検索、`SyllabusDepartmentModel`・`SyllabusDepartmentService` は取得と保存。`LinksView` はリンクの一覧と検索、`LinkRow` は行と色、`SafariLinkView` はブラウザ。`LinksAPI` は応答検証、`LinksModel` は公開・学内限定の自動取得、`LinksStore` は保存。 |
| 日時表示 | `JapaneseDateDisplay` は取得・確認・解析等の日時を日本時間で表示するFoundationの書式。`TakupokeApp` の環境タイムゾーンも日本時間にそろえる。 |
| データの取得・授業時刻 | `AccountDataSettingsView`はリンク一覧・シラバス・授業時刻の状態、`AccountDataModel`は授業時刻の認証と取得。`TimetableTimesModel`・`TimetableTimesService`は日付別時刻の確認・取得・保存。`SyllabusData`はシラバス科目データの検証と照合、`SyllabusModel`・`SyllabusService`は自動の確認・取得・保存、`SavedRevisionFile`は版付きJSONの読み込み、`SyllabusOpenSection`は授業詳細の「シラバスを開く」と、そこからの移動。 |
| 正式名称 | `RoomLegend` はPDFの凡例、`SchoolNames` はシラバス・凡例との照合、`MappingRules` は規則の適用、`Changes` は変更欄の分解と科目・クラス別教員照合、`MappingModel` は作成と更新、`ArtElective` は芸術の選択と表示の判定。`MappingModels`・`MappingService` は規則と公開revisionの共通処理、認証は `MappingOIDC`。 |
| ファイル取得 | `ScopedMaterialSelection` はアクセス権の保持と中止。`MaterialAccess` の `MaterialWorker` は取得・更新、`Analysis` は解析、`Provider` はFile Providerの読み取り。 |
| 資料保存 | `MaterialModels` は保存モデル、`MaterialLibrary` は原本の確定、`Analysis` は解析結果・失敗記録の保存、`Validation` は検証。DBは接続・初期化、現在の保存、`Snapshot` による検証付き読出し、レコード、DDL、旧形式処理に分離。 |
| PDF読み取り | `PDFKitReader` はページ読出し、`Diagnostics` は全文診断。`PDFPathReader` は罫線・矢印、`PDFCharacterGeometry` は文字の境界。 |
| PDF描画文字 | `PDFTextGeometry` は文字描画状態、`PDFUnicodeMap` は文字コードとフォント情報、`PDFDrawnTextReader` は演算子、`Fonts` はフォントリソースの読出し。 |
| 通常PDF解析 | `PDFAnalysis` はモデル、`PDFParseError` はエラー、`PDFGrid` はセルの位置関係。`PDFSchoolParser` と `Timetable`・`Events` は既存解析。旧行事PDFのタグ付け規則も維持。 |
| 試験・返却PDF | `SpecialSchedule` はモデル、`SpecialScheduleParser` は文書検証と共通セル処理、`Times` は時刻、`Pages` は各PDF書式の読出し。`SpecialScheduleRecord` は保存モデル。 |
| 試験・返却の取得状態 | `SpecialSchedulesModel` は状態と直列実行、`Startup` は起動時確認、`Analysis` は選択・再解析、`Provider` は原本の読出し。 |
| 行事API・診断 | `SchoolEventsAPI` は応答検証、`SchoolEventsStore` は保存。`PDFDiagnostics` は固定コードと数値の診断、`PDFFullReadDiagnostic` は全文診断モデル。 |
| XLSX | `ChangeAnalysis` はモデル、`ChangeNormalizer` は正規化、`Dates` は日付・曜日処理、`XLSXReader` はZIP・ブック検証、`Worksheet` はセル・式・結合セルの読出し、`BoundedXML` は上限つきXML読出し。 |

日付、文字表記、OIDC、URLSession通信、各画面モデルなど、既に一つの役割にまとまった処理はその単位を維持しています。ファイル分割のために通信・保存・キャンセルの順序や、トランザクションの範囲を変えません。

## テストとビルド

大きなテストは同じXCTestCaseのextensionへ移し、テスト名・入力・期待値・setUp/tearDownを保持します。PDFは通常時間割・行事・診断・PDFKit、時間割統合は変更・連続授業・行事、DBは旧形式・現在の保存、XLSXは正規化・ブック・プレビュー・保存、試験／返却は架空入力・解析・保存に分けています。

復旧Builderのテストは `RecoveryBuilderTests+Ordered` / `Ruled` / `Calibration` / `Parallel` / `Special` / `Raster` に分け、XLSXの行除外は `ParsingTests+RowSkips` にまとめます。通常の画面テストは `ApplicationChecks` が起動と共通状態を持ち、`Navigation` / `Changes` / `Recovery` / `Timetable` / `Settings` / `Events` / `Notifications` のextensionが操作補助と各ケースを持ちます。架空入力・測定は `ApplicationFixture+Changes` / `Events` / `Grid` / `Selection` / `Recovery` / `OCR` / `NotificationPermission` に分け、Sceneの状態と背景処理の登録は元のentrypointに保持します。

手動訂正は `ManualAssistanceChecks` に共通状態、同型のextensionに原本変更・1項目訂正・3項目確認と4項目拒否のケース、入力・移動・レビュー・背景復帰を分けます。`ManualAssistanceGeometry` が実画面・キーボードの境界を扱います。シナリオと期待値は分割の前後で維持し、ファイル数と実行ケース数を区別します。

画面テストとfixtureのファイル一覧は `tools/ui_test_manifest.py` を共有し、使い捨てXcodeプロジェクトのSwiftコンパイル対象へ全ファイルを登録します。未登録ファイル・ケース欠落・重複は失敗させます。手動訂正テストは専用のケースファイルだけを登録し、通常画面テストのextensionを混ぜません。

Xcodeプロジェクトと `Package.swift` の明示的なソース一覧を両方更新します。`tools/test-materials.sh` はSPMとは別にコンパイルするため、ここにも必要なモデルと処理を登録します。プラットフォームごとの `canImport` 条件とmacOS限定の通信テストを維持します。

移動前後の実装行、テスト名一覧、ファイル登録を照合します。CIのSwiftテスト・iPhoneビルドは実機の画面比較とは区別し、結果を[検証記録](verification.md)に残します。

## PDFの表示検証と変更行の表示

`PDFContentVisibility` はdevice color、矩形クリップの包含、表示を変えないタグの検証を共用する。
`PDFDrawnTextReader` は文字を直接取得し、`PDFPathReader` は実際に描画した罫線との重なりを調べる。
可視性の条件は[PDF仕様](pdf-specification.md)、架空入力の検証結果は[検証記録](verification.md)へ置く。

`ChangeReviewGroup` は元行IDを保ったまま、連続する同一の曜日のみの行を表示上まとめる。
`ChangePreviewView` は範囲ごとの選択を元行ID集合へ戻し、既存の確認・保存経路を使う。
XLSXの構造や除外の許可条件をグループから推測しない。

## ホームと時間割の共用処理

`HomeTodayView` は今日の行事・クラスごとの授業・詳細への操作を担当し、既存の行Viewは `HomeLessonRow` に置きます。`TimetableDaySchedule` は保存済み解析からの授業・時刻・不足状態と、日本時間での授業中判定を担当します。`TimetablePresentation` は両画面の変更前後の情報を共用し、`Details` に既存の授業詳細を置きます。週グリッドの描画は既存の `TimetableView` に残します。

## 2026-09-29の確認範囲

行数の多いファイルから、時間割・ホーム・ファイル選択・PDF解析画面、通常／試験PDF解析、XLSX、資料保存、名称照合、認証、行事・一覧の取得、File Presenterを確認しました。

- 分割した元ファイル：`TimetableView`、`TimetableView+Grid`、`HomeTodayView`、`TimetablePresentation`、`MaterialsView`、`MappingRules`、`ChangeNormalizer`、`XLSXReader`、`MaterialLibrary`、`LocalMaterialDatabase+Current`。
- 構成を維持した確認対象：`SpecialScheduleStore`、`PDFAnalysisView`、`TimetableView+Cards`、`PDFAnalysis`、`PDFPathReader`、`WebPDFDownloader`、`SchoolEventsModel`、`MappingOIDC`、`PDFKitReader`、`MaterialsModel`、`LinksModel`、`SpecialScheduleParser`、`TimetableSchedule`、`SelectedFilePresenter`。保存の確定・通信の終了・監視のロックといった一連の処理は、同じファイル内のまとまりを維持しています。

分割した10ファイルは、移動前後の実装行と118個のメソッド・プロパティの内容と順序を照合しました。XLSXのワークシート処理だけは既存の連続した処理を引数付きメソッドへ移し、呼出し位置と検証順序を維持しています。

ファイル選択は `MaterialsView` が4種類共通の要求を作り、`MaterialDocumentPicker` が表示待ち・開閉・要求ごとの結果を管理します。`GuidedDocumentPicker` は上部案内と標準ピッカーの領域を分け、`MaterialPickerLayout` が寸法を計算します。

`tools/build-ios.sh` は `parallel_build.py` でUI検証と `build-ios-app.sh` を並列実行し、両方の成功後にIPAを生成します。UI検証には本体と同じSwiftUI接続・UIKit表示コードを使用します。

アプリ全体のUI検証は`test-app-ui.sh`で実行し、`ui_test_manifest.py`で各OSの2組への分割と完了結果を照合します。公開用の実行では検査を繰り返さず、ビルド前に`release_gate.py`で、画像レビューを行った同じコミットの実行（最新の試行）の全検証の成功を確認します。`timed_command.py`は各工程の経過時間を記録します。

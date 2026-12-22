# 警告・エラーの実画面検証

[#243](https://github.com/n624-dev/takupoke-ios/issues/243) のアプリ全体の棚卸し。各状態の必須写真と登録済みテストの対応は、[撮影台帳](../tests/ui-warning-evidence.json) にある。台帳の `requiredCheckpoints` は公開前の必須状態で、`captures` は製品画面のテストまで接続した状態。テストの登録、XCTestの成功、PNGの取得、画像を直接確認した結果をそれぞれ照合する。

## 表示経路

表のテスト名は入口を探すための例です。撮影位置を含む全チェックポイントは[撮影台帳](../tests/ui-warning-evidence.json)に記載する。

| 入口と主な実装 | 写真で確認する状態 | 撮影を組み込んだ既存・追加ケース |
| --- | --- | --- |
| ホームの今日の予定・更新情報、`HomeTodayView`・`MaterialLibraryState.scheduleWarning`・`CountdownHomeSection` | 通常／変更／試験／返却と行事の未反映・取得失敗・解析失敗・前回結果、通常だけの参考表示、読込中・読込失敗・再読込、保存済みクラスが候補外、元PDF更新待ち、複数警告、詳細への遷移 | `testAuxiliaryReadFailuresKeepLessonsAndWarnUntilFilesRecover`、`testFileFailuresKeepResultsAndStayInTheirOwnDetails`、`testChangedAccountDataNoticeOpensSharedAcquisition`、`testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent` |
| 週時間割・日付見出し・変更一覧と詳細、`TimetableView`・`TimetableView+WeekSection`・`TimetableView+GridHeaders`・`TimetableView+Changes`・`TimetablePresentation+Details` | 読込失敗、学期不明、前回結果、曜日振替競合、試験・返却未反映、正常に確認済みの空欄、行事による通常授業抑制、保存済みクラス欠落、変更の対象時限未確定、詳細からの復帰。復旧後の試験・返却の重複、土曜の補講と日曜の全日行事、通常・変更・試験・返却が並ぶ週の標準と拡大表示 | `testAuxiliaryReadFailuresKeepLessonsAndWarnUntilFilesRecover`、`testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent`、`testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery`、`testSharedTimetableRectanglesFollowVisibleOverlap`、`testMergedCardsFromAllSources` |
| 一覧・リンク操作、`LinksView`・`LinksPreferencesWarning`・`LinkRow`・`LinksDataDetailView` | 初回通信・認証失敗、保存済み一覧を表示中の更新失敗、保存読込・個人設定の失敗と再読込・復旧、外部アプリで開けない標準アラート、設定への遷移、成功時 | `testDistributedFailuresKeepSavedDataAndClearAfterRetry`、`testStatusScreenUsesPublicResourcesAndDataRoutes` |
| カウントダウン管理・詳細・編集・行事選択、`CountdownView`・`CountdownModel` | 登録や自動表示の入力不正、日付・起点日・通知日数などの検証、行事を取得できない状態、登録元の変更、保存／移行／削除失敗、設定保持、通知対象なし、保存読込不能、通知の取消・初期化の確認と結果、再登録 | `testCountdownDeleteWriteFailureKeepsDetailAndCanRetry`、`testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList`、`testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration` |
| 設定トップと配信データ詳細、`SettingsView`・`AccountDataSettingsView`・`LinksDataDetailView`・`TimetableTimesDetailView` | 未取得、複数の更新・確認エラー、認証中・中止、前回結果、読込・保存失敗、実際の更新確認後 | `testEmptyDataCanBeConfigured`、`testDistributedFailuresKeepSavedDataAndClearAfterRetry`、`testAuthenticationFailureIsVisibleInSettingsAndSetup` |
| ステータス概要・サービス詳細・学校行事の確認状況、`AppStatusView`・`SchoolEventsStatusDetailView`・`ServiceStatusView`・`StatusRow`・`StatusPresentation` | 配信の状態・鮮度・確認、学校行事の確認状況の更新待ち、サービス稼働から取得失敗・前回監視結果、機能別未確認、障害報告、端末のネットワークと保存を独立表示 | `testStatusScreenUsesPublicResourcesAndDataRoutes`、`testDistributedFailuresKeepSavedDataAndClearAfterRetry`、`testStatusShowsDeviceNetworkAndStorageFailures`、`testStatusShowsExpiredFunctionWithFreshSibling`、`testStatusShowsActiveAndResolvedIncidents`、`testStatusMonitoringFailureRetainsPreviousResult`、`testStatusShowsPublisherUpdateWaiting` |
| 時間割ファイルの選択・取得と状態、`MaterialsView`・`MaterialsView+FileSummary`・`FileRefreshControls`・`MaterialDocumentPicker` | 4種の未選択、通常処理と中止・終了待ち、取得・解析・保存・読込の各失敗、部分復旧、ファイル再選択、標準ファイルピッカーの中止、自動確認の休止と再開 | `testEmptyDataCanBeConfigured`、`testSettingsGroupsAndCompactDataOverviews`、`testSetupCanBeSkippedAndOffersAllFiles` |
| 時間割ファイルの詳細と原本、`PDFAnalysisView`・`ChangeAnalysisView`・`SpecialScheduleAnalysisView`・`SavedPDFView` | 4種の資料別エラー、長文、コードと説明、旧版・保存済み・現在の解析の区別、年度入力、再選択、選択解除アラート、通常・試験・返却の原本を開けない状態、返却授業詳細の位置情報取得失敗 | `testFileFailuresKeepResultsAndStayInTheirOwnDetails`、`testUnopenableSavedPDFShowsRecoveryGuidance` |
| PDF復旧と端末内モデル、`PDFRecoveryView`・`PDFRecoveryCoordinator`・`LocalAIModelManagementView` | OCR失敗・中止、復旧再試行、端末能力とモデル利用不可、元PDFの変更、要確認入力・検証拒否・件数制限、未採用比較、採用と保存失敗、復旧後。試験・試験返却の採用前プレビューは、結合時限の架空授業と翌日の時刻を日本語・英語で撮る | `testRecoveryPreviewOriginalBlankFieldsAndExplicitAdoption`、`testSpecialRecoveryShowsMergedAndDifferentDayClocksBeforeAdoption`、`testChangedOriginalCannotSubmitOrReplaceLastGood`、`testThreeFieldsRequireEachAcknowledgementAndFourRefuses`、`testOneCorrectionRequiresUncheckedAcknowledgementAndSurvivesBackground` |
| 個人修正、`ChangePreviewView`・`ChangeWorkbookEditorView` | 未解決の行・項目と入力不正、以前の個人修正との競合、列を確認できない案内、読込・保存／反映失敗、確認アラートと取消、反映後 | `testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch`、`testChangeReviewShowsInvalidItemAndPreviewFailure`、`testChangeReviewShowsUnusablePreviousEdit`、`testChangeReviewWriteFailureKeepsEditsAndCanRetry` |
| 時間割変更の対象確認、`HomeTodayView`・`TimetableView+WeekSection`・`TimetableView+Changes`・`TimetablePresentation+Details`・`ChangeAnalysisView`・`ChangeWorkbookEditorView`・`ChangePreviewView` | ホーム・週・変更一覧の確認待ち、日付と対象クラス、前回結果、資料の一部確認待ち、個人修正の確認グループ・対象行・反映前の確認・プレビュー、無関係なクラスの通常利用、対象確定後のホーム | `testStoredChangeTargetsRecoverWithoutSelectingTheWorkbook`、`testPartialChangeReviewKeepsConfirmedDraftAndNamesUnresolvedScope` |
| 学校行事、`SchoolEventsSettingsSection`・`SchoolEventsResultView`・`SchoolEventsWarnings` | 年度入力不正、初回取得失敗・更新失敗・中止と再取得、年度別の保存エラー、他年度正常保持、配信元の更新待ち・未確認と実際に取得した新しい結果 | `testEventCacheCorruptionKeepsHealthyYearAndAllowsExplicitRepair`、`testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent`、`testSchoolEventsFirstFetchFailureAndRecovery`、`testSchoolEventsCachedFetchFailurePreservesResult`、`testSchoolEventsCancellationKeepsRetryAvailable`、`testSchoolEventsSaveFailureAllowsRetry`、`testSchoolEventsSourceUnverifiedPreservesResult` |
| 名称対応表、`MappingSettingsView`・`AccountDataModel` | 初回と前回結果、認証・通信・検証・保存・読込の失敗、配信確認済み、正常な取得・更新 | `testAuthenticationFailureIsVisibleInSettingsAndSetup`、`testDistributedFailuresKeepSavedDataAndClearAfterRetry` |
| 初期設定、`SetupView`・`AccountDataSettingsView`・`MaterialsView` | 初回取得、認証の開始・失敗・取消、4種のファイル選択、行事の取得、通知の許可・拒否、途中からの再設定 | `testSetupCanBeSkippedAndOffersAllFiles`、`testAuthenticationFailureIsVisibleInSettingsAndSetup`、`testFirstAcquisitionFailureOpensRecoveryFromListAndSetup`、`testSetupAndMaterialsCancelTheNativeFilePicker` |
| 通知、`NotificationSettingsView`・`ScheduleNotifications` | 標準の許可ダイアログ、拒否とiPhone設定への導線、許可確認エラー、登録・更新通知、正常に有効になった状態 | `testNotificationControlsAndAppearance`、`testNotificationWarningAfterAuthorizationErrors`、`testNotificationPermissionPromptAndDenial` |
| 保存期間とサポート、`ContentView`・`LegalDocumentView`・`OpenSourceLicensesView` | 保存期間の読込失敗・復旧・区分切替の確認アラート、法的文書とライセンスの読込エラー | `testRetentionMarkerRecoversAutomaticallyAndPreservesOriginals`、`testRetentionShowsStoreReadFailureAndPeriodChangeConfirmation`、`testUnhandledLinkAndBundleErrorsShowTheirOwnMessages` |

旧行事PDFの分類・終了日警告は現行の製品画面への入口を持たない。ファイル一覧・ステータスの両方で、PDF解析詳細を開く通常PDFは同じ通常時間割Kindを渡す。現行の学校行事はAPIの取得・確認画面で追う。

## 環境と記録

標準のiPhone 16／ライト／標準文字サイズは通常アプリの既存A・Bと手動訂正を維持して採る。追加の警告経路は同じランナーの種類・アプリ生成器を使うW1とW2に分け、両OSで各ジョブの成功と撮影artifactを確認する。iOS 26.5と27.0を使用し、OS 26.0のRuntimeでの実行はこの構成に含まれない。追加の2ジョブではiPhone SE（第3世代）／ダーク／アクセシビリティ大と、iPhone 16 Pro Max／ライト／最大の標準文字サイズで、認証失敗と復旧の長文を採る。週時間割の警告・長い見出し・復旧は別のiPhone SE／ダークジョブでも採る。標準サイズと最大アクセシビリティサイズで開閉した状態の全画面と警告部分を記録し、資料詳細への遷移、保存結果の復旧後に残る1件、警告がない週を確認する。保存失敗を表示するホームでは同じ端末で標準とアクセシビリティ大を測る。iPad（A16）／iOS 27では、iPad用アプリ（`TARGETED_DEVICE_FAMILY = 1,2`、#252）として、iPadでしか表示されない画面だけを撮る：時間割の右の欄（何も選んでいないときの時間割変更一覧、授業をタップしたときの授業詳細）と、複数列のリンク一覧。日英の縦・横のホームでは、アプリが画面全体に表示され、向きに合わせて回ることを確かめる。iPhone Duo（専用ランタイム `iOS-27-2-iPhone19-4`、端末名 `iPhone Duo`）では、開いた内側の画面で時間割の右の欄（変更一覧と授業詳細）を日本語で撮る（`Warning evidence / duo-inner`）。外側の画面で起動した場合は、その旨を示して失敗にする。折り目での分割（本の形・テーブルトップ）は、配置の判定を単体テスト（`tests/AdaptiveLayoutTests.swift`）で確かめ、実際の表示は Device Hub のシミュレーターで手動で確認する。標準通知の拒否は未許可の専用iPhone 16を両OSに用意し、既存の通知許可・配信シナリオの端末状態から独立させる。

各PNGにコミット、実行ID・試行、テスト、画面・状態・スクロール位置、Simulator機種、iOSの版とビルド番号、SDK、外観、Dynamic Type、寸法とSHA-256を対応付ける。XCTestの正常・異常状態の到達確認後に、実際に表示された要素の測定枠と画面を採る。重複配置の撮影では、短い「留架空C」と折り返しを確認する長い架空名の両カードが同時に見えることを求める。留学生表示を切り替えたあとのカード幅も測る。画像は既存の警告色で確認する。撮影失敗・必須PNGの欠落・不一致は成功扱いにしない。テスト失敗の既存診断は通常どおり取得し、XCTest開始前など所有端末の終了時に撮れた画像も失敗manifestに記録する。直接レビュー用のジョブでは画像のBase64本文を公開ログへ重複保存しない。Apple側の起動失敗などで有効な画像がない場合は、取得不能として記録する。

XCTestの失敗画像には、撮影時のテスト名をPNGのチェックサムと同じ記録に含める。有効な名前をその場で取得できなかった画像は、撮影元の診断として保存する。

公開CIで使用するのは生成した架空のアプリデータと制御した通信応答。生成器で本番URLを書き換え、URLProtocolは想定外の要求も遮断する。認証失敗のケースは生成アプリのブラウザー結果境界に架空の失敗を渡し、実際の学校アカウントを使用しない。公開Actions artifactに含めるものは登録済みの架空画面PNGと撮影manifestに限る。ジョブ終了時に所有する一時領域を回収し、GitHub側の画面artifactは3日で失効する。

## 公開判定

1. 公開候補の `main` コミットで全検査を実行する。実行・試行の組合せごとに撮影を揃える。保存画像の不足がある場合は候補を公開しない。
2. `python3 -B tools/review_ui_warning_evidence.py --commit <SHA> --run <RUN> --attempt <ATTEMPT>` で、完備した同一試行のartifact、画像、manifestを照合して画像集合のSHA-256を得る。画像の保存期限を過ぎた場合は再撮影し、両者が新しい集合を確認する。
3. Codexは対象PNGをすべて直接開き、画像のチェックポイント・端末・OS・文字サイズを区別して画像ごとに所見と判定を記録する。折り返し、見切れ、重なり、余白、罫線、色、操作と状態、復旧後の整合を確認する。追加のスクロール位置とサイズ違いも毎回確認する。利用者には同じ画像集合と、コミットSHA・実行ID・試行番号・画像集合のSHA-256を提示する。利用者は同一の対象PNGを直接開き、合格と判断した時点でこのチャットで明示的に承認する。要修正の場合は修正したコミットで撮影から確認し直す。
4. 1人目のレビューはCodexが行う。Codexを利用できない間は、利用者の決定（2026-12-10）によりClaudeが同じ手順で画像別にレビューし、承認文は `Claude approved <SHA> <RUN>.<ATTEMPT> <SHA256>` とする（入力名は `codex_review` のまま）。利用者の承認は常に必要。公開操作を行う担当者が、Codex（またはClaude）の画像別レビュー記録とこのチャットの利用者の承認を、同一のコミットSHA・実行ID・試行番号・画像集合のSHA-256に結び付ける。元の記録に基づき、公開ワークフローの実行入力に `Codex approved <SHA> <RUN>.<ATTEMPT> <SHA256>` と `User approved <SHA> <RUN>.<ATTEMPT> <SHA256>` を指定する。同じGitHubアカウントから運用できる。アプリのテストやGitHubの実行成功から承認を生成しない。
5. 公開ジョブはApple側の検査を繰り返さず、レビューした実行（同じコミット・最新の試行）で警告経路の追加10ジョブとローカライズを含む全27検査の成功を確認し、両者の元記録に対応する2つの承認入力を、承認された画像集合と照合する。両者の承認がそろったコミットだけを公開する。検査結果は実行入力とmanifestのSHA-256を記録したログで追える。未登録の必須経路、欠落画像、異なるコミット・試行・画像集合、承認不足、失効した画像を受理しない。

6. 利用者が例外を承認した場合（[テスト保守方針](test-maintenance-policy.md)）、例外のテストの画面は撮影されず、直接レビューの対象から外れる（2026-12-08利用者選択）。レビュー用のSHA-256は `review_ui_warning_evidence.py --waived-tests <テスト> --waiver-approval <承認文>` で求め、出力の「Not reviewed under the user's waiver」の画面を検証記録に未確認として残す。失敗した段階の撮影は、欠けている画面が例外のテストのものだけである場合に限り受理し、失敗時の画像はレビュー対象に含めない。

7. 所有者の例外公開（2026-12-16利用者決定）: 利用者が公開実行の `owner_override` に `Owner override <検査したSHA> <RUN>.<ATTEMPT>` を指定した場合だけ、その実行（完了したmainの最新試行）で検査したコミットのソースを、必須チェックの失敗と画像の直接レビュー・承認入力なしで公開する。公開するmainのコミットは検査したコミットの子孫で、追加の変更が公開ツール（`.github/workflows/ios-release.yml`・`tools/release_gate.py`・`tools/publish.py`・`tools/release.py`・`tests/test_distribution.py`・`tests/test_release_gate.py`・`tests/test-catalog.json`）と `docs/` だけの場合に限る（`release_gate.py` の `verify_owner_override`、`publish.py` でも再確認）。成功しなかった必須ジョブはログに残す。`waived_tests`・`waiver_approval`・`codex_review`・`user_review` は空にする。入力が空の通常の公開は従来どおり。

## 現時点の検証

撮影台帳は必須チェックポイント301件を製品画面のXCTestに接続する。言語別の撮影では画面で観測したアクセシビリティのラベルとアプリが解決した言語・地域をPNGのSHA-256に対応付ける。週の警告は全画面と実要素の切り出しを別々のチェックポイントに登録する。標準文字のiPhone 16では、架空の単独1時限の授業内容が初期画面で読めることを確認する。iPhone SE（第3世代）では、同じ週を実際に縦スクロールして火曜1限の科目・教員・教室とカード全体が表示領域に収まった時点で撮影する。このチェックポイントはiOS 26.5／SDK 27.2／ダーク／標準文字の日本語・英語の小型端末枠に各1枚必要とする。#206の独立した任意訂正ケースは、解除後に残した確認、元のOCR値に戻ったプレビュー、差し替えた訂正の採用を撮り、採用記録を再起動前後に照合する。候補ごとの実行結果と、画像の直接レビュー・公開・実機確認の状況は[検証記録](verification.md)を参照。

事前に失敗索引を `ApplicationChecks`、`simulator-failure`、`N187`、`N183-CI26`、`イベントキャッシュ`、`通知`、`iOS 26`・`iOS 27`、`#241` で確認した。N183-CI26のカウントダウン初期化ダイアログは操作期限と実確定を維持する。N187のネイティブ撮影とsimctlフォールバックを維持し、成功画面の登録、画像の保存、直接確認を追加する。#241のSimulator停止・画面非到達や選択タップ未配送は成功に数えない。

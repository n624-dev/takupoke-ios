## 2027-01-02 学習タブとアプリ内のシラバス

- 実装したもの（利用者の決定、まだ公開していない）：「一覧」タブを「学習」に変え、自分の学科と学年のシラバス、科目詳細、科目とリンクの検索を追加した。授業の詳細の「シラバスを開く」も同じ科目詳細を開く。データは学科ごとの `/v3/syllabus` から取得する。仕様は[学習タブ](links-tab.md)。
- 追加したテスト：`SyllabusDepartmentTests`（学科と学年の決定、専攻科の学年、年度の境目、形式の検証、空欄、原文と違う項目、科目名の検索）、`test_syllabus_department_lifecycle.py`（404・失敗・年度違い・学科の変更・削除と再取得、設定とステータスへの接続）、`testTheSyllabusOfTheDepartmentIsRemovedWithTheOtherSyllabusData`。UIテストは `testLearningTabShowsTheSyllabusAndSearchesSubjectsAndLinks`、`testLearningTabAsksForTheClassUntilTheDepartmentIsKnown`、`testLearningTabDoesNotAskForTheClassWithoutADistributedSyllabus`、`testWithoutADistributedSyllabusOnlyTheLinksAndThePlainLessonRemain`、`testAFailedSyllabusIsShownInSettingsAndByTheStatusCheck`。
- 変えたテスト：リンクを使うUIテストは「学習」→「リンク」から開く。`SyllabusTests` の照合は新しいデータで同じ結果を確かめる。データや学科がないときの案内は廃止したため、その確認は、欄を出すかどうかを決める学科・年度の判定のテストに置き換えた。
- 失敗の記録は `testLessonSyllabusStaysOpenAndReturnsToTheLesson`、`testLinkPreferencesSurviveRelaunch`、`syllabus-open`、`fullScreenCover` で検索した。授業の詳細で開いた画面が一緒に閉じる件と、タブバーの横のボタンを押せない件に合わせ、移動先は一覧に1つずつ付け、ボタンは画面の実際の位置で確かめる。
- まだ確認していないもの：すべてのテストの実行、Macでのビルド、画面の見た目（ライトとダーク、大きい文字、iPad）、本番の `/v3/syllabus`。

## 2027-01-01 送れなかった通知を試験のPDFの処理で消さない

- 直したもの（0.1.692 にある不具合）：対象クラスを読み取れない行の通知を送れなかったとき、同じ確認の中で読めた試験・試験返却のPDFを処理すると、送り直すための記録も消え、次の確認で通知を取り消していた。この記録は時間割変更のときだけ読み書きする。
- あわせて、送った後の記録が次の読み取れない更新まで残り、同じ行をもう一度知らせることがないようにした。
- 追加したテスト：`testAnUnsentNoticeAboutRowsStaysWhenExamFilesAreReadToo`。
- まだ確認していないもの：Macでのビルドと、実機での通知。

## 2026-12-30 確認できないだけでは通知・表示を止めない

- 利用者の決定：資料を確認できないことだけを理由に、通知・表示・データを止めたり消したりしない。保存済みの内容で続け、不確かなときは書き添える。
- 通知：元PDFの未確認・確認中・確認失敗でも保存済みの日程で予約する。元PDFの差異と時間割変更の未確認は本文に書き添える。資料を読めない間は前の予約を残す（`testUncertainDatesAreNotifiedWithTheirNoteAndUnreadableDatesKeepReservations`、`test_notification_settings_lifecycle.py`）。読み取れない更新は同じ更新につき1回だけ知らせる（`testAnUpdatedFileThatCannotBeReadIsAnnouncedOnce`、`testARowWithoutDecidedClassesIsAnnouncedOnceWhileItStaysInLaterFiles`）。
- 半期の切り替え：通知の取り消しにiOSが応答しなくても進み、取り消しは後でやり直す。
- ウィジェット：学校行事とカウントダウンは14日目以降も保存期間の最終日まで続ける（`testEventsAndCountdownsGoOnAfterTheDaysUntilThePeriodEnds`、`testCountdownsOfLaterDaysGoOnToTheNextExam`）。大・特大の「次の授業」「今日の予定」「時間割変更一覧」「学校行事」は、空いていた右側と下側を使う並びに作り直した（見本の図で利用者が了承。「今日の予定」は1つの一覧のまま、見出しは中でも消す）。拡張の名前を「Widget」にした。
- `42eed06b` のレビューで2件を直した：送れなかった「読み取れない更新」の通知が次の照合で消えること、予約の追加中に資料を読めなくなると、その予約を取り消すこと。
- `436a59d9` の[短いCI](https://github.com/n624-dev/takupoke-ios/actions/runs/52558725648)は試行2で成功し、ビルドとウィジェットの画像（ライトとダーク、日本語と英語）を確認した。大の「次の授業」で特大の文字の時刻が切れていたため、公開せずに直した（[UIテストの失敗の記録](ui-test-failures.md)）。
- 直した `b958e006` は、[ウィジェットだけのCI](https://github.com/n624-dev/takupoke-ios/actions/runs/52670131562)で画像を確認した（340枚のうち変わったのは「次の授業」の大の3枚だけ）。利用者の承認で全体のCIを省き、0.1.692（692.1）を[公開](https://github.com/n624-dev/takupoke-ios/actions/runs/52673578243)した。
- まだ確認していないもの：実機での通知とウィジェット、App IDの名前。

## 2026-12-29 0.1.689 の公開

- `8f6dfe82` の[短いCI](https://github.com/n624-dev/takupoke-ios/actions/runs/52503952356)はすべて成功し、利用者の承認で全体のCIを省いて 0.1.689（689.1）を[公開](https://github.com/n624-dev/takupoke-ios/actions/runs/52520765529)した。
- ジョブ内の再試行が1件あった（[UIテストの失敗の記録](ui-test-failures.md)）。

## 2026-12-29 試験PDFの備考にある教室

- 直したもの（公開版にもある不足）：1年の学科別の試験は、教室が表の下の備考だけに書かれていて、アプリでは空欄だった。備考の教室を試験に表示する。試験PDFの教室の説明は「*」がないため読んでいなかったが、読むようにした。
- 追加したテスト：`testExamRemarksNameTheRoomOfADepartmentsExam`、`testExamNotesWithoutAMarkGiveRooms`、`testRoomOfTheRemarksReachesTheDepartmentsExamAndIsSaved`。
- まだ確認していないもの：Macでのビルドと、PDFKitで実際のPDFの備考を読むこと。

## 2026-12-27 レビュー後の修正（正式名称・初期設定の続き・学内限定のリンク）

- 教員の正式名称は、その科目のシラバスの担当者だけから決める（利用者の方針どおり）。これまでは、科目の担当者で決まらないと学校全体で1人だけの姓を使い、別人の可能性がある名前を出すことがあった。担当者にいない教員は、ファイルの表記のままにする。変更欄を科目と教員に分けるときだけ、学校全体の姓を使う（`testATeacherIsNamedOnlyFromTheSubjectsOwnTeachers`）。
- 「、」や「,」で並んだ教員が、略称のまま出ることがあったのを直した（同じテスト）。
- 実際の後期の時間割を端末外に出さずに照合した：学年・科目・教員の組243件のうち223件で、これまで配信していた名称と同じ正式名称になり、違う名前になったものはなかった。残り20件は、特別活動など担当者がシラバスにないもので、表記のまま出る。照合にはアプリのコードではなく、同じ規則のPythonの確認用プログラムを使った。
- 3つ並んだ教室を、芸術の授業でなくても音楽・美術・書道の教室に置き換えることがあった。芸術の教室を指す部分だけを置き換える（`testThreeRoomsAreTheElectivesOnlyWhereTheyNameThem`）。凡例で同じ略称に2つの教室があるときは、どちらにも決めない。
- 学科名のついたセミナーに当てはめるのは「工学セミナー」だけにした（`testOnlyTheGeneralSeminarNameMeansTheClasssOwnSeminar`）。
- 設定から開いた初期設定も、途中でアプリが終了したら次の起動で続きから開く（`testSetupOpensTheFileListAndContinuesWhereItWasLeft` に追加）。
- 学内限定のリンクを一度も取得できていないとき、学外にいるのではない失敗も一覧の下に出す。リンクの注意書きに制御文字があるデータは受け取らない。
- `a74f23e1` の [Linux CI](https://github.com/n624-dev/takupoke-ios/actions/runs/52117274606) は、UIテストの件数を100件に直していなかったために失敗した。取得した直後の状態を「更新確認済み」と期待していたUIテスト2か所も、実際の表示「取得済み」に直した。
- 直さないもの：試験・試験返却の更新の通知は、クラスで絞らずPDF全体の変化で出す（公開版と同じ）。シラバスの古い形式の保存データは消えるが、ログインなしで自動で取り直す。
- `f083f3d6` の [Linux CI](https://github.com/n624-dev/takupoke-ios/actions/runs/52118536610) は成功した。
- まだ確認していないもの：Macでのビルドと、変えたUIテスト。

## 2026-12-27 初期設定の順番

- 実装したもの（利用者の決定、まだ公開していない）：初期設定を、データの取得、OneDriveの準備、時間割ファイル、クラス、通知、学校行事の6段階にした。Webの案内ページと同じ順で、一覧や設定を先に開かなくても、初期設定の中で終えられる。
- OneDriveの準備では学校のファイル一覧をアプリ内で開く。アプリを離れる手順があるため、進んだ段階を保存し、途中でアプリが終了しても続きから表示する。通知をオンにしなくても次へ進める。オンにする操作の後は、設定と同じ切り替えと、許可しなかったときの案内を出す。
- 2026-12-28（利用者の決定）：OneDriveの準備の5つの手順に、押す場所を示す図を付けた。図はSwiftUIで描き、ライトとダーク、文字の大きさ、日本語と英語に合わせる。VoiceOverでは手順の文だけを読む。「使い方」には図を出さない。自動で取得するデータの説明は「学内限定のデータは、学内ネットワークに接続しているときに取得します。」だけにした。`testSetupCanBeSkippedAndOffersAllFiles` で図を2か所撮る。短いMacのCI 52310207518 の画像で、iOS 26・27の日本語と英語の表示を確認した。ダークと大きい文字、実際のOneDriveでの操作は、まだ確認していない。
- テスト：`testSetupOpensTheFileListAndContinuesWhereItWasLeft`（ブラウザを閉じても初期設定が残ること、再起動後の続き、終えた後は最初から始まること）を追加した。初期設定を通る既存のテストは新しい順に合わせ、OneDriveと学校行事の画面を撮影の対象に加えた。
- まだ確認していないもの：Macでのビルドと、上のUIテスト。実際のOneDriveと学校のファイル一覧での操作。

## 2026-12-27 ログインなしの取得・端末内の正式名称・芸術の選択科目

- 実装したもの（方針は利用者の決定、2026-12-27。まだ公開していない）：
  - 公開リンクとシラバスはログインなし、学内限定のリンクは学内ネットワークの判定だけで自動取得する。授業時刻だけは学校アカウントを使う。
  - 正式名称は、時間割PDFの凡例（教室）とシラバス（科目・教員）から端末内で作る。配信していた名称データとその画面は廃止した。
  - 1年生の芸術の選択科目を、設定と初期設定に追加した。
- 仕様は[正式名称とシラバス](mapping-distribution.md)と[リンク一覧](links-tab.md)。
- 追加したテスト：`RoomLegendTests`、`SchoolNamesTests`、`ArtElectiveTests`、`test_links_model_lifecycle.py`（2つの一覧）、`test_syllabus_model_lifecycle.py`。UIテストは `testCampusLinksAppearAtSchoolAndStayAwayFromIt` と `testArtElectiveChoiceNarrowsTheTimetable`。
- 削除したテスト：名称データのパッケージの検証（対象の処理がなくなったため）と、名称データの性能を旧ソースと比べる `mapping-performance-baseline`（旧ソースが新しいコードと一緒にコンパイルできないため）。
- `7480c867` の [Linux CI](https://github.com/n624-dev/takupoke-ios/actions/runs/52114002473) は失敗した。原因はすべてテスト側で、名前や型の変更に合わせていなかった（`TimetableScheduleTests` の引数の型、実際のメソッドを取り出して動かす4つのテストの代役、UIテストの件数と画像の登録）。`TimetableScheduleTests` がビルドできなかったため、Swiftのテストは1件も動かなかった。
- `1b891fa0` の [Linux CI](https://github.com/n624-dev/takupoke-ios/actions/runs/52115148506) では、Swiftのテスト1084件のうち `testValidationRejectsMalformedData` だけが失敗した。シラバスのデータを新しい形式（`schemaVersion` 2、教員つき）にしたのに、「古い形式を断る」例と読み込みの例が前の形式のままだった。テストを新しい形式に合わせ、教員の決まり（空・前後の空白・重複・31人以上を断る）を足した。
- まだ確認していないもの：Macでのビルド、UIテスト、サーバーを本番に入れた後の取得。
- 記録だけにしたもの：文字の下の下線が本物の仕切りから4ポイント以内にあると、仕切りと区別できない。復旧で採用した結果には凡例がなく、教室は略称のまま表示する。

## 2026-12-27 点線で分けられた試験

- 直したもの（公開版にもある不具合）：試験の表で、1つの時限の枠を上下に分ける線が、小さな正方形を並べた点線のとき、2つの試験を1つにまとめていた。左右に分ける点線も同じ。Androidから共有された。試験・返却の読み取りと復旧用の読み取りで、点線を罫線として扱う（`testARowOfSmallSquaresIsADivider`、`testDottedDividerSeparatesTwoExams`、`testDottedDividerSeparatesTwoExamsOfOnePeriod`）。PDFから図形を取り出す部分はMacでしか動かないため、まだ確認していない（`testNativeReadersOfExamsReadADottedDivider`）。
- アプリの画面の文は正しいが、UIテスト用に通信先を置き換える処理が「https://」で始まる文の後ろまで消していた。実際の通信先だけを置き換える（`test_network_rewrite_keeps_a_scheme_named_in_a_sentence`）。
- `eeda9659` のレビューで見つかり直したもの（公開していない不具合）：文字の下の点線の下線や、細い網かけも罫線として読み、1つの試験を2つに分けていた。両端が表の罫線まで届かない点線と、ページ全体で見て平行に並んだ点線は使わない（`testOnlyADottedRowFromRuleToRuleDividesACell`、`testARowOfSmallSquaresIsADivider`）。
- 直さず記録だけにしたもの：枠いっぱいの幅の文字に引いた点線の下線は、仕切りと区別できない。切り抜きの端のすぐ外（1.5ポイント以内）にある見えない点線は、普通の罫線と同じく残る。同じ正方形を2度重ねて打ち消し合う点線も、見えないのに残る。どれも実際の例は確認していない。
- `0f3ce3f0` の[短いCI](https://github.com/n624-dev/takupoke-ios/actions/runs/52049202635)は全部成功した。

## 2026-12-27 短いCI 51980892665 の結果

`ac28ca42` の [短いCI](https://github.com/n624-dev/takupoke-ios/actions/runs/51980892665)（試行2）は、27件のMacのジョブのうち23件が成功し、4件が失敗した。アプリの不具合は見つかっていない。失敗の内容とテスト側の修正は `docs/ui-test-failures.md` の「短いCI 51980892665 の失敗」にある。修正のMacでの確認は、まだしていない。

## 2026-12-27 Androidから共有された4件の確認

- 直したもの（公開版にもある不具合）：試験・返却の自動更新で、読み取った結果を端末に保存できないと、ファイルを取得できなかったと表示していた。「PDF解析結果を保存できませんでした。」と表示する。次の確認でもう一度読むのは前と同じ。復旧した試験の時刻の確認も、保存の失敗の後にやり直す（`test_special_provider_refresh_keeps_cancellation_separate_from_failure`、`testSelectedPDFAndFailurePersistWithoutReplacingPreviousAnalysis`）。
- コードを読んだ限り起きないもの：通知の許可を求める処理の失敗は「通知の許可を確認できませんでした。」と表示し、設定からやり直せる。取り消しのお知らせの後に同じ訂正をし直すと、取り消しの記録から外れて適用される。前の版で採用した復旧結果は、読み込むときに今の規則で検査し、合わなければ使わない。

## 2026-12-27 個人予定の場所は詳細だけに出す

- LinuxのCI（51975589242、`855b364e`）は成功（Swift 1,055件、Python 610件）。下の変更はその後のもの。
- 個人予定の場所（利用者の決定、2026-12-27）：会議のURLなどが入ることがあるため、中サイズの「今日の予定」とホームには出さず、その日の「個人予定」の画面だけに出す。ホームの予定を押すとその画面が開く。ウィジェット用のファイルにも場所を書かない。前の版が書いた場所は、次に書き出すときに消える（`testThePlaceInAnEarlierFileIsNotWrittenAgain`）。画面は `testPersonalEventsFollowTheLinkTheCalendarsAndEachLayer` で確かめる（MacのCI。未実行）。
- カレンダーの共有URL（利用者の決定、2026-12-27）：題名・場所・カレンダー名では、登録したカレンダーと同じサイトのURLをサイト名だけにする。別のサイトのURLの中に入っているときは、何重にエンコードされていても、外側のURLをそのサイト名だけにする。ほかのサイトのURLはそのまま残す。同じサイトの普通のリンクを見分ける条件はなくした。`testAddressesOfTheCalendarsSiteAreShortenedToItsName`（元の `testOnlyTheSecretPartsOfTheAddressAreTakenOut`。同じサイトのリンクを残す例は、この決定に合わせて期待値を変えた）。
- `e3e56fd8` のレビューで残っていた3件（登録用のURLのすぐ後の「は4/1まで」、`%E9%83%A8活` のような混ざった書き方、`【2032】架空資料.pdf` のリンク）は、この変更で対象の処理がなくなった。
- `e1222280` のレビュー（Astra）で見つかり直したもの（どれも公開していない不具合）：
  - サイト名だけにした題名が、端末のカレンダーの同じ予定と一致せず、1つの予定が2つ出ていた。元の題名のハッシュを保存して比べる（`testAnEventWithAShortenedNameIsStillFoundOnTheDevice`）。`aa704a08` では端末側の題名を短くして比べたが、別の予定を1つにまとめることがあり、レビューで見つかって作り直した。
  - 登録用のURLにメールアドレスが入っていると、同じメールアドレスを含む会議のURLが消えていた。ほかのサイトのURLの中では、メールアドレスだけを理由に消さない。URLに日本語が入っていても同じ。
  - カレンダーの名前の欄に登録用のURLを貼ると、そのまま保存して表示していた。サイト名だけにする（`testTheAddressAsANameIsShortened`）。変更した後の入力欄も、保存した名前に置き換える（画面は未確認）。
  - 場所にURLがコンマ区切りで並んでいて、先頭が登録したカレンダーと同じサイトのとき、後ろの会議のURLも消えていた。コンマでURLが終わるものとして読む（登録用のURL自体にコンマがあるときを除く）。
  - 場所が200文字で切れ、長い会議のURLが途中までしか出なかった。題名と場所の上限を4,000文字にした（`testOnlyTheUsedLinesAreKeptAndWithoutTheAddress`）。
- プライバシーポリシーに、ウィジェット用に予定の場所も保存するという古い説明が残っていたので消した。更新内容の「会議のURLなどがウィジェットやホームに出ることはありません」は、題名に書かれたURLは出るため、場所についてだけの説明に直した。
- 直さず記録だけにしたもの：登録用のURLに「、」などが入っているときは、コンマの後の会議のURLも消える。キーチェーンから共有URLが消えた後に、その共有URLを名前の欄に貼ると、そのまま保存する。サイトの一番上（`https://…/`）をそのまま登録したときは、同じサイトのURLを短くしない（秘密の部分がないURL）。カレンダー自身の名前にほかのサイトのURLが入っていると、その名前を使わずサイト名にする。9重にエンコードされた登録用のURLは残る。`DTSTART` など時刻の行の、アプリが使わない引数に登録用のURLが書かれていると、保存するファイルに残る（画面には出ない）。どちらも実際の例は確認していない。
- `e1222280` のLinuxのCI（51976482003）は、テストの型の書き間違いでコンパイルできず失敗（Swiftのテストは未実行。Python 610件は成功）。`251591fe` で直した。

## 2026-12-27 e3e56fd8 のレビュー後の修正

- LinuxのCI（51973798234、`e3e56fd8`）は成功（Swift 1,055件、Python 610件）。
- 一番上のクラス：見出しの帯の下の線が月曜1限にないときに、ほかの時限の線と文字から帯を推測する処理を外した（利用者の決定、2026-12-27）。推測を誤ると、上の授業がまとめて消えていた。この形の表では、公開版と同じく見出しの文字が授業に混ざることがある。実際の資料でこの形を確認した記録はない。`testShortUpperLessonsUnderALowHeaderBandAreKept`。`testUnevenHeaderBandOfTheFirstClassIsNotALesson` からこの形の2例を外した。
- 試験返却：「02月2日」と書かれた注記を拒否していた（公開していない不具合）。「12月」との取り違えだけを防ぐ。`testANoteAboutDecemberDoesNotGiveTheTimesOfFebruary`。
- 利用者から受け取った実際の資料3つ（通常時間割1ページ、試験5ページ、試験返却1ページ）を、公開版と修正版の解析に手元で読ませた。授業は579件・234件・353件で、内容はすべて同じ。見出しの帯の文字は授業に入っていない。文字と線はLinuxで取り出したもので、iOSのPDF読み取り自体は確認していない。資料は外に出していない。

## 2026-12-27 66873423 のレビュー後の修正

- LinuxのCI（51973009460、`66873423`）は失敗（Swift 1,055件のうち `testOnlyTheSecretPartsOfTheAddressAreTakenOut` の1例。Python 610件は成功）。日本語をはさんで登録用のURLが2回続くと、2つ目が残っていた。1つ目を取り除いた後の文字を読み直す。
- カレンダーのファイル（どれも公開していない不具合）：登録用のURLの下にある `架空資料.pdf` のような日本語名のファイルのリンクは残す。日本語の一部だけが `%` の形で書かれた登録用のURLも取り除く。`testOnlyTheSecretPartsOfTheAddressAreTakenOut`。
- 一番上のクラス：見出しの帯の線と授業の区切り線のどちらも月曜1限にない表で、上の授業が消えていた（公開していない不具合）。見出しの文字は、すぐ上の線との間だけで探す。`testShortUpperLessonsUnderALowHeaderBandAreKept`。
- 試験返却：注記の前に `①` のような番号があると、番号を月の数字とみなして読み取りを拒否していた（公開していない不具合）。`testANoteAboutDecemberDoesNotGiveTheTimesOfFebruary`。
- 残したもの：「12月」の1と2が別の行に分かれた注記は「2月」と読む（公開版と同じ）。前の行の終わりの数字は別の文のことが多く、拒否すると正しい資料が読めなくなる。

## 2026-12-27 a3617f5f のレビュー後の修正

- LinuxのCI（51966852962、`a3617f5f`）は成功（Swift 1,052件、Python 610件）。
- カレンダーのファイル（どれも公開していない不具合）：
  - 登録用のURLに日本語のフォルダー名があり、予定にそのままの文字で書かれていると、URLが残っていた。日本語の部分も続きとして読む。登録用のURLの下にある `[2032]` のような名前のファイルは残す。`testOnlyTheSecretPartsOfTheAddressAreTakenOut`。
  - 読み込みの途中で非表示にしてすぐ表示に戻したときは、その結果を使わず、もう一度読む。`testACalendarHiddenAndShownWhileItIsReadIsReadAnew`。
- 一番上のクラス：見出しの帯がなく、月曜1限だけ分かれていない表で、上の授業が消えていた（公開していない不具合）。月曜1限に線がないときは、線の上に時限の見出しの文字があるときだけ帯とみなす。`testShortUpperLessonsUnderALowHeaderBandAreKept`。
- 通常時間割：途切れた下の線がクラス欄の線から少しずれていても、注記を授業に混ぜない（公開版にもあった）。`testANoteBelowAnInterruptedTableLineIsNoPartOfTheLastLesson`。
- 試験返却：「12月2日」を「2月2日」と読んでいた（公開版にもあった）。`testANoteAboutDecemberDoesNotGiveTheTimesOfFebruary`。
- 復旧の読み取り：1つのマスの上段と下段で、またがる時限が違うとき、上段の授業を下段と同じ時限すべてに付けていた（公開版にもあった。Windows版の知らせで見つけた）。推測せずエラーにする。`testLayoutRecoveryRefusesPartsOverDifferentPeriods`。

## 2026-12-27 850767cc のレビュー後の修正

- LinuxのCI（51963463912、`850767cc`）は成功（Swift 1,048件、Python 610件）。
- カレンダーのファイル（どれも公開していない不具合）：
  - 登録用のURLの中の `:` より後や、`/` で終わるURLのすぐ後に `)` が付くとき、URLの一部が残っていた。URLから後は、区切りまですべて取り除く。`testOnlyTheSecretPartsOfTheAddressAreTakenOut`。
  - UIDに引数が付いていても、同じ予定の印がそろう。`testTheAddressInAnIdentifierKeepsItsEventsTogether`。
  - 「この回から後」を取り消した後に、その最初の回だけが変わっても、後の回は取り消したままにする。`testACancellationFromOneStartOnIsComplete`。Windows版の知らせで見つけた。
  - 読み込みの途中で非表示にしたカレンダーは、その結果を保存しない。`testACalendarHiddenWhileItIsReadKeepsWhatItHad`。Windows版の知らせで見つけた。
- 通常時間割：行を3等分した表で、半分を超える時限が同じ線を持つと、2クラスの合同授業が片方から消えていた（公開していない不具合）。クラスの境目の線を持つ時限があるときは、行の高さの約3割以上離れた線を境目とみなさない。`testSharedLessonsOfEqualPartsStayWhenMostPeriodsHaveTheirLine`。
- 通常時間割：表の一番下の線と、すぐ下の注記の枠の線が同じ所で途切れていると、注記が授業に混ざっていた（公開版にもあった）。`testANoteBelowAnInterruptedTableLineIsNoPartOfTheLastLesson`。
- 試験返却：「通常の授業時間」と書かれた期間に入らない日の列があるとき、時刻を推測せずエラーにする（公開版は通常の時刻を付けていた。Android版の知らせで見つけた）。`testAReturnDayOutsideTheNotedDaysIsRefused`。
- コードを読んだ範囲でiOSでは起きないもの：表の下の欄を最後のクラスの授業として読むこと、日付の寄せ方で返却のPDFを拒否すること、応答しない読み取りを待つ更新確認が終わらないこと、休憩中の授業がウィジェットで先に出ること、通信の上限を超えて読み続けること。

## 2026-12-26 d1494899 のレビュー後の修正

- LinuxのCI（51961385315、`d1494899`）は成功（Swift 1,046件、Python 610件）。
- カレンダーのファイル：登録用のURLの中に `:` があっても取り除く。前に付いた言葉は残す。`calendar.pdf` のように、登録用のURLに文字が続く別のURLは変えない。`testOnlyTheSecretPartsOfTheAddressAreTakenOut`。
  予定の識別子（UID）から取り除いた所には、元の文字が分からない印を残す。同じ予定の取り消しが効かなくなっていた。`testTheAddressInAnIdentifierKeepsItsEventsTogether`。どれも公開していない不具合。
- 一番上のクラス：見出しの帯の下の線が2.5ポイントずれている時限が多いと、見出しを授業として読んでいた（公開していない不具合）。同じ線とみなす幅を2ポイントから3ポイントにした。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- アプリを開いたときの最初の読み込みを中止したら、保存済みの資料の読み直しも始めない。`test_actual_dispatch_retains_review_after_failure_and_closes_only_after_success`。試験・返却も同じ直し方で、こちらは画面だけ。
- 復旧の読み取り：1限の枠の中に区切り線がある表で、行が途中から始まり、上の授業が欠けていた（公開版にもあった。Windows版・Android版の知らせで見つけた）。`testLayoutRecoveryKeepsTheLessonAboveADivisionOverTheClassName`。
- 補講がまだ載っていない補講日に、ホームで「授業はありません。」と出ていた（公開版にもあった。Android版の知らせで見つけた）。「補講の登録はありません。」にした。`testWeekdaySupplementaryCardAndHeaderAvoidDuplicateTitles`。
- 残したもの：採用済みの復旧結果は読み直さないので、以前に欠けたまま採用した結果は、復旧をやり直すまで直らない。
- コードを読んだ範囲でiOSでは起きないもの：元の試験PDFがなくなった状態で解析の版が上がると通知の予約が消えること（保存した写しを読み直す）、全日休みの週に個人予定を出すと終了すること。

## 2026-12-26 0456653b のレビュー後の修正

- LinuxのCI（51960853319、`5f99aa70`）は失敗。新しい型の名前がアプリの別の型と重なり、Swiftのテストをコンパイルできなかった。Pythonの610件は成功。`OwnCalendarAddress` に変えた。
- LinuxのCI（51958774457、`0456653b`）は成功（Swift 1,044件、Python 610件）。最初の試行では、変えていない `test_links_model_lifecycle` のコンパイルが60秒の制限で打ち切られた。同じコードで失敗した組だけを動かし直して成功した。
- 一番上のクラス：低い見出しの帯のすぐ下で多くの授業が分かれている表で、上の授業が消えていた。月曜1限にある線を先に使う。`testShortUpperLessonsUnderALowHeaderBandAreKept`。
- カレンダーのファイル：登録用のURLは、題名・場所などの文の中だけで、同じ宛先を指すものを書き方によらず取り除く。別のURL、普通の言葉、日時の時差の名前は変えない。`testOnlyTheSecretPartsOfTheAddressAreTakenOut`、`testTheAddressLeavesZonesAndTheLimitCountsAllCalendars`。
  予定の数の上限は、ファイルの中の全部のカレンダーを合わせて数える。
- 保存済みの資料の読み直しを中止したら、待っていた次の読み直しも始めない。`test_actual_dispatch_retains_review_after_failure_and_closes_only_after_success`。試験・返却も同じ直し方で、こちらは画面だけ。
- 残したもの：登録したカレンダーの削除で、キーチェーンの後始末が終わるまで、別のウインドウに予定が残って見えることがある。後始末が終わると消える。
- Windows版で見つかった画面の失敗（時間割が古い位置へ戻る、離れた画面へ戻される、検索語が残る、4月・10月の週の範囲、空き時限の時刻）は、コードを読んだ範囲ではiOSで起きない。

## 2026-12-26 ec585047 のレビュー後の修正

- LinuxのCI（51956065821、`ec585047`）は成功（Swift 1,043件、Python 610件）。
- 一番上のクラス：見出しの帯があるとみなすのを、クラス欄が時限の見出しのすぐ下から始まるときだけにした。帯のない表では、全時限を分ける線があっても上の授業を残す。帯の下の線が少しずれて一部欠けていても、見出しを授業として読まない。
  `testLessonsDividedOnMostDaysKeepTheirUpperParts`、`testLessonAboveADivisionOverTheClassNameIsKept`、`testUnevenHeaderBandOfTheFirstClassIsNotALesson`。
- カレンダーのファイル：登録用のURLは、別の書き方（ポート番号、`/` の有無、`%` の表記）でも取り除き、長い部分はそれだけでも取り除く。関係のないURLは壊さない。`testOnlyTheSecretPartsOfTheAddressAreTakenOut`。
  予定の数の上限は、読めない予定も数え、並び順で結果が変わらないようにした。`testOtherContentIsRejected`。
- LinuxのCI（51957681667、`ad5f339c`）は失敗。足したテストの変数名が重なり、Swiftのテストをコンパイルできなかった。Pythonの610件は成功。名前を直した。
  次のCI（51958122153、`d52700a2`）はSwiftの1,044件中1件が失敗し、Pythonの610件は成功。照合用の読み取り（`parseCertified`）に見出しの下端を渡し忘れ、帯のない表で上の授業が消えていた。省略できない引数にして渡した。`testLessonAboveADivisionOverTheClassNameIsKept`。

## 2026-12-26 6c8a82d5 のレビュー後の修正

- LinuxのCI（51954576789、`6c8a82d5`）は成功（Swift 1,042件、Python 610件）。
- 一番上のクラス：多くの曜日の授業が同じ高さで上下に分かれ、月曜1限だけ分かれていないとき、区切り線を見出しの帯の下端と取り違え、上の授業が消えていた（公開していない不具合）。`testLessonsDividedOnMostDaysKeepTheirUpperParts`。
- カレンダーのファイル：予定の中に書かれた登録用のURLは、ポート番号が付いていても、秘密の部分を取り除く。`testAnAddressIsRegisteredReadAgainAndRemoved`。

## 2026-12-26 e5cd6420 のレビュー後の修正

- LinuxのCI（51953027511、`e5cd6420`）は成功（Swift 1,040件、Python 610件）。
- 一番下のクラス：縦線の切れ目が3ポイント近くあっても、授業を残す。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- カレンダーのファイル：「この回から後をすべて取り消す」という知らせを、読めない予定として数えない。登録したカレンダーで、取り消した予定が残らないようにした。`testACancellationFromOneStartOnIsComplete`。
  予定の中に書かれた登録用のURLは、大文字と小文字が違っても取り除く。`testAnAddressIsRegisteredReadAgainAndRemoved`。
- 授業変更：曜日だけの行を除外するときも、読める方の更新日時を使う。`testUnreadableUpdateTimeDoesNotStopTheSkippingOfAnotherRow`。

## 2026-12-26 9e12cbb6 のレビュー後の修正

- LinuxのCI（51951201154、`9e12cbb6`）は成功（Swift 1,039件、Python 610件）。
- 一番下のクラス：縦線が、クラス欄の下の線の少し下で切れていても、授業を残す。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- 更新確認：選び直したファイルの読み込みが始まる直前に、中止と決めない（モデル側は画面だけ）。
- 授業変更：2つの更新日時の列の片方が「-」のような文字でも、読める方を使う。`testUnreadableSecondUpdateTimeDoesNotStopTheReading`。公開版にもあった。
- カレンダーのファイル：予定の取り消しを知らせるファイル（`METHOD:CANCEL`）を予定として表示しない。`testAMessageThatCancelsShowsNoEvent`。
  保存すると上限を超えるファイルは、登録の時点で断る。`testOtherContentIsRejected`。

## 2026-12-26 562b4354 のレビュー後の修正

- LinuxのCI（51949428287、`562b4354`）は成功（Swift 1,039件、Python 610件）。
- 一番下のクラス：下の線が太い縦線の内側で終わっていても、授業を残す。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- 更新確認：同じ画面更新の間に別の確認が続いても、先の確認の結果を取り違えない（画面だけ）。選び直しがほかのファイルの終わりを待つ間は、中止と決めない（`testAQueuedCheckWaitsForTheEndOfASelection`）。
  選び直した直後に、要らなくなった順番待ちの確認で読み直さない（画面だけ）。この3つは公開版にもあった。
- カレンダーのファイル：読めない繰り返しでは、追加の日付（RDATE）も出さず、最初の1回だけを出す。`PersonalCalendarFileTests`。

## 2026-12-26 83a6c9f0 のレビュー後の修正

- LinuxのCI（51947989042、`83a6c9f0`）は成功（Swift 1,039件、Python 610件）。
- 一番下のクラス：縦線の切れ目が1ポイントを超えていても、授業を残す。判定は「クラス欄の下の線の少し下を縦線が通るか」だけにした。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- 更新確認：中止したか、待つのをやめた確認が、順番待ちに残って後から余分に読み直すことをなくした（待ち行列の後始末は画面だけ。要るかどうかの判断は `testAQueuedCheckWaitsForTheEndOfASelection`）。
- 止まった確認が、続けて始まった別の確認の結果を自分の結果にしない。選び直しが時間切れで再試行を待つ間は、結果を決めない（同じテスト）。

## 2026-12-26 43d7a5f7 のレビュー後の修正

- LinuxのCI（51946521688、`43d7a5f7`）は成功（Swift 1,039件、Python 610件）。
- 更新確認：ファイルの選び直しが通信の失敗で再試行を待つ間に、順番を待っている確認が使い捨てになっていた。再試行が終わってから確認する。通常時間割・授業変更は `test_invalid_year_blocks_change_acquisition_without_stalling_other_queued_materials`。試験・返却も同じ直し方で、こちらは画面だけ。
- 選び直しで止まった確認は、選び直しが終わるまで待ち、新しいファイルを取れなければ中止と伝える。`testAQueuedCheckWaitsForTheEndOfASelection`。
- 一番下のクラス：高い行で30ポイントより下まで続く授業、縦線の途中の切れ目、途中で切れた全時限の枠も正しく扱う。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。

## 2026-12-26 67c85fc2 のレビュー後の修正

- LinuxのCI（51945503924、`67c85fc2`）は成功（Swift 1,038件、Python 610件）。
- 一番下のクラス：表の縦線がクラス欄の下の線をわずかに越えているだけのとき、全時限を覆う枠を授業として読まない。低い行でも30ポイント下まで続きを探す。形を組み合わせた96通りの表もテストに入れた。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- 合同授業：低い行で、区切り線の一部だけが10ポイントより離れているときも、両方のクラスに残す。`testLessonSharedWithAPartOfTheNeighbouringRowStaysInBothClasses`。
- 順番を待っている更新確認は、ファイルの選び直しが終わるまで待つ。選び直しが新しいファイルを取れなければ、確認の結果を伝える。取れたが読み取れなかったときは、選び直したと伝える。`testAQueuedCheckWaitsForTheEndOfASelection`。

## 2026-12-26 93d8ef93 のレビュー後の修正

- LinuxのCI（51941786868、`93d8ef93`）は成功（Swift 1,037件、Python 610件）。
- 一番下のクラス：線の形ごとに条件を足すのをやめ、「左右の縦線がクラス欄の下の線を越えて続くか」だけで決める形に作り直した。縦線のわずかな切れ目、低い行、線の多いページも扱える。全時限を覆う枠は、近くても読まない。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
  区切り線・下端・ずれ・切れ目・結合を変えた架空の表1,680通りで、公開版と同じく授業がすべて残った。
- 合同授業：区切り線の高さが時限ごとに少し違うとき、片方の時限だけ抜けていた。テストがクラス名だけを見ていたため見逃した。時限の数も確かめる。`testLessonSharedWithAPartOfTheNeighbouringRowStaysInBothClasses`。
  重なり・時限の数・線のずれ・クラス名の位置を変えた架空の表2,304通りで、公開版と同じ結果だった。
- 架空の表4,500枚の読み比べは、前と同じ87件のまま。
- 順番を待っている確認を中止したとき、「確認できませんでした」にしない（画面だけ）。
- 順番を待つ間にファイルを選び直したら、続けて終わった確認の結果ではなく、選び直したと伝える。`testAFileSelectedBeforeAQueuedCheckBeganIsReportedAsTheSelection`。

## 2026-12-26 df56918b のレビュー後の修正

- LinuxのCI（51939944558、`df56918b`）は成功（Swift 1,037件、Python 610件）。
- 一番下のクラス：`df56918b` で入り、公開していない不具合を直した。区切り線の下で2つの時限が1つのセルになっているときと、下の縦線が上と少しずれているときに、授業が抜けた。
  表の下の離れた枠と、全時限を覆う枠は、今までどおり読まない。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- 合同授業：区切り線の高さが時限ごとに少し違うとき、近いほうの部分だけで境目と判断しない。`testLessonSharedWithAPartOfTheNeighbouringRowStaysInBothClasses`。
- 状況の画面から中止した確認も、あとに始まった別の確認の結果を自分の結果にしない。中止した読み込みの状況が年度の切り替えで消えたときは、待ち続けずに中止で終える。`testACancelledRunDoesNotWaitForAReadingThatHangs`。
- 架空の表4,500枚の読み比べは、前と同じ87件のまま。

## 2026-12-26 5511c0c0 のレビュー後の修正

- LinuxのCI（51936488952、`5511c0c0`）は成功（Swift 1,037件、Python 610件）。
- 合同授業：一番上のクラスの欄が見出しの帯まで含むときと、区切り線の高さが列ごとに少し違うときも、両方のクラスに残す。`testLessonSharedWithAPartOfTheNeighbouringRowStaysInBothClasses`。
- 一番下のクラス：表の外側の縦線だけが下へ続いているとき、その下の離れた枠を授業として読まない。その時限の左右の縦線が続いているときだけ、続きを読む。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- 一番下のクラスで、授業の中の区切り線がほかの時限の下端と同じ高さにある形（Android版の作業から知らされた）は、抜けずに読めた。同じテストに足した。
  ほかの時限の下端がクラス欄の下の線から10ポイントより離れている表は、公開版と同じく読み取れないというエラーになる。
- 個人修正の確認を待っている授業変更は、更新確認でファイルが同じだったときも読み直さない。個人修正がなく、確認の操作だけが古くなっていたときは、これまでどおり読み直す。`testUnknownConfiguredYearCannotMatchAttemptOrRequestAutomaticReanalysis`。
- 中止した確認が、そのあとに始まった別の確認の結果を自分の結果にしない。`testACancelledRunDoesNotWaitForAReadingThatHangs`。
- 別のウインドウで消した以前の起点日を、編集中のウインドウから戻さない。`test_countdown_only_withdraws_disabled_owners_after_saving`。
- 架空の表4,500枚の読み比べは、前と同じ87件のまま。

## 2026-12-26 46e95e3d のレビュー後の修正

- LinuxのCI（51934832210、`46e95e3d`）は成功（Swift 1,037件、Python 610件）。
- 合同授業：クラス名が行の真ん中から少しずれていても、座標に端数があっても、重なりが3割なら両方のクラスに残す。`testLessonSharedWithAPartOfTheNeighbouringRowStaysInBothClasses`。
- 一番下のクラス：表のすぐ下にある離れた枠も、授業として読まない。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- 保存済みの資料の読み直しを待っている間は、試験の通知の予約を残す。授業変更は `testClassExamDistinguishesAbsentUnloadedAndUnconfirmedChanges`。試験のPDFと、待っているかどうかの判断は画面だけ。
- 利用者の確認を待っている授業変更を、起動のたびに読み直さない（DBを使うテスト。`ParsingTests+Persistence.swift` の `needsStoredChangeAnalysis`）。
- 再試行を待つ間に中止したとき、状況の見出しを「確認が完了しました。」にしない（画面だけ）。
- 起点日のテストの代わりのコードに、選択クラスの試験の例を足した。
- 架空の表4,500枚の読み比べは、前と同じ87件のまま。

## 2026-12-26 0f79812e のレビュー後の修正

- LinuxのCI（51932935109、`0f79812e`）は成功（Swift 1,036件、Python 610件）。
- カウントダウンの起点日：学校の試験では、別のウインドウで変わった日付を見つけられていなかった。テストの代わりのコードが、アプリと違う日付を渡していたため見逃した。代わりのコードも直した。`test_countdown_only_withdraws_disabled_owners_after_saving`。
- 背景更新で起動したとき、保存済みの授業変更も読み直す。止めた読み込みがまだファイルを使っているときは、終わってから読み直す（どちらも画面だけ）。
- 合同授業：重なりがちょうど3割のときと、行が低い表でも両方のクラスに残す。`testLessonSharedWithAPartOfTheNeighbouringRowStaysInBothClasses`。
- 一番下のクラス：表と離れた枠を授業として読まず、縦線が部分に分かれていても続きを読む。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- 続けて始めた別の更新確認の結果を、先の確認の結果にしない。`testTheFirstEndedCheckStaysTheAnswer`。
- 学校年度の入力中は、待っている更新確認も始めない（画面だけ）。壊れた前の資料の読み直しも、その版では1回だけにする。
- 架空の表4,500枚の読み比べは、下の節と同じ87件のまま。

## 2026-12-26 392c9341 のレビューとLinuxのCIの後の修正

- LinuxのCI（51926836940、`392c9341`）は失敗。Swiftの1,035件とテスト一覧は成功し、Pythonの5件が失敗した。4件は、変えた関数が使う名前が代わりのコードになかっただけ。
  残る1件は、年度が無効な間に選んだ授業変更を捨てずに待たせるようにした変更に、期待値が合っていなかった。待たせた選択が、年度が有効になってから順に読まれることも確かめる形にした。
- 合同授業（この版の修正で入り、公開していない不具合）：2つに分かれた行の3分の1ほどを使う合同授業が、片方のクラスから消えた。`testLessonSharedWithAPartOfTheNeighbouringRowStaysInBothClasses`。Android版の作業から知らされ、架空の表で再現した。
- 一番下のクラスで、クラス欄の下の線より10ポイント以上下で終わる授業が抜けた（同上）。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。表の下にある別の線や枠は読まない。
- 返却時間割の見出しの下の線が、すき間なく並んだ部分に分かれていると、見出しを授業として読んだ。`testInterruptedRuleBelowTheReturnHeadingsKeepsThemOutOfTheLessons`。
- 保存済みの資料の読み直し：背景更新でアプリが起動したときも読み直す（画面だけ）。前の資料を読み直せなかったときは、その版では1回だけにする。`testOnlyResultsOfAnEarlierParserAreReadAgain`。
- 学校年度の入力を待っている選択は、保存期間の切り替えで捨てる（画面だけ）。入力の途中では、ほかの処理が終わっても読み始めない。`test_invalid_year_blocks_change_acquisition_without_stalling_other_queued_materials`。
- ファイルの詳細画面から中止したときも、止まらない読み込みを待たずに確認を終える。`testACancelledRunDoesNotWaitForAReadingThatHangs`。
- カウントダウンの起点日も、編集中に別のウインドウで変わっていたら上書きしない。`test_countdown_only_withdraws_disabled_owners_after_saving`。
- 土日の補講日と曜日振替の日は、授業変更が未取得なら、ウィジェットでも「授業はありません。」と断定しない（画面だけ）。
- 個人のカウントダウンに、関係のない学校行事の失敗を出さない（画面だけ）。取り消しの通知の識別は、対象の並び順によらない。`testWithdrawalsOfDifferentChangesInOneSlotAreDifferentNotices`。
- クラスの境目の決め方を変えたため、架空の表4,500枚（授業192,087件）を `392c9341` と読み比べた。所属の誤りはどちらも87件、二重表示と抜けはどちらも0件。この表には合同授業がない。
- 手元（Linux）：構文とソースの検査と、関係するSwiftのテスト、Pythonのテストが成功。画面とデータベースはCIで確かめる。

## 2026-12-26 Android版の失敗と以前の指摘を確かめて直したもの

Android版で起きた失敗と、以前のソース調査で挙がった指摘を、1件ずつiOSのソースと小さな検査で確かめ、起こるものだけを直した。実際の資料や端末で起きた記録はない。「画面だけ」と書いたものは、Appleの環境だけのコードで、専用の自動テストがない。

- 試験・返却のPDF：途切れた罫線、半分だけの時限の区切り（R442）、見出しと最初の日の間の空き。決まりは `docs/pdf-specification.md`、検査は `SpecialScheduleTests.swift`。
- 通常時間割：最後のクラスより下に出た区切り線で、授業がとなりのクラスに入らないようにした。`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`。
- 解析の版が上がったとき、保存済みの通常時間割と試験・返却も、アプリを開いたときに手元の写しから読み直す。`testOnlyResultsOfAnEarlierParserAreReadAgain`、`testPreviousVersionAnalysisStillProvidesSelectedSource`。同じファイルで確認待ちになった行に、古い版の結果を残さない。`testAnEarlierParsersAnswerForTheSameFileIsNotKept`。
- 授業変更の見出し：以前の版が確認前のファイルを確認済みと記録していることがあるため、確認の記録を別に持つ。`testConfirmedHeadingRowStaysChosenWhenItsTextIsRepeated`。
- 授業変更の編集画面（画面だけ）：確認の計算が終わる前の古いまとまりに操作しない。反映中と開き直している間は入力を止める。同じシート・見出し行を選び直しても、入力を捨てない。
- 更新確認の結果：直後に自動確認が始まっても、手動の確認の結果を失わない。ファイルの読み込みが止まらないときも、中止した確認は終わる。`FileCheckRunTests`、`testAnAutomaticCheckKeepsTheEndedManualResultReadable`。
- 学校年度の入力：打っている途中の年度で確認画面を閉じたり、待っている選択を捨てたりしない（画面だけ）。
- カウントダウン：編集中に別のウインドウで変更・削除された設定を、古い内容で上書きしない。`testAnEditorSavesOnlyOverTheSettingItWasOpenedWith`。アプリを開いている間に通知が届いたら、続きを予約する（画面だけ）。
- 通知：同じ時限で別の変更が取り消されたら、別の通知として送る。`testWithdrawalsOfDifferentChangesInOneSlotAreDifferentNotices`。
- ウィジェットと「今日の予定」：休み時間、時刻の分からない授業、未確認の日、未取得の変更と行事、保存期間の後、端末の時計を戻したとき、日ごとのカウントダウンと時刻。`WidgetSnapshotTests` と `CountdownTests`。個人予定の消去は、画面の処理の外で行う。
- 授業の詳細で、まとめた時限ごとに違う元の記載を出す。`testMergedPeriodsKeepEachPrintedText`。シラバスの候補に同じ名前があるときは、科目コードと年度で見分ける。`testCandidatesWithTheSameNameShowWhatDiffers`。
- 試験・返却の通知から、表示しているクラスに関係のない日へ移らない（画面だけ）。
- 状況：アプリを開いて止まった背景更新を「時間切れ」としない（`test_notification_settings_lifecycle.py`）。一度も取得していないデータに「更新があります」と出さない。学校行事の失敗は、確認した年度だけに出す（あとの2つは画面だけ）。
- 認証：サーバーが断った認証は使い回さず、次の操作で認証し直す（画面だけ）。
- 保存データを開けないときも、公開されている学校行事は読み込む（画面だけ）。
- PDFの復旧：2つのウインドウで開いたときは、片方だけが操作する（画面だけ）。
- 直さなかったもの：通知センターが受け付けた直後にアプリが終わると、同じ通知がもう一度届くことがある。直すと送り漏れが起こり得るため、今の動作を残す。
- テスト一覧を `CountdownModel`、`SchoolEventsModel`、`PDFRecoveryView`、`WidgetSnapshot`、`ChangeWorkbookEditorView` で、失敗索引を `別の画面`、`カウントダウンを設定`、`recovery-`、`change-group`、`events-check-result` で検索した。
- 手元（Linux）：構文とソースの検査と、カウントダウン・シラバス・通知・試験の状態・更新確認・時間割の135件が成功。画面とデータベースはCIで確かめる。

## 2026-12-26 個人予定にURL・ファイルのカレンダーを追加（#265）

- 利用者の決定：アプリを開いている間は15分ごとに読み直す。名前と日時がちょうど同じ予定は、端末のカレンダーと合わせて1つにまとめる。登録の数に上限を付けない。ファイルは元のファイルを読み直す。表示の決まりは docs/timetable-tab.md「URL・ファイルのカレンダー」。
- 繰り返し・時差・例外・移動した予定は `PersonalCalendarFileTests` で確かめる。`tests/fixtures/calendar-recurrence.json` はWindows版と同じ架空のデータで、別のライブラリで求めた結果420件と比べる。
- 登録・保存・読み直しの失敗・削除・同じ予定のまとめ方は `RegisteredCalendarTests`（通信とキーチェーンは架空のものに置き換える）。画面は `testACalendarAddedByItsAddressShowsItsEventsWithoutTheLink` と画像4枚で確かめる。
- 実際のキーチェーン、通信、ファイルの選択と読み直しは、CIでは確かめていない。
- 失敗索引を `personal-events` と `typeText` で検索した。文字の入力は、値がすべて入るまで待つ既存の書き方に合わせた。
- 手元では構文とソースの検査だけを行った。テストはCIで確かめる。

## 2026-12-26 cf124cc8 のレビュー後の修正

- 時限ごとのクラスの境目：自分のクラス欄の線がある時限はその線を使い、残りは、その過半数が共有する線を使う。`PDFParsingTests+Timetable.swift` に、半数ずつ線が違う表を足した。
- 見出しの確認を待っている間は、保存した訂正を照合しない。除いた行は、文字列ではなくセルと見出しで見分ける。`ParsingTests+Persistence.swift`。
- 授業変更の解析の版を18に上げ、保存済みの同じファイルも読み直す。
- 更新日時の列に日付の書式がない数値があるときも、読めない日時として扱う。`ParsingTests+Workbook.swift`。
- 学校のデータを入れ替えたとき、アプリを開いたままなら、利用者による一時停止を残す。

## 2026-12-26 3c496ee7 のレビュー後の修正

- 時間割の境目：過半数の時限がクラス欄の線で終わっていても、残りの時限は自分たちが共有する線を使う。近い線と、より多くの時限にある線が食い違うときは決めず、公開版と同じ所属を残す。`testEachPeriodKeepsItsOwnBoundary` と `testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons` に例を足した。
- 授業変更：訂正が済んだ行と取り消した行も、文字列ではなくセルと見出しで見分ける。`testExcludingAChangedRowKeepsTheEarlierRowWithAnotherNote`。
- 個人予定（#265）：保存するのは表示に使う行だけにし、内容に書かれた共有URLは取り除く。1件も読み取れない内容では置き換えない。読み取れない例外や「これ以降」の変更がある繰り返しは、確かな分だけを出す。追加の日時ごとの長さを使う。片方の削除に失敗しても、もう片方は消し、次に開いたときにやり直す。`PersonalCalendarFileTests` と `RegisteredCalendarTests`。
- 続くレビューで直したもの：クラス欄の線がある時限が混ざっていても、残りの時限は10ポイントより遠い線まで探す。Outlookの終日の予定は、UTCで書かれた例外と終わりをカレンダーの時差で日付に直す。開始のない取消や、読めない変更も、置き換える回を消す。追加したカレンダーどうしの予定はまとめない。
- クラスの境目の決め方は、架空の表1,500枚（授業の線のずれ5種類×3〜15ポイント、区切りの間隔12・16・20ポイント、授業約64,000件）を公開版と同じ条件で読み比べて選んだ。所属の誤り・二重表示・抜けは、公開版が7,252件、前の修正が121件、共有する線が決まらないときに重なりの大きいクラスへ入れる今の方法が23件。公開版で正しかった授業が誤りになったのは1件（ずれ15ポイント）。重なりだけで決める方法は、線を探す方法より誤りが増えた。実際の資料でこの形を確認した記録はない。
- 個人予定：取り消された繰り返しは、それより古い変更も表示しない。同じ回を日付とUTCで書いた変更は1つとして扱う。開始を書かない全体の取消も読む。
- 一番上のクラスの補助の見出しは、4分の3以上の時限が共有する線で終わる。なければ、1限が半数以上と共有する線で終わる。それ以外の線は授業の区切りとして扱う。一番下のクラスの授業は、表の下の線がずれていても残す。
- 時差は、ファイルの説明より、OSが知っている地名を優先する（Windows版と同じ）。レビューでは逆の指摘があったが、配信サービスの説明は今の規則だけのことが多いため変えていない。
- 端末のカレンダーどうしの同じ予定は、公開版と同じく別々に表示する。まとめるのは、端末のカレンダーと、追加したカレンダーの間だけ。
- 非表示から表示に戻したときの15分ごとの読み直しは、Appleの環境だけのコードで、自動テストがない。

## 2026-12-26 全体CI 51789628060 で見つかった失敗の修正

- 対象は公開済みの `89c0dfed`。失敗の記録は `docs/ui-test-failures.md` の先頭にある。
- `testLessonSyllabusStaysOpenAndReturnsToTheLesson` の「開いたまま」の確認を、見失ったときにすぐ1度だけ見直す形に直した。ブラウザは、開くたびにページの読み込みがちょうど1回であることも確かめる。検索語は `testLessonSyllabusStaysOpenAndReturnsToTheLesson`、`waitForNonExistence`、`does not have a process ID`。同じ書き方はこの2か所だけだった。
- 通知の許可画面を使う2つのテスト（`testNotificationPermissionPromptAndDenial`、`testNativeLocalizedBackgroundUpdateDeliversOneAndMultipleChanges`）だけを動かすジョブは、Simulatorの準備完了から10分待って始める。`test_notification_permission_probe_waits_for_the_simulator_to_settle` で両方を確かめる。診断用のワークフローの制限時間も合わせて延ばした。
- やり直し前のSimulatorの再起動が実際のCIで動かなかった点を直した。以前のテストは、偽の `xcodebuild` が要求の記録を自分で出していたため見逃していた。実際と同じく端末のログからだけ流す形に変えた。
  まとめて動かすジョブの2つ目以降でも再起動できるように、記録のファイルを部分ごとの片付けの対象から外した。`test_an_unanswered_permission_request_in_a_later_part_also_restarts_the_device` は、以前のファイル名に戻すと失敗する。実際のSimulatorでの再起動は未確認。
- 1回目だけ失敗したテストも調べ、訂正の件数の文、カウントダウンの名前の入力、中止後の終了待ち、変更の確認の準備を直した。検索語は `requirePreview`、`typeText`、`waitForNonExistence`、`fixture-ready-timeout`。変更の確認の2件は原因が未確定で、次に区別するための記録を足した。
- 全体CIは、失敗したジョブだけの再実行（試行2、修正前の `89c0dfed`）で47ジョブすべて成功。2件は1回目に失敗し、ジョブ内のやり直しで成功した。うち1件は照会の時間切れで、原因は未確定。停止時の記録を、やり直しで成功したときも残すようにした（`test_passed_collection_prints_the_spindump_of_a_case_that_needed_its_retry`、全件がやり直しになった段階は `test_a_phase_whose_every_case_needed_its_retry_still_prints_the_first_spindump`、手動の修正は `test_a_passing_retry_prints_the_first_runs_spindump_once`）。
- 試行1の画像の一覧を目で確認した（iOS 27の日本語と英語、iOS 26の日本語の一部、小さい画面、大きい文字、iPad、Duo）。配置の崩れはなかった。`files-cancellation-completed` では、中止が終わった後も「更新確認」の欄に「ファイルを取得中」または「ファイルへのアクセス待ち」が残る。この画像だけは、iOS 26と27、日本語と英語の4枚を並べて見比べ、すべて同じだった。アプリ側の表示の問題で、下のとおり直した。iOS 26の英語のほかの画像と、ウィジェットの画像は見ていない。
- 上の表示の修正：`FileRefreshControls` の処理中の行は、`ForEach` の中で処理の状態を直接読んでいた。SwiftUIから見ると入力が変わらず、最初の表示が残ったと推定している。処理中のファイルと状態を配列にして渡す形へ変えた。`testFileOperationShowsCancellationAndSaveFailure` で、行が「ファイルを取得中」になってから中止し、中止後に更新確認の行とファイルの行の両方が「中止しました・終了待ち」へ変わることと、終わった後に更新確認の行が残らず、ファイルの行が「確認を中止しました」になることを確かめる。取得と中止後の待ちは、テストが画面を確かめてから次へ進める（上限はどちらも120秒）。失敗索引を `取得中|アクセス待ち|FileRefreshControls` で検索し、同じ現象の記録はなかった。Macでは未確認。
- 手元（Linux）：構文、fixtureのソース、UIの実行手順・やり直し・UI一覧・Simulatorの記録・手動の修正のPythonのテスト152件（うち18件は環境によるスキップ）に失敗なし。レビュー後の修正では、関係する119件（うち17件はスキップ）を動かし、失敗なし。Macでは未確認。

## 2026-12-26 Android版の作業で見つかった6件の修正

- Android版の調査で見つかり、iOSのソースでも起こり得ると読み取れた不具合を直した。実際の資料や端末で起きた記録はない。残りの5件（#266〜#270）は下の節で直した。
- 通常時間割：最初の時限のセルがクラス名より上の線で分かれていると、上の授業が抜けた。`testLessonAboveADivisionOverTheClassNameIsKept`（最初のクラスの見出し帯の有無と、後のクラス。2つの解析器）と `testUnevenHeaderBandOfTheFirstClassIsNotALesson`（見出し帯の下の線がずれている表と、途切れている表）、`testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons`（授業の線とクラス欄の線がずれた表）、`testDividedLessonUnderAGapOfTheHeaderBandIsKept`（見出し帯の線が途切れた列で、授業が分かれている表）。
- 試験・返却のPDF：切り抜きで見えない罫線も表の線として読んでいた。`testRulesOutsideTheClippedAreaAreNotVisible`（範囲の計算）と `testNativeSpecialReaderIgnoresRulesHiddenByAClip`（PDFの描画命令から。Macだけで動く）。
- 授業変更の訂正：別の行が未確認のまま、時限や月日の訂正を取り消すか別の値に変えると、前の訂正の結果が残った。`testWithdrawnOrReplacedPeriodCorrectionDoesNotStayWhileAnotherRowIsPending`（同じファイルと、行が動いた更新後のファイル）、`testWithdrawnCorrectionsOfIdenticalRowsDoNotStayAfterTheFileChanged`（内容が同じ行。まとめて、または1つずつ取り消す）、`testCorrectionEndsWhenItsColumnGetsAnotherHeading`（時限の列を変えたとき）、`testCorrectionMadeAgainAfterItsWithdrawalIsKeptWhileItsRowIsPending`（取り消した後に同じ行を直し直したとき）、`testExcludingARowKeepsAnotherRowWhoseValueDiffersOnlyInSpacing`（空白だけが違う行）。内容が同じ2行の片方だけが数値のセルで、更新後にもう片方が消えた場合は、保存した結果にセルの種類が残っていないため、前の結果が残ることがある。
- 授業変更の見出し：使わない列の見出しを空にして保存すると、次の確認で保存した訂正が外れた。`testEmptiedOptionalHeadingKeepsSavedCorrectionsOnTheNextAnalysis`。
- 未確認の行がある資料を何度も確認すると、前の版の変更の順が毎回逆になった。`testRepeatedAnalysisOfAPendingFileKeepsTheNewestRetainedChange`（逆のまま保存されたものを、読み直す前から正しい順で表示することも確かめる）。
- 裏での更新が、開いている変更の確認画面を閉じた。`test_paused_files_do_not_start_background_work_before_foreground_return` で、確認画面を残す指定を確かめる。
- 解析の版は通常時間割を35、試験・返却を41に上げ、保存済みの同じファイルも読み直す。
- 失敗索引を `ChangeReview`、`確認画面`、`罫線` で検索し、同じ現象の記録はなかった。
- 手元（Linux）：Swiftのテストのうち、時間割・変更・試験・復旧・保存に関係する976件が成功。その後の最後の修正では、新しいテストを含む18件だけを動かして成功し、残りはCIで確かめる。最初に足した4つのテスト（授業の抜け、訂正の取り消し、空の見出し、前の版の順）は、直す前のコードに戻すと失敗することも確かめた。切り抜きのPDFのテストと画面のソースはLinuxでは構文だけを確認した。Macでは未確認。

## 2026-12-26 #266〜#270の修正

- #266：1904年基準の日付の補正を、読み取りと同じ「月日」の列にかける。`test1904DatesAreCorrectedInTheColumnWhichIsRead`。
- #267：同じ内容の見出し行が2つあっても、確認済みの同じファイルでは選んだ行を使う。`testConfirmedHeadingRowStaysChosenWhenItsTextIsRepeated`。
- #268：更新日時と認識した列は、すべてエラー値や数式を許す。読める列があればその日時を使う。ほかの列のエラー値は読み込みを止める。`testUnreadableSecondUpdateTimeDoesNotStopTheReading`。
- #269：手元のLinuxで、65,536件の表を128個作ると、文字幅で約260MB、文字の対応で約390MB使った。1ページのフォント全体で合計524,288件までとし、超えたら R440／R441 で断る。`testFontTablesOfAPageShareOneLimit` と `testNativeReadersLimitTheFontTablesOfAPage`（Macだけで動く）。
- #270：利用者による自動確認の一時停止を端末に保存し、裏で読む前に確かめる。画面で再開したときと、アプリを開いたときに消す。保存期間の切り替えによる停止は保存せず、切り替えが済んだら解除する。`testTheUsersPauseIsSavedApartFromTheAppsOwnPause` と `test_paused_files_do_not_start_background_work_before_foreground_return`。
- 失敗索引を `一時停止` と `月日` で検索し、同じ現象の記録はなかった。
- 手元では構文とソースの検査だけを行った。テストはCIで確かめる。

## 2026-12-25 返却時間割の分かれたクラス欄と、中サイズの「今日の予定」の場所（0.1.679で公開）

- 返却時間割：Android版の作業で、クラス名の欄が上下に分かれて片方だけに名前があると、名前のない側の授業が警告なしに抜けると分かった。0.1.677のソースに架空の表を入れて動かし、iOSでも、エラーが出ず、17クラスの範囲を確認済みとしたまま授業が1つ消えることを確かめた。
- `returnClassRows` で、クラス名のない欄も、全時限の列を横切る罫線までは同じクラスの行として読む。所属が決まらない授業があれば R439 で止める。版を39から40に上げ、同じファイルも読み直す。
- 検索した既存テスト：`testReturnScheduleTreatsHorizontallyDividedCellAsTwoLessons`、学年帯の2件。クラス欄が分かれる表はなかったため、`testBlankPartOfADividedReturnClassCellBelongsToTheSameClass`（上・下・最後のクラス。ほかの授業が変わらないことも比べる）と `testBlankReturnClassCellOfAnUnknownClassIsAmbiguous` を足した。
- 差分レビュー（別エージェント）の指摘で、一番下のクラスの抜けと、抜ける授業のない表までエラーにする点を直し、`testLastReturnClassCellCanHaveSeveralBlankParts` と `testBlankReturnClassCellWithoutALostLessonKeepsTheTable` を足した。直した部分の再レビューで、表の下の別の線まで最後のクラスの欄とみなす点と、2クラスにまたがる授業が片方だけに入る点を直し、`testRulesAndNotesBelowTheReturnTableKeepTheLastClass` と `testLessonAcrossTheBorderOfADividedReturnClassCellIsAmbiguous` を足した。
- 最初のクラスより上にクラス名のない欄がある表と、最後のクラスの下でクラス欄自体の罫線が欠けた表は対象外。実物の返却PDFではiOSの解析を試していない。
- ウィジェット：中サイズの「今日の予定」で、時刻のある予定の場所を右端に出す（利用者の指定）。場所を保存するため、設定の説明とプライバシーポリシー（1.7）を変えた。ポリシーは追記で読みにくくなっていたので、利用者の依頼で全文を書き直し、別エージェントの校閲を受けた。旧版に抜けていたシラバスの科目データの取得・保存・削除も、コードで確かめて書いた。終日の予定の場所は表示しないので保存しない。
- `testPlaceIsTheFirstLineOfALocationAndOptionalInAnEarlierFile` を足し、消去のテストに場所を加えた。`WidgetRenderCheck` の架空の予定2件に場所（短いものと長いもの）を付けた。
- UIの失敗索引を `PersonalEvent|ウィジェット|個人予定` で検索した。今回と同じ表示の失敗はなかった。
- 手元（Linux）：`swift test` のうち、返却の行の処理を最後に直した後に試験・返却の86件、その前に復旧・ウィジェットのスナップショット・個人予定が成功。Pythonは配布・UI一覧・通知設定・拒否番号・変更の確認の140件が成功。ウィジェットのソースは構文だけを確認した。全件はCIで確かめる。
- 短いCI（[51764085769](https://github.com/n624-dev/takupoke-ios/actions/runs/51764085769)・試行1、`89c0dfed`）が成功。MacのSwiftのテストは1094件で失敗0。ウィジェットの画像で場所の表示を、画面の画像で設定の説明を目で確認した。
- 利用者の承認で、全体のテストとファイル選択の画面のテストを省いて[公開](https://github.com/n624-dev/takupoke-ios/actions/runs/51786653640)。配信元の版・サイズと、IPA内のアプリとウィジェットの版（0.1.679／679.1）が一致した。
- 未確認：実物の返却PDF、実機での場所の表示、プライバシーポリシーの画面の見え方。

## 2026-12-25 0.1.677 の公開（65c8bbc0）

- Linuxのテスト（[51729136373](https://github.com/n624-dev/takupoke-ios/actions/runs/51729136373)）と、復旧・学校行事・ウィジェットだけのMacのテスト（[51729797595](https://github.com/n624-dev/takupoke-ios/actions/runs/51729797595)、試行1）が成功。iOS 27の手動の修正の2件はジョブ内のやり直しで成功した。
- 利用者の承認で、全体のテストとファイル選択の画面のテストを省いて[公開](https://github.com/n624-dev/takupoke-ios/actions/runs/51742808758)。配信元の版・サイズと、IPA内のアプリとウィジェットの版（0.1.677／677.1）が一致した。

## 2026-12-25 大・特大のウィジェットの教員名（#251、0.1.677で公開）

- 0.1.674の実機で、「次の授業」の大に教員名が出ないと報告があった。教員名の対象は「今日の予定」だけで、その「今日の予定」でも、教室のない授業には教員名を付ける行がなく、教室の名前が長い授業では右に入らなかった。
- 「次の授業」も対象にし、教室の右に入らない授業と教室のない授業には、教員名だけの行を足す。文字の大きさと行の数を優先する。
- `WidgetRenderCheck` に、教室のない2つの授業（教員5人を含む）と、4つの授業の画像を足した。
- 最初の版（`f0e964f8`）の[Macでの描画](https://github.com/n624-dev/takupoke-ios/actions/runs/51716819621/job/159876977979)は成功と判定されたが、画像を見ると、入りきらない一番大きい文字が選ばれ、行事や時間割変更のウィジェットでも中身が切れていた。0.1.674の画像では余白まではみ出したものが234枚中2枚（どちらも「次の授業」の中の一番大きい文字）、この版では294枚中88枚。
- `EnlargedToFit` の `ViewThatFits` の候補を、繰り返しと条件で作る形から、1つずつ書く形に戻した。`WidgetRenderCheck` は余白へのはみ出しも失敗にする。直した版（`65c8bbc0`）では、はみ出しは0.1.674と同じ2枚だけで、教員名を足した2つのウィジェット以外の画像は0.1.674と一致した。描く時間は最長2.24秒、増えたメモリは最大5.2MB。

## 2026-12-25 復旧の終了待ち・曜日振替の指示・元PDFのリンク（#211・#239・#222、0.1.677で公開）

- #211：`RecoveryWaitWatch` を追加。`tests/RecoveryWaitWatchTests.swift` で時間の数え方と表示の条件を、`tests/test_manual_input_lifecycle.py` で実際の `start`・`cancel`・`recoveryWorkerFinished` を「中止しても止まらない認識」につなぎ、同じ資料を再開できないこと、別の資料は復旧できること、遅れた結果を使わないことを確認する。画面は `testRecoveryOffersToContinueAndReportsWorkThatDoesNotEnd` で確認する。
- 案内を出す時間を決めるため、`testRecoveryOCRTimesAndCancellationAreRecorded` で、架空の画像だけのPDF（1・4・12ページ）の認識時間と、中止から終了までの時間を記録した。Macのシミュレーターの値で、実機の速さではない。測定（[51716819621](https://github.com/n624-dev/takupoke-ios/actions/runs/51716819621)）の結果、12ページで最長148秒だったため、2分の案を3分にした。中止は6回とも0.1秒以内に終わり、1分は変えない。
- #239：`timetable` の曜日を行事名より優先する。未知の指示は応答全体を拒否する。
- #222：`sourceUrl` の有無・`null`・公式サイト以外のURLを区別する。
- APIを先に本番へ反映した（[takupoke-api #105](https://github.com/n624-dev/takupoke-api/pull/105)、`edc795f9`）。本番のv1の本文は反映前と同じで、v2の曜日振替7件に `timetable` が付き、照合状態に `sourceUrl` が返り、前回の照合結果も残っていた。
- 差分レビュー（別エージェント）の指摘を直した：照合を終えた年度で確認を繰り返し得た点、新しい行事データを受けた後に2026年度のリンクが戻り得た点、同じ年度に不要な警告が出得た点、中止の測定で終わり方を区別していなかった点、`tools/test-widget.sh` の枚数。
- Linuxで `swift test` の959件が成功した。Pythonのテストは577件が成功し、`test_application_ui_runner` は手元で同時に動かし過ぎて9件が15秒の制限を超えた。同じソース（`7d175fc5`）の[LinuxのCI](https://github.com/n624-dev/takupoke-ios/actions/runs/51712966364)では、この9件を含む全件が成功した。
- 未確認：実機での表示と速さ、アプリから本番のAPIへの接続。

## 2026-12-25 0.1.674 の公開（94842a0f）

- Linuxのテスト（[51692309312](https://github.com/n624-dev/takupoke-ios/actions/runs/51692309312)）と、選んだMacのテスト（[51692955583](https://github.com/n624-dev/takupoke-ios/actions/runs/51692955583)、試行1）が成功。4件はジョブ内のやり直しで成功した（`docs/ui-test-failures.md`）。
- 「今日の予定」の大・特大、小さいiPhoneのダーク、通知から開く画面、言語の切り替えの画像を目で確認し、問題はなかった。
- 利用者の承認で、全体のテストとファイル選択の画面のテストを省いて[公開](https://github.com/n624-dev/takupoke-ios/actions/runs/51702666544)。配信元の版・サイズと、IPA内のアプリとウィジェットの版（0.1.674／674.1）が一致した。
- 未確認：ホーム画面でのダークのアイコン、実機のiPadで2つのウインドウを並べて通知から開く動き。

## 2026-12-25 ダークのアプリアイコンの背景

- `Takupoke/AppIcon.icon/icon.json` のダークの背景を、固定の1色（#18181B）から `system-dark` に変えた。iOSが用意する暗い背景を使い、色は指定しない。明るい表示と前景は変えていない。
- 実機のスクリーンショット（JPEG）で測ると、標準アプリのダークアイコンは上が #1E1E1E 前後、下が #101010 前後のグラデーションだった。測った範囲（標準と他社の11個ほど）で単色だったのは、たくポケだけ。
- テストは変えていない。関係するのはテスト一覧の app-ui の組だが、背景の色を見るテストはない。ビルドは次のMacのCI、見え方は実機で確かめる。
- 手元ではJSONとして読めることと、`tests.test_distribution` の40件の成功（Linux）を確認した。Xcodeでのコンパイルと、ホーム画面での見え方は未確認。

## 2026-12-25 #251・#252 の残りと、ときどき失敗するUIテスト

- #252 を仕様と1つずつ照合した。実装されていなかったのは、iPadでウインドウを2つ並べたとき、「時間割の更新」の通知を、iOS が選んだウインドウで開くことだけ。カウントダウンの通知と同じ方法（`targetScene`）にした。画面でもまだ見ていないもの：この通知の動き、Duo の外側の横向き、シートを開いたままの開閉。
- #251 の利用者の決定：ロック中も内容を隠さない。「今日の予定」の大・特大は、場所が余るときだけ教員名を出す。
- 失敗の原因と対応は[UI失敗索引](ui-test-failures.md)の「全体実行 51563732075」と「small-dark のタブの切り替え」。
- この環境（Linux）で確かめたのは、画面のコードの構文と、PythonとSwiftのテストだけ。型の検査、ウィジェットの画像、2つのUIテストは、次のMacのCIで確かめる。

## 2026-12-25 #243 の残り

- 留学生向けの授業と時間割変更が同じ日に重なる場合（2クラス、共通の変更、留学生向けの変更）の単体テストを足した。アプリのコードを変えずに通った。
- 標準の文字サイズのダークで、ホーム・一覧・時間割・設定の縦と横を撮るため、`small-dark-timetable` のジョブに `testMainTabsStayReadableInPortraitAndLandscape` を足した（`DARK_STANDARD_SIZE_TESTS`）。画像別レビューでも必須にし、ジョブ内の再試行で記録が2つに分かれても、2つのテストがそろえば合格にした。MacのCIではまだ動かしていない。
- 失敗索引を `testMainTabsStayReadable` で検索した。51539296693 で、同じテストが同じ端末のダークのタブの切り替えで失敗している（原因は照会の遅れ。手元で対応、CIでは未確認）。今回の違いは、文字がアクセシビリティ大ではなく標準の大きさであること。
- 残り：次の全体CIの画像を1枚ずつ見た記録と、試験の原本を確認したクラス・曜日の数（原本のPDFがもう一度必要）。

## 2026-12-25 0.1.672 の公開（d4e325d3）

- 公開（利用者決定）：全体CIとファイル選択のテストを省き、所有者の例外（`owner_override`、51601316287 attempt 1）と `picker_skip` で 0.1.672（672.1）を公開した（51673884119、試行1）。0.1.668 からのアプリの変更は、ウィジェットの背景と、個人予定の設定の並び順だけ。
- 公開URLの4添付を認証なしで取得し、`release.json` のSHA-256、IPAのサイズ、版・ビルド（アプリとウィジェット）、コミット、更新内容が合うことを確かめた。固定のSource URLも同じ内容だった。
- 実機で未確認：AltStoreでの更新、置いたままのウィジェットの背景（ライト、ダーク、切り替え）、設定の新しい並び順。

## 2026-12-24 0.1.668 の公開（4cef4f20）

- 公開（利用者決定）：全体CIとファイル選択のテストを省き、所有者の例外（`owner_override`、51554793856 attempt 1）と `picker_skip` で 0.1.668（668.1）を公開した（51559222832）。アプリの画面は、1つ前の `77f487ae` の短いCI 51539296693 で確かめた。その後の変更はウィジェットの見た目、更新内容の文、記録だけ。
- 公開URLの4添付を認証なしで取得し、`release.json` のSHA-256、IPAのサイズ、版・ビルド（アプリとウィジェット）、IPA内のコミット、更新内容が合うことを確かめた。固定のSource URLも同じ内容だった。
- 公開後、同じコミットの全体CI 51563732075 が成功した（試行2）。試行1は `localization-27-settings+notification-language-change` の1件だけが失敗し、自動の再実行で通った。[UI失敗索引](ui-test-failures.md)に書いた。この結果で #237 を閉じた。更新直後の緑のチェックと、4ファイルの確認の「変更あり」「一部失敗」「中止」などは、実機では未確認。
- 利用者の実機（0.1.668）：ウィジェットの個人予定は、普通の表示、クリア、色合い調整で予定と授業を見分けられ、「ウィジェット」をオフにすると消えた。「選択したファイルの更新を確認」のあと、時刻と結果が残った。リンク一覧の更新直後の緑のチェックは、更新するものがなく未確認（自動テストでは確認済み）。授業の途中に重なる予定は、クリアと色合い調整では見ていない。
- 同じ実機の画像で、ダークのウィジェットの背景が黒ではなく明るめのグレーだった。ライトは白、ダークは `#1C1C1E` にすると決めた（利用者決定）。手元で直し、描画の検査の背景も同じ色にした。画面のコードなので構文だけ確認。実際の色と、授業の枠（`.fill.quaternary`）の見やすさは、次の `tools/test-widget.sh` の画像と実機で確かめる。
- 背景の結果：短いCI 51601316287（`d4e325d3`、試行1）の全234枚で、背景はライト162枚が `#FFFFFF`、ダーク72枚が `#1C1C1E` だった。日本語の大を中心に6種類のライトとダークを見て、授業の枠、文字、個人予定が見分けられた。ホーム画面での色と、ライトとダークの切り替えは実機で未確認。
- #237 の「残りの作業」（2026-12-21 のコメント）を1つずつコードと照合し、すべて実装されていることを確かめた。

## 2026-12-24 個人予定の設定の並び順（#254）

- 利用者の決定：「表示する場所」を「カレンダーと連携」のすぐ下に移す。順番は、連携、表示する場所、カレンダーの一覧、「授業とぴったりの予定」。並び順だけの変更。
- `testPersonalEventsFollowTheLinkTheCalendarsAndEachLayer` は、カレンダーの行をスクロールして探し、「表示する場所」がカレンダーより上にあることを確かめるようにした。連携をオフにしたとき、「表示する場所」も消えることを加えた。索引を `testPersonalEventsFollow|personal-events` で検索し、該当は四角の高さの記録だけで、今回とは別の段階だった。
- `d4e325d3` のLinuxのCI 51600431508 と、ウィジェットを合わせた短いCI 51601316287 が、どちらも試行1で成功した。iOS 26・27、日本語と英語の画像で新しい順番を見た。「ウィジェット」がオンでも最初のカレンダーが開いてすぐ見える。

## 2026-12-24 Linuxだけで動くCI（`test-tools.yml`）

- 0.1.668 の後のウィジェットの背景の変更をこのサーバーで検査したとき、Swift（953件ほか）と Python の3組は成功したが、`test_application_ui_runner` の28件で `tools/test-app-ui.sh` の15秒の時間切れが、1回目に12個、2回目に3個、残りの3件だけの3回目に1個出た。時間切れ以外の失敗はなく、どの確認も一度は成功した。別の作業で load が8〜21と混んでいた。混雑が原因と見ているが未確定。制限の15秒は変えていない。
- 利用者の要望で、このサーバーの検査をLinuxのCIで動かせるようにした。既存の `test-tools.yml` に足りなかった検査（文言、日付の書式、PDFの枝番号、全シェル、画面とウィジェットのSwiftの構文）を足し、Python を3台に分けた。分けても609件すべてが1回ずつ選ばれることを確かめた。内容は [開発手順](development.md) の「Linuxだけで動くCI」。
- 作業用ブランチの `c54816e4` で動かし（51581438066、試行1）、5つのジョブがすべて成功した。始まりから約4分。専用の実行マシンでは28件に時間切れがなかった。このCIだけは作業用ブランチで動かす（利用者決定）。

## 2026-12-24 ウィジェットの個人予定と「授業とぴったりの予定」（#264）

- 利用者の決定：「ウィジェット」の切り替え（最初はオフ）、入りきらない日に残すもの（これからの分・授業を優先・朝から順）、アプリとウィジェット共通の「枠と名前」「塗りつぶし」、今週の時間割はアプリと同じ時間軸。表示の決まりは docs/widget.md「個人予定」。
- 並べ方・残す行・表の縮め方・切り替えの時刻・名前の削除は `WidgetSnapshotTests` と `PersonalEventsTests` で確かめる（Linux で成功）。塗りつぶしでは、表示をオフにしたときの細い枠も出ない。
- 画面は `testPersonalEventsFollowTheLinkTheCalendarsAndEachLayer`（設定・塗りつぶしの画像2枚と、ウィジェット用のファイルの中身）、ウィジェットの見た目は `tools/test-widget.sh` の画像で確かめる。短いCI 51539296693（`77f487ae`、試行1）で両方とも成功した。設定、塗りつぶし、枠、オフのときの画面と、ウィジェットの画像を見た。
- 同じ画像で見つけて手元で直したもの。ウィジェットだけの短いCI 51554793856（`4cef4f20`、試行1）の画像で、3つとも意図どおりになったことを見た。1時限だけの授業にぴったりの予定が2件以上ある場合と、アクセシビリティ2より大きい文字は、画像がなく未確認：
  - 今週の時間割の大で、ぴったりの予定が3件あると2件目の名前が「…」だけになった。最後の段を「ほか◯件」だけにした。
  - 特大の大きな文字で、同じ3件のとき科目名の下が枠の線に重なった。下側の枠の幅を計算に入れていなかった。
  - 今日の予定の中の大きな文字で、授業が1件も出ず「ほか4件」だけになった（個人予定がなくても起きる）。残す1件を短い形で出すようにした。
- 同じCIの3つのジョブは、テストの自動のやり直しで成功した。2つ（Application iOS 26 UI A、localization-26-errors-B）はシミュレータのシステム画面の応答なし、1つ（Warning evidence / small-dark）はタブを押しても選択が切り替わらなかった。タブの原因は調べていない。
- レビューで見つけて直したもの：ウィジェット用のファイルがバックアップから除外されていなかった（0.1.662 までの授業のデータも同じ。次の版で書き出すときに除外する）、大で9行目以降が入っても隠していた、背景の更新でカレンダーを読み直さないことがあった、選んだカレンダーがアプリの停止中に削除されると名前が残ることがあった。
- ホーム画面の色を変える表示（色なし・ガラス）での見え方は、この検査では描けない。

## 2026-12-24 取得した直後の配信データを緑のチェックにする（#237）

- 利用者の報告：0.1.662 でリンク一覧を更新すると「一覧を更新しました。」と出るのに、印がグレーの「－」だった。
- 原因：取得の成功（`adopted`）を「未確認」と同じ扱いにしていた。取得では、応答の版が直前に確かめた配信中の版と同じことを検査しているので、確認済みとして扱う。まとめの表示でも未確認に数えない。
- 変えないもの：一度も確認していない古い保存データ、取得の失敗、「更新あり」。
- `testRevisionObservationDistinguishesUnchangedNewerAndFailedWithSavedData` で確かめる。画面では確かめていない。

## 2026-12-24 横向き・ダーク・iPadの狭いウインドウの撮影を追加（#243・#252）

- 足りなかった確認：普通のiPhoneの横向き、時間割と認証エラー以外のダーク、iPadの狭いウインドウ。既存テストを調べ、横向きはiPadのホームとiPhone Duoだけ、ダークは小型端末の2ジョブだけだった。
- `testMainTabsStayReadableInPortraitAndLandscape`：4つのタブを縦と横で撮り、タイトル・タブ・行の枠がウインドウに収まることを見る。行の中の文字の切れや重なりは画像で見る。標準のiPhone 16（両OS・日英）、iPhone SE（ダーク・アクセシビリティ大）、iPhone 16 Pro Max（最大の標準文字）で動かす。
- `testIPadWindowMadeNarrowKeepsDetailsInSheets`：右下の角を引いてウインドウを狭め、右の欄がなくなること、授業詳細がシートで開くことを見る。シミュレータでウインドウを狭められるかは、動かすまでわからない。
- 短いCI 51509960054（`4248dd9a`）の撮影：縦向きは3機種とも崩れがなく、iPadのウインドウは実際に狭くなり、授業詳細はシートで開いた。
- 同じ実行の横向き12枚は、画面の左側しか写っていなかった。`app.screenshot()` が縦向きの範囲で切り取っていたため、iPadの横向きと同じ画面全体の撮影に変えた。行の枠の検査は合格したが、横向きの右側は、短いCI 51539296693（`77f487ae`）で撮り直し、文字の切れや重なりがないことを見た。
- iOS 26.0 で実行できない理由は `docs/ui-warning-evidence.md`「環境と記録」に書いた。

## 2026-12-24 複数の授業にまたがる予定の枠（#254 の追加）

- 利用者の決定：始まりと終わりが授業とちょうど合っていれば、複数の授業にまたがる予定も枠にする。最初の授業の始まりの行から最後の授業の終わりの行までを1つの枠で囲む。オフのときの細い枠も同じ範囲。間に空き時限があっても同じ。どちらかが1分でも違う予定と、時間が重なる別の予定があるときは、これまでどおり四角。
- `testOnlyAnEventFromExactlyALessonsStartToALessonsEndIsAFrame`、`testOutlinesStayOnTheLessonsWhileTheLayerIsOff`、`testAFrameFollowsTheTimeThatTheCardShows` で確かめる。並んだ別の授業が予定の外まで続くときは、枠の線がその授業を横切るので四角のままにする。UIテスト `testPersonalEventsFollowTheLinkTheCalendarsAndEachLayer` に、1日の授業全部とちょうど同じ架空の予定を足した。画面はまだシミュレータで確かめていない。
- Linux で Swift 944件、Python 600件が成功した（画面は構文だけ）。
- 全体CI 51458855725 で失敗した `testWeekChangeRoutesKeepUnresolvedTimesInTheirDetails` は、ドラッグの開始位置を直した（docs/ui-test-failures.md）。

## 2026-12-24 0.1.665 の公開（4248dd9a）

- 短いCI 51509960054 は、試行1ですべて成功した。画像で問題は見つからなかったが、横向きの右半分は写っていない（上の「横向き・ダーク・iPadの狭いウインドウの撮影を追加」）。
- 全体CIはこのコミットでは動かしていない。1つ前の `708b730d` の全体CI 51458855725 は試行2も `testWeekChangeRoutesKeepUnresolvedTimesInTheirDetails` で失敗し、直したテストは短いCIの同じジョブで成功した。
- 公開（利用者決定）：所有者の例外（`owner_override`、51509960054 attempt 1）と `picker_skip` で 0.1.665（665.1）を公開した（51533286061）。
- 公開URLの4添付を認証なしで取得し、`release.json` のSHA-256、IPAのサイズ、版・ビルド（アプリとウィジェット）、IPA内のコミット、更新内容が合うことを確かめた。固定のSource URLも同じ内容だった。
- 利用者が実機を 0.1.665 に更新し、複数の授業にまたがる予定の枠の確認をお願いしたところ「OK」と返事があった。

## 2026-12-24 0.1.662 の公開（708b730d）

- 短いCI 51448087712 は、試行1ですべて成功した。画像で、英語の小の「次の授業」が残り3件のとき2件と「1 more」になり、時刻の終わりも出ることを確かめた。ほかのウィジェットの画像は、ea1d132b のときと画素まで同じだった。
- 公開（利用者決定）：所有者の例外（`owner_override`、51448087712 attempt 1）と `picker_skip` で 0.1.662（662.1）を公開した（51454169657）。
- 公開後、同じコミットで全体CI 51458855725 を始めた。

## 2026-12-24 0.1.659 の公開（738ee918）

- 短いCI 51368569511 は、attempt 1 ですべて成功した。iOS 26 の英語でも、稼働履歴の日の切り替え（#260）が成功した。
- 画像で、同じ時間の個人予定3件の帯と細い枠、小と中のウィジェット（ライトとダーク）を確かめた。個人予定のダークは撮影していない。
- 公開（利用者決定）：全体CIとファイル選択のテストを省き、所有者の例外（`owner_override`、51368569511 attempt 1）と `picker_skip` で 0.1.659（659.1）を公開した（51377370732）。

## 2026-12-24 個人予定の枠の条件と、小の「次の授業」の行間（#254・#251）

- （複数の授業にまたがる予定の扱いは、上の「複数の授業にまたがる予定の枠」で変えた）
- 個人予定の枠：利用者の指定は「授業と完全に同じ時間のとき」だったが、授業を含む長い予定も枠にしていた。ちょうど同じ時間だけを枠にし、ほかは時間どおりの四角にした。オフのときの細い枠も同じ条件。比べる時刻はカードに出ている時刻で、時限の時刻と違う試験の日も、出ている時刻に合わせる（`testAFrameFollowsTheTimeThatTheCardShows`）。`testOnlyAnEventFromExactlyALessonsStartToALessonsEndIsAFrame` と `testOutlinesStayOnTheLessonsWhileTheLayerIsOff` で確かめる。
- 小の「次の授業」：短いCI 51368569511（738ee918）の画像で、日本語は残りが2件以上でも「このあと」が1件だけだった。すき間を合計4ポイント詰めた。英語は時刻の終わりが切れていたので、縮めても入らないときだけ「Periods」を省く。
- Linux で Swift 944件、Python 600件が成功した。
- 残した見た目の点：カードの時刻が時限の時刻と違う日に、枠の近くに余白が空くか、前後に続く予定の四角が枠の端に重なることがある。
- ea1d132b の短いCI 51384187988（試行1）は全ジョブが成功した。画像で、個人予定の枠（ちょうど同じ時間だけ）、オフ時の細い枠、日本語の小の「次の授業」（残り3件で2件と「ほか1件」）、英語の時刻の終わりは意図どおりだった。英語の小では、残り3件のとき「このあと」が2件から1件に減っていた。時限を数字だけにした行が元の大きさで描かれ、日本語より約3ポイント高くなっていた（画像の見出しの位置）。数字だけの行の文字を0.8倍にした。2件入ることは次の短いCIの画像で確認する。この修正は Linux で Swift 944件、Python 600件が成功した（ウィジェットは構文だけ）。

## 2026-12-24 日別の稼働履歴で、押した日と違う日が反応する不具合（#260）

iOS 26 の英語で、開いている日の隣を押すと、開いている日のボタンが動いて詳細が閉じていた（記録は `docs/ui-test-failures.md` の 51356195966）。日ごとのボタンをやめ、押した位置から日を決めるようにした。見た目、詳細の内容、VoiceOver の読み上げは変えていない。ただし、押している間に日が薄くなる表示はなくなった。

- 位置から日を決める計算（日の中、隙間、行の間、日のない場所）は `testAHistoryTapChoosesTheDayItLiesInOrTheNearestAcrossTheSpace` で確かめた。
- 画面の操作は `testStatusDayDetailsSwitchDaysAndUseASheetForLargeText` で確かめる。まだシミュレータで実行していない。
- Linux で Swift 943件、Python 600件が成功した（この日の変更すべてを含む。画面とウィジェットのコードはコンパイルの対象外で、構文だけを確かめた）。
- 日はボタンでなくなり、VoiceOver などの操作は `accessibilityAction` で受ける。実際の VoiceOver での操作は確かめていない。

## 2026-12-24 小の「次の授業」に「このあと」を追加（#251）

利用者の依頼：小のウィジェットの空きに情報を増やす。中サイズの時限と時刻は小さすぎたので、10ptから11ptにする。小は最初の授業の高さを先に取り、余りに「このあと」を入る行数だけ出す。

- `tools/test-widget.sh` に、小の「次の授業」の画像（残り2件・1件・0件のライトとダーク、幅の狭い iPhone）を加えた。描画はまだシミュレータで実行していない。Linux では構文だけを確かめた。
- 0.1.656 の実機（iPhone）の画像で、日付が変わったあとの「次の授業」（小・中）と「今週の時間割」が、その日の授業を表示していることを確かめた。

## 2026-12-23 個人予定の枠の角と、オフのときの表示（#254）

利用者の報告：授業をまるごと占める予定で、名前の帯の角が外枠と合っていない。コードでは枠の内側の角が8、帯の角が4で、間に0.5ポイントの隙間もあった。帯を枠の線の下まで付け、同じ中心の角にした。オフのときも、終日の予定は四角のまま、枠で囲む授業には細い枠を残す。

- 位置と対象（授業の範囲だけ、行を広げない、同じ時間の予定は件数分）は `testOutlinesStayOnTheLessonsWhileTheLayerIsOff` で確かめた。
- 描画は `testPersonalEventsFollowTheLinkTheCalendarsAndEachLayer` の画像2枚（`personal-events-frame`、`personal-events-layer-off`）で確かめる。予定が1件のときの枠、帯、細い枠は、短いCI 51356195966（1c3eb0e8）の画像で確かめた。そのあと、細い枠を1本だけから件数分に変え、同じ時間の3件を架空の予定に加えた。3件の表示はまだシミュレータで実行していない。
- `docs/ui-test-failures.md` をこのテスト名で照合した。
- Linux で Swift 942件、Python 600件が成功した（画面のコードはコンパイルの対象外で、構文だけを確かめた）。

## 2026-12-23 未確認だった点のシミュレータ検査（#252・#259・#260）

短いCI 51256213736（1732aa76）の最初の試行で、iPhone Duo の3件、9・10限、VoiceOver の検査が成功した（画像も直接確認した）。稼働履歴の日の切り替えは失敗し、アプリを直した。直したあとはまだシミュレータで実行していない（[失敗の記録](ui-test-failures.md)）。

修正（日の切り替え、Duo の表の右の空白、右の欄の区切り線）は、この環境（Linux）で確かめた：Swift 941件成功。Python 599件は、並行実行の負荷で `test_application_ui_runner` の2件が15秒の時間切れになり、そのファイルだけの再実行で27件すべて成功した。表の左右の余白（`requireEvenTimetableMargins`）と区切り線（画像）は、短いCI 51291723392 で確かめた。日の切り替えは iOS 26 の英語表示だけで失敗したため、作りを変えた（[失敗の記録](ui-test-failures.md)）。最初に変えた作り（b84488a2）は短いCI 51318789417 で失敗し、もう一度直した。Linux では Swift 941件、Python 599件が成功した（`ServiceStatusView` はコンパイルの対象外で、構文だけを確かめた）。直したあとはまだシミュレータで実行していない。

日の切り替え（#260）が iOS 26 の英語表示だけで失敗する原因は、まだわかっていない。タップがボタンに届いたのか、吹き出しを閉じる処理に取られたのかが既存のログに残らないため、UI検査用のアプリだけに記録を加えた（`instrument_status_days` と `FixtureCITrace.markPopover`）。配布するアプリのコードは変えていない。Linux では記録の差し込みと構文だけを確かめ、シミュレータではまだ実行していない。

- #259：`testLateMakeUpLessonsAddPeriodRowsOnlyToTheirWeek`（9・10限の補講がホームと週に出る、その週だけ10行、別の週は8行、戻ると10行）。通知は単体テスト `testChangesAfterTheEighthPeriodAreCountedAndTargeted`。
- #260：`testStatusDayDetailsSwitchDaysAndUseASheetForLargeText`（開いたまま別の日を押すと切り替わる、同じ日で閉じる、大きな文字ではシート）。シートであることは位置と画像 `status-day-details-sheet` で見る。VoiceOver での読み上げとダブルタップは、`testVoiceOverReadsTimetableCard` の終わりに加えた。
- #252：iPhone Duo の3件（本の形、テーブルトップ、外側の画面）。`docs/ci-performance.md` の「iPhone Duo のジョブ」を参照。
- 既存テストを調べた結果：右の欄は開ききった Duo と iPad、稼働履歴の日の詳細は開閉、VoiceOver は時間割のカードだけを見ていて、上の点は含まれていなかった。

## 2026-12-23 起動直後の重さ（0.1.648 の実機報告）

- 報告：アプリを開いた直後、ホーム・時間割・設定のどのタブでも重い。実機の計測はなく、原因は確定していない。
- 調べた結果：通知の比較の準備が、時間割変更の全行のハッシュと名称データの当てはめを、通知がオフでも、確認のたびに画面と同じ処理の中で行っていた。別のエージェントにも候補を伝えずに調べさせ、同じ処理を最有力とした。
- 直した点
  - 通知の比較の準備と、保存した基準の読み込みを画面の処理から外した。取り込んだ結果と名称データが同じ間は使い回す（`ScheduleNotifications.prepare`、`PreparedChanges`）。
  - ハッシュを文字にする処理を `String(format:)` から変えた。出力は同じ。1ファイルに1回だけのハッシュは変えていない。
  - ファイル確認の途中経過では、その状態を表示する画面だけを描き直す（`FileStageActivity`）。
  - リンク一覧の読み込みを、ほかの保存データと同じ `SavedDataLoader` にした。
- 計測（Linux x86_64、最適化ビルド、架空データ、5回の中央値。iPhone の時間ではない）

  | 1回の準備 | 500行 前 | 500行 後 | 1,000行 前 | 1,000行 後 |
  |---|---:|---:|---:|---:|
  | 行のハッシュ | 97 ms | 37 ms（画面の外、初回だけ） | 210 ms | 77 ms（同） |
  | 名称データの当てはめ | 68 ms | 84 ms（画面の外、初回と名称データの変更時） | 140 ms | 141 ms（同） |
  | 同じ結果かの照合（2回目から） | なし | 0.1 ms | なし | 0.3 ms |

  名称データの当てはめ自体は速くしていない。前後の差は測定のぶれである。起動1回あたりの回数は数えていない。
- テスト：Linux Swift 6.4.4 の `swift test` で940件成功。追加した確認は、文字への変換が従来と同じこと、準備した行が取り込んだ結果と一致すること、準備がメインスレッドの外で1回だけ動き、名称データの変更と新しい結果で作り直し、途中で消したデータを戻さないこと、準備中に通知をオフにしても比較の基準を作ること（`test_changed_rows_are_prepared_off_the_main_actor_once_per_accepted_result`）。
- 照合：テスト一覧を ScheduleNotifications・ScheduleNotificationSnapshot・MaterialsModel・LinksModel・FilePipeline で、UI失敗索引を `ScheduleNotifications|reconcile|filePipelineChanged|LinksModel|loadIfNeeded` で検索した。N107 のリンク設定の再読込（一覧の準備と個人設定は独立）は保った。N75 と同じく、抽出する検査に新しい状態を足した。
- 差分のレビュー（別のエージェント）の指摘で直した点：準備中に通知をすべてオフにすると比較の基準が更新されなかった。準備中に名称データが変わると、当てはめが画面の処理に戻っていた。
- 未実施：Xcode でのビルド、UIテスト、実機での起動の確認。

## 2026-12-22 保存済みデータの起動時読み込み

- Linux x86_64、Swift 6.4.4、ローカル依存ライブラリ指定の `swift test` で920件成功。最終差分の SchoolEvents / Mapping / TimetableTimes / Syllabus に絞った再確認は70件成功。重複する実行を合算していない。
- `testSavedDataLoaderJoinsOnceAndDiscardsBeforeReuse` で同時要求、破棄、同期呼出しとの合流を検査。`testBackgroundSnapshotKeepsValidYearsAndReadFailures` でメインスレッド外の実読込と破損年度の分離、`testConcurrentDatesMatchFreshFormatters` で日時の並行変換と従来結果の一致を確認した。公開行事は保持期限の切替時に未反映の読込だけを破棄する。
- `GITHUB_STEP_SUMMARY` を外し Python の manual_input_lifecycle、notification_settings_lifecycle、change_preview_actions、mapping_oidc_form、date_formatting、localization、ui_test_manifest の7モジュール117件成功。起動待機中の表示・世代変更・保護・背景化を追加し、manual_input_lifecycle と test_catalog の20件、起動と通知の再検査8件、行事破棄追加後の保持期限関連7件も成功。既存のプレビュー維持・取消・保存完了ケースで代入抑制後の最終状態と完了通知を検査した。Combineの発行回数は未計測。
- UI失敗索引を MappingModel、SchoolEventsModel、loadIfNeeded、MaterialsModel、SpecialSchedulesModel、MappingPerformance、mapping-performance、SchoolEventsSourceStatus、FullReadReports で検索。N105の未読込と未取得を区別し、N107のリンク設定再読込は変更しなかった。#120・#121の任意形式は保存済みの対象と要求形式で照合。N245の抽出ハーネスに合わせ、テスト用の解析エラーにも本体と同じ等値比較を追加した。N140とN183-L5の名前衝突・文言期待値は変更していない。
- Swift構文解析、生成したアプリ用fixtureとXCTestの構文検査、日時表記検査、テスト一覧の再生成と edf3e02c 基準の検査が成功。補助検査ではSwiftUIの状態ラッパーと通信入口をLinux用の一時スタブに置き換え、Swift Cryptoと実ストアで名称SQLiteの復元、破損JSONの警告、期限リセット後の再作成防止、行事の保護解除後の再試行を確認した。
- Apple専用モデルのXCTest、SwiftUIの実描画、実際のファイル保護・通知、起動時間の実機測定、CIは未実施。同期完了が必要な呼出しと保持期限リセットでは直列キューの完了を待つ。

## 2026-12-20 「次の授業」ウィジェットの試作（#250）

- Linux Swift 6.4.3で `bash tools/test-parsing.sh` を実行し、861件が成功、失敗0。`WidgetSnapshotTests` の5件を含む。授業中・次の授業・終了後・授業なし・日付切れの表示と、更新時刻（授業の開始・終了と日本時間の翌0時）を架空の授業で確認した。
- `python3 -B -m unittest discover -s tests` が成功した。次の2点を確かめた。
  - ウィジェット拡張のプロジェクト構成と、UIテスト用プロジェクトからの除去。
  - IPA内の拡張とApp Groupの署名entitlements、Sourceの `appPermissions.entitlements`。
- `docs/ui-test-failures.md` を「widget」「ウィジェット」で照合した。該当はSimulator内のホーム画面のメモリ計測だけで、この変更に関わる失敗はない。UIテストではウィジェット拡張を除いたプロジェクトを使うため、Simulator内の常駐は増えない。
- 未確認の項目:
  - Apple SDKでのビルドとウィジェットの描画（Actionsで確認する）。
  - AltStoreでのインストール・署名更新・ウィジェットの追加、更新後もApp Groupのデータが残ること（実機で確認する）。手順は [ウィジェット](widget.md)。

## 2026-12-20 ステータス・学校行事画面を状態中心に整理（#257）

- ステータス画面の配信データの行を状態だけにした。学校行事の行は新しい「学校行事の確認状況」画面に移す。閉じている間の更新は「最後に実行」だけを一覧に出し、3つの時刻は詳細画面に出す。学校行事画面の通常表示は「更新状況」と「最終確認」の2行にした。
- 詳細画面のUIテストは既存ケースに加えた。
  - `testStatusShowsPublisherUpdateWaiting`: 確認状況画面の撮影 `status-events-detail-update-waiting` を撮影台帳に追加した。
  - `testStatusScreenUsesPublicResourcesAndDataRoutes`: 閉じている間の更新の詳細画面を確認する。
- Linux Swift 6.4.3で `bash tools/test-parsing.sh` 856件が成功した。ほかに次の検査が成功した。
  - `check_localization.py`（1304件）
  - fixtureの構文検査（app・manual）
  - `python3 -B -m unittest discover -s tests`
- 未確認の項目: SwiftUIの型検査、実画面の表示、変更前後のスクリーンショットの比較（Actionsで確認する）。

## 2026-12-20 画面の文言の整理（#256）

- Linux Swift 6.4.3で `bash tools/test-parsing.sh` を実行し、856件が成功、失敗0。学校行事の照合結果の文言検査（`SchoolEventsSourceStatusTests`）を新しい文に合わせた。
- 次の検査が成功した。
  - `python3 -B tools/check_localization.py`（1300件）
  - `python3 -B tools/check_ui_fixture_sources.py app`・`manual`（生成アプリ215ファイル、XCTest 19・12ファイルの構文）
  - `python3 -B -m unittest discover -s tests`
- UIテストの期待文を新しい日本語・英語に合わせた。対象は通常UI 6ファイル、手動訂正4ファイル、手動訂正の生成器とそのテストです。
- 時間割変更（Excel）の編集・詳細の「原本」は、利用者の決定で「元のファイル」に言い換えた。UIテスト `ApplicationChecks+Changes` の期待文も合わせた。
- PDF復旧画面の先頭の外部送信なしの注記は、手動訂正のUIテストが一覧の先頭の目印に使っているため残した。
- `docs/ui-test-failures.md` を変更前の文言（「通常時間割は参考表示」「前回の正常結果を保持しています」「採用原本」）で照合し、該当する失敗記録はなかった。
- 未確認の項目: Apple SDKでのビルド、実画面の表示、変更前後のスクリーンショットの比較（Actionsで確認する）。方針と対応表は [画面の文言](ui-wording.md)。

## 2026-12-05 VoiceOver・Files・手動訂正の失敗修正

- 統合CI 47465441580は手動訂正の限定ワークフローを実行するLinuxテストで停止した。GitHubが実ジョブに渡す撮影設定・SDK・一時領域を同じテストに渡し、撮影ありのSDK 27.2・対象外SDK、準備失敗、タイムアウトと一時領域の回収を確認した。`test_manual_ui_runner.py` はLinuxで7件成功。Appleの操作は前段の失敗で未実行。 [失敗ログ](https://github.com/n624-dev/takupoke-ios/actions/runs/47465441580/job/145500948349)

- `UI_VOICEOVER|VoiceOverTouch|moveForward` で従来の日本語・英語・GUIの失敗と比較した。最初の発話が得られたときは既存のVoiceOver移動を続け、無音のときは実際に見えている時間割カードへ一度だけ触れてフォーカスする。両経路で実サービスから同じカードの科目・時刻・教員・教室の発話を取得する。 [失敗ログ](https://github.com/n624-dev/takupoke-ios/actions/runs/47367372727/job/145160991026)
- `FullDocumentManagerViewControllerNavigationBar|Failed to resolve remote element` で以前の照会失敗と今回の接触座標を比較した。Filesの取消はスナップショットで見つけた画面座標へ一度接触する。実ボタンの一意性・有効・包含、両入口からの復帰、未選択と撮影は既存の実テストで確認する。 [失敗ログ](https://github.com/n624-dev/takupoke-ios/actions/runs/47367373038/job/145161136302)
- `manual-ack-cell-1-0:0:room|The current native Button must match` で再解決の失敗を照合した。教室の確認操作は前の要素を使わず、実Listの表示内で確認したボタンをその場で取り直し、枠・内容・有効・操作可能の一致後に実接触を送る。元の16回の探索と選択・保存の判定を維持する。 [失敗ログ](https://github.com/n624-dev/takupoke-ios/actions/runs/47367876913/job/145162805287)

## 2026-12-04 実VoiceOverとFilesの限定確認

- `currentSpeech|moveForward|U50|47048896027` を照合した。英語の実カード到達は見出しに触れてから56.69秒後で、従来の初回発話用45秒を既に過ぎていた。初回45秒と移動最大60回を維持し、対象カードを見つけた後に最大15秒だけ、フォーカスを動かさずに同じカードの発話を照合する。科目・時刻・教員・教室の判定とAppleの実VoiceOverを維持する。 [失敗ログ](https://github.com/n624-dev/takupoke-ios/actions/runs/47266473918/job/144820558759)
- Filesの限定失敗を `FullDocumentManagerViewControllerNavigationBar|Failed to resolve remote element|Browse View` で過去の停止と照合した。取消の実ボタンは所有するFilesバーに限定し、現在のアプリのスナップショットから再解決せず取得する。Simulatorの発話・操作は限定CIで確認する。 [失敗ログ](https://github.com/n624-dev/takupoke-ios/actions/runs/47363862838/job/145148482407)
- 英語のカウントダウンの警告と保存失敗は `e41c7232`、iOS 27.0／SDK 27.2の限定CIで成功した。 [実行](https://github.com/n624-dev/takupoke-ios/actions/runs/47363905416)
- 高信頼の手動訂正の失敗は、実送信でレビューへ進んだ後の見出し照会だった。既存のListスナップショット探索で、この見出しを正確な識別子と表示文で探す。元のレビュー・採用・保存・再起動の確認と探索回数は維持する。限定workflowで架空画面を指定したときは3日保存できる。 [失敗ログ](https://github.com/n624-dev/takupoke-ios/actions/runs/47266473918/job/144820274631)

## 2026-12-04 英語の大きな文字での時間割スクロール検査

- `testTimetableCommonClocksAndEventOnlyWeekScale|No visible list label|45127238474|45131022827` で過去と現行の候補を照合した。最大文字で日付の枠が完全に画面外の場合だけ、既存の候補から同じ方向へ短く動かせる見出しを選ぶ。始点・終点は本文内とし、全長の実ドラッグを選べる場合はそちらを使う。元の6回上限、完全表示の判定、横スクロール、週移動と行事撮影を維持する。実XCTestで画面を確認する。 [失敗索引](ui-test-failures.md#英語最大文字の共通授業時刻と行事週で縦ドラッグの始点がない2026-12-04)
- Linux Swift 6.1.2で画面座標のXCTest18件を実行し、失敗0。`timetable-clocks` の実生成アプリ215ファイル・XCTest19ファイルの構文と、必要な実ケース一件だけの選択を確認した。Apple SDKの型検査、実ドラッグと撮影は限定CIで確認する。

## 2026-12-04 英語の画面見出しと生成UIコードの事前検査

- `ce4b195c` の[限定CI・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47273580055/attempts/1)はiPhone 16／iOS 26.5・27.0で成功した。両OSの `Data & Updates`、`Exam Countdown`、`Select Week` の架空PNGをCodexが直接確認し、同じ6枚について利用者が元のチャットで表示を承認した。承認範囲はこの3画面の表示。 [iOS 26.5](https://github.com/n624-dev/takupoke-ios/actions/runs/47273580055/artifacts/15815910458)・[iOS 27.0](https://github.com/n624-dev/takupoke-ios/actions/runs/47273580055/artifacts/15813354392)
- Swift 6.1.2で実生成したアプリ各215ファイル、通常UIのXCTest19ファイル、手動訂正のXCTest12ファイルを構文検査した。手動訂正の追加加工後のソースがコンパイラに渡り、その失敗が処理全体を停止させることもPythonで検査した。UIマニフェスト67件、手動生成器22件、通常UIランナー22件、ワークフローの対象パス6件が成功した。並記復旧は、既存の実シミュレーターの同一ケースで授業2件と採用・保存・再起動後を確認する。 [失敗索引](ui-test-failures.md#限定の並記復旧はlist内のセル照会が繰り返され時間切れ2026-12-04)
- 並記復旧の失敗索引で、制限時間による終了と手動取消が同じ終了コードに見える経路を照合した。期限の到達を確認でき、画像保存を指定した実行だけで、所有Simulatorの失敗時撮影を1回試みる。Linuxの計時と所有プロセス回収5件、撮影処理7件を確認した。Apple側で期限に達した場合の撮影は未確認。
- `41c9d817` の [並記復旧限定・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47284361003/attempts/1) はiPhone 16／iOS 27.0／SDK 27.2で成功。指定のXCTest一件を160.315秒で完了し、所有Simulatorの実行識別と架空画像の保存を確認した。統合候補の全検査は別に確認する。
- PR #249の失敗画像とログを `進捗スイッチ|short-contact-50ms|N239`、`Browse View|Interrupted by waiter|testSetupAndMaterialsCancelTheNativeFilePicker` で過去の失敗と照合した。進捗の実操作とFilesの取消の対象確認を調整した。既存の両入口での取消・復帰・未選択と、進捗の実値・警告・保存・再起動を検証するXCTestを使う。Linux Swift 6.1.2で通常生成の各215ファイルとXCTest19ファイルの構文検査を両限定設定で通過した。Appleの結果は限定CIで確認する。 [失敗索引](ui-test-failures.md#pr-249の個別修正前に確認した停止箇所2026-12-04)

## 2026-12-02 日本語・英語のローカライズ基盤（#247）

- `readableDate|月日|XLSX|ServiceStatusView` でN102の型付きXLSX日付と、日本語の週日付順の先行障害を照合した。訂正の行要約・適用済み訂正と保存済み変更の見出しで、英語の年月日を各地域のFoundation書式で表示する。原本の表示、日付入力欄の既存書式、保存する元データを維持する。サービス履歴の期間・日別内訳・VoiceOverも英語の年月日へ切り替わり、日本語のISO日付と期間区切りは従来どおり。架空の期間と内訳を既存の日英XCTestに追加した。日英String Catalog 1,304項目、Linuxのローカライズ10件、変更Viewの構文とテスト台帳が成功。Appleの画面とVoiceOverの結果は未確認。

- iOS 27.0／SDK 27.2の[通常errors-Bと手動単項目](https://github.com/n624-dev/takupoke-ios/actions/runs/46890489998/attempts/1)で、唯一のコンパイル診断だった復旧画面のcaseを `.return` に修正した。`RecoveryDocumentKind` の通常・試験・試験返却の3種と、試験資料側で `.examReturn` を使う別の型を照合した。Linux Swift 6.1.2で実際の列挙型とタイトルの分岐を通常／手動の生成コードから抽出し、修正後は両方成功、`76ed3d37` の旧式では同じ `no member 'examReturn'` を再現した。通常UIマニフェスト60件とカタログ検査が成功。Appleでの再ビルドは未実行。
- 通知受入fixtureは、生成アプリのシーンで製品と同じapp-refresh登録と非同期呼出しを保持する。架空の背景遷移は製品の同じ更新メソッドを呼ぶ。Linuxの手動生成器22件と架空背景更新の変更範囲検査が成功した。

- 配布ターゲットのリソースと、同じプロジェクト定義・ソースを使う通常／手動UI用の生成アプリに日本語・英語のString Catalogを組み込んだ。開発言語は日本語。配布ビルドで両言語のアプリ内文言とOS表示用のファイルが含まれることを検査する。日本語のキーと学校資料・配信データ・利用者入力の型は維持する。
- UI失敗索引で `localiz|ローカライズ|LinkRow|Picker|Dynamic Type` を検索した。N242のリンク長押し／メニュー到達、N183-CI5の独立Pickerターゲットでの依存型不足、N117の詳細閉鎖の条件を照合した。今回はリンクの色・メニュー文言とPickerの閉鎖名を翻訳し、操作・対象の識別・生成プロジェクトの元ソースは維持する。
- Linux Swift 6.1.2の変更ファイルの構文検査、Pythonの配布32件・手動UIプロジェクト22件、テスト一覧との差分検査が成功。基盤候補 `f559d530` では `tools/test-parsing.sh` の845件が失敗0。時限変更の原資料を型にした後の一覧・ホームの名称2件と、Linux用のリンク設定回帰1件も成功した。LinuxのFoundationで通常・手動の一時Xcodeプロジェクトを生成し、両方のResourcesフェーズ、元カタログとの同一性、各213件の生成Swiftソースの構文も照合した。Xcodeのカタログコンパイル・実描画・通知・疑似言語・実機全画面の結果は別に記録する。既存配布はiPhoneの縦向きターゲットで、iPadでの動作確認は互換表示の条件を明記する。

- Linux／Python 3.12の修正後の全体再実行は402件、失敗0、環境skip 2件（458.289秒）。最初の併走で既往の架空Runtime 2条件が15秒で停止した記録は失敗索引で照合し、期待値と期限を保った再実行では通過した。

### 時間割、警告、通知と配布検証の統合

- Debian 13／Swift 6.1.2／SQLite 3.53.4で候補 `a4e70c33` の解析・保存・通知と日時の849件がすべて成功した。アプリの言語リソースがない実行ファイルでFoundationが `en` を返した初回は、既存の日本語表示4ケースが停止した。日本語リソースがあるときだけアプリの選択言語・地域を使用するため、日本語の元の期待値と地域別の英語書式を同時に確認できた。
- 同候補のPython全414件は環境skip 2件と架空iOS 26 Runtime子プロセスの時間切れ2件。該当テストをSwift検査の終了後に単独実行し、同じ15秒の期限と条件で対象の全状態が成功した（124.111秒）。通知ライフサイクル16件、変更プレビューと資料取得9件、リンク設定1件と通常UI runner 19件を個別にも確認した。
- 統合したString Catalogはアプリ表示1,297件、OS表示2件。基点 `da0aa04d` の必須撮影225件を台帳上で項目ごとに照合し、ローカライズ41件を追加した。通常と手動の生成Xcodeプロジェクトでは両リソースと実行時抽出の設定を確認し、Swift構文検査も行った。手動専用の7文言は生成アプリだけに追記する。Apple SDKのコンパイル結果、Simulatorの実操作・全対象画像・VoiceOver・疑似言語・OS設定変更、物理端末の通知とAltStoreは候補の検証を待つ。
- `cebc1774` でアプリ表示1,300件とOS表示2件、通常UIマニフェスト56件、ローカライズ8件、資料取得・変更プレビュー9件が成功した。生成プロジェクトでは各213件のアプリソースと通常17件・手動12件の英語XCTestソースを構文検査した。実際のFoundation書式で8種類の地域を照合し、日本語の短い月日は従来の月・日順に揃えた。変更の編集欄は日本語では従来の年月日、英語では既存の解析器で往復可能な `YYYY-MM-DD` を使用し、資料の原本表示と保存データを維持する。
- 残りの通常画面と通知を統合し、基点の225項目を維持して計295チェックポイント、36ローカライズジョブを登録した。通常UIマニフェスト57件、証拠18件、ローカライズ10件が成功した。生成プロジェクトのアプリ各214ソースと通常18件・手動12件の英語XCTestソースでSwift構文を検査した。#243のiOS 27.0生成ビルドで `SQL` と推論された週警告の対応箇所は、実際のGRDBモジュールを参照して型検査と架空2クラスの日本語表示を確認した。通知センターの実配信、切替途中の表示と全ての画像はApple側の実行とレビューを待つ。

### 試験・試験返却PDFの復旧プレビュー

- 基点 `a00e4d215` の `testSpecialRecoveryShowsMergedAndDifferentDayClocksBeforeAdoption` は、日本語の通常UI Bで汎用診断画像を撮る構成だった。両言語でそれぞれの復旧タイトル、結合時限の日付・時限、架空授業の科目・教員・教室と元の時刻、翌日の日付・時限・空欄と資料種別ごとの元の時刻を実際の行から照合する。試験・返却それぞれで結合行と翌日行を別々に撮影し、公開台帳に4件を追加した。保存の観測には既存のアクセシビリティ要素を用いる。試験・返却の撮影中は生成アプリの観測用文字を透明にする。採用前の保持、1回の採用操作、成功表示、再起動後の保持も照合する。
- 失敗索引は `SpecialRecovery|Recovery.swift|復旧プレビュー|試験返却|recoveryVisible|sheet viewport` で検索し、#247のタイトルのビルド停止と、N60の既知行を大きなドラッグで通り過ぎた事例、N47・U05・N217の枠・List・所要時間を照合した。今回は復旧シート内の一意な行を既存の有界スクロールで探し、1回の行スナップショットで各ラベルと枠を照合する。既存の待機上限と通常UI Bの配分を維持する。
- Debian 13／Python 3.12.14で撮影・公開ゲート19件、ローカライズ10件、通常UIマニフェスト60件、通常UIランナー19件が成功。新しい4チェックポイントは通常Bと英語の `localization-errors-B` に割り当てられ、架空のホストPNGとmanifestによる照合でiOS 26・27と日本語・英語の16組のうち1組でも欠けると公開判定が失敗した。Swift 6.1.2で日本語・英語の構文を確認した。文字カタログ1,302項目、対象ラベルと試験・返却の架空入力2件、テスト台帳516登録も照合した。Apple SDKのビルド、実シミュレーターでの操作・撮影、画像の直接レビューは未実行。

### PDF画面の日付・時限のローカライズ

- 試験・試験返却の復旧プレビュー、訂正位置・比較、解析済み授業の一覧・詳細と旧行事PDFの期間を点検した。英語表示では日本時間の学校日付を既存のロケール書式で表示し、単独時限は `Period 1`、連続時限は `Periods 1–2` とする。日本語のISO日付・時限表記、通常時間割の曜日、採用の時刻キー、原文の科目・教員・教室・セル・行事名・証跡を照合した。復旧プレビューと訂正前後の英語の実画面期待値を更新した。
- 失敗索引を `PDFRecoveryView|復旧プレビュー|SpecialRecovery|日付.*地域|plutil` で検索し、#247の復旧タイトルの型検査と日本語の月日順、N60の行探索、N190のLinux変換を照合した。対象の表示用文字列を変え、撮影行の探索と採用の操作・期限は既存のまま扱う。
- Debian 13／Swift 6.1.2で日付のXCTest6件が成功した。3月31日と4月1日の暦年とJST、米国・英国の書式、日本語の既存表示、解釈できない日付の保持を照合した。Python 3.12.14のローカライズ10件・撮影19件・手動生成器22件・通常マニフェスト60件、文字カタログ1,303項目、テスト台帳516登録も成功した。通常／手動の生成アプリを一時Foundation変換で作り、変更ソースと実画面XCTestのSwift構文を検査した。Apple SDKでのビルドと実画面撮影は未実行。

## 2026-12-03 学校行事の設定入口（#246）

- 設定の学校行事への入口は、通常A・Bと警告Wの既存ケースで、実ボタンから学校行事画面へ遷移させる。警告Wのキャッシュあり3ケース、初回取得と保存失敗の2ケースを使えば、同じステータスの要約がある状態とない状態を通り、失敗・中止・前回結果の保持と回復を確認できる。[失敗索引](ui-test-failures.md#246-学校行事の設定入口と破損キャッシュ再取得で停止2026-12-02)
- Debian 13、Swift 6.1.2で関連Swift構文とテスト一覧を確認した。Linuxの `plutil` が変換に非対応だったため、同じOpenStepプロジェクトをFoundationのPropertyListSerializationで一時的にJSONへ変換して通常UI生成器を実行した。生成した設定画面に入口のIDが一つだけあることと、そのSwift構文を確認した。通常UI登録58件、通常UIランナー19件、手動訂正生成器22件のローカル契約検査が成功した。修正後のiOS 26.5／27.0の実操作は未実行。
- キャッシュ破損の既存ケースで、実入力の4桁、実操作によるキーボードの消失、他年度の結果と警告の保持、実再取得後の警告消失と再起動後の保存を検査する。画面全体の上スワイプを、リストの表示範囲内から下方向に行う実ドラッグへ変更した。Swift 6.1.2の構文検査とテスト一覧を確認した。Simulatorでのタッチ配送とキーボードの消失は未実行。

## 2026-11-29 試験・返却の退避コピーと保存期間の自動復旧（#191・#196・#215）

- 試験と返却を同じSQLiteへ保存した後、片方だけを壊して復旧した。選択解除後に、別の資料を参照する行、参照先を判別できない行、同じファイル名を参照する行をそれぞれ検証した。2件の削除が中断した場合も、両方の原本が保持され、1回の再起動で分離可能なコピーを削除できた。Linux Swift 6.1.2で試験・返却、保存期間、復旧の91件が成功した。
- 失敗索引で `retention-notice` と `retentionMarker` を検索した。#215のiOS 27で通知サービスが応答しなかった記録を踏まえ、製品の前景タイマーと保存期間の準備処理を使い、通知を再び取得できる場合に操作なしで準備が完了することを検証した。背景時はタスクを生成しないことも検査した。Linuxのライフサイクル6件、関連画面の契約検査9件、配布スクリプト13件が成功した。
- 端末内のAI・OCR復旧は従来の専用上限を維持する。追加期限の判断に使う読み取り時間と通知の保持件数は、物理iPhoneでの計測を後続とする。

## 2026-11-27 配信版の確認証拠・認証中止・稼働情報の解析（#227・#233・#235・#237）

- 設定・詳細・ステータスで同じ配信版の判定を参照する。旧版の保存データだけでは確認済みにしない。版の確認、取得後の採用、再起動、同一revisionでの取得し直し、破損した確認記録、確認中止と他の呼出しの継続を対照に含める。
- `StatusPresentation`・`testStatusScreenUsesPublicResourcesAndDataRoutes`・`1440秒`・`更新待ち` で失敗索引を検索し、N246・N248・N250の実行時限とN183-L5／CI4の行事文言を照合した。今回追加したUI判定は、既存の架空配信でETagが一致したリンク一覧カードを観測する。サービス状態の検査、すべての遷移、待機上限を維持する。
- 独立レビューで、確認を後から開始した要求の中止が先に待っていた要求も無効にする競合を検出した。3種類で1件の通信を共有し、各呼出しの取消を分けた。リンクの架空の実取得から再読込、0.25秒と0.75秒の別取得を追加照合した。
- Swift 6.1.2 / Linuxの公開ステータス解析の比較は架空310,619バイト、障害160件・経過960件、最適化ビルドのウォームアップ後5回の中央値で200.63 msから56.64 ms。Apple端末上の遅延は別途確認する。
- 共有処理への変更前のLinux検証はSwift 751件・失敗0、Python 362件・失敗0・予定skip2。共有処理変更後の実リンク取得・再起動と認証境界は個別に確認した。修正後のiOS 26／27、iPhoneの認証画面、設定トップから全体の「更新確認済み」への到達は別途確認する。

## 2026-11-24 設定・ステータス画面のiOS先行実装（#183）

基点 `9bffdbff66c7617c2c86f0f7b2618ef0e10acebe`、作業ブランチ `codex/ios-settings-status-ui`。
利用者が承認した画面を先行実装する。未確定だった操作は確認し、自動チェック停止は次の起動・前景復帰まで、公開監視結果は画面表示中に3分ごと、とした。
6区分の設定、4区分のステータス、4行のファイル一覧と詳細操作を実装。既存の原本表示・訂正・除外・復旧とAI許可のsetterは維持する。
起動時の解析停止の根本解消、学校行事の内容検証、API・認証・Windowsの実装は今回の完了範囲に含めない。

### 変更前のテスト・失敗索引との照合

`test_catalog.py search` で設定UI／原本取得／File Refresh／SchoolEventsSourceStatusを照合した。新規状態判定・公開JSON読取りには独立した架空入力のSwiftテストを追加し、生成器と実UIの操作・登録も更新した。
索引検索語は `SettingsView|MaterialsView|設定|ステータス|ファイル|Navigation|iOS 27`、`SettingsGroupsAndCompact|testEmptyDataCanBeConfigured|testSetupCanBeSkipped|SettingsDetail|詳細.*操作`。U73（Setupの実要素照会）、U23（有限な表示枠）、U10（passive textのactivation point）、U74（AI許可の実Switch／再起動）、N143（生成後のMainActor型境界）を詳細まで読んだ。
今回は標準Listの行・見出し配置を変える。ピッカー・復旧sheet・詳細navigationTitleの生成器目印は維持し、既存の実入力・有効・表示領域・保存・再起動の条件を緩めない。ファイル情報→操作→解析結果の実配置に合わせて検査順を更新し、スクロール前後の異なるviewportの座標を比較しない。

### ローカル検証

- Linux x86_64／Swift 6.1.2。初回のSQLiteヘッダー欠落をN244へ記録し、公式Debianの同じ版のheaderと共有libraryを専用prefixへ展開した。
- `bash tools/test-parsing.sh`: 715件・失敗0、実行91.083秒、依存取得・ビルド込み271.0秒。新規JSONのID／関連付け、無関係な障害、未知・未監視・重複日付、解決済みかつends_atなし、更新順序、キャッシュの失敗・期限・時計逆行・304、取消と正常結果保持を含む。
- 背景へ移るだけで自動停止が解除されていた経路を確認し、実際の前景復帰まで保持するよう接続した。関連Python検査8件は実Swiftの背景入口・performを実行し、停止中のdispatchなし、再開後のdispatch、4種類の取消でcompletion=false／failed=false／前回結果とプレビュー保持を確認（11.247秒）。
- Python全体の初回351件はN245の抽出ハーネスの宣言不足1件でERROR、予定skip2。既存のプレビュー保持・成功時だけの閉鎖を残してハーネスを同期し、関連検査は上記のとおり成功。ハーネス同期後の全体352件は266.187秒・失敗0・予定skip2で完了した。
- 1回目のレビュー修正後のSwift関連38件は0.336秒・失敗0（ビルド込み175.7秒）、Python関連93件は66.121秒・失敗0。2回目の修正後は、実処理を抽出する8件が12.162秒・失敗0。既存の取消／通常変更なしの拒否を維持し、同じbytesの試験・返却でも明示的な強制取得では原本取得・解析・保存まで進むことを追加確認した。
- 最終の状態判定・監視キャッシュ・File Refresh・行事判定39件は0.402秒・失敗0（ビルド込み178.5秒）。欠落／重複したサービスの前回履歴保持と、304でも欠落側の日時が進まないことを含む。
- 変更Swiftと生成器によるendpoint／Settings加工後の構文解析、Xcodeの新規6ファイルの一意な参照・Sources登録を確認。SwiftUI／Combine／UIKitのApple型検査や実画面成功の代用にはしない。
- `test_catalog.py write` と `check --base 9bffdbff66c7617c2c86f0f7b2618ef0e10acebe` は481登録ファイルで成功。公開学校URLへのテスト通信はなく、全要求を捕捉するFixtureNetworkと架空のstatus応答を使う。

### 独立したコード差分レビュー

初回は新規GPT-6.2 Sol／Highへコード差分のみ（SHA-256 `7e8906f65048b99f4b44ee585439b9d1e411f423aa8e28dd91612e2b7384bc0a`）を渡した。指摘を主担当で確認し、以下を修正した。

- 準備未完了・認証処理中に画面を開いた場合も、準備完了後に配信確認が始まるよう、SwiftUI taskのキーを実行可能条件と共有する。既存3メソッドの戻り値がasync Voidであることも確認した。
- 学校行事の保存済み元PDF一致が、取得失敗や確認中を隠さないよう実状態を先に判定する。同じ本番判定をSwiftで検査する。
- neutralだけから保存データの存在を主張しない。取得済みだけでは更新確認成功を推測せず、総合表示にも未確認を反映する。現段階で証拠が足りない項目を緑へ変えて正常分岐を成立させない。
- 公開用の操作は「更新確認の記録をコピー」とし、従来の汎用診断コピー・全文出力を禁止するIPA検査を維持する。固定記録マーカーとの併存でも禁止が解除されない回帰を追加した。
- 詳細画面は状態→ファイル情報に加え、実Listのファイル情報→操作の順を検査する。異なるスクロール位置の座標は比較しない。

2回目のコード差分（SHA-256 `2805f516ccadbc24bcb9368b597fab003e7a19a362e57c13cdf44f880e1be69f`）も別の新規GPT-6.2 Sol／Highで確認した。時間割変更の選び直しへ追加されていた年度制限を取り除き、未選択資料にも保存された取得失敗理由を表示する。行除外数の補足がその理由を上書きしないよう併記する。公開リソース欠落・曖昧応答は、現在の未確認と前回履歴を分けて保持し、304で欠落側の日時を進めない。初回取得失敗に前回情報があると表示する文言も修正した。

ファイル一覧上部には共通判定と、選択済み資料のうち最後の成功確認日時を表示する。全資料が同時に確認済みという意味にしない。既存の固定診断Snapshotがenum・数値のみで最大512件であることをコードで再確認し、単調時計の利用理由35F9.1をPrivacyInfoへ追記した。

修正後の差分（SHA-256 `7598c53d1ec9fd62b093ecf8a4c131806b5e19c9efed3de4308d258c274e20fa`）を3人目の新規レビュアーへ渡した。指摘された一時停止／中止の分離はIssue #183の承認済み仕様どおりで、進行中の処理は専用「処理を中止」で止める。片方の保存先だけが読めない場合も、利用できる側の一括確認を実行可能に修正した。両モデルの実入口が `guard ready, !busy` を持つことを主担当で確認した。変更した小差分（SHA-256 `3c2d5c8fc1635448ea96dece2dc23d9ab4e180570755e6e790237196c3683f53`）は4人目の新規レビュアーでblocking指摘なし。構文と条件を再確認した。

強制再取得の保存保全は、変更していない `SpecialScheduleStore.saveSelection` が新しい原本と保存済みの正常解析を別テーブルで保持し、元の正常原本を参照中は削除しないことを読んだ。全体715件で `testSelectedPDFAndFailurePersistWithoutReplacingPreviousAnalysis`（0.110秒）と `testCancellingSpecialReanalysisKeepsOnlyTheSameOriginalRecoveryJob`（0.007秒）が成功済み。同じdigestもsaveSelection内に別の削除分岐はなく、強制取得の本番分岐は抽出ハーネスで確認した。この組合せを実機File Providerから失敗までの一貫検証とは扱わない。

レビューはAppleでの実型検査・UI操作を代替しない。

### Apple側で確認する範囲

限定 `status-settings` は設定6区分・停止／再開、ステータスのデータ／サービス詳細、未選択資料の設定、既存のAI許可と4資料詳細、Setupを対象にする。新しいケースは通常Aにも登録し、正式検査から除外しない。現行のSDK・Runtimeで生成アプリの型検査と実操作を確認する。制限時間・正式ゲート・実操作の期待を変更しない。
Actions開始前に毎回新規GPT-6.2 Sol／Highへ実行対象のコード差分だけを渡し、指摘があれば修正・再確認してから開始する。実行結果、ソース、SDK、runを下へ追記する。
引き渡しZIPの作成時点ではLinux環境にApple SDKとGitHub CLI認証がなく、pushとApple側の確認はできなかった。受け取り側のCLIから、同梱コミット `668628e` を `codex/ios-settings-status-ui` へpushした。
物理端末のOneDrive／File Provider、AltStore導入・配布も未確認。親Issue #183は完了扱いにしない。

### 受け取り後のレビューと限定CIの条件

`9bffdbf` から `668628e` までの実行対象コード差分を新規GPT-6.2 Sol／Highでレビューし、指摘のあった実装を照合した。時間割変更の編集画面の中止を処理だけに適用し、確認再開まで自動確認を止める操作と分離した。更新記録には中止を失敗として記録せず、再解析の有無と実際のハッシュ比較を区別した。選択済みのファイル行でVoiceOverが名称と状態の補足も読めるようにし、回帰検査を既存ケースに追加した。修正後の製品差分を再確認した。

失敗索引を `status-settings|testSettingsGroupsAndCompactDataOverviews|testSettingsAccountDataAndFileDetails|testSetupCanBeSkippedAndOffersAllFiles|file-details` と編集画面の中止で検索し、U10／U23／U73の初期設定表示枠、U74のAI許可、N143のビルド段階を確認した。直近の同SDKの限定 [45243562141](https://github.com/n624-dev/takupoke-ios/actions/runs/45243562141) では設定詳細が467.530秒で成功した。今回の5ケースには、既存の実操作に加えて新しい設定・ステータスとファイル名のアクセシビリティ値を含める。

修正コミット `002aae045d44c7f636e65053c6e3a62d9e45d335` を `case=status-settings`、`ios=both`、`sdk26=27.2`、`sdk27=27.2` で実行する。生成アプリのビルドと各ケース完了を、iOS 26.5（GUI）と27.0（headless）で照合する。

Linux x86_64・Swift 6.1.3で `FileRefreshTests`、`ServiceStatusTests`、`StatusPresentationTests` の計27件、`test_change_preview_actions.py` の8件、`test_ui_test_manifest.py` の44件、ワークフローのソース経路5件が失敗・skipともに0。変更Swiftの構文、登録481ファイル、限定セレクター5件も確認した。

[最初の限定45374452872・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45374452872)は、両OSでApple SDKのビルドと先行3ケースが成功した後、初期設定中に1440秒の期限で終了した。残るステータス画面のケースには未到達。N246に各OSの到達点を記録した。次の実行に向け、同じ `status-settings` を各OSで設定詳細1件と残り4件に分けた。設定詳細の605.354秒と407.742秒を他ケースと別の実行枠に割り当て、5ケース、個別操作条件、両方の実行期限を維持する。独立した新規GPT-6.2 Sol／Highでこの実行構成と照合条件をレビューし、修正を要する指摘はなかった。

実行構成を変更したソースは `6f2770bb7a4c190b455ccc43b1e7e11b10a27be6`。製品コードと実UIケースは `002aae0` と同一。LinuxでUIマニフェスト44件、UIランナー18件、登録481ファイルの確認が成功し、`actionlint` で既存のカスタムラベル `xcode-27` の指摘だけを除外してワークフロー構文を確認した。

[分割実行45379230056・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45379230056)のiOS 27設定詳細では、初回のAI・OCR操作でUIと保存値が0のまま失敗した。N247に実スイッチへ届いた約3.66msの開始から解放を記録した。設定詳細ケースの先頭3回に80ms指定の実タップを使う候補を用意した。実スイッチの枠と状態、UIと保存値、45秒、再起動後のドラッグと再起動後の保持確認を維持する。コード差分を新規GPT-6.2 Sol／Highでレビューし、構文、UIマニフェスト44件（失敗・skip 0）、登録481ファイルを確認した。変更箇所を通る `testSettingsAccountDataAndFileDetails` をSDK 27.2で両OSに再実行する。

同じ分割実行の設定一覧側でiOS 27は4ケースを完了したが回収中に期限となった。iOS 26は3ケースを完了し、ステータス詳細の最後の検査前に期限となった（N248）。全5ケースを維持してステータス詳細を独立実行に変更した。新規GPT-6.2 Sol／Highで差分をレビューし、指摘はなかった。`status-settings-screen` をSDK 27.2で両OSに実行し、iOS 26.5の最後の操作と、iOS 27.0の回収を含むジョブ完了を確認する。

[ステータス単独実行45384183180・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45384183180)はsource `a87d58f560b285d18ddd06aafa964c550c9fa84c`、SDK 27.2。iOS 26.5は142.175秒、iOS 27.0は93.750秒で成功。両OSで1ケースの実行identity、完了件数、回収と外側の照合を確認した。配信リンク、両サービスの正常状態、APIの監視結果・稼働率・履歴、端末欄、固定記録のコピーボタン、設定への復帰を架空応答で検証した。

[時刻付き静止タップのiOS 27](https://github.com/n624-dev/takupoke-ios/actions/runs/45382618904/job/138405259984)は、UIKitに届いた静止接触が約8.51msで値が変わらなかった（N249）。初回3回だけ既存の0.33秒の実つまみ移動を使い、元の再起動後操作と結果検査を維持する。静止タップの候補経路を除去。新規GPT-6.2 Sol／Highの差分レビュー、変更Swiftの構文、操作の契約検査、登録481ファイルが成功した。SDK 27.2で設定詳細を両OSに実行する。

[実つまみ移動の設定詳細45386853188・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45386853188)はsource `b5377c08c6ad28b046674bd5d281f11a37f7c574`、SDK 27.2。[iOS 27.0](https://github.com/n624-dev/takupoke-ios/actions/runs/45386853188/job/138419901566)ではAI・OCRの表示と保存値が `0→1→0→1`、再起動後の解除で `1→0`。元の再起動後の保持と資料詳細を含む1ケース617.959秒が成功した。実行identity、完了件数、回収、外側の照合を確認した。

[同試行のiOS 26.5](https://github.com/n624-dev/takupoke-ios/actions/runs/45386853188/job/138419901052)も4操作の表示と保存値は同じ順に変化した。その後、学校行事から設定へ戻る途中で1440秒の制限に達し、回収後に終了124となった（N250）。このOSの設定詳細ケース全体は、同じ製品コードの初回限定45374452872で407.742秒で成功した。

### 両OSで実際に完了したUIケース

製品コードとXcodeプロジェクトは `002aae0` 以降同一。下表は各ケースの成功を確認した結果で、実行全体の合格を示すものではない。期限で終了した実行とスイッチ操作の比較はN246〜N250に記録した。

| ケース | iOS 26.5 | iOS 27.0 |
| --- | --- | --- |
| 空の状態から設定 | [69.080秒](https://github.com/n624-dev/takupoke-ios/actions/runs/45379230056/job/138393594171) | [158.937秒](https://github.com/n624-dev/takupoke-ios/actions/runs/45379230056/job/138393594453) |
| 設定構成・ファイル一覧・一時停止と再開 | [164.084秒](https://github.com/n624-dev/takupoke-ios/actions/runs/45379230056/job/138393594171) | [337.909秒](https://github.com/n624-dev/takupoke-ios/actions/runs/45379230056/job/138393594453) |
| 初期設定 | [128.453秒](https://github.com/n624-dev/takupoke-ios/actions/runs/45379230056/job/138393594171) | [118.526秒](https://github.com/n624-dev/takupoke-ios/actions/runs/45379230056/job/138393594453) |
| ステータスの配信・サービス・端末欄 | [142.175秒](https://github.com/n624-dev/takupoke-ios/actions/runs/45384183180/job/138410697080) | [93.750秒](https://github.com/n624-dev/takupoke-ios/actions/runs/45384183180/job/138410696622) |
| 設定詳細・AI許可・4資料詳細 | [407.742秒](https://github.com/n624-dev/takupoke-ios/actions/runs/45374452872/job/138376809363) | [617.959秒](https://github.com/n624-dev/takupoke-ios/actions/runs/45386853188/job/138419901566) |

実機OneDrive／File Provider、AltStore、正式配布の全必須チェックは未確認。

## 2026-10-20 留学生向け変更の空欄修正を419.1へ公開

source `1e3fe81ecad3890ba9086b88c0b0afb373ea5688`、[run39397264222・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/39397264222)の全15必須チェックが成功、全job終端・保存Actions artifact0。公開後に通常Release／Latestと固定AltStore Sourceを照合した。

N51の原因は、非表示の変更も通常・特別授業の置換判断に含め、後から変更を隠す順序だった。表示対象の変更だけで置換を決める読取り専用projectionに修正。元のSlot・詳細・保存内容、表示対象の休講／補講の優先と試験／返却の空欄を保持する。解析・取得・保存は変更せず、再解析は不要。
独立架空入力では変更前515件中3ケース7assertion失敗、修正後515件・失敗0。今回同sourceのNative591件（skip1／失敗0、149.136秒）で新4回帰を個別に確認した。Python263件（skip21／失敗0）。両OS通常UI・訂正8ケース、Picker3件・遷移、iPhoneビルドも同じ実行で成功した。

N52のACK照会、N53のPicker準備、N54の既知ID照会の候補を継承。旧415・416・417の失敗は履歴として保持し、限定成功を今回の全体成功へ合算していない。
N55の旧418は選択訂正27のRunner bootstrap開始前異常終了と、26Bの長押しでSafariへ進む失敗により未公開。全実job終端／artifact0を確認し、未展開の必須4名を成功や実skipに数えない。
Manual runnerは停止中に同一buildを完成してからboot、同じbuildで実行。LinkRowはApple標準Menu(primaryAction:)へまとめ、元メニュー・行内容・スワイプを維持した。同じリンクcaseの実長押し・お気に入り解除・再起動保持・再追加を残し、実タップ→nativeブラウザ→Close→ブラウザ消失／一覧操作可能も追加。N55の両OS限定比較と今回の全15成功を別々に確認した。下位原因・OS全般の恒常的解消は未証明。
製品の差分は表示用の時間割4ファイルとLinkRowだけで、他197製品ファイルはN51前とbytes不変。Strict本体・全入口／経路、Parser33／32、追加モデルは不変。

| 添付 | bytes | SHA-256 |
|---|---:|---|
| altstore-source.json | 2843 | `5659d20a529ad03bfbdd873173cc257bf456be8d65ce7ab954e6ae11762589af` |
| icon.png | 130461 | `7ed41c1462f9bd46427b11e1045caddd95c10bea459a5984298c60776ab6177f` |
| release.json | 1054 | `e44969aa153b192fc8fdb14efb252e1f57732dfc502fc0266c5192788b3277d6` |
| takupoke.ipa | 17097183 | `9e6d72652a6771d3229f0419828465757fd23e2ef265f2250869d35a26f34d1e` |

公開4添付の全bytes／GitHub digest／ハッシュ、IPA内部のversion・build・source、固定Source実bytesが一致。Source／Bundle ID・最低OS・権限は414.1と不変。AltStoreのSource／更新一覧を更新して導入でき、再登録・削除・資料選び直しは不要。
修正版の実機確認・物理iPhoneの更新、新認証の実機完了、学校OCR品質は未確認。利用者の切替による原因切り分けと今回の架空回帰／CI／公開物照合を区別する。学校PDFを再取得せず、資料／画像／本文は公開せず、追加学習も行っていない。

## 2026-10-20 N55の限定比較結果（正式配布前）

候補source`dfb185c2ae4beb4d3d0d67bd5cd8e75c6e41d7b7`。リンク比較run39392202975・試行1は両OSの元の長押し・お気に入り解除・再起動保持・再追加と、追加した実tap→nativeブラウザ→Close→消失／一覧hittableが成功（27 154.355秒、26 135.767秒）。
選択訂正の比較run39392461496・試行1も、元caseの実入力・ACK・4項目拒否・再起動・採用／保存まで両OS各1件成功（Native input iOS 26 1236.623秒, Native input iOS 27 1529.649秒）。両実行は全job終端・保存artifact0、正確な完了件数と新完了logを照合した。
Linux Python263件（予定skip15）・失敗0、Manual runner4件・失敗0、Swift構文とcatalog432も成功。正式用fresh82のコード差分レビューはblockingなし。Strict本文・全入口／経路は不変、製品は時間割表示4＋LinkRow1のみ変更し他197ファイルのbytesを保持する。
限定成功を正式配布の全15必須チェックへ合算しない。次の同一ソースの全体検証と公開物照合、修正版の物理端末再確認はこの時点で未完了。旧418と過去失敗を成功へ書き換えず、bootstrap／AX／Filesの下位原因と恒常的解消は未証明。

## 2026-10-19 正式415の三項目訂正UI失敗と実要素取得の比較（N52）

日本時間10月19日の確認。source`095e4d9f69718f37a08b5640d951bf82ea8b5460`、
[正式415・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/39267940809)の
三項目訂正27・job118113079971は14:39:31Zに失敗した。N52へ対処前に事実を記録した。
元の製品・UI case・入力helperは414から変更していないが、今回の成功には数えない。
残りを取り消さず、全必須未達の415は公開しない。

原ログSHA`a70f2243dd71d1e13992466bc659cf5fbe750b314a5c1e64ac96d56b766e46cb`。
第1・第2項目の実入力／個別ACK／未完了submit=falseは成立し、第3項目の44px clearを一回操作、
空入力の待機も成功した。直後のInput.swift:75の`ack(id).value`照会がAX snapshot timeoutとなった。
561.997秒・1ケース・1失敗で、第3項目の実文字入力へは未到達。matching crash reports0だけでは下位原因を証明しない。

`clear / ack / snapshot / Input.swift / iOS27`で検索し、U05・U11・U17・U62・U72の全文、
検証記録の351〜354・388〜389とb765302／e285172／現行コードを照合した。
U11の古いeditor、U17／U62の追加診断、U72の完了Buttonとは段階が異なるため、
必須ACK解除の検査を削除したり、入力後へ移したりしない。
候補は現在の一致IDの実Switch配列を一度取得し、一意性とvalue0を同じ時点で要求する。
clear・空値・実keyboard／全文置換・個別ACK・3項目／4項目拒否・保存／再起動・45秒・全15gateは維持する。
製品・Strict本文／入口／経路はsource095eから変更しない。

既存の物理編集契約を現在実Switch・一意性・value0・入力前の順序へ強化した。
Python17件は失敗0（0.359秒）、Swift構文解析とcatalog431整合も成功した。
限定UIと全必須検査・公開の成否は別に記録し、AX原因・恒常的解消は未確認とする。
source`133bfd68f8ba023b589cc225a56308984de028fc`の
[限定比較14・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/39273783457)は両OSで成功した。
元の三項目case各1件・失敗0・正確な完了件数一致、26は373.650秒、27は481.371秒。
全job終端・保存artifact0、両新完了ログを一回保存した。
clear直後の実ACK0・個別ACK・比較review・4項目拒否・正常結果保持を省略していない。
次の正式全体開始前に、新規GPT-6.1 Sol／High（74）が同じコード差分だけを確認し、blocking指摘なし。
製品コードは095eと全bytes同じ。個別比較と正式全15／公開を区別し、415の失敗を上書きしない。

Nativeの新規空欄回帰4ケースを含む591件は予定skip1・失敗0（146.709秒）、
Distribution Python262件は予定skip21・失敗0（77.180秒）で、失敗したUIの代用にはしない。

## 2026-10-19 非表示の留学生向け変更が一般授業を消す問題（N51・ローカル検証済み）

調査開始は`b22ae4788c36251f83392f3ba991d254096b6faf`。利用者の実機報告では特定日の2時限が
「変更込み」で空欄となり、「通常」で表示が戻る。追加確認で、留学生向け休講が同時限の一般授業へ
影響しているとの報告を受けた。画像は調査用コピーだけをリポジトリ外で確認し、削除した。
授業本文・画像・元資料をテストや公開ログへ入れていない。

失敗索引を`空欄 / blank / international / 留学生 / TimetableSchedule / 変更`で検索し、
N51を対処前に記録。既往の2026-09-24のprefix非表示・名称対応表適用の詳細と現コードを照合した。
既存の`testInternationalStudentFilterUsesNormalizedSubjectPrefix`と
`testInternationalStudentMappingFlagHidesNonPrefixedSubjectsAcrossSources`は単独判定を確認するが、
非表示変更と一般授業の統合は対象外だった。N47〜N50の入力・通知許可の失敗とは段階が異なる。

原因は表示投影の順序。全変更行で元授業を抑制した後に留学生表示条件を適用していたため、
一般授業も変更カードも残らない場合があった。候補修正は表示用slotの変更行だけを先に絞り、
週グリッド・ホームの共通ブロック、共通時刻、週末列で同じ判定を使う。
未加工のslot・変更全行・保存・詳細は保持し、通常の休講・最後の補講優先と特別時間割の空欄非補完を維持する。
変更はFoundation表示投影4ファイルに限定し、Strictを含むその他198製品ファイルは編集前と全bytes一致した。

独立架空の既存2032年度fixtureへ4回帰ケースを追加した。prefixと対象クラスの名称対応判定、翌週対照、
留学生表示ON、普通の休講／補講との順序入替、試験／返却の元授業と空欄、曜日振替の週末列、
共通時刻と原文行保持を検査する。実資料の名前置換ではなく、元資料の取得・解析も行っていない。
新規GPT-6.1 Sol／High（72）が対象コード差分だけをレビューし、blocking指摘はなかった。
Python262件は失敗0・予定skip2（50.547秒）。修正前の実製品ソース＋新4回帰ではLinux Swift6.1.2の515件中、上記の3ケース・7assertionが期待どおり失敗（85.364秒）。残る512ケースは成功した。これはN51の再現であり、合格へ読み替えない。修正後は同じ515件が失敗0（76.603秒、準備・ビルド込み237.9秒）、新4回帰もすべて成功した。全必須CI・公開と実機の修正版表示はこの時点では未確認。
既存のホーム・変更優先・行事・試験／返却・Strict互換・全UIを省略しない。

## 2026-10-17 正式408.1を固定AltStore Sourceへ公開・実bytes照合成功

利用者の指示に従い、[0.1.408（408.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.408-build.408.1)を正式Release・Latestとして公開した。
ソース`da1c7a4b81b3298644e2a8ea15896dbf8f637252`、
[実行39014002201](https://github.com/n624-dev/takupoke-ios/actions/runs/39014002201)・attempt1の全15必須チェックが成功し、全job終端。
前段14件に加えて、公開job内の実ピッカー3件・ホスト検査・iPhone向けビルド・Source生成・公開照合を完了した。
旧D40の成功との合算や再実行回の借用は行っていない。

- 配布検査：Python258件・失敗0・予定skip21（68.056秒）、実ソースの純粋Swift27対照・失敗0（0.104秒）、一覧430。
- Native SDK26.6：580件・失敗0・予定skip1（126.418秒）。旧239.1アーカイブの対実行は未設定のためskipし、実行した互換性検査とは区別する。
- 通常UI26／27 A・B：4組すべて成功し、各15回の正確な完了照合も成功。27のVoiceOver実行と両OSの文字サイズ各3追加確認を含む。26のVoiceOver専用項目は予定どおりskip。
- 手動訂正：4ケース×両OSすべて成功。新しい明示選択訂正は26で1403.763秒、27で929.306秒、各1件・失敗0・正確な完了照合まで成功。
  入力保持・全ACK解除／再確認・第四項目拒否・3項目の保存と再起動後保持を省いていない。
- 配布job117357496306：25分12秒で成功。ピッカー3件は482.413秒、SDK27.0のホスト580件は失敗0・予定skip1（82.579秒）、iPhone向けReleaseビルドも成功。
  同一run／source／attemptの全14前段成功を再確認してから公開し、Release ID415698148は通常Release・Latestになった。

公開後、認証なしで4添付すべてを再取得し、サイズ・GitHub digest・release.jsonのハッシュ・IPA内部の版／ソース／iPhoneOS・最低OS・署名なし構成・Privacy／法務・公開診断除外を照合した。

| 添付 | bytes | SHA256 |
|---|---:|---|
| takupoke.ipa | 17,058,025 | `f032fcc2732b1ea957f3256ed1ad93847f1f91746c7ffe4833730e64cedd4310` |
| altstore-source.json | 2,703 | `f0de99a9f6bcf5eb33420d336b9a4fe3baac1e07f6105b55ddb038efefc2b8be` |
| icon.png | 130,461 | `7ed41c1462f9bd46427b11e1045caddd95c10bea459a5984298c60776ab6177f` |
| release.json | 914 | `071fd178305a21a1e71ffffa67f475b220394c701d07212fe955dc24b805827b` |

固定URL `https://github.com/n624-dev/takupoke-ios/releases/latest/download/altstore-source.json` の再取得bytesも、このReleaseのSourceと完全一致した。
Source内の0.1.408／408.1・固有IPA URL・サイズ・更新内容は公開IPAと一致。
更新前401.1の実Sourceと比較し、Source識別子・Bundle ID・最低OS・権限は同一、新しいversionは大きい。
Sourceの再登録・アプリの削除・個別IPAの手動取込を要求しない、既存Sourceからの更新用配布である。
照合用ダウンロードは所有TemporaryDirectory内だけに保存し、終了時に削除した。

今回の配布作業では新しいアプリコード・テスト・公開条件を変更していない。
208本体／Package／projectの205ファイルとVendor21ファイルは引継ぎ8bf6c8aとbytes一致し、差分は既に検証済みのOCR専用3ファイルだけ。
Strictの開始・モデル再試行のメソッドも元のbytesと一致し、Strict全入口／経路・共有取得処理は維持する。
追加モデル・追加学習はなく、実資料精度と物理iPhoneでのAltStore更新操作・動作は未確認。

## 2026-10-17 固定AltStore Sourceから更新できる正式配布へ進む（公開前）

利用者の追加指示により、開発IPAの手動取込に限定した配布を改め、既存の固定Sourceへ新しい版を掲載する。
追加のアプリコード・Strict・その全入口／経路・配布ゲートは変更しない。
main8bf6c8aと開発cd56ae2を照合し、mainの独自変更なし、74commit先行のfast-forward関係を確認した。
本体の差分は既に全15成功したD40と同じOCR専用3ファイルで、その他の本体と共有取得処理は不変。
74commitすべての空白検査も失敗0。削除済み学校PDF・旧私有評価データは取得していない。

テスト一覧をreleaseで検索し、配布／公開ゲート・UI完了集合の既存ケースを確認した。
新仕様やコード変更がなく、同一run／source／attemptの14前段チェック・Release内ビルド・添付／Source照合を既存main経路で再検証するため、テストは変更しない。
失敗索引をmain／正式／公開／Source／環境で検索し、N28／N38の参照不足、N16のtransport切断、N14／N37のAPIと転送条件を照合した。
今回のN39は作業ディレクトリ欠落で、認証失効や実装・UIの失敗とは区別する。
新規コード差分レビュー後にmainへfast-forwardし、同一コミットの公開完了と固定Sourceの実内容を確認する。
過去の開発406.1の成功を、これからの正式配布や実機更新の成功とは扱わない。

復元した環境のPython258件は38.304秒・失敗0・予定skip11、テスト一覧430・base cd56ae2も成功。
新規GPT-6.1 Sol／Highレビュー37は460,516 bytesのコード差分だけを照合し、blocking findingなし。
研究workflowは開発branch限定、通常公開の14前段ゲート・全操作・OCR専用境界の維持を確認した。
読取り監査のSwift単独件数の誤ったassertはN40へ先に記録し、元の208全ファイルとVendor21ファイルの対象差を照合した。

## 2026-10-17 OCRプレビューの明示訂正・全15チェック成功と開発406.1公開

source `d40ba83544a544409d0a9ec82e952af0862fa9a8` の
[全体38978574667](https://github.com/n624-dev/takupoke-ios/actions/runs/38978574667)・attempt1は、
同一ソース・実行・試行の15必須チェックがすべて成功し、全jobが終端した。
従来13件と新しい明示選択訂正の26／27各1件を含み、旧実行・focused成功との合算ではない。

- DistributionはPython258件・失敗0・予定skip21（79.998秒）。実ソースの純粋Swift27対照も失敗0（0.004秒）、一覧430の整合性検査も成功。
- Nativeは580件・失敗0・予定skip1（118.461秒）。239.1のアーカイブとの対実行は環境未設定でskipし、実行した互換性検査と区別する。
- SDK27.0のiPhone向けReleaseビルドと実ファイル選択3件が成功。構築ジョブ内のhost検査も580件・失敗0・予定skip1（85.538秒）。
- 通常UIは26／27のA・Bすべて成功し、各組の正確な15回の完了照合とOS文字サイズの追加確認を通過した。27のVoiceOverは実行成功、26の専用ケースは従来どおり予定skip。
- 手動訂正4ケース×両OSすべて成功。元3ケースを保持し、新しい高信頼項目の明示訂正は26で1027.402秒、27で1103.922秒、各1件・失敗0・正確な完了照合まで成功。
  教員／教室の追加、既入力保持、全ACK解除と再確認、実メニューからの第四項目拒否と正確なstatus、3項目の正式保存・再起動後の保持を確認した。

変更した本体はOCR専用のCoordinator・View・ManualAssistanceの3ファイルだけ。
それ以外の本体205ファイル、resources・Package・project・Vendorは引継ぎ元8bf6c8aと同じ。
Coordinatorの開始・モデル再試行も元のbytesを維持し、Strict本体・入口・通過経路・取得共有処理は変更していない。
通常Parser33・試験／返却32、Native信頼度0.85・最大3項目を維持する。

今回の合格は架空資料の契約・UI操作・保存とビルドの検証である。
追加OCRモデルは製品へ導入しておらず、自動認識精度の向上、実資料の復旧率、物理iPhoneでの推論・メモリ・導入／更新の成功は未確認。
N36など過去のAX問題の一般原因・恒常的解消も断定しない。

新規GPT-6.1 Sol／Highレビュー36で対象コード差分だけを再確認し、blocking findingなし。
その後の[公開38989902909](https://github.com/n624-dev/takupoke-ios/actions/runs/38989902909)・attempt1は、
同じD40を実行ソースとして、先行run38978574667・attempt1の全15成功と所有draft415458329を再検証し、30秒で成功した。
公開run自体のテストskipには検証の加点をせず、全job終端を確認した。main／正式latestの公開前後一致ゲートも通過した。

[開発0.1.406（406.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/dev-ios-38978574667-1-d40ba83544a5)は
prerelease・公開Release ID415458329。認証を付けず3添付すべての実bytesを再取得し、サイズ・GitHub digest・SHA256SUMSを照合した。
IPAは17,058,016 bytes、SHA256 `c01905274be53f6554b1cdf1c0ac01ad951a6f1461fd7399b544eefe99fb1911`。
INSTALL.txtは1,177 bytes、SHA256 `48edd99103454b0d35c9556a067b4227c03f0f7e9ac659df9ac525f927cf8962`。
SHA256SUMSは157 bytes、SHA256 `555e26f9a96b73c419c79e085e69361fa32ea445aa12ccb8667ec3b701ea0ee7`。
IPA内の0.1.406／406.1・D40・iPhoneOS・最低OS・署名なし構成・法務／Privacy同梱・公開診断除外も実検査した。
匿名の正式latest再取得も401.1と一致。通常Latest・固定AltStore Sourceは変更せず、開発IPAをAltStore Classicへ手動取込する配布である。
照合はメモリ内で行い、ローカルにIPA・インストール用一時ファイルを残していない。

## 2026-10-16 任意メニュー選択の改訂が両OSで完了（新しい全15・配布前）

source465a11d8a1fc57090ba04c7ebfc527ef6b4ae379の[focused38974530183](https://github.com/n624-dev/takupoke-ios/actions/runs/38974530183)・attempt1は両OS成功、全job終端。
新規レビュー33後の新ケースが、iOS26／job117220656001は1010.174秒、iOS27／job117220656256は1595.262秒で、
各1件・失敗0、元の正確な完了照合まで通過した。第四項目の実メニュー・上限status・3件保存・再起動も省いていない。
一般的なhittability／AXの下位原因を解消した証明ではなく、N36の改訂後の対象比較として記録する。

同sourceの開発38974460601も全job終端。Swift504件・失敗0（48.636秒）、Python258件・失敗0（57.093秒、予定skip21）。
新しい4対照を含む実ソースの純粋Swift27対照もCIでコンパイル・実行し、失敗0（0.104秒）だった。
新しい全15必須チェック・配布は未完了で、前回の14成功と合算しない。本体・Strict全経路・main・正式401.1は不変である。

## 2026-10-16 全体実行の任意メニュー探索を改訂（Apple再検証前）

source9274ca7711fcc970eb87c9dfa10a788e45ae30e1の全15実行38965830079・attempt1は全job終端、14成功・1失敗。
元13必須チェックはすべて成功し、新しい明示訂正27も897.936秒・失敗0、Native580件・失敗0・予定skip1（100.681秒）、
iPhoneビルドと非公開IPA構築も成功した。通常26／27 A／Bは各15回の完了照合まで通過した。
新しい明示訂正26だけが1131.203秒で、第四メニューの有界探索に失敗した（N36）。このIPAは公開しない。
全job終端後、同じrun／attempt／sourceの所有証明を既存helperで照合し、非公開draft415398713を削除した。

原ログ・N25／N32／U05詳細・旧実装と現在のコードを読んで、a58a83dで失敗事実と根拠を先にpushした。
最初の別授業Textは表示枠内でも操作可能でなく、そのIDへ固定したまま末尾へ進み、反転して上限に達した。
そのTextが操作可能でなかった下位原因は未確定で、第四操作・拒否・保存はこの回に完了していない。
任意の別授業を選ぶ箇所だけ、実候補の有限・正寸法・全包含・hittableを満たす実Textを各回に探す。
入力／ACKの既定の探索、16回上限、一回反転、実スクロール、不成立時失敗、第四操作・全assert・期限・15件ゲートは維持する。

実ソースの純粋な選択関数に、先頭が表示済みでも不操作なら後続候補を使う対照、
不正枠・切れ・領域外・不操作の拒否、不正viewportの拒否、全包含境界の4対照を追加し、元23対照を保持した。
Linux manual系37件・失敗0・予定skip4（2.816秒）、一覧write／check430・basea58a83dは成功。
Swift／Xcode未設置のため純粋Swift27対照の実行とApple UIの成功は未確認で、次の新規レビュー後に検証する。
本体は5d7099eと同一で、Strict全経路・認識条件・採用条件・main・正式401.1は不変である。

## 2026-10-16 明示訂正の独立ケースが両OSで完了（全15・配布前）

source5d7099eca1522d8e911e0c62fb3af4c445781e7bの[focused38961358839](https://github.com/n624-dev/takupoke-ios/actions/runs/38961358839)・attempt1は両OS成功、全job終端。
新規レビュー29後に開始した同じ独立ケースが、iOS26／Xcode26.6（job117176949849）1212.320秒、
iOS27／Xcode27.0（job117176950304）1079.336秒で各1件・失敗0、厳密なXCTest完了照合まで通過した。
原画像確認・既入力保持・教員／教室の追加・全ACKの解除と再確認・実メニューからの第四項目・正確な上限status・
3項目の保持と明示採用・保存・再起動後の保持を、元のassertと期限で確認した。
新規完了ログは各1回だけ取得した。SDK26.6のコンパイル失敗N31／N33とstatusのN32は、この改訂後の対象比較で成功した。
N35の一般的AX原因は未確定のまま保持し、この一回の両OS成功を恒常的解消とは扱わない。

同sourceの開発38961314000もSwift504件・失敗0（80.436秒）、Python258件・失敗0（72.881秒、予定skip21）、全job終端。
全15必須チェック・iPhone向けビルド・開発IPA公開・物理iPhone確認はまだ完了していない。
main・正式latest401.1・Strict全経路・認識と採用の条件は不変である。

## 2026-10-16 プレビューBuilder分割と上限statusの可視化（Apple再検証前）

f5bb0f2の開発38959217900はSwift504件・失敗0（49.374秒）、Python258件・失敗0（76.796秒、予定skip21）で終端。
新規レビュー27後のfocused38959258252の26は再びコンパイル失敗となり、診断は既存の手動説明Textへ移った。
N33へ記録・実コード照合を行い、7c3a067で根拠をpushした。小さなメニュー式の分割だけでは解消しなかった。
読み取り結果の3個のSectionを同じView型のprivate @ViewBuilder関数へ移す。
字下げ除去後の移動前後全bytes一致を確認し、State所有者・List・条件・modifier順序・表示と操作を維持する。
QAの見出しmarkerの字下げ不一致によるローカル4errorsはN34へ先に記録し、b4c4654でpushしてから字下げだけを合わせた。

先のf1abea0のfocused27は858.692秒・1件失敗で終端だった（N32）。第四項目の実メニュー操作は通過したが、
授業行の位置で先頭の上限statusを待って失敗した。拒否表示・保存／再起動の成功は未確認。
N32へ原ログ・U05詳細・旧82ca252と現コードの比較を記録し、551af19でpushしてから、
元の正確な文言のassert前に既存の有界visible(towardTop:true)を追加した。
原assert・期限・一回操作・3項目保持・保存／再起動をそのまま要求する。Navigation本体と製品の採用条件は変更しない。

一覧検索PDFRecoveryView.swift／ManualAssistanceChecks+OneCorrection.swiftで既存の両OS操作・生成契約を照合した。
改訂後Linux Python258件・失敗0・予定skip11（28.638秒）、一覧430・baseb4c4654の整合検査が成功した。
新規GPT-6.1 Sol／Highレビュー28は対象コード差分だけで指摘なし。実Appleコンパイル・操作の結果とは区別する。
元3ケース・15件ゲート・Strict全経路は不変。次の新規レビュー後、両OSで再検証する。

## 2026-10-16 iOS26の訂正メニュー式を分割（Apple再検証前）

f1abea0の開発38956603390はSwift504件・失敗0（79.765秒）、Python258件・失敗0（103.003秒、予定skip21）で終端。
新規レビュー25後のfocused38956671414では、iOS26がXcode26.6の訂正Button式の型検査で失敗し、XCTest未開始だった。
iOS27の実行は取消さない。N31へ原事実・原ログ・過去N03／N20／N21と実コードの照合を先に記録し、37e0172でpushした。

同じView型のprivate関数へ追加のmenuとbutton式だけを移し、元のnativeCapture分岐・ForEachの役割・対象・文言・無効条件を維持する。
Coordinator・Strict全経路・認識／採用条件・原3ケース・15件ゲート・各期限は変更しない。
一覧検索PDFRecoveryView.swiftで既存対応を確認した。仕様変更がなく、既存の原画像・入力保持・ACK・上限・保存／再起動の両OSケースをそのまま使用する。
Linux manual系37件・失敗0・予定skip4（3.225秒）、一覧430・base37e0172の整合検査は成功。
Swift／Xcode未設置のため、この結果をSDK26.6のコンパイル成功には数えない。次の新規レビュー後、両OSで再検証する。

## 2026-10-16 明示選択UIを独立ケースへ分離（Apple再検証前）

20a1c0fの全13実行38948658443では、Native580件・失敗0・予定skip1（105.313秒）、
iPhone向けビルド、通常iOS27 A／B、従来の3項目訂正27が成功した。
Nativeの旧239.1 archive実行はこのworkflowでは行っておらず、ソース一致の検査と区別する。
新しい選択段階を含めた単項目27は、GitHubの45分上限でcancelledとなった（N27）。
約12分の準備後、元の背景保持・再編集・1件保存／再起動は完了したが、
追加段階は3項目レビュー中に打ち切られ、第四項目の探索・拒否・3件保存／再起動へ未到達だった。
XCTest完了0件で、この実行の下書きIPAを公開しない。残るjobは取消さず終端を確認する。

事実・annotation・U51／U07／N25の詳細・当時の実コードと現コードの照合を先にpushした。
旧コードの不足objectは固定SHAだけを読み取り取得した（N28）。適用前patch不一致（N29）も記録した。
新しい選択操作を第4ケースへ移し、元3ケースの本文が引継ぎ8bf6c8aと全bytes一致することを確認した。
元13必須jobを残し、新ケースの両OSの2jobを追加した15件を公開ゲートへ登録した。
元13件だけの成功、各15件の欠落・別source／attempt、未完了・cancelled・skipを拒否する。
各配布前手動jobの45分、各操作の期限、探索16回、一回操作、入力／原画像／全ACK／保存／再起動は維持する。
focusedは新ケースだけ配布前と同じ45分、元3ケースの35分は維持する。

一覧検索ManualAssistanceChecks／ui_test_manifestで既存契約を照合し、宣言一覧430を更新した。
最初のLinux Python258件は旧宣言数3／manual数6の2assertで失敗し、N30へ先に記録した。
4／8へ追加し、旧借用拒否の全件loop・幾何検査は維持した。再検証は258件・失敗0・予定skip11（29.766秒）。
ここには模擬Actions／Appleコマンド契約も含み、実Apple UIの成功ではない。
新規GPT-6.1 Sol／Highレビュー24はコード差分のみで指摘なし。本体は8616156と全bytes一致し、
Strict全経路・main・公開401.1は不変。分割後の両OS UI・全15・配布・実機確認は未完了。

## 2026-10-16 別系統のTesseract原コード比較も見送り

私有Linuxで既設Tesseract5.5.0／eng／LSTMのみ／PSM13 raw-lineを、
V1と同じ192原RGBからbyte一致を確認したPNGへ各1回実行した。語彙追加・白リスト・文字置換・拡大はない。
初期化前の設定ファイルでsystem／frequency DAWGをOFFにし、同じengの事前照会で実値0を要求した。
初回の設定事前照会の失敗はN26へ事実・公式コード照合を先に記録し、d654dadでpushしてから改訂した。

実CLI192回・実行エラー0。文字列一致44/192、同じLinux原画素のV1 168/192に対し改善1・悪化125だった。
全TXT／TSVの元word confidence／元文字box・元画素SHA・fieldを保持し、比較と枠を独立再照合した。
word confidenceの0〜100はNative／CTC確率へ転用せず、新しい採用閾値も設定していない。
この固定raw-line候補は採用しない。他のTesseract設定・全文書・iOS・実機の結果へ一般化しない。
完全架空の既使用192画素だけで、新しいツール／モデルの設置・学習・本体変更・Windows編集はない。
私有の生成RGB／PNG／CLI一時出力は終了後に削除した。既設エンジン・モデルは読取り専用で保持した。

## 2026-10-16 原コード英語OCRは採用せず、V3単純置換も見送り

f452d2428e477b5faa078a63dd38c90b1e8feae2の
[研究38948260594](https://github.com/n624-dev/takupoke-ios/actions/runs/38948260594)・job117132798518は比較完了。
同じ原RGB192画像へNative192回・EnglishV1 192回を実行した。
文字列一致はNative60/192、V1 175/192。Nativeによる改善0・悪化115で、
Native自身0.85以上の一致60・誤読102、V1自身のpiece0.85／reject0.05／padding条件では一致87・誤読0だった。
V1でも正しいが自身条件を満たさない88件と誤読17件が残る。追加の閾値緩和やNativeへの切替は行わない。
API／文字枠例外0、欠落文字枠0。小crop外のNative観測枠162はそのまま別計数し、clampしていない。
literal比較は枠の包含・物理セル所属・全文書の品質合格ではない。

全192原Native／CTC記録・field・score条件・affine・集計をLinuxで独立再計算した。
モデルJSON、入力manifest、oracleは原行から元byte SHAまで完全一致した。
Swiftの元Native JSONのbyte再構成と、実行終了後に削除した元RGBのローカル照合は行っていない。
Macの入力manifest SHAはcf815b571176cc13c2790ef8414ce12733ccd024dbc2a9ec10b2b75b844e1016で、
Linux生成のb10cbb1d804092260aba950170524a45423e5e331bdc75aaff590175ad66303bとは異なる。
同一oracle・固定字体でもOS間の元画素一致を仮定せず、旧結果との単純加算はしない。

既存の最初の比較の原記録も照合した。混合コード24件ではV1 23一致・V3 24一致、
V3はその全24件が自身条件を満たしていたため、別の私有Linux比較でV1／V3を同じ192原画素へ各192回実行した。
既存Windowsモデル2件と辞書の固定SHAを照合して読取り専用で参照し、学習・Windows編集はしていない。
同条件ではV1 168/192・V3 152/192、改善11・悪化27。自身条件を通る一致92→126、誤読0→2。
Kaisei群84→94に対しZen群84→58で、期待字体を見て切り替える実装やV3への一律置換は採用しない。
これは既使用2字体の探索であり、Macの175件との比較、未見評価、iOS実行、アプリ採用合格ではない。
私有の一時ORT実行環境と生成RGBは終了後に削除し、学校資料は取得していない。

f452d24の開発38948260382はSwift504件・失敗0（50.716秒）、Python258件・失敗0（77.309秒、予定skip21）。
UI探索修正20a1c0fの開発38948504137もSwift504件・失敗0（47.316秒）、Python258件・失敗0（50.975秒、予定skip21）。
両実行の全job終端と新規完了ログを確認した。任意Native PDFは未起動skipで、全13成功に読み替えない。
新規レビュー23の後、20a1c0fの全13実行38948658443を開始した。旧82ca252実行はN25失敗を保持し、残りも取消さない。
アプリ・Strict全経路は8616156と同一。新しいモデルの製品組込み・配布・物理iPhone確認はしていない。

## 2026-10-16 明示訂正UI・第四項目の画面外探索を修正（Apple再検証前）

82ca252の全13実行38943603378で、単項目iOS27は1427.616秒・1件失敗となった。
既存の背景保持・再編集・1項目保存・再起動、新しい教員／教室選択・3項目入力・全ACK・レビューまでは通過。
第四項目の探索で、先頭見出しに戻った直後に画面外メニューを全列挙して0件となった。
失敗事実・原ログと実コード／U05／U67／U72の照合・候補をN25へ先に記録し、aa4eb89／5821f63でpushした。
第四項目の実操作・拒否・新しい3項目保存／再起動は未完了で、この実行から配布しない。

テストの探索だけを現在の対象を除くqueryと既存visibleの有界スクロールへ変え、表示した実IDを使う。
実メニュー・元の一回操作・拒否・保存・再起動の検査は維持し、Navigation helperと製品コードは変更しない。
一覧検索ManualAssistanceChecksで既存の仮想化／操作／完了検査を照合し、追加の模擬UIテストは作らない。
Linuxのmanual系37件・失敗0・予定skip4（2.371秒）、一覧430・base5821f63の整合検査が成功。
SwiftコンパイラとXcodeがないため、Appleでの効果は未確認。新規GPT-6.1 Sol／Highレビュー22はコード差分のみで指摘なし。

同じ82ca252のNativeは580件・失敗0・予定skip1、iPhone向けビルドと原本変更拒否iOS27も成功した。
IPAは非公開の下書きにあり、全13成功・配布・実機確認は未達。進行中jobは取消さず残りも確認する。
厳格な解析とその全経路、他205本体・Package／project／Vendor、main・公開401.1は不変。

## 2026-10-16 教室コードの英語専用OCR比較準備（Native実測前）

残る教室コードのI欠落・O/0混同を対象に、独立した192画像（16短コード×6サイズ×既使用2字体）を固定した。
原RGB8をそのままVNRecognizeTextRequest revision3・accurate・en-USのみ・補正OFF・語彙追加なしへ渡し、
同じbytesへ固定EnglishV1を実行する。新規学習・拡大・辞書補完・アプリ組込みは行わない。
Readerは番号付きRGB・寸法・SHAのみを読み、期待文字・字体・サイズは両Reader完了後の比較器だけが読む。
原画素readback、全候補・全文字枠・APIエラー・元confidence・CTC pieceを保持し、全192呼出しを要求する。

literal一致と自身の高スコア誤読を別集計する。Native0.85とEnglishV1のpiece0.85／reject0.05／paddingは混ぜない。
小crop外のNative枠はclampせず別計数し、この新しいliteral指標を旧crop包含込み指標の改善へ読み替えない。
同画素・異文字も除外せず報告する。物理セル所属・全文書・未見字体・iOS実行・物理iPhone・採用の合格ではない。
旧混合言語NativeとV6の補完5件（高スコア2件）はすべて異体字群で、教室の改善根拠へ流用しない。
旧V1末尾候補の正しい未選択9件／描画条件はすべてpiece下限で拒否され、長さ制限だけが障害ではなかった。

一覧検索OCRで旧群を照合し、新群ocr-code-english-screenを登録した。
Linuxの比較器契約8件・失敗0（0.058秒）、shell構文、一覧430・base bcb31fe・空白検査成功。
ローカルの原画像生成は192件・618891 bytes、異なるliteralで同一RGBになる群0。
この入力確認と模擬出力による契約検査は、実OCR精度の実測ではない。Native Swift／新192推論は未実行。
アプリは8616156と同じ3ファイル変更の状態を固定し、他205本体・Strict全経路・Package／project／Vendorは不変。
別の全13実行38943603378は82ca252のまま継続し、新研究と配布判定を混ぜない。

## 2026-10-16 OCR明示訂正の開発CI成功、Apple全13の前

ソース861615662abc3d1f0f8ab5fc9b6ef992adc8ea37、
[開発38942820388](https://github.com/n624-dev/takupoke-ios/actions/runs/38942820388)は必須2job成功。
Swift504件・失敗0（80.784秒）、Python250件・失敗0（58.398秒、予定skip21）。
全jobの終端を確認し、取消していない。任意Native PDFは未起動skip。
旧98a1dfb／e03069d／7d0b172の失敗はN20〜N22へ保持し、後から成功へ書き換えない。
e03069dの全13実行38942018267はDistribution失敗で残り未実行、配布合格ではない。

Foundation-only依存stubの新しい2状態不足は、背景保持／明示取消の実precondition追加で検証した。
schema1の版番号だけを2へ変える既存拒否テストを変更せず、schema2へ実要求集合の記録・検証を追加した。
欠落・重複・未知対象・全訂正で不一致の集合は拒否し、schema1の追加keyはnilでJSONへ出ない。
原文・原raster・union最大3・全ACK・別採用は維持する。
他205本体・Strict239.1とその全入口／経路・Recognition／Validator本体・Package／projectは基準8bf6c8aと一致。
新規GPT-6.1 Sol／Highレビュー20はコード差分限定でblockingなし。要求集合には既に照合した必須欄も含む。
両OS UI・iPhone SDK・全13必須チェック・新配布・物理iPhone確認はこの時点では未達。

## 2026-10-16 全範囲2x比較完了と英数字モデル両iOS実行

ソース8729dcd48d671a2440a13201e3a0a78735a5ad2eの
[全範囲2x研究38935100407](https://github.com/n624-dev/takupoke-ios/actions/runs/38935100407)は
全6job成功。原PDF2倍／4096上限の同じ既使用資料を再読し、初回N13の4失敗はそのまま保持した。
17クラス・5日・通常／返却8時限・試験6時限、11220本文値・102クラス名を減らしていない。

| 架空資料 | 本文の文字＋実セル所属一致 | 自身piece0.85等を通る本文不一致 | クラス名一致 |
| --- | ---: | ---: | ---: |
| f1通常 | 1851/2040 | 76 | 17/17 |
| f1試験 | 1393/1530 | 62 | 17/17 |
| f1返却 | 1870/2040 | 59 | 17/17 |
| f2通常 | 1872/2040 | 168 | 16/17 |
| f2試験 | 1402/1530 | 128 | 16/17 |
| f2返却 | 1867/2040 | 173 | 16/17 |

合計10255/11220（91.40%）。科目・教員7480値は全一致、教室2775/3740一致。
965不一致はすべて教室で、うち自身の条件を通るもの666。I欠落・O/0等が残る。
class EnglishV1はV6セル入力96/102から99/102、改善3・悪化0。残るAI_2→Al_2を置換表で補っていない。
本文の未割当領域は全6件0だが、見出し等の非本文領域は別に残る。全文書の意味・正式採用合格ではない。

新たに完了した6件の全文ログは各1回取得できた。N14で取得できなかった旧ログは取り直しておらず、
転送障害の恒常解消とも断定しない。候補原V6全11881行・V6クラス102行・ASCII102行、
11220本文値・102クラス値の文字／piece／padding／実所属と候補サマリーをローカルで再照合し、
全6認識JSONを原行から再構成したSHA-256が元receiptと完全一致した。
元Visionは各1回・元2048画像と元座標で比較されているが、今回は候補条件だけをNN実行したため、
元Vision原行・元geometryはログに出ていない。その独立再計算まで行ったとは主張しない。
これは純粋な文字認識率・新しい未見評価・実学校資料の品質・物理端末合格ではない。

[英数字iOS研究38935100370](https://github.com/n624-dev/takupoke-ios/actions/runs/38935100370)も両job成功。
EnglishV1／ORT1.23.2 CPUの2入力・2出力について、各OS288実推論・292実Swift RGB変換を検査した。
全probability・reject差は両OSとも最大0、CTC／全piece0.85／reject0.05判定が一致した。
iOS26.5 job117088495236は45.4903秒・peakRSS125550592 bytes、
iOS27.0 job117088495682は40.7892秒・peakRSS115720192 bytes（Simulator推論batchのみ）。
両プロセスの実Simulator ID・PID・compile targetと、iPhone／Simulator両バイナリの実C API定義を検査。
ローカルでも全288報告の順番・valid_width実INT64ハッシュ・差・piece範囲をOS別に照合した。
全確率bytesと292変換bytesの照合はCI内の実検査で、削除済みのtensorをローカルで再取得した証明ではない。
同じ144値の再読であり576の独立精度資料へ加算しない。iPhone実機の速度・品質は未確認。

[開発CI38935100142](https://github.com/n624-dev/takupoke-ios/actions/runs/38935100142)は
必須2job成功：Swift500件・失敗0（78.468秒）、Python245件・失敗0（69.902秒・予定skip21）。
任意Native PDFは未起動skip。全ソース8729dcdのActionsは取消せず完了確認した。
Strict実装・全入口／経路・本体208ファイル・Package・Vendor・main・公開401.1は変更していない。

## 2026-10-16 次の認識器比較準備：従来型Visionと正確な画素反復

全範囲で残る教室コードに対し、VNRecognizeTextRequest revision3／accurate／ja-JP・en-US／補正OFFを
原の墨+2px画像と正確な4倍nearest反復画像へ渡す、別の固定認識器screenを用意した。
過去の新RecognizeTextRequestのaccurate／言語補正変更を再試行するものではない。
Swiftが実CGImageを読み戻して全RGBAと元画素の対応を確認し、native候補・confidence・原枠を保存する。
144値・2条件を全試行後に別比較器がoracleを読み、文字一致・自身native0.85の誤読・改善／悪化を数える。
設定・言語未対応は全OCR前に拒否。performエラーは全条件の後も失敗。
文字枠APIのエラーでも成功済みraw候補を消さず別に記録し、全記録後に失敗する。

認識器screenのgenerator物理枠と既使用字体を使う探索で、実取得・全文書・新規未見資料の合格ではない。
一覧検索Visionで既存OCR群を読み、欠落／重複／source hash／倍率／設定変更拒否、
原confidenceと高スコア誤読、APIエラーと空結果の区別、文字枠エラー時のraw保持を5テストで確認した。
Linux5件・失敗0（0.050秒）、shell構文・一覧421ファイル・空白検査成功。
Appleの新API結果は未確認。新規GPT-6.1 Sol／Highの改訂コード差分レビューはblockingなし。
アプリの認識・しきい値・Strict・全経路には接続していない。

## 2026-10-16 class英数字候補の実測と全範囲の初回失敗

ソース5605be7cc8b19a342020d5cb340e2d4073005cf5、
[小規模研究38930731925](https://github.com/n624-dev/takupoke-ios/actions/runs/38930731925)
job117073735735は16:17:15〜16:22:26UTCに成功した。
同じ原クラスセルへ固定EnglishV1を各70回追加し、両描画条件ともV6単独66/70から68/70、
改善2・悪化0。68件は自身のpiece0.85／reject0.05／padding条件も満たした。
残る2件はZen試験／返却のAI_2をAl_2と読む。クラス一覧による置換はしていない。
本文は各311/444・405/444のままで、原PDF2xの教室39不一致は解消していない。

元Vision391行の全順位・全1461原V6行・140V6クラス行・140ASCIIクラス行、
888本文値・140クラス値・全12サマリーをローカルで再照合した。
V6クラス全140行の元piece0.85とpadding判定も再計算した。
両認識JSONを原行から再構成したSHA-256は
397393dc60dd45c9209d45b856054f2fec73c29e1bd9d4e47551e3fef04acfab／
396777fd8720195b8408719f98863ce413e7076c03d2344fd8cb6afa65df1de3と一致。
これは元画像の再取得やローカル再推論の証明ではない。

[全範囲初回38930731975](https://github.com/n624-dev/takupoke-ios/actions/runs/38930731975)は
全6jobが完了し、通常2成功・試験／返却4失敗。取消はしていない。
失敗4件とも公開annotationはcompare.py:82の一意な実クラスセルへの所属エラー。
f1試験だけは全文ログを取得でき、current側1339V6回／ASCII0回、2x側1649V6回／ASCII17回の後、
current側の比較で失敗した。残る3件の描画条件・実呼出数は未確認。
通常2成功の品質数値も取得できていない。N13／N14に記録し、全範囲合格とは呼ばない。
ログMCP転送切断と認証付きログ／annotation取得の401、匿名ログ転送先の403により、
同じ転送を繰り返さず公開REST JSONのmetadata／annotationを使う。
後続の数値noticeはCI内の限定集計で、原ログの独立再構成とは明確に分ける。

同じソースの[開発CI38930731904](https://github.com/n624-dev/takupoke-ios/actions/runs/38930731904)は
Swift500件・失敗0（76.403秒）、Python233件・失敗0（77.141秒・予定skip16）。
必須2job成功、任意Native PDFは未起動skip。本体208ファイル・Strict全経路・401.1は不変。

## 2026-10-16 次の比較準備：原PDF2x固定とASCIIのiOS実入出力

N13の初回失敗を保持し、別研究ocr-full-scope-source2xでは既使用の全17クラス・5日・全時限を
原PDF2x／4096上限に固定する。取得段階の2ラスタ・元Vision2048実1回は変えず、
候補NNと比較だけを2x条件に限定する。原クラス所属・罫線・全墨・score条件は緩めない。
比較より先に実取得geometryを記録し、失敗時の未取得観測を減らす。

classで2件の改善があったEnglishV1は、V6と異なる2入力／2出力を持つため、別のiOS CPU証明を行う。
同じ探索144値×2枠の288入力と4RGB対照を用い、実Swift変換292件の全FP32 bytes、
実valid_width INT64入力、全438確率・reject出力、CTC・0.85・reject0.05判定を比較する。
別C++プロセスの実Simulator UDID／PID／compile targetも照合し、両SDKバイナリの
OrtGetApiBase実定義を検査する。iPhone SDKリンクと物理iPhone実行は区別する。

Linuxの対象20テスト・失敗0（0.049秒）、数値noticeのallowlist／失敗伝播5テスト・失敗0（0.003秒）、
C++構文・両shell構文を確認。生成対応一覧415ファイル。
新規GPT-6.1 Sol／Highの同一候補改訂差分レビューはblockingなし、指摘2件も修正後確認済み。
この準備時点では新しいApple結果は未確認。正式Builder／Validator・本体組込み・実資料・実機・配布へ代用しない。

## 2026-10-16 次の固定比較：全17クラス・5日・全時限とclass英数字候補

小規模探索を正式範囲へ代用せず、別設計の独立架空PDF6件を推論前に固定した。
2既使用字体それぞれに、通常17クラス×5曜日×8時限、試験17クラス×5日×6時限、
返却17クラス×5日×8時限を持たせる。各本文2040／1530／2040、計11220値と102クラス名。
新しい架空prefix・乱数・表密度・後期／年度を使い、学校原本の名前差替えではない。
字体は既使用で学習データの所属も不明。字体未見・pretraining非重複とは主張しない。
2描画条件は同じ11220値の再読取りで、22440の独立資料へ加算しない。

既定探索の6件／444値は保持し、明示full-scopeだけが固定protocolの1資料／種類別完全件数へ分岐する。
取得器はPDF・kind・ID・SHAだけを受け、全NN終了後に別の比較プロセスがoracleを読む。
生成器の単体検査は別に生成した一時資料の契約を確認し、認識器へ期待座標や文字を渡さない。
元Vision2048と元座標、V6原PDF2x上限4096、原RGB／全墨／罫線条件は変えない。
各資料を独立jobに分ける。各V6実測0.11〜0.14秒／回から1job最大約4000回を見込み、
元30分上限内で比較する。全6jobを取消せず確認し、cache／artifactは使わない。

v5で残った大文字I／小文字lの4誤読に対し、同じ実測classセルの原RGBへ固定EnglishV1も渡す候補を追加した。
非ASCII本文末尾の改善0という結果は撤回せず、その経路は再実行しない。
元V6がprintable ASCII・2〜32文字・数字を含むclassセルだけを対象にする。
原V6・ASCIIの双方を残し、同長・英数字_/-・自身piece0.85・reject0.05・padding支持でのみ選ぶ。
class一覧によるAl→AI置換・数値スコアのエンジン間比較・元V6の上書きはしない。
同じフレームを実際に受けたexpertがRGB SHAを独立計算し、比較器でも3者の一致を検査する。

一覧を検索し、全6PDFの画像のみ／17クラス・5日・全時限と全3役割、再現性・上書き拒否の
Linux生成3件・失敗0（13.027秒）。既存の探索23件・失敗0（1.554秒）も確認した。
class specialistの原記録保持・元枠不一致／実RGBハッシュ不一致・呼出欠落・低score拒否を追加し、
改訂した対象25件・失敗0（1.497秒）、一覧403ファイル、両shell構文・空白検査が成功した。
新規GPT-6.1 Sol／Highが最終コード差分だけをレビューし、blocking／nonblockingとも指摘なし。
準備コマンドの区切りエラーN12は事実・コード照合を87cfc98へ先にpushし、分離した差分適用後に検査した。
この時点でAppleの新しい全範囲結果・ASCII class効果は未確認。
本体208ファイル・Strict全入口／経路・Package・Vendor・main・配布は変更していない。
merged／parallel／空欄／回転、正式Builder／Validator、実資料・物理iPhoneは別確認である。

## 2026-10-16 v5完了：クラス欄の全墨入力で66/70、本文は不変

bc52f56d26d2399305950f88714229815513d886の
[研究38928309550](https://github.com/n624-dev/takupoke-ios/actions/runs/38928309550)・試行1、
SDK26 job117065505121は15:59:15〜16:07:54UTCに成功した。
元V6実724／737回に、実測クラス列の全墨セル入力を各70回追加し、ASCIIは実行していない。

| クラス名：文字＋実セル所属 | 元の投影取得 | 全墨セル入力 | 改善 | 悪化 |
| --- | ---: | ---: | ---: | ---: |
| 現行2048：70個 | 2 | 66 | 64 | 0 |
| 原PDF2x／4096上限：70個 | 0 | 66 | 66 | 0 |

66一致はすべて自身のpiece0.85／padding条件も満たす。一方、Zenの試験・返却各2件は
AI_1／AI_2をAl_1／Al_2（大文字Iを小文字l）と誤読し、自身の条件を通った。
期待クラス一覧で置換していない。未対応セル・余分な候補セル墨はこの資料では0だったが、
これだけで任意の複数行・曖昧な表も扱えるとは主張しない。
本文の一致は各条件311／405のまま。元1461件の入力SHA・原RGB SHA・文字・全pieceはv4と全一致した。

元Vision391行の全順位、V6全1461行、代替クラス140行の原piece・padding・自身score条件、
888本文値と140クラス値の所属、全12サマリーを再計算した。
両認識JSONを全原記録から再構成し、元SHA-256
fa4273b1d97f2206b3bdb1aac01c03340ff2abf312eb9620ff3d7d80946987d4／
64a05da75d58bd225a3df635b5d9fa66111838483f45dc83277528c7e790a2c3と一致した。
これは元画素をローカルで再取得したり、全probabilityを再推論したとの主張ではない。

同じソースの[開発CI38928309674](https://github.com/n624-dev/takupoke-ios/actions/runs/38928309674)は
必須2job成功：Swift500件・失敗0（74.097秒）、Python231件・失敗0（68.798秒・予定skip15）。
任意Native PDFは未起動skip。全Actionsを取消せず完了確認した。
既使用字体・小さい初期範囲の探索で、正式Builder／Validator・全17クラス5日全時限・
実資料・iPhone実機合格へ代用しない。本体208ファイル・Strict全経路・公開401.1は不変。

## 2026-10-16 v5候補：原クラス欄の全墨を一つの入力へ保持

d83339dを基準とし、実際の高score「クラス」が一意に所属する表左上セルと、
その下へ連続する曖昧でない物理列だけから、クラス欄の代替V6入力を作る。
既定の投影取得・全原記録・本文指標は保持する。元RGBを消去・加工せず、
全非罫線墨と固定2px余白を取得し、underscoreの別行化をNN入力で避けられるか比較する。
原セルの全墨／全元recordとの件数一致と、全高が最大投影行高の1.5倍以下という
限定条件を要求する。これは文字意味や任意の複数行がないことの証明ではない。
空欄、明確な複数高さ帯、競合列、見出しの別印字、未対応幅は失敗・未対応のままとする。

認識器は期待クラス一覧・正解文字・oracle座標を読まない。別の原record／CTCとして保持し、
全NN完了後だけ70クラス名の文字＋実セル所属、改善／退行、固有score条件と余分なセルを検査する。
同じ墨の再読取りを取得網羅性へ二重加算せず、本文444値や正式Builder／Validatorとも分ける。
追加改善0だったASCII末尾は今回は実行しない。条件を下げて再採用はしない。

対応一覧を検索し、本文に印刷した同名語／低score／別セル・見出しの別印字、
非連続／競合列の拒否、underscoreの全墨保持、明確な2行／空欄／墨欠落の拒否、
比較器の実セル所属・余分な墨・低score保持を5ケースで追加確認した。
Linux対象23件・失敗0（1.586秒）、一覧397ファイル。レビューで未対応セルの余分な原墨の計数と、
literal一致／自身score条件を満たす一致の区別を指摘され、元recordからの未対応セル墨確認と
eligible exact・未対応セル数の集計を追加した。ownerタグだけでなく元inkBoxの実セルへの一意包含も
比較器で再確認する負例を追加し、改訂後23件・失敗0（1.565秒）。
新規GPT-6.1 Sol／Highの最終コード差分レビューはblocking／追加指摘なし。
Apple実行・クラス精度への効果は未確認。
アプリ・Strict・その全入口／経路・Package・Vendor・配布は変更していない。

## 2026-10-16 v4完了：ASCII末尾追加の改善は0、組込み保留

ソース9a355bdfcddfea6f42e0d648340c46cd24fe4d88の
[研究38925992246](https://github.com/n624-dev/takupoke-ios/actions/runs/38925992246)・試行1、
SDK26 job117057544162は15:41:41〜15:49:36UTCに成功完了した。
V6実724／737回にEnglishV1を実125／182回追加したが、同じ各444本文値の
文字＋元物理所属一致は311／405のまま。V6からの改善0・悪化0だった。
高解像条件の39不一致と自身score条件を通る24不一致も残った。

ASCIIを実行した末尾のうち元V6と異なるliteralは2048条件14、4096条件9。
試験／返却のO／0修正候補は出たが、固有pieceが0.606〜0.785などで固定0.85条件を満たさない。
既に正しい教科数字を欠落・誤読する候補も拒否された。しきい値を下げて改善へ加算しない。
選択された57／104件は元literalと同じで、この条件の新しい精度向上を示さない。
追加学習・名称の推測補完はしていない。native ASCII 2入力／2出力照合の草稿は未実行で保留した。

元Vision391行の全順位と6件の行数を照合した。V6全1461行、ASCII実307回の原piece・
padding・rejectと組立の選択結果、888本文値の3方式の所属、12サマリーを再計算し一致した。
両条件の認識JSONを全原記録から再構成し、元SHA-256
22085377b19124da4e846bd2a1cc8afa4fe4284dd21628e996a10cd6406113a3／
329f69891b2bcf74d7b641f72cc6ce7e4639029a13de4905c913a24e8085a7a4と一致した。
全文probabilityの再推論や全元画素のローカル再取得をしたとの主張ではない。

同一ソースの[開発CI38925992247](https://github.com/n624-dev/takupoke-ios/actions/runs/38925992247)も
必須2job成功：Swift500件・失敗0（76.492秒）、Python226件・失敗0（64.227秒・予定skip13）。
任意Native PDFは未起動skip。全Actionsは取消せず完了確認した。
本体208ファイルのSHA・project・Package・Vendor・Strictと全入口／経路は8bf6c8aと不変。
main・公開401.1・固定Source・Manifestは未変更。これは使用済み架空資料での否定的比較結果で、
実資料・実機・全文書Builder／Validatorの合格ではない。

## 2026-10-16 v4候補：原白帯を持つ英数字末尾だけを比較

c1d62baを基準とし、元のV6文字・CTC・各描画条件を保持したまま、
既存の固定EnglishV1（438 token・valid_width入力・独立reject出力）を末尾だけに試す。
原CTCが示す非ASCII prefix／ASCII末尾の間に、元RGBの全白縦帯がある場合だけ使う。
白帯は文字種・正しい読字の証明ではない。元観測・仮説・入力SHA・実出力を分けて残す。
既知の名称・クラス一覧・oracleで枠を選ばず、原V6の文字やconfidenceへASCII値を代入しない。

ASCII選択は文字数一致、数字を含む英数字／_／-、元padding支持、固有piece0.85以上、
reject0.05以下という固定条件とする。V6の欠落Iを推測で補うことはしない。
元V6＋ASCIIの複合literalと所属、固有score条件、V6からの改善／退行を別に集計する。
科目の既に正しい数字末尾も選別せず対象に含める。Standaloneのクラス断片は対象外。
モデルは以前の144値の探索で使用済みで、追加学習は行わない。

対応一覧を検索し、原白帯がない場合・元padding非対応・クラス断片・文字数変更・
低score／rejectの拒否とUnicode原prefixの不変を検証した。
Linux対象17件・失敗0（1.615秒）。モデルの新しい実出力・効果はまだ未確認。
差分レビュー後に表記を観測条件の「非ASCII prefix」へ統一し、実際の組立関数を使う
元記録不変・Unicode・prefix低score保持・選択拒否時の元V6への復帰も検証した。
改訂した対象18件・失敗0（1.397秒）、一覧396ファイル・shell構文・空白検査が成功。
iOSでの当該ASCIIの2入力／2出力Runtime実行、未使用評価、正式Builder／Validator、実機成功も未確認。
本体・Strict・入口／切替・最大3訂正・配布Manifestは変更していない。

## 2026-10-16 v3：原画素を保持したV6入力で94項目を改善、退行0

7c27f709fcd4259f8e14269f67f58d5497d2ddbaの
[研究38923287440](https://github.com/n624-dev/takupoke-ios/actions/runs/38923287440)・試行1、
SDK26 job117048353703は成功（15:21:46〜15:28:07UTC）。
Visionは現行2048条件の実6回だけで、V6は2048条件724回・4096上限条件737回。
同じ独立架空PDFの各444値を比較した。

| 本文：文字＋元物理所属の一致 | V6 現行2048 | V6 原PDF2x／4096上限 |
| --- | ---: | ---: |
| Kaisei通常120値 | 50 | 104 |
| Zen通常120値 | 68 | 108 |
| 試験／返却204値 | 193 | 193 |
| 計444値 | 311 | 405 |

同じ本文targetのV6同士で修復94・退行0。通常の本文未割当領域は両字体とも7→0になった。
新条件の教科148／教員148は文字＋所属が全一致し、残る39不一致はすべて教室コードの
O／0、I／1／縦棒、I欠落などだった。うち24項目はV6自身の0.85条件を通っていた。
正解数をスコアの上昇や誤読の正規化で増やしていない。
試験／返却は両条件の原画素寸法が同じで、2回分を別の精度成功資料へ加算しない。

元Vision391行・6資料の全nativeOrderを各receiptの行数と照合し、欠落・重複なし。
全888本文記録、1461原V6記録、元Visionの全枠・元物理セルから両engineの所属・
未割当・自身score条件・12サマリーを再計算し、記録値と一致した。
両認識結果JSONも全原記録から再構成し、それぞれの元SHA-256と一致した。
N10はこの出力分離条件で再発しなかった。N11の元2048入力制限は解除していない。

一方、投影による行分割では「1_1」のunderscoreを別行の「一」として扱う例が残る。
本文405/444を、クラス見出し・全資料のBuilder／Validator合格へ読み替えない。
学校資料・実機・未使用評価資料の成功ではなく、両字体とも既に使用済みの探索結果である。
Windowsのdetector＋connected-ink取得全体の移植もまだ完了していない。

同じソースの[開発CI38923287584](https://github.com/n624-dev/takupoke-ios/actions/runs/38923287584)も
必須2job成功：Swift500件・失敗0（76.885秒）、Python222件・失敗0（55.938秒・予定skip11）、
任意Native PDFは未起動skip。アプリ208ファイル・project・Package・Vendorは8bf6c8aと差分0。
Strictと全経路、main、公開401.1、固定Source、配信Manifestは変更していない。

## 2026-10-16 描画条件v2の上限失敗と、v3の比較範囲

188cc91の[研究38921530894](https://github.com/n624-dev/takupoke-ios/actions/runs/38921530894)・試行1、
SDK26 job117042389792は失敗。Swiftコンパイル後、テスト35.188秒で元Vision captureの
2048px上限に達した。NN開始・2条件の全取得・精度集計は未完了である（N11）。
同じソースの[開発CI38921530897](https://github.com/n624-dev/takupoke-ios/actions/runs/38921530897)は
必須2job成功：Swift500件・失敗0（78.678秒）、Python220件・失敗0（55.796秒・予定skip11）。
任意Native PDFは未起動skipで、研究の失敗を相殺しない。

5692e63にN11の事実・当時のコードとの照合・次の条件を先にpushした。
v3では元のVision capture／acquisitionの2048px上限をそのまま維持し、
Vision6回はcurrent2048だけ。source2x4096はV6用の原画素・罫線・所属の取得で、
Vision未実行を空の認識結果へ変換しない。
比較時は元Visionを元2048座標と元物理セル、V6を各自の座標と実取得セルへ割り当て、
同じPDFの同じ本文targetだけを対応付ける。4096条件を同じ画素での認識器比較とは呼ばない。
全NN終了前のoracle読出し、期待値による枠生成、元captureの書換えは加えない。

元座標を保つ比較・別PDFの拒否・未実行と空captureの区別を追加検証し、
Linux対象14件・失敗0（1.741秒）、一覧395ファイル・shell構文・空白検査が成功した。
v3のApple結果・N10のログ完全性・精度効果はまだ未確認。本体・Strict・全経路は不変。

## 2026-10-16 同じ独立架空PDFで描画2条件を準備

eeb7b3aを基準とし、画像PDF6件の設計・literal・seedを変えず、
現行最大2048pxと、最大4096px・2px/PDFpoint上限の取得を比較する。
通常は3440px幅まで原PDFの詳細を保持でき、試験／返却は元から両上限の範囲内である。
v1通常の欠落例では、残った非白の罫線画素と本文がつながり、
3行が高さ162pxの1枠へ結合していた。文字の縮小とともに取得段階を測る根拠とする。
しきい値・所有／全墨検査・0.85・元画素・固定2px余白・最大3訂正・Strictは変更しない。
各描画条件444値、実Vision計12回。全条件の認識終了後だけ比較器へoracleを渡す。

N10の対処として、Swift中の大量printを取り除き、テスト終了後に元captureの保存済みbytesから
単独Pythonで原文字・score・観測枠・全候補の順位を出力する。欠損した旧行は推測復元しない。
Unicode・元順位・候補重複・score・観測枠の保持と不正な行番号の拒否を追加検証し、
Linux対象12件・失敗0（1.583秒）、一覧395ファイル・shell構文・差分空白を確認した。
Appleでの新しい描画・出力完全性・精度の結果はまだ未確認。本体・Strict・全経路は不変。

## 2026-10-16 全文書取得v1：処理完了と本文指標の限界

ソースa4a853eafe97f264e036a994db50aa182532eb29、
[研究38919732549](https://github.com/n624-dev/takupoke-ios/actions/runs/38919732549)・試行1、
SDK26 job117036235118は成功。画像PDF6資料・原Vision6回・V6推論724回を完了した。
全非白／非罫線画素の取得数は元画素数と一致し、原PNGと本体RGBAのgrayscaleも全画素で一致した。

| 独立した架空資料 | 本文値 | Vision：文字＋所属一致 | V6：文字＋所属一致 | 修復／退行 | V6自身のscore条件を通る不一致 | V6本文の未割当領域 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Kaisei通常 | 120 | 0 | 50 | 50／0 | 11 | 7 |
| Kaisei試験 | 51 | 0 | 48 | 48／0 | 2 | 0 |
| Kaisei返却 | 51 | 0 | 45 | 45／0 | 1 | 0 |
| Zen通常 | 120 | 1 | 68 | 68／1 | 8 | 7 |
| Zen試験 | 51 | 0 | 49 | 49／0 | 2 | 0 |
| Zen返却 | 51 | 0 | 51 | 51／0 | 0 | 0 |

計444項目の文字と物理所属を合わせた初期指標はV6が311、Visionが1。
これは純粋な読字率ではなく、異なるAPIの観測枠・元所属を含む比較である。
通常はV6が118/240、試験／返却は193/204で、条件をまとめた平均だけで実用化を決めない。
誤読には「教員→教员」「O→0」「Iの欠落」などがあり、スコアだけでは解消できない。
全本文一致かつ本文未割当0は6件中1件。Builder／Validator・見出し・全文書採用の合格ではない。

原FIELD444行から一致数・修復／退行を再集計し、6サマリーと照合した。
全V6原記録724行から結果JSONを再構成し、元認識ファイルのSHA-256
`a43345f4bee8e46a5ed0e380406059aaa0d83b6ff53fa9e90abac0c743a24759`と一致した。
V6の全原枠から物理所属・本文未割当数も再集計し、6サマリーと一致した。
原Visionのprintログには途中接合した2行があり、全原記録からの独立再計算は未成立（N10）。
欠損した原出力を推測補完せず、次の比較前にログ出力経路を分離する。
小さい通常本文と物理所属の不一致は、元画像・実罫線・原観測枠を分けて追加分析する。

同一ソースの[開発CI38919732508](https://github.com/n624-dev/takupoke-ios/actions/runs/38919732508)も
全必須2job成功。Swift500件・失敗0（77.513秒）、Python218件・失敗0（70.771秒・予定skip11）、
任意のNative PDFは未起動skip。全13配布前検査の代用ではない。
アプリ208ファイル・project・Package・Vendor・Strictの全経路は8bf6c8aと差分0。
公開版401.1・main・固定Sourceは不変。

## 2026-10-16 原PDFだけを使う全文書取得の初期比較を準備

e8694d2を基準とし、先のgenerator指定領域を使う認識器探索とは別に、
新しい独立設計・seed202610162901の画像PDF6件を準備した。本文は444値。
通常は1クラス・月〜金・各8時限、試験／返却は各17クラス・1日・1時限という初期範囲である。
結合・並記・空欄・回転・複数通常クラスの合格へ広げない。両字体は使用済みで未見とは呼ばない。
生成の入力と期待値に学校原本・その置換入力は使わない。

ReaderへはPDF・ID・種別・SHAだけを渡し、期待文字・配置・対象クラスは渡さない。
iOS本体の原RecoveryRasterGrid／PDFGridを所有Packageコピーで動かし、実罫線と物理領域を得る。
private maskの読み取り専用getterだけを同じ所有ファイルへ追記し、元の全bytesのprefix一致を検査する。
追加Swiftテストの登録も所有Packageだけで、元Package・アプリ・Strictの全経路は変更しない。
全非白／非罫線画素を取得し、競合・削除・重複・隣行の墨混入を拒否する。NN入力は元の画素のままである。
PNGと既存RGBA由来grayscaleも全画素で照合し、上下を合わせて救済する処理は加えない。

固定V6と既定全ページVisionを比較し、全認識終了後だけoracleを読み、
本文一致・実取得セル所属・修復／退行・自身のscoreを通る誤読を別に集計する。
本文に重なる未割当領域も別計数し、全項目一致でも未割当があれば本文全一致としない。
期待領域による観測の割当は比較器だけにあり、NNへ渡す枠の生成や出力選択には使わない。
幅の未対応・文字欠落・観測の分割／広すぎる枠は成功や空欄へ変換しない。
失敗索引をN06／Vision／unknownError／crop／maskで検索し、SDK27の全12認識エラーと
以前の原画素切り抜き・認識設定だけの失敗記録を再読した。
その条件は再実行せず、今回の初期探索はSDK26に限定する。両iOSのCPU互換性の成功を流用しない。

編集前の一覧検索independent-wide-timetableとRecoveryManualAssistanceを確認し、
新しい生成・画素取得・比較専用の一覧分類を登録した。
Linuxで初期対象9件・失敗0（1.398秒）、全Python221件・失敗0（29.364秒・既存環境skip9）、
一覧395ファイル・shell構文・空白・保護対象8bf6c8aとの全差分0を確認した。
差分レビュー後、正しい3項目とは別に境界をまたぐ余分な認識があるケースを追加し、
改訂した対象10件・失敗0（1.563秒）、一覧検査も成功した。
Swift／Appleの新規全文書取得・モデル出力・精度指標はまだ未確認。
本体への組込み・正式採用・新しい配布・物理iPhoneの成功は主張しない。

## 2026-10-16 native入力v2：iOS26／27の実プロセスで一致

ソース3c3bcbab26df0b12a861f5fd2474f3d7f8ce0842、
[研究38914275770・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38914275770)は両job成功。

| 実Runtime | job | Swift入力の全bytes一致 | native／CPU参照 | 全確率最大差 | native batch | peak RSS |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| iOS26.5 | 117017599803 | 292/292 | 各288回 | 0 | 32.5097秒 | 159,154,176bytes |
| iOS27.0 | 117017599316 | 292/292 | 各288回 | 0 | 52.2518秒 | 163,905,536bytes |

両方とも実SwiftプロセスのUDID・OS版・Simulatorコンパイル条件・正のPIDを照合した。
保存済み完了ログの各288原記録を、順序・ID重複なし・最大差0で別に集計した。
greedy文字列・全CTC区間・各選択文字0.85判定も実比較を通過した。
停止・所有UDID削除も完了。N07の全device一覧の停止が解消した証明ではなく、
その一覧を使わない実プロセス照合という別条件での成功である。
元の782ad0d比較もiOS26 job117011938993は成功（288回・差0）、iOS27失敗を維持して全完了した。

同じ3c3bcbaの開発CI38914275940は必須2件成功：Swift500件・失敗0（76.660秒）、
Python212件（69.493秒・予定skip7）。任意native PDFジョブは未選択skipで成功に数えない。
実iPhone SDK26／27向けリンクも成功。専用Swift実行器のdevice側はSimulator専用の実行拒否により
到達不能コードの警告が出るが、device実行の成功を主張しない。既存本体の警告は変更していない。

この結果は明示RGB8の数値変換と固定PaddleV6の実Runtime互換性だけである。
CGImage取得・色空間・alpha・方向、全文書の領域取得／セル所属、独立評価の精度、物理iPhoneは未確認。
同じ使用済み認識器cohortを新しい独立正答件数へ加算しない。アプリ208ファイル・Vendor・project・
PackageとStrictの全経路は基準8bf6c8aと不変。公開版401.1・配信Manifest・mainは変更していない。

## 2026-10-16 native入力v2と所有端末の実プロセス照合

N07の継続失敗・特定UDIDの清掃応答・次条件を4d8e6baで先にpushした。
研究v2では全deviceの状態一覧を、所有UDID内の一回のSwiftプロセスによる独立照合へ置換する。
実プロセスが自分のSIMULATOR_UDID・ProcessInfo OS版・Simulatorコンパイル条件・PIDを返し、
呼出側で所有UDID・選択Runtimeとの一致を要求する。端末IDやOSの期待値は実行器へ渡さない。
bootstatus360秒・実spawn120秒、292入力全bytes・288全確率／CTC／0.85の条件は維持する。

端末違い・OS違い・hostビルド・PID不正・応答欠落を拒否する追加ケースを含め、
ローカルの対象13件・失敗0。一覧386・shell構文・空白検査・保護対象の全差分0を確認した。
新規GPT-6.1 Sol／Highのreview05は初版・今回の修正差分ともblocking／nonblockingなし。
実Appleビルド・プロセス・入力変換・推論結果は未確認。公開版401.1と全Strict経路を維持する。

## 2026-10-16 N07：画面起動後も全device一覧で停止

782ad0d、研究38912610294のiOS27 job117011938274はfailure。
Device Hub起動30.055秒、bootstatus100.073秒、所有device画面URL起動15.536秒は成功した。
その後の全device一覧は124.294秒で時間切れとなり、推論は未到達。
所有UDIDのshutdown14.453秒・delete19.761秒はどちらも成功した。
元のN07と同じ一覧停止であり、フロントエンド起動を修正成功として採用しない。
同ソースのiOS26は14:12UTC時点で実行中、取消さず完了を確認する。
開発CI38912610108は必須2件成功：Swift500件・失敗0（79.102秒）、Python209件（103.272秒）。

次は全device列挙を、指定UDID内の実プロセスによるUDID・OS版の独立照合へ置き換える比較候補。
bootstatusと実行期限・全確率・認識条件を維持し、実応答も端末一致もない場合は失敗とする。
全device APIだけが今回停止したことと、同じUDIDの清掃は応答したことを根拠にし、
起動確認を省略したり、timeoutを無視する変更ではない。効果は未確認。
事実・過去U33／U34／U35／U65と現コードの比較・次条件を新しい試行前にpushする。

## 2026-10-16 iOS Swift入力変換の独立照合を準備

782ad0dのSimulator起動条件比較の完了を待つ間、別の研究段階v2を準備した。
モデルRuntimeだけでなく、Windows／Pythonと同じ元RGB8からiOS Swiftが同じFP32入力を作れるか確認する。
288原画像と色順・非対称行・奇数寸法・最大幅の4画素対照で、全292件の全bytesを照合する。
iOS推論は一致確認したiOS製入力を読み、Mac参照はPythonで独立に作った入力を使う。
原RGB8は明示的な配列であり、CGImage取得／色空間／alpha／画像方向の検証とは区別する。
期待文字や正解JSONを読み込まず、推論確率・CTC・0.85の条件も維持する。

一覧をocr-ios-runtime-parityで検索し、全bytes改変・件数欠落・幅改変を検出する2ケースを追加した。
LinuxのPython12件・失敗0、一覧386ファイルのwrite／check・shell構文・空白検査を確認した。
追加後の全Python211件も28.744秒・失敗0（ローカル環境による予定skip9）。
新規GPT-6.1 Sol／Highのコード差分レビューは指摘なし。
Swift／Appleの実コンパイル・292変換・推論結果は未確認。アプリ・Strict・全経路の変更はない。

## 2026-10-16 N07起動条件の限定比較を準備

3839b98で事実・過去照合・次条件を先にpushした後、研究compare.pyだけに既存UIと同じ
選択Xcodeのフロントエンド起動と段階計測を追加した。アプリ・Strictと入口・切替は不変。
bootstatus360秒、状態照会120秒、各288回・全確率5e-5・CTC・0.85条件は維持する。
shutdown失敗も記録し、finallyでdeleteを必ず試みる。delete失敗は成功にしない。

一覧検索ocr-ios-runtime-parityの既存確率／清掃ケースを維持し、実在する両frontendと所有UDID、
元のbootstatus期限、不在時拒否・shutdown非ゼロ後のdeleteを検査する3宣言を追加した。Linuxで対象10件・失敗0、
一覧384ファイルのwrite／check、空白検査、保護対象の基準8bf6c8aとの全差分0を確認した。
N08のmock引数形状の誤期待は先に事実をpushして訂正後、10件成功した。
新規GPT-6.1 Sol／Highのコード差分レビューでshutdown非ゼロの挙動変更を指摘され、
従来の許容を保持して失敗stageだけを記録する形へ修正。修正差分の再レビューは指摘なし。
mockによる準備契約はSimulator実動作の成功ではなく、Appleでの次の比較は未実行。

## 2026-10-16 N07の過去照合と次の起動条件比較

失敗索引をsimctl／bootstatus／CoreSimulator／U65／U51で検索し、U33・U34・U35・U65の本文、
verificationのDevice Hub起動・U65の詳細、現行test-app-ui.shと研究compare.pyを照合した。
既存UIは選択Xcode内の実在するSimulator.appまたはDeviceHub.appを起動するが、研究CLIは開いていない。
この差を研究専用に比較する。過去の通知未返答が画面起動で解消したとは記録せず、
今回の状態照会停止も同じ原因とは扱わない。boot／bootstatus／Booted確認・全確率条件と期限を維持し、
段階の開始・完了・実時間・失敗、および所有Simulatorの清掃結果を追加記録する。
N07の事実・差・根拠は次の試行前にpushする。実装効果は未確認。

## 2026-10-16 別実行の画素同一性の再照合は未成立

保存済みログだけで、iOS26 native結果と前のMac認識器比較を結び付けようとしたが、
最初の対象で入力テンソルSHAは一致、元PNG SHAが不一致だった（N09）。
同じ入力変換の結果だけでは元画像の全画素一致を証明しないため、
前の136/144をこのiOS実行で別に測定した認識精度とは記載しない。
同一実行内の288 native／参照全確率一致という到達範囲を維持する。

## 2026-10-16 iOS CPU照合の完了とiOS27の未到達

ソース40e1aab、[研究38910595845](https://github.com/n624-dev/takupoke-ios/actions/runs/38910595845)は全体failure。
iOS26.5 job117005147322は288回のnative実推論と288回のMac CPU参照を完了した。
全確率の最大差0、greedy文字列・全CTC区間・各文字0.85判定がすべて一致した。
Simulatorのbatch79.7608秒、process peak RSS159,121,408bytesであり、物理iPhoneの速度・メモリではない。
iPhone SDK向けリンクも成功したが、実機起動は未確認。

iOS27 job117005147744はSDKビルド後、Simulatorの状態一覧120秒と清掃shutdown60秒の時間切れで失敗（N07）。
モデル呼出しへ到達しておらず、iOS27の認識精度・互換性は未確認。
次の対処を決める前に失敗索引へ記録した。条件を緩めて成功にせず、過去の詳細とコードを照合する。

同一ソースの開発CI38910595740は必須2件成功。Swift500件・失敗0、Python206件・予定skip7。
既存アプリとStrictを維持した研究コードの検査であり、全文書OCR・実資料改善・実機合格・新配布ではない。

## 2026-10-16 日本語V6のiOS CPU Runtime照合を準備

Mac27 Visionの全対照エラーは未解決として保持し、画像や判定条件を変えて成功へ置き換えない。
SDK26で有望だった日本語V6を、別のiOS専用CPU実行器で検証する。
固定ONNX Runtime1.23.2の公式iOS Frameworkは、既存の同一配布archiveを読取専用で照合し、
SHA256 `60cd467b88cbe61142dd3f9f6c1e5f4e1d88e3c48a943335aea7587324d48bb6`、
46,790,152bytes、API23、最低iOS15.1、device arm64とSimulator arm64/x86_64を確認した。
Framework内はfat形式のstatic archiveであり、Appleの依存を明示リンクする。
モデルの実iOS実行やリンク成功は、このファイル形式の確認だけでは主張しない。

同じ使用済みの架空原画素から固定288入力を作り、iOS26／27 SimulatorのC APIとMac CPUへ
各1回だけ渡す。元画像／入力／native確率のハッシュ、全確率差5e-5、全greedy文字列・CTC区間、
各選択文字の0.85判定の一致を必要とする。正解やoracleは両実行器へ渡さない。
実iPhoneSDKのarm64リンクとSimulator実行を分け、物理iPhoneの推論・メモリと混同しない。

ローカルは公式C API headerによるLinux C++ syntax、新規Python7件、shell syntax、
一覧384ファイルのwrite／checkが成功。Apple側のリンク・native実行は未確認。
新しい検査は新規GPT-6.1 Sol／High review03を使用し、対象差分だけのSHA256は
`031dee5b6311b525e109d8d8d6c7dbfffe19aaf4b077a075970b4356c0a7976a`、blockingなし。
製品・Strict・経路・Parser33／32・配信Manifest・公開版401.1は変更しない。

前段65fafd2の開発CI38908559884は必須2job成功、任意Nativeは条件付きskip。
Swift500件・失敗0・77.416秒、Python199件・予定skip3・失敗0・76.592秒。
診断38908560099は12実行エラーによるfailureを維持し、CI成功へ合算しない。

## 2026-10-16 SDK27限定対照：全12条件でnative実行エラー

ソース65fafd2・実行38908560099・job116998263336は、準備・コンパイルを通過し、
4画像×3経路の全12実呼出しがそれぞれエラーを記録して終了値1になった。
元PDFKit画像は既に8bit／32bpp。PNG往復と明示DeviceRGB RGBA8コピーは同じ元画素SHAを保持した。
別の512×160 CoreText RGBA8対照でも、既定／ja-en DocumentsがunknownError、
accurate Textがe5rt_e5_compiler_compile call failed（11）を返した。
元PDFの画像形式や言語指定だけで説明する根拠はなく、採点・品質合格はない。
Mac27の認識Runtimeが動かなかった事実と、iPhone本体での未確認を区別する。
同条件の再実行、画像の都合のよい置換、しきい値変更、再起動依頼はしていない。

SDK26の比較は、実出力6ページ・576局所Vision・1,152 ONNXをログから意味上再構成し、
既存compare.pyで全195集計行が完全一致した。再推論0回、未使用資料の追加成功0件。
元ファイルのbyte SHAは記録へ保持し、再構成JSONがSwiftの元ファイルとbyte一致したとは主張しない。

## 2026-10-16 SDK27画像形式・言語の限定対照を準備

N06の事実と過去との違いをf537ed3で先にpushした後、別の診断コードを準備した。
元の比較コード・条件・結果は変更せず、同じ使用済み架空PDFの先頭ページ、PNG往復、RGBA8コピー、
独立したCoreText RGBA8対照の4画像と、既定Documents・ja/en指定Documents・accurate Textの
全12条件を各1回だけ測る。全入力を準備してから開始し、準備失敗と認識失敗を区別する。
一つの認識例外後も残る独立対照は測るが、例外が一つでもあれば終了値1を維持する。
新しい未使用資料の品質合格や、失敗条件の押し直しによる解消とは扱わない。

対象の新規Swift／shell／workflowを一覧へ登録し、write／checkは376ファイルで成功。
既存9ケースは画像・候補の扱いと共通生成器を対象とし、診断API自体の動作確認には数えない。
新しい実行は別の新規GPT-6.1 Sol／High review02を使用、対象コード差分だけのSHA256は
`5ff4ca69659418b029ecb4c63bec5c2e5cbb6b6bb5aefa4af61ef54ee240e0bb`、blockingなし。
SDK27の型/APIと実対照は次のCIで検証し、未実測のまま製品へ接続しない。

## 2026-10-16 最初のSDK26認識器比較完了

研究実行38907039537・dff1e9dのSDK26 job116993096105は成功し、残るSDK27失敗を取消せず確認した。
macOS26.6.2・ONNX Runtime1.23.2、架空144項目・13条件・1,872レコード、
実Vision582呼出し・実ONNX1,152呼出し。全生出力と元画像・モデル・入力の同一性を保存したログから確認する。
既定ページDocumentsは120/144項目が完全一致。観測ink＋2pxの日本語V6は136/144で、
正解からの改善16・悪化0、文字誤り33→8/1,260文字だった。
日本語V6にも自身のスコア条件を満たす誤読7項目があり、元画像・本文所属・全体の検証を省けない。
ONNX側プロセスのpeak RSSは315,228,160bytes。iPhoneやアプリ全体の使用量ではない。

同じink切り抜きをVisionへ使うとDocuments9/144、accurate Text8/144へ悪化し、
物理セル内側のDocuments127/144にも既定の正解から3項目の悪化がある。
同じ切り抜き条件を別エンジンへ機械的に移さず、全条件・分類・字体ごとに比較する。
144項目の物理範囲は生成器から与えており、セル検出・所属・文書全体の復旧を通した実績ではない。
単体の英数字v1／V3はいずれも93/144で、日本語を含む全項目へ適用する結果でもない。
独立した追加評価・iOS Runtime・元資料保持・本文3項目以内の確認・全体の既存条件は未確認。
アプリ・Strict・既存経路・配信Manifest・公開401.1は変更しない。

## 2026-10-16 Apple比較の到達範囲と既存CI

N06の完了ログを接続ツールで確認。macOS27.0.1／Xcode27.0・build27A266a、
研究用9件・依存・固定モデル取得・Swiftコンパイルを通過した。
その後のPDF画像からのVision呼び出しでCRImageReaderError.unknownErrorが未捕捉となり停止。
個別ページ完了を出力していないため、SDK27の完了ページや実Vision呼出し数を0や6へ推定しない。
ONNX認識には未到達。画像形式・OS依存等の原因は未確定で、採点結果・品質合格はない。
過去索引・改善記録で`CRImageReaderError`／`TextRecognition`／`unknownError`の同症状を検索したが、
今回と同じ失敗の記録は見つからなかった。旧研究はmacOS26.6の8bit CGContext入力で、
今回はmacOS27.0.1のPDFKit thumbnailを直接渡す点も異なる。次は画像形式を記録する独立対照を行う。

同一dff1e9dの開発CI38907039422は必須2job成功、任意Nativeは条件付きskip。
portable Swift500件・失敗0・77.096秒、Python199件・予定skip3・失敗0・100.386秒。
これをSDK27の認識失敗やiOS実機の品質成功へ加算しない。既存Strictを含む製品全体は不変。

## 2026-10-16 OCR比較の最初のApple完了失敗

ソースdff1e9d、研究実行38907039537・試行1のSDK27はfailureで完了。
最初の予定確認時点でSDK26は継続中。失敗後も取消・再実行していない。
完了ログのCLI取得は外部保存先から拒否されたため、原因を未確定として先にN06へ記録した。
認識・準備・ビルドのどこまで到達したかはログ確認後に区別する。
アプリ本体とStrict・入口・切替経路、公開401.1は変更していない。

## 2026-10-16 iOS OCR移植の開始と比較コード一覧検査の失敗

Actions開始前、新規GPT-6.1 Sol／Highが対象コード差分だけを読取専用レビューした。
初回SHA256 `2eec9b2168dd10a322e11699b8e0b560548638abc7c9f7fafaf1daabc58e9410`、
同じ開始前の修正差分`a2f8892dff8f7ae76ed409c3b63ac626855b4f774cbeb059af32f0d62f31dd81`、
いずれもblockingなし。レビューはSDKビルドや精度の実測ではない。
この比較のための追加Actionsを開始する場合は別の新規レビューを使用する。

新しい開発用コピーでHEAD／remote／cleanを確認した。開発ブランチとmainはともに
8bf6c8a45c6b41b3e78ae9e5615424fd827d4cfc。既存の参照コピーは変更していない。
このLinux環境にSwift／Xcodeはなく、文書記載の旧Swift設置先もない。
ソース・Python検査は可能で、Apple依存の実測はCIで行う。再起動依頼はしていない。

ユーザーの追加指定に従い、Strict本体だけでなく入口・経路・切り替え条件・Parser33／32も
変更禁止とする。OCR専用経路への移植は、独立架空資料で効果を確認したものに限る。
Windowsの本文訂正128項目や合格値をiOSの最大3項目・精度実績へ移さない。
モデルの配信Manifest・公開401.1・アプリ本体は変更していない。

認識器だけの比較コードを準備中。既存iOSの低native confidence、補正OFFでの
高スコア誤読増加、局所クラス認識の退行を改善記録と当時の研究コードで照合した。
Windowsの見出し根拠の二段収集と異なり、iOSは同じループでページ順に収集しており、
同じ順序修正をそのまま移す根拠は得られていない。

一覧生成・checkが新しいPythonテストの宣言を検出せず失敗した（N05）。
対象unittestの9件成功とは区別し、対処前に失敗索引へ事実を記録した。
今回の記録コミットに研究コードやアプリ変更は含めず、次の検査前にリモートへ保存する。
登録コードはPythonの`test_`開始だけを列挙し、既存テストも同規約だった。
新規9ケースだけを命名規約へ揃える方針を確認した。検査器・期待値は維持し、その方針の記録push後、一覧write／check・新規9件・全Python199件（予定skip9、27.112秒）が成功した。
6ページ／144項目／144種類の完全架空文字列を含む画像PDF生成も成功したが、OCRは0回。
アプリ・プロジェクト・Packageを含む208ファイルのSHA256は引継ぎ時点から不変。
独立した比較器は全144項目×13条件の計数を要求し、正解は全推論後にだけ読む。
Apple依存の認識・Runtime・実機・全文書成功は未確認。公開版401.1のまま維持する。

## 2026-10-15 401.1公開後：見出し非混入と1年の学科移行の実機報告

401.1の公開・更新案内後、利用者から「いい感じだと思う。入ってないです。」との回答を受けた。
直前に案内した返却の時限見出し混入について、授業名へ混入していないという実機報告として記録する。
続いて「移行もできています。大丈夫です」との回答を受け、1年授業の学科所属への移行も
利用者が確認した範囲で実機成功の報告として記録する。文書の現在の確認状況へ反映した。
学校資料の本文・画像・診断データの追加取得は行っていない。
全授業項目・全PDF経路の網羅的な照合や、診断の取得・コピー、AltStore Source経由の更新方法は
今回の回答だけでは確認済みとしない。実資料での改善をOCR／モデル品質の合格へ加算しない。
文書のみを更新し、配布ソース・公開物・コード・検証条件は変更しない。

## 2026-10-15 401.1公開・全13必須検査と配布物照合完了

配布ソース：`bb87a5be860956b7ba460c90b87f3fc38d01362c`。
[全体401](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123)・試行1で、同じ実行ID・試行・commitの全13必須jobが成功した。
公開APIのrun／attemptの全jobを取得し、既存release_gate.check_snapshotと配布job自身の一致・成功を別途検査した。
[0.1.401（401.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.401-build.401.1)を通常Release・Latestとして公開し、固定AltStore Sourceも更新した。

実装した変更：原文授業名による1年授業の学科所属移行、保存成功時の旧所属有効行の除去、
クラス欄が下段見出しまで結合する返却PDFの実罫線による本文分離、本文なし数値位置診断の手動取得・コピー。
通常・試験のStrictに復旧専用条件を追加せず、試験・返却の原本17クラス・Evidence・元セル所属の検証を維持した。
XLSX・学校行事APIは学科移行の対象外。通常Parser33・特殊32で旧Strict保存を再解析し、失敗時は旧正常結果を保護する。

SDK26.6 Native：576件・予定skip1・失敗0、126.224秒（準備込み304.2秒）。
配布SDK27.0 Native：576件・予定skip1・失敗0、106.261秒（準備込み217.2秒）。
既存の独立36文書・96ページの全文比較と、別の独立見出し対照を維持した。
通常UI4ジョブ・手動訂正6ジョブが成功し、通知・27の実VoiceOver・追加3文字サイズも完了した。
ファイル選択UI3件：540.859秒（UI処理894.3秒）。iPhone Release build472.8秒。
配布Python190件・失敗0（87.911秒）と共通契約7件が成功。
文書以外のコードが同じfd6e42cの開発CIはSwift500件・失敗0（77.448秒）とPython190件・失敗0（63.222秒）。

| 必須job | 結果 |
|---|---|
| [Distribution tests](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116301196792) | 成功 |
| [Application iOS 27 UI B](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116301791595) | 成功 |
| [Manual correction iOS 27 / testThreeFieldsRequireEachAcknowledgementAndFourRefuses](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116301791616) | 成功 |
| [Application iOS 27 UI A](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116301791732) | 成功 |
| [Manual correction iOS 27 / testOneCorrectionRequiresUncheckedAcknowledgementAndSurvivesBackground](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116301791786) | 成功 |
| [Native PDF and recovery tests](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116301791889) | 成功 |
| [Manual correction iOS 27 / testChangedOriginalCannotSubmitOrReplaceLastGood](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116301791933) | 成功 |
| [Application iOS 26 UI B](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116313927738) | 成功 |
| [Manual correction iOS 26 / testThreeFieldsRequireEachAcknowledgementAndFourRefuses](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116316743524) | 成功 |
| [Application iOS 26 UI A](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116316743656) | 成功 |
| [Manual correction iOS 26 / testChangedOriginalCannotSubmitOrReplaceLastGood](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116316743659) | 成功 |
| [Manual correction iOS 26 / testOneCorrectionRequiresUncheckedAcknowledgementAndSurvivesBackground](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116316743664) | 成功 |
| [Build and publish AltStore release](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123/job/116340378911) | 成功 |

4添付をAuthorizationヘッダーなしの公開URLから取得し、サイズ・全bytesのSHA-256とGitHubの全4 digestを照合した。
既存release.validateでmanifestの3添付、IPAのソース・版・build401.1・SDK27.0・最低OS26.0・iPhone・署名なし・
プライバシー宣言・全文診断混入禁止・Source・iconを確認した。Release本文と共通更新内容も一致。
固定Source URLとタグ側Sourceは全bytes一致し、実行ファイルには数値専用診断のマーカーが存在した。
照合のダウンロードは所有TemporaryDirectoryで回収した。

| 添付 | bytes | SHA-256 |
|---|---:|---|
| altstore-source.json | 2,856 | `52f486e00f29fa39a5cc6e112e178691545637f7563adc7882b7be4e8977d5d1` |
| icon.png | 130,461 | `7ed41c1462f9bd46427b11e1045caddd95c10bea459a5984298c60776ab6177f` |
| release.json | 1,067 | `1191d35ef1cc38d924aad90274a48e124a0e7b485da4be62d010367e29092582` |
| takupoke.ipa | 17,029,227 | `90986be389484e81d9fd84a202ddb2903d05b50bd5e51a05e0fd34d2d07cfef7` |

機密PDF3件は今回添付された資料だけをリポジトリ外でローカル確認し、作業用コピーと空の個別領域を削除した。
学校サイトから削除済み旧PDFを再取得していない。原本・抽出本文・画像・実座標・digestをGit・CI・公開物へ転記せず、
リモートOCR・クラウドAI・Private Cloud Computeへ送っていない。
公開・配布物照合の完了時点では実機の見出し改善・学科移行・診断取得とコピー・AltStore更新は未確認だった。
その後、見出し非混入と学科移行の実機報告を受領した（冒頭参照）。診断操作・更新方法等は未確認のまま。
混入が残る場合は、返却の「詳細を見る」→対象授業→「位置情報を取得」→「位置情報をコピー」で非公開の開発相談へ共有する。

旧397は全13成功後に新しいmainを検出して公開を見送り、旧398〜400は失敗で未公開。
いずれも取消さず終端と残るログを確認した。401の成功で旧失敗や依存skipを上書きしない。
U76／U77は401では再発しなかったが、SpringBoard・入力配送の下位原因と恒常的解消は未証明。
結果文書の追記は公開完了後、文書のみのcommitに`[skip ci]`を付けてmain・開発ブランチへ反映する。
検証済み配布ソースとのコード差分0を確認し、文書の追記だけで別の配布を起動しない。製品・検査条件・workflowは変更しない。
最終文書更新後のローカルファイル参照1109件、テスト一覧363登録、固定枝番号一覧と差分空白も確認した。

### 実装・失敗照合から公開までの経緯

全体400の手動訂正27・3項目は、最初のapp.launchのautomation session準備中に
SpringBoardのcritical process crashで失敗した。U76へ対処前に記録した。
buildは成功、入力・ACK・reviewの検査には未到達。診断collectorに対応crash本文はなく、原因未特定。
U65とU51の詳細・コードを照合し、成功した399から製品・手動case・実行scriptの差分0を確認した。
今回の1行は通常UI専用のhelperの共有だけで、手動プロジェクトには含まれない。
製品・SDK・操作・期限・期待を変える根拠はなく、文書更新をmainへ反映し、新規Runner・所有Simulatorで
全必須検査を新しい実行として評価する。旧400を取消し・成功扱いにせず、部分再実行で旧成功を流用しない。
公開ゲートは実行ID・試行・commitの一致を要求するため、次の全体でも13件すべての成功を確認する。
次のActions前に新規Sol6.1 Highレビュー10が空のコード差分（文書のみ、0 bytes）を確認した。
コード上の確定指摘なし。レビュー対象は空の差分だけで、既存実装・文書・実行時動作の証明ではない。

07:21 UTCのまとめ確認：400のNative SDK26.6は576件・予定skip1・失敗0（99.262秒、準備込み204.6秒）。
原本変更27は256.666秒で成功。単一訂正と通常27 A／Bは継続しており、400は公開不可。
旧399は残る単一訂正27も781.207秒で成功して完了failure。UIのN04を失敗として保持し、依存skipを成功へ数えない。
旧399は終端まで確認したため監視対象から除く。GitHub状態は次に約15分後、完了ログだけを取得する。
文書21ファイルの更新dd46a9cは開発ブランチへpush済み。path条件により新しいActionsは発生していない。

失敗記録・照合根拠と文書更新をbb87a5be860956b7ba460c90b87f3fc38d01362cとして開発ブランチへ先にpushし、
その後mainへ非forceで反映した。fd6e42cからの文書以外の差分は0 bytes、各未送信コミットの空白検査も成功。
[全体401](https://github.com/n624-dev/takupoke-ios/actions/runs/38698658123)・試行1を開始した。
07:36 UTCの確認で配布Python190件・失敗0（87.911秒）と共通契約7件が成功。
27のUI Bと3項目訂正が実行中、残るApple検証は実行枠待ち。次のまとめ確認は約20分後とする。
全体400は残る通常27 A／B・単一訂正を続行しており、取消していない。

07:56 UTCのまとめ確認：401はNative SDK26.6が576件・予定skip1・失敗0（126.224秒、準備込み304.2秒）。
3項目訂正27は381.511秒・失敗0で成功し、400のSpringBoardクラッシュはこの実行では再発しなかった。
原本変更27も247.473秒で成功。通常27 A／Bと単一訂正が継続中で、全体成功・公開は未達。
400の通常27 A／B・単一訂正も成功した。Aは14件1616.394秒と通知69.637秒、単一訂正680.740秒。
400は3項目訂正の失敗を保持し、手動26は依存skip。通常26 A／Bを取消さず継続し、完了後に終端を確認する。
401の残る通常UIの開始からの経過を踏まえ、次のまとめ確認は約20分後とする。

08:16 UTC：401の通常27 A／Bと単一訂正も成功し、全7事前検査が成功した。
Aは14件1225.804秒と通知49.928秒、単一訂正812.421秒。通常26 Aは枠待ち、Bと手動26の3ケースが進行中。
通常26の所要時間から次のまとめ確認は約25分後とする。完了済みログを反復取得しない。
旧400の通常26 Bは、通知用の新所有Simulatorで設定tabへの一回接触後も選択されず失敗した（U77）。
観測を先に索引へ記録し、U63／U75の詳細と9ffdf0eのtab実装を照合、現行のtab本文と全bytes一致を確認した。
同じ400の週カレンダーcaseは54.896秒で成功し、通常6件・設定・残り3件は成功、予定VoiceOver skipも完了。
U77と398のカレンダー失敗を同じ原因とは扱わず、401の実行条件も根拠なく変えない。

08:41 UTC：401は9事前検査が成功、通常26 A／B・単一訂正26が実行中。
手動26の3項目634.742秒・原本変更338.678秒が成功し、全検査・公開はまだ未達。
通常26 Aは08:24頃の開始で、過去の所要時間から次の確認は約20分後とする。
旧400は残る通常26 Aも14件1509.631秒と通知138.864秒で成功して、実行全体はfailureで終端。
U76・U77を失敗として保持し、手動26と配布の依存skipを成功へ数えない。取消なしで残りも確認した。
旧400は終端まで確認できたため、以後の監視対象から除く。

09:01 UTC：401の事前検査は11成功、残りは通常26 Aだけ。
通常26 Bは通知設定case202.613秒と追加3文字サイズを含め成功し、U77はこの実行では再発しなかった。
単一訂正26も701.792秒・失敗0で成功、手動訂正は両OSの6件すべて成功した。
通常26 Aの開始からの経過を踏まえ、次は約10分後にまとめ確認する。
監視対象は401だけなので、未完了のjobsを1回取得し、新しい完了ログだけを読んだ。

09:11 UTC：401の全12事前検査が成功し、job116340378911の配布ビルドが開始した。
通常26 Aは14件1484.478秒と追加通知81.351秒が成功。両OSの通常UI4ジョブ・手動訂正6ジョブを完了した。
公開jobのSDK27.0 Native・ピッカー・iPhone Release build・配布物照合はこれから確認する。
旧397などの同種job所要時間を踏まえ、次のまとめ確認は約25分後とする。
最終文書の結果追記は公開完了後に行い、配布ソースとの差分が文書だけであることを確認する。
09:36 UTCは公開jobが引き続き実行中。新しい完了がないためログは取得せず、次の確認を約10分後とした。

配布検証中に、利用者が問題の返却PDFを添付し、確認・修正と作業後の削除を指示した。
リポジトリ外の専用添付領域だけでMuPDFを使い、本文・画像を出力せず位置関係を確認した。
クラス欄の最初のセルが下段のコマ見出し帯と縦に結合され、授業列側だけにその下端の横罫線がある。
そのためクラス欄セル上端による396.1の境界では、下段が別の授業として採用され得る。
PDFKitをこのLinuxで実行した観測ではなく、実罫線と文字配置と既存セル列挙コードを照合した診断。
原本の座標・文字・画像・digestは公開記録・テストへ転記しない。
独立した架空表で、クラス欄が見出し帯まで結合された構造と横断罫線を別途設計する。
確認用のローカルPDFは削除済み。本文・画像・座標ファイルは生成せず、プロセス内での抽出だけに限定した。
修正候補は複数日列の明記されたコマ見出しと、その直下の全時限列を横断する実罫線を使う。
一日だけの語や部分罫線では境界を動かさない。原文授業名・結合範囲・時刻は改変しない。
特殊Parser32で旧31の成功・失敗も同一内容の再解析対象にする。通常Parser33と行事4は変更しない。
復旧の原本所属・Evidence・31以降の学科投影の再検証条件も維持する。
Actions前の新規GPT-6.1 Sol／Highレビュー6は、候補の横断判定が列中心までしか見ていない点を指摘した。
主担当が確認し、既存Gridの先頭・末尾列の外縁まで届く罫線へ限定した。
両端が列内で止まる対照も追加し、元の本文境界と記載を保持させる。取得不能時も元の境界を使う。
Python190件は失敗0・skip0（77.053秒）。独立架空PDFの旧／追加見出し構造の生成も成功し、一時資料を回収した。
下段見出し修正の初回Linux Swift500件は失敗0・skip0（92.083秒、準備込み357.5秒）。
この実行は列中心までの初期候補のコピー。外縁確認・中心だけの負例を含む最終差分でも全体を再検証する。
レビュー6はその追加差分を再確認し、指摘対処済み・新たな確定指摘なし。
新しい罫線候補ループへ既存のthrowing checkを渡し、同じyの重複候補を除いた。追加差分もレビュー6が確認した。
外縁を検査するローカル全体のコピーはこの中止伝播追加前であり、最終ソースCIで確認する。

398のiOS26 Bは週範囲Buttonの操作で失敗。索引へ対処前に記録してU65／U73と当時のコードを照合した。
詳細dismiss後、背面にも存在するcalendarへ直接firstMatch.tapしており、閉じたこと・操作可能な領域の証明がなかった。
根本原因は未確定。元の5秒以内にsheet消失・一意・可視包含・enabled・hittableを要求し、現在のindexed要素へ
一回の物理tapを送る候補を追加する。ケース・期待値・待機期限・公開ゲートは緩めない。
新規レビュー6はこのUI追加差分も確認し、確定不具合・検証弱体化の指摘なし。
外縁確認を含むLinux Swift全500件は失敗0・skip0（86.746秒、準備込み377.6秒）。
中止伝播の追加とUI readinessは構文検査が成功し、同一ソースCIで実行検証する。
UI修正後のPython190件は失敗0・skip0（62.114秒）。一覧・固定枝番号・レビュー済みartifactの一致と空白を確認した。

52a945e1dfb905efcd3e56dc79864dd48f9a7fa3をmainへ反映し、
[全体399](https://github.com/n624-dev/takupoke-ios/actions/runs/38694211705)・試行1を開始した。
開発同期前には新規Sol6.1 Highレビュー7が同じ332行のコード差分を確認し、確定指摘なし。
Git pushの認証が利用不能となったため、GitHubコネクターで旧HEAD 7f340c8を条件に非force更新し、
同一52a945eの[開発CI38694414756](https://github.com/n624-dev/takupoke-ios/actions/runs/38694414756)・試行1を開始した。
公開リモートをfetchしてHEADの一致を確認。認証情報の書換えや環境再起動は行っていない。
399はUI Bのビルドで別ファイルprivate helperへの呼出しが不可能となった。N04へ対処前に記録した。
既存bodyViewportの実装とN03を照合し、テストmodule内のinternal共有へ変更する1行だけを追加する。
元のfooter除外・可視包含・期限と実操作を維持する。Linuxの構文検査は型・アクセス検証の代替ではない。
次のmain開始前の新規Sol6.1 Highレビュー8は、その1行だけを確認し、確定指摘なし。
一覧とSwift構文と空白検査は成功。送信時の作者・コミッターを指定のnoreplyに保つため、
Git CLI用の書込み認証の再接続を依頼した。GitHubコネクターのcommit APIは両者の指定を提供しないため、
作者が保証できないサーバー既定のコミットを作る回避は行っていない。
続いて秘密値を出さずGitHub APIの応答と残数を調べ、HTTP200・残14763／15000を確認した。
回数制限ではなく、既存GH_TOKENをGitへ渡すcredential helperが未設定だった。
コマンド限定の`git -c credential.helper='!gh auth git-credential' push`で指定作者のまま送信できた。
再接続を依頼する前の主担当の確認不足であり、利用者側の操作・環境再起動・グローバル設定変更は不要だった。

fd6e42cc254a6c1e2e7ed134b1a425d37b3c5919の
[全体400](https://github.com/n624-dev/takupoke-ios/actions/runs/38695099094)・試行1を開始した。
開発同期の前にも新規Sol6.1 Highレビュー9が13行のコード差分だけを確認し、確定指摘なし。
399のNative SDK26.6は576件・予定skip1・失敗0（111.049秒、準備込み272.4秒）、
配布Python190件（53.156秒）と共通契約7件が成功。原本を使わず独立架空PDFで下段見出しを検査した。
同一52a945eの開発CI38694414756は試行1で完了success。
Python190件（65.534秒）、Swift500件・失敗0（77.99秒、準備込み246.5秒）。
400の配布Python190件（81.625秒）と共通契約7件も成功し、Apple環境の実行枠待ち。
同一fd6e42cの[開発CI38695221711](https://github.com/n624-dev/takupoke-ios/actions/runs/38695221711)・試行1も監視する。
利用者の追加指示で、この作業のGitHub監視は2分固定をやめ、ジョブ種別の所要時間から次回を決める。
完了済み実行は再取得せず、状態はまとめて確認し、新しい完了・失敗ログだけを読む。
まず約10分後に全体状態を確認し、通常UIは開始後30〜40分を目安にする。
その後、利用者が通常・試験の機密PDFも添付し、確認後の削除を指示した。
今回の添付だけをリポジトリ外でMuPDFによりローカル確認した。学校サイトから旧資料を再取得していない。
ページ構成・native textの有無・学科記号の文字種を確認し、文字正規化で新たな学科記号が生じる差はなかった。
通常のクラス欄は学年とクラスを別に扱う既存PDF239契約と照合した。単純な「学年-クラス」の文字列探索結果を
Parserの成功／失敗とは扱わない。通常・試験に追加変更を要すると断定できる情報はなく、Strictの変更は追加しない。
両ローカルPDFを確認後に削除し、抽出本文・画像・座標ファイルは作成していない。
原本のPDFKit／iPhone解析・表示の確認や、実資料を直接使うテスト・学習の実施を示すものではない。

07:06 UTCのまとめ確認：fd6e42cの開発CI38695221711は試行1で完了success。
Python190件・失敗0（63.222秒）、Linux Swift500件・失敗0（77.448秒、準備込み228.3秒）。
全体400は配布検査成功後、Apple実行枠待ちのまま。次の確認は約15分後とする。
旧397は全13必須jobが成功して完了したが、実際の公開stepで新しいmainを検出して公開を行わなかった。
そのSDK27.0 Native573件・予定skip1・失敗0（86.729秒）、iPhone build300.7秒。
旧398はUI26 Bの既知失敗で完了failure。残るUI26 Aは14件と追加通知1件が成功し、配布jobは依存によりskip。
旧399の手動訂正27の3項目・原本変更も成功した。単一訂正のみ継続中で、失敗済み実行を取り消していない。
旧397・398と開発400は完了したため、以後の状態再取得対象から除く。

利用者の追加指示でGitHubの文書を点検した。現行コードと照合し、通常33／特殊32、Validator8、
Strictと復旧用Certifiedの分離、通常26のSDK27・実Runtime26.5、1年の所属移行と保存、数値診断の扱いを更新する。
393.1の互換性文書と差分監査は過去の固定ソースの記録と明示し、復元後の仕様へのリンクを付けた。
旧版の失敗・件数・未確認事項を実績として書き換えず、現行情報と区別する。今回の未実装方針には進捗を追加しない。
全公開文書のローカルファイル参照1110件と、変更文書内のローカル見出し参照21件は、存在しない対象なし。
文書のみの変更であり、製品コード・検証条件・Actionsを変更していない。配布完了後の実測も同じ更新へまとめる。

### 当初の引き継ぎ時点と実装の経緯

以下は添付PDFの取得・下段見出し修正前からの経緯であり、各時点の未取得・未完了を現在の状態とは扱わない。
今回の環境は最初pending／offlineだったが、起動完了後にpwdを実行できた。
/workspaceに以前のcheckoutはなく、指定リモートを新規cloneした。
開発HEAD f1889724155b44263eef49df38330c42f0768bdd・main 6bc600d・変更なしを確認。
Actions38537278758（58b288c）と38520616177（6bc600d）はともに完了success。
既存のローカル変更は見つからず、破棄していない。

396.1でも見出し混入が継続するとの実機報告を受け、未解決として扱う。
原PDF・診断データは未取得で、削除済み原本の再ダウンロードも行わない。
返却の境界・文字列・時限・時刻の条件は変更せず、指定授業の実採用行を数値専用の型で観測する。
従来の全文診断は内部Debug条件を維持し、IPA検査は全文操作の検出を追加する。
通常Releaseの検査・Sourceを使って数値診断対応版を配布する設計。

所属移行はPDF専用の共通投影で行う。原文授業名だけを使い、元slot・Evidence・本文は保持。
原本17クラスの検査を維持し、有効授業は移行先だけに置く。特別時間割の学科空欄も通常授業で埋めない。
通常33／特殊31へ更新して旧Strict結果は再解析し、旧採用済み復旧は旧投影一致の検証後に新投影を保存する。

AGENTSと指定の方針・仕様・復元・失敗記録、公開物・保存期限・配布手順を読んだ。
test_catalog searchをPDF239SpecialScheduleParser／RecoveryConversion／SpecialSchedule／Diagnosticsで実行。
既存のStrict互換性・保存・復旧再検証を維持し、所属投影・文字列なし診断・空欄非補完の対照を追加する。
UI索引検索はSpecialScheduleAnalysisView／診断／返却／P12／R126。
U03・U05および設定画面・原本解析関連の詳細と既存ソースを参照し、固定位置・救済tap・待機緩和は使わない。
設定の既存ケースで返却の授業詳細から位置情報取得入口を検査し、Nativeでは実PDFKit読取後の採用行を検査する。

Swiftの既設場所は存在せず、利用者の許可に基づき公式Swift6.1.2を/workspace/toolchainsへ導入した。
Debian13/x86_64で起動を確認。SQLite開発headerとUbuntu ICU74を専用場所へ展開し、TLS検証は維持した。
最初のapt downloadはpackage索引がないため未実行となり、公開配布元のパッケージをローカル展開した。
所有一時領域の削除を含むshellは自動審査で拒否されたため、Python TemporaryDirectoryによる所有範囲の回収へ変更した。
これは製品テストやActionsの失敗ではない。学校サイトへの通信は行っていない。

Pythonの初回確認190件・skip9・失敗0（43.658秒）。Swift関連probeの一部はPATH未設定のため未実行。
PATHを設定した2回目のPython190件はskip0・失敗0（66.052秒）。
保存・Web PDFの実ソース検査も成功（コンパイル41.3秒、実行0.2秒）。
初回Swift全体はビルド後、LocalDatabaseTestsの最初の検査でSignal11となった（234.9秒）。
N02へ対処前に記録し、システムSQLite3.46.1とheader／static library3.53.4の不一致を確認。
対応する3.53.4共有libraryを導入して再実行する。初回を成功へ置き換えない。
2回目は追加復旧テスト2か所のコンパイルエラーで終了（219.8秒）。N03へ対処前に記録した。
既存throws helperとletの名称型を照合し、tryと名称値全体の置換だけを修正する。
固定期待値・改変拒否条件は維持する。
3回目のLinux Swift6.1.2全497件は失敗0・skip0（96.789秒、準備・ビルド込み350.5秒）。
通常・特殊の原文所属投影、旧復旧の再証明、文字列値なし診断、17原本クラス、学科空欄の非補完、
SQLiteでの旧所属行の除去・対象外保持・保存失敗時rollbackも成功した。
N02の対象DB検査も通過したが、ほかの環境での恒常的解消や製品の不具合修正として一般化しない。
元のプロンプトbyte検査と7件の共通契約検査も成功。学校資料・モデル推論を使っていない。
Apple Native・UI・配布検査はこれから実施する。

Actions前に新規GPT-6.1 Sol／Highを作成し、コード・テスト差分だけを中立レビューさせた。
確定した不具合・検証弱体化・期待値注入の指摘なし。2か所のコンパイル修正差分も同じActions開始前に再確認した。
主担当は改変拒否テストの教員・教室が既存fixtureの架空教員A／架空教室Aと一致することを確認した。
レビューの制限指摘：復旧採用PDFでも数値診断はStrictで再読取するため、Strictが読めない資料には使えない。
今回報告されたStrict成功後の返却見出し混入を対象とする。OCR／AIの診断機能としては案内しない。
UI構文・Xcode登録のID一意性・一覧・固定枝番号・差分空白もローカルで確認した。

開発46aeac7の[Actions38683836873](https://github.com/n624-dev/takupoke-ios/actions/runs/38683836873)は試行1で完了success。
Python190件（77.446秒）、Linux Swift全497件・失敗0を原ログで確認した。未選択Nativeは予定skipで成功に数えない。
CLIのjobログ取得は一時URLへのアクセスで403となり、通常のrunログは全体実行中に取得できなかった。
環境の接続・ネットワーク適用状態を再確認し、GitHubコネクターで完了したjobの原ログを取得した。
テスト失敗や検査の省略としては扱わない。

配布Actions前の別の新規GPT-6.1 Sol／Highも同じコード差分を確認し、重大な確定不具合なし。
追加の空欄検査に、1_CN以外はもともと通常授業がないという不足を指摘した。
4クラスすべてへ通常授業を用意し、特別PDFなしでは各1件・ありでは各0件の対照へ強化する。
原本17クラスは通常の1年3ホームルームを含む全体を検証しており、その1年欄が学科授業へ分かれるため、
派生学科の空欄にも元PDFの適用日を使う。元クラス集合を削ったり、AIで範囲を推測しない。
診断はStrict成功結果だけが対象で、UI自動検査は入口まで、生成・エンコードはNativeで検査する。
端末上の取得・コピー操作は未確認で、今回の配布後に利用者の操作が必要となる。

配布コミット0b2eb844156f7c252fd4f4c8c5af6412761a1e5dをmainへ反映。
[全体397](https://github.com/n624-dev/takupoke-ios/actions/runs/38684317869)、試行1。
配布Python190件・失敗0（51.337秒）と共通契約7件が成功。
SDK26.6 Native573件、予定skip1、失敗0（84.171秒、準備込み184.6秒）が成功。
Nativeでは実PDFKitからの採用行取得、数値型のみの出力、4所属の通常授業あり／特殊空欄対照も成功した。
既存の独立36文書のStrict oracleを維持した。実資料の改善・実機操作・OCR品質とは区別する。
残るUI・SDK27.0 Native・iPhoneビルド・公開物検査は進行中。

開発ブランチへ強化した空欄テストを同期する前にも、新規GPT-6.1 Sol／Highが20行のコード差分だけを確認した。
確定指摘なし。各未送信コミットの空白検査とレビュー済みartifactの一致を確認してpushした。
同一0b2eb84の[開発CI38684846470](https://github.com/n624-dev/takupoke-ios/actions/runs/38684846470)を監視する。
CLIの一部照会は401となったが、認証設定を変更せず、公開APIの読取とGitHubコネクターで監視を継続する。
環境はconnected／running、ネットワークはenforced。環境の再起動や利用者の再認証は依頼していない。

配布待機中の追加静的確認で、手動訂正の前回比較がStrictの有効classNameを元セルslotへ直接使っていることを確認。
移行した元セルのsourceClassNameが使われないため、範囲不一致で比較不可になり得る。
採用・保存の検証は通り、元データ消去や誤採用の観測ではないが、比較の退行を防ぐため共通sourceSlotで元所属へ戻す。
元のPDF／Evidence／有効所属は変更しない。通常・特殊・CN／ES／ITで元セル比較できる対照を追加する。
テスト一覧はRecoveryManualReviewで検索し、失敗索引はRecoveryManualComparison／comparison／比較／previousで検索した。
一致する前例の失敗条件はなし。既存の比較coreとCoordinatorのprevious生成を読んで変更箇所を2呼出しへ限定する。

新規GPT-6.1 Sol／Highが比較修正の86行だけを中立確認。確定した本番不具合・弱体化・期待値注入の指摘なし。
追加テストはComparison coreの元セルキーを検査し、Coordinator呼出し全体を直接通す検査ではないとの制限を指摘した。
主担当が通常・特殊の2呼出しでsourceClassName・元のday／periodを渡すことを確認し、既存UI検査を維持する。
特殊のテストmetadataもexam／return・term nil・元のtimeへ揃える。比較不可を成功へ変える条件の緩和はない。

比較修正後のLinux Swift498件は失敗0・skip0（102.339秒、準備込み336.1秒）。
このローカル実行は特殊テストmetadataを揃える前のコピーであり、metadataの最終差分は次の同一ソースCIで確認する。
Python190件も失敗0・skip0（61.960秒）。一覧・差分空白検査が成功した。
新規レビュー4はmetadataの追加差分も確認し、確定指摘なし。
開発0b2eb84のActions38684846470は試行1で完了success。
Python190件（78.230秒）、Linux Swift497件・失敗0（76.687秒、準備込み230.3秒）を原ログで確認した。

比較修正を含む7f340c8c34eebbd627c887ebdad40785f0e23defをmainへ反映し、
[全体398](https://github.com/n624-dev/takupoke-ios/actions/runs/38686133870)、試行1を開始した。
全体397は取消せず完了まで確認する。公開処理は既存のmain一致検査を維持している。
開発同期の前にも新規GPT-6.1 Sol／Highレビュー5が90行のコード差分だけを確認し、確定指摘なし。
同一ソースの[開発CI38686178388](https://github.com/n624-dev/takupoke-ios/actions/runs/38686178388)、試行1も確認する。

開発CI38686178388は試行1で完了success。Python190件・失敗0（104.584秒）、
Linux Swift498件・失敗0（76.382秒、準備込み233.6秒）。特殊metadataの最終差分も含む。
全体398の配布Python190件・失敗0（67.710秒）、共通契約7件も原ログで確認した。
SDK26.6 Native574件・予定skip1・失敗0（136.102秒、準備込み318.7秒）も成功。
予定skipは独立ordered-row資料の評価専用ケースで、失敗・未実行を成功へ読み替えていない。
398のiOS27手動訂正は全3job成功。単項目519.123秒、3項目428.174秒、原本変更269.053秒。
実入力・個別ACK・背景復帰・採用と再起動保存、原本変更時の前回正常結果保持の条件を維持した。
398のiOS27通常UI A／Bも成功。Aの基本14件は1977.218秒で失敗0。
Bの設定・ファイル詳細ケース（277.647秒）で返却授業の位置診断入口を確認し、
通常の通知・VoiceOver・文字サイズ検証も維持した。UIの取得・コピー実操作の未確認範囲は変わらない。

## 2026-10-14 除外初回操作・返却PDF時限見出し：396.1公開完了

配布ソース6bc600d73fb2c20f0d2988499c7714200dc1a6fa。
[全体396](https://github.com/n624-dev/takupoke-ios/actions/runs/38520616177)、試行1の全13必須チェックが成功。
再試行・取消・途中のコード差し替えはない。各完了jobの原ログを確認した。
新規Sol6.1 Highレビュー35・36に続き、状態行のAX識別子を加えた最終差分も新規37が確認。
Blockingなしでmainへpushした。結果の注入、待機条件の緩和はない。

| 検証 | 結果 |
| --- | --- |
| 配布Python検査 | 189件、失敗0、68.152秒 |
| Native SDK26.6 | 567件、予定skip1、失敗0、96.389秒 |
| 公開ジョブNative SDK27.0 | 567件、予定skip1、失敗0、79.421秒 |
| 通常UI | iOS27 A／B、対応するiOS26 A／Bの4job成功 |
| 手動訂正UI | 両OSの全6job成功 |
| XLSX初回除外・保存・再起動 | 27で161.927秒、26で196.575秒、成功 |
| iPhone Releaseビルド | SDK27.0、成功、303.0秒 |

初回の実操作だけで103行の除外と「解析済み」を確認し、再起動後も確認した。
通知・VoiceOver・追加文字サイズ・ファイル選択の配布前検証も保持した。
Nativeでは既存の独立36文書・96ページの期待結果と比較し、別の見出し混入PDFも検証。
全体396では旧239.1を新しくcheckoutして再実行する設定は使っていない。
今回の36文書比較を新しい旧版実行との比較としては報告しない。
返却対照は見出し除外と本文内の同じ文字の保持を検証する。実学校PDFは未評価。
今回のUI原ログにInvalid frame dimensionはなかったが、過去U03の原因解明とは扱わない。

[396.1 Release](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.396-build.396.1)は
通常Release・Latestで公開し、固定AltStore Sourceも更新した。匿名で4添付を取得し、
全ハッシュ、IPA内の版・build・ソース・SDK、固定Sourceとの一致を確認した。
IPAは16,971,920 bytes、SHA-256は
`39808814c72723375216a0dd12457f248ad94cfebe0611980cb5ad5bf4cf3a89`。
確認用ダウンロードは所有する一時領域から削除した。Actionsのキャッシュ・保存用artifactは使っていない。
AltStore実機更新、実資料の見出し混入の解消、以前の初回失敗の発火条件は未確認。
診断取得は許可されたが、原PDF・診断本文は取得していない。
以下は実装判断と失敗履歴であり、OCR／モデル品質や実資料の復旧率には加算しない。

開発ブランチへ未反映の6bc600dと公開記録を送る前に、新規Sol6.1 Highレビュー38で
060ccd9からのコード差分だけを確認した。Blocking・非Blockingなし。
状態行の識別子と2か所のlabel/value観測以外の差分はなく、操作回数・15秒待機を維持する。
実AX表現・実学校PDF・実機の解消は差分レビューの範囲外であり、自動検証と分ける。

開発ブランチ58b288cの[Actions38537278758](https://github.com/n624-dev/takupoke-ios/actions/runs/38537278758)、
試行1も完了し、2必須チェック成功。Python189件、失敗0（52.862秒）、Linux Swift6.4の
491件、失敗0（76.089秒、準備・ビルド込み255.1秒）。未選択Nativeは予定skipで成功に数えない。
同ブランチのコードは配布ソース6bc600dと一致し、公開記録だけが追加されている。
この追記は文書だけを開発ブランチへpushし、再配布しない。所有する検証用一時ファイルを回収した。

編集前のソース2558df1。395.1の実機で初回除外後に「解析失敗（前回結果あり）」と
見えたとの報告は、利用者が記憶を確定できず、現在は再発せず再起動後もエラーなし。
実機の過去の発火条件は未確定。コードでは確認画面を先に閉じた後、busy・年度不一致で
操作を黙って捨てる経路を確認した。受け付け前は画面と選択を保持し、理由を表示する。
受付後の取得・再検証・正式保存は既存経路を維持する。自動再試行・結果の注入は行わない。
自動ファイル変更確認だけは表示中の確認を保持する。処理中は確定を無効にし、内容SHA・
原本選択・年度が変わった場合は古い確認を実行せず再確認を求める。
除外失敗の記録は、実際に再検証した同一原本だけへ結び付ける。

UI失敗索引を `ChangePreview|除外|解析済み|シート|U19|U49|U05` で検索。
U19（実Switch入力未反映）、U49（保存後の再起動）、U05（不在・画面外AX探索）の詳細を読み、
既存の操作回数・観測した実コントロール・起動方式・探索を変更せず、初回保存後と再起動後の
「解析済み」検査だけを既存ケースへ追加する。これらの恒常的な解消は主張しない。

利用者の追加説明で表は左端がクラス、上側が3コマ・4コマ等の列見出しと確定。
主担当が「縦のラベル」を縦書きと誤解した実装は撤回し、未push・未配布。
R423は未公開の撤回案用として予約し、今後も別条件へ転用しない。
239.1にもセル内先頭行を教科名とする同じ経路がある。実際の原本位置は未評価。
今回の修正は返却のみ、左の最初のクラス欄の罫線から表の上端を求め、
元のセルで時限・連続範囲を決めたまま、内容の取得範囲だけをその上端で区切る。
見出しの文字列・時限番号・縦書きに依存しない。本文内の同じ文字は保持する。
通常・試験のReader／Parser、復旧・OCR・AI、拒否条件は変更しない。独立架空資料で検証する。

ローカルPython既存187件、skip7、失敗0（25.556秒）。Swiftの最初のローカル起動は
swift:6.1.2-nobleのpython3不足で終了127。テスト本体は未実行、製品失敗ではない。
ホストの文書記載Swift設置先も存在しない。所有コンテナへ必要なPython・開発ヘッダーを
導入してから同じスクリプトを実行する。検証結果は後で追記する。

Python導入後の実コールバック／受付判定probeは1件成功（1.369秒）。
Swift Packageは依存clone時のCA検証で終了し、テスト本体は未実行（1.8秒）。
学校資料への通信ではなく公開依存取得の失敗である。所有コンテナに環境の公開CAを
read-onlyで渡して通常の証明書検証を維持する。SSL検証の無効化は行わない。

撤回した縦書き案の新規Sol6.1 High差分レビュー33はBlockingなし。混在検出の同一行不足を指摘されたため、
複数クラスの罫線セルに限って同一行のラベル＋内容も拒否し、同一SourceLineの架空対照を追加。
Nativeではラベルが実際に取得されたことも検査する。受付probeは処理開始の代替実装を使うため、
SwiftUI描画・自動確認中の画面保持を検証したものではない。配布UIと実機の範囲は分ける。
ホストPython188件、skip8、失敗0（24.977秒）。所有Swiftコンテナでは受付／失敗所属の
実ソースprobe2件、失敗0（2.102秒）。通常・試験および他の返却授業は既存36文書比較も維持する。

最初のLinux全体：Swift6.1.2、492件、4失敗（65.141秒、依存取得・ビルド込み341.3秒）。
RecoveryTestsのSpecialScopeVersion、UnusedFontReaderVersion、ParallelAlignmentVersion、
OCRCoverageVersionで特殊Parser30と固定期待値29の不一致。撤回前の縦書き役割3ケースは成功。今回の見出し修正の成功には加算しない。
対処前にこの結果を記録する。UI実行・学校PDF解析・モデル推論の失敗ではない。
N01として失敗索引へ保存。2026-10-13のParser版期待更新と当時の検査を比較した。
今回承認した返却役割変更を旧29の同一SHAにも反映するため30へ進めたので、固定版の
期待だけを30へ更新する。旧29の成功／失敗からの再解析を追加し、旧21と現行版での
再解析／無限再解析拒否を保持する。授業内容・OCR期待値・CIゲートは緩めない。

撤回前の縦書き案を再検査したLinux492件は失敗0（64.966秒、準備込み325.1秒）。
この成功は列見出し修正の検証には数えない。列見出し案は返却の2ファイルに限る小差分で、
表の上端を実際のクラス欄から取得し、授業領域内の行順・文字・セル所属と時限範囲を維持する。
新しい拒否条件はない。既存36文書と、独立した列見出し混入のNative対照1文書を検査する。
最終の見出し案は新規Sol6.1 High差分レビュー35でBlockingなし。
最初のクラスは既存guardで17件、cy昇順を保証し、最初のクラス罫線を上端に使う。
レビューの不足指摘どおり、受付probeはSwiftUI描画・自動確認中の選択保持・エラー表示を
実測したものではない。既存UIの初回保存と再起動後の「解析済み」を別途確認する。

060ccd9の列見出し案はLinux491件、失敗0（65.318秒、準備込み325.6秒）。
ホストPython189件、skip9、失敗0（24.063秒）。新しい受付・失敗所属probeは実Swiftでも2件成功。
開発Actions38519601846は同ソース・試行1の2必須チェック成功、未選択Nativeは予定skip。
配布前の実UIはこれからである。SwiftUIのLabeledContentは既存の「変更後、架空科目C」のように
label/valueを結合するため、今回の状態検査は裸の「解析済み」を全画面検索せず、状態行だけの
識別子で表示labelの末尾またはvalueが「解析済み」であることを待つ。文言・待機・操作回数・
解析結果を変えず、旧結果や別の資料の状態を成功に数えない。

## 2026-10-14 XLSX除外保持版395.1：公開と匿名照合完了

配布ソース23e562a0bbc69bb530ff844ce0dd420f4c188817。
[全体395](https://github.com/n624-dev/takupoke-ios/actions/runs/38504385862)、試行1の全13必須チェックが成功。
修正後のコード再push・再試行・取消はなく、各完了jobの原ログを確認した。
通常画面は27 A／B成功後に対応26 A／Bを実行し、手動訂正も両OSの全6ケースが成功した。
旧監視セルが使えなくなった際と、状態照会がローカルsessionを返した際には監視だけを切替えた。
GitHub Actionsには取消・再試行などの変更を加えていない。通常の状態確認は120秒間隔。

SDK26.6 Native：564件、予定skip1、失敗0、101.080秒。
配布SDK27.0 Native：564件、予定skip1、失敗0、126.283秒。
両SDKで旧版相当のSQLite判断の再検証・失敗時保持・bookmarkによる原本区別の3追加ケースと、
通常／試験／返却のStrict全文比較3ケースが成功した。
PDFのStrict・復旧Validator・通常Parser32／特殊29・XLSX Parser6は変更していない。
36文書・96ページの独立した架空PDFの比較を維持し、学校原本は使用していない。

除外UIの実選択・200〜300行目の一括選択・確認キャンセル・103行除外・残る内容・
保存後の再起動保持が、27で183.123秒、26で160.900秒の各既存ケースで成功した。
右上の標準toolbar実ボタンを観測して一回操作し、固定座標・押し直し・状態注入は使わない。
通常Aは27で14件1498.752秒、26で14件1229.034秒。通常Bの通知・追加文字サイズと27のVoiceOverも成功。
配布Runnerのpicker3ケース・iPhone Release build（584.2秒）・公開前照合・所有領域回収も成功した。
今回の原ログでInvalid frame dimensionは観測しなかったが、U03の原因・恒常的解消は未確定のまま。

[0.1.395（395.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.395-build.395.1)を
通常Release・Latestとして公開し、固定AltStore Sourceを更新した。
4添付を認証なしで取得し、GitHub側のdigestと実bytesのSHA-256を一致確認した。
IPA内のソース・版・build395.1・SDK27.0・最低OS26.0、共通更新内容と固定Sourceの全bytesも一致。
IPAは16,966,298 bytes、SHA-256は
`861725ebd73eea8d0ce7128304b7eaac06f5bff88921e2b96332ab4eba100cac`。
照合用の所有ダウンロードは削除済み。過去の公開開発版は削除していない。

AltStoreでの実機更新後の除外保持と、OneDriveでの同一原本再選択は未確認。
既に解除された判断を過去の正常結果から自動復活させる処理は追加していない。
CI・架空XLSXの成功を実機引継ぎやOCR／モデル品質へ代用しない。

## 2026-10-14 実機のStrict復旧報告とXLSX除外保持の修正

394.1公開後、利用者から通常・試験・試験返却の解析が「戻りました」と報告を受けた。
原PDFは239.1から不変、AI／OCRはOFFという以前の報告を前提とする。
原本・画像・文字・診断本文を取得せず、実機で3種類が再び読めた報告として記録する。
AltStore更新経路・全授業項目の一致・OCR／モデル品質の確認には広げない。
[原因調査](strict-pdf-regression-cause.md)に、確認した拒否箇所と未特定の範囲を分けた。

承認されたXLSX修正は、旧Parser版の除外判断を保持して現在の原本を再検証し、
成功後に除外と結果を同じ保存処理で更新する。同一原本の再選択は保存bookmarkの
参照先との一致で判定し、同一名・SHAだけでは選択を引き継がない。
右上へ除外実行、左上へキャンセルを配置した。PDFのStrict・OCR・Validatorは変更しない。

編集前にtest_catalog search rowSkipでXLSX・取得・UIの既存ケースを確認した。
UI失敗索引は除外・rowSkip・ChangePreviewで検索し、U19（Switch）、U49（再起動）、
U05（画面外探索）の本文を読んだ。今回の差は実行ボタンの標準toolbarへの移動で、
Switch操作・再起動待機・タイムアウトの救済は追加しない。

ローカルPython187件、予定skip7、失敗0、24.526秒。
ホストの旧Swift設置先は現環境に存在せず、Swift実行前にFileNotFoundErrorで停止した。
テスト本体は未実行で、成功・製品不具合には数えない。
既存のSwift6.1.2-nobleコンテナーへ切り替えた初回はpython3がなく、テスト開始前に停止した。
所有する使い捨てコンテナーへPython・SQLite・zlibを導入し、所有一時領域だけで再実行する。
Appleのbookmark・SwiftUI・実機アップデートはこのLinux検証だけでは未確認。

Swift6.1.2 Linux：489件・失敗0、63.963秒（依存取得・build含む374.6秒）。
旧版相当の除外をSQLiteから開く、現在の原本で再検証する、同内容再取得で維持する対照と、
年度違い・取消・保存失敗時の判断と正常結果保持が成功した。
別原本・内容更新・旧内容へ戻る場合・除外不能行・空結果の既存拒否も維持した。
保存／WebPDFの架空検証は成功、compile23.9秒・実行0.2秒。
最終Python187件（予定skip7・失敗0）、25.680秒、一覧整合性・差分空白検査も成功。
新規review31（GPT-6.1 Sol／High）がCODE差分22,118 bytes、
SHA256 fc482458ee54e88059d85ce05ca986cd02959185c5fbe47dabd5fdfb718e61b4を読取専用で確認し、Blockingなし。
同じ差分のfeature push前レビューとして使用する。次のActions開始には別の新規agentを使う。

ソース23e562a0bbc69bb530ff844ce0dd420f4c188817をfeatureへpushし、
[開発128](https://github.com/n624-dev/takupoke-ios/actions/runs/38504040235)は試行1で成功。
portable Swift489件・失敗0・48.032秒（build含む149.0秒）、Python187件・予定skip7・60.574秒。
完了jobの原ログを確認した。optional nativeは条件付きskipでApple成功には数えない。
main更新前に新規review32（GPT-6.1 Sol／High）が同じCODE差分を独立して確認、Blockingなし。
非Blockingは、旧判断適用中の再検証失敗と解析後の中止の専用対照がないというテスト範囲の指摘。
主担当は現Readerの除外適格性／全行検証、保存前check、例外時にpersistを呼ばない経路を確認した。
既存の除外不能行の拒否と今回の失敗保持の動作対照を併せて使う。
専用対照がない範囲を実測済みとは記載せず、結果・取消・保存期待値を緩めない。
同じ23e562aをmainへfast-forwardし、[全体395](https://github.com/n624-dev/takupoke-ios/actions/runs/38504385862)
の全13必須検証を開始した。再試行・取消はしない。

## 2026-10-14 Strict全復元候補のローカル依存取得がTLSで停止

## 2026-10-14 239.1のStrict復元版394.1：全13チェック・公開・匿名照合完了

配布ソース `b2721dc7d8a3597b96c21ec881cc74391de5a8ff`。
[Actions394](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961)、試行1、全13必須job成功。
コードpush前に新規review29、main更新前に別の新規review30（各GPT-6.1 Sol／High）を使用した。
コードの再push・Actionsの再試行・取消はなく、各完了jobの原ログを取得して確認した。
CLIの一時的な状態取得失敗は接続ツールで照合し、回復後に同じ120秒間隔で監視を継続した。

SDK26.6 Native：561件、予定skip1、失敗0、122.446秒。
配布SDK27.0 Native：561件、予定skip1、失敗0、94.267秒。iPhone Release build成功、377.2秒。
両SDKで本番Strictの通常・6ページ試験・返却の全文oracle3ケースが成功した。
独立3設計・36文書・96ページで、授業のまとまり・日付・時限・科目・教員・教室・時刻を検査した。
239.1の同じ入力・同じ固定oracleは、変更していない生成器と旧ソースのNative126にて両SDKで成功済み。
復元13ソースは型名と固定失敗IDを逆変換すると旧blobと全bytes一致する。
共有依存のSchoolDateは差分なし、TimetableLessonNamesは表示helper追加だけ、
TimetableScheduleの通常時刻配列は旧版と同一で、Strictの値生成へ別の新判定は混入していない。
旧8行・非固定17件・9行拒否・保存全文、年度・空欄・座標・日付・時刻、
capture未昇格、候補限定・旧失敗再解析の追加対照も成功した。

通常UIは27 A／B→26 A／Bの順で成功。通知・文字サイズ・27 VoiceOverも成功。
手動訂正は26／27の全6ケースが成功。pickerの実3ケースも配布Runnerで成功した。
今回の取得ログではInvalid frame dimensionの文字列を観測していないが、
過去のU03の原因や恒常的解消は未確定のままとする。製品UI・UI操作・SDK・workflowは変更していない。

| 必須job | 結果 |
|---|---|
| [Distribution tests](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115612544029) | 成功 |
| [Application iOS 27 UI A](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115612922266) | 成功 |
| [Application iOS 27 UI B](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115612922307) | 成功 |
| [Manual correction iOS 27 / testChangedOriginalCannotSubmitOrReplaceLastGood](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115612922339) | 成功 |
| [Native PDF and recovery tests](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115612922375) | 成功 |
| [Manual correction iOS 27 / testThreeFieldsRequireEachAcknowledgementAndFourRefuses](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115612922438) | 成功 |
| [Manual correction iOS 27 / testOneCorrectionRequiresUncheckedAcknowledgementAndSurvivesBackground](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115612922515) | 成功 |
| [Application iOS 26 UI B](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115623839768) | 成功 |
| [Manual correction iOS 26 / testThreeFieldsRequireEachAcknowledgementAndFourRefuses](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115625335527) | 成功 |
| [Application iOS 26 UI A](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115625335578) | 成功 |
| [Manual correction iOS 26 / testOneCorrectionRequiresUncheckedAcknowledgementAndSurvivesBackground](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115625335580) | 成功 |
| [Manual correction iOS 26 / testChangedOriginalCannotSubmitOrReplaceLastGood](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115625335600) | 成功 |
| [Build and publish AltStore release](https://github.com/n624-dev/takupoke-ios/actions/runs/38489953961/job/115636119100) | 成功 |

[0.1.394（394.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.394-build.394.1)を
通常Release・Latestとして公開し、固定AltStore Sourceも更新した。
4添付（IPA、Source、icon、release.json）を認証なしで取得し、GitHub側のdigestと全bytesのSHAを照合した。
IPA内のソース・版・build394.1・SDK27.0・最低OS26.0、共通更新内容、固定Sourceの全bytes一致も確認した。
所有する照合用ダウンロードは削除済み。元の公開開発版22c8ee2は削除していない。

IPA：16,970,891 bytes。
SHA-256：`34ef706597efb21cf574a768240c0394024d8f002a38e9909fae470a0c676302`。

利用者の不変の3PDFは再取得・直接テスト・Git登録・外部送信していない。
393.1の通常R265・試験R267・返却R270という実機報告は履歴として保持する。
394.1の実資料3PDFの成功、AltStoreの実機更新、実機のモデル・OCR品質は未確認。
CI・架空Strict互換の成功を復旧率や実機合格へ加算しない。


## 2026-10-14 復元版ローカルと開発Actions127の成功

ローカルSwift6.1.2 Linux再検証は487件・失敗0・64.051秒、準備／build含む370.3秒。
初回の失敗を記録した2文書コミット後、最新版assertと架空クラス位置だけを訂正した。
通常の年度・空欄・座標と、試験の8行／非固定17件・保存全文・9行拒否・時刻／返却日順の
旧Strict対照も成功。PDFKitの可視性・実ファイルReaderはLinuxでは実行対象外であり、
この成功をApple・実機・OCR品質として扱わない。

開発Actions127／38489805136、source b2721dc7d8a3597b96c21ec881cc74391de5a8ff、試行1は成功。
portable Swift487件・失敗0・72.484秒、tools Python187件・予定skip7・失敗0・68.227秒。
このpushでは任意のnative jobは条件付きskipであり、Apple検証成功に加算しない。
全13公開用Actions394／38489953961を同じsourceで開始した。
Distribution Python187件・予定skip7・失敗0・65.193秒は成功し、Nativeと27 UIは継続中。
新規完了jobの原ログを接続ツールで取得・確認した。CLIのログredirect取得に接続失敗が
あったためローカル監視だけを切替え、GitHub Actionsは取消していない。
状態確認120秒、同じ完了jobは再取得しない。署名付きログURLや認証値は記録・公開しない。


## 2026-10-14 復元ソースのコードpushとmain公開検証開始

復元ソースはb2721dc7d8a3597b96c21ec881cc74391de5a8ff。
featureのコードpush直前に新規review29、main更新直前に別の新規review30を使用。
両者GPT-6.1 Sol／High、読取専用CODE差分204,774 bytes、
SHA256 17f2b8ca717555bfcc45cf2219968c53fafdb8f15fba3157641edbd09141ced4、Blockingなし。
API経由のblob登録は一時的にHTTP401になったが、通常git pushが同じコミットで成功し、
feature refを全40桁一致で確認した。認証値の表示・TLS無効化・別authorのcommit生成はしていない。
開発Actions127／38489805136を開始、完了まで監視する。
mainは8fdaac45467086c29115f95c04977fbc829d0fc5から同じb2721dcへ、
expected SHAとforce=falseでfast-forwardし、remote mainとの全40桁一致を確認した。
既存workflowで全13必須検証を通す。SDK26 NativeとSDK27配布Runnerが、
同じ36表現・96ページの本番Strict全文比較を含むSwift全検査を実行する。
旧239.1の同一fixtureと固定oracleは、変更していない独立生成器で両SDKのNative126にて
既に成功している。不要な別dispatch・UI構成変更は追加しない。
状態確認は120秒間隔、新しい完了jobだけ原ログを読む。失敗後も取消しない。
公開・匿名hash照合・AltStore実機・利用者の3PDFの成功はこの時点で未確認。


## 2026-10-14 Actions前の新規差分レビュー29

新規GPT-6.1 Sol／Highが読取専用でCODE差分を確認した。
初回200,974 bytes SHA256 c0f4f107359a779f77e7f2afc8dc4a3a7371684a6116a90a3d6d326f9107b571。
最終204,774 bytes SHA256 17f2b8ca717555bfcc45cf2219968c53fafdb8f15fba3157641edbd09141ced4。
両方Blockingなし。旧Strict／復旧専用入口・capture未昇格・限定候補・上限拒否・
保存受入・ビルド登録・既存対照の移動を確認した。
修正差分はRecoveryTestsの最新版assert7件とSpecialScheduleTestsの3-ES位置だけ。
旧版・再試行可否・行事4・8行・17件・certified拒否・保存全文・9行拒否は維持した。
主担当がfixtureの文字位置と各assertを確認し、ローカル再検証を開始した。
レビューの成功はビルド・PDF品質・実機の成功を意味しない。
この確認をfeatureコードpushの自動Actions開始前のレビューとして使う。
次のActions開始には別の新規agentを使用する。


## 2026-10-14 ローカルSwift初回の完了と追加の架空入力位置不一致

初回は487件、8assertion失敗、64.254秒（準備・ビルド含む369.7秒）。
7件は直前に保存した最新Parser版の固定値31／28と32／29の不一致。
残る1件は新しい8行・非固定17件対照の期待クラス位置。
fixtureの第3ページは3-CN x200、3-ES x440、3-IT x680で、448／452の文字変更は
3-ESを3-XXへ変える。実測3-XXは存在し3-ITも存在するため、3-IT不在のassertionが失敗した。
8行の全文、17件、保存・再読込、9行拒否は通過。製品の採否を変更して対処しない。
対処は同じ入力位置が表す3-ES不在へ直し、旧版再試行契約の最新版だけ32／29へ更新する。
旧版番号・再試行可否・行数上限・原文全文・保存の期待を維持する。
失敗を保存後、Parser更新記録と実fixture座標・各assertionを照合した。
次の試行前に文書pushし、元CODEレビューの修正差分にも追加する。


## 2026-10-14 ローカルSwift初回：Parser版の固定値検査が旧版のまま

対象は239.1復元の未コミットCODE（初回差分SHA256 c0f4f107359a779f77e7f2afc8dc4a3a7371684a6116a90a3d6d326f9107b571）。
所有Docker Swift6.1.2 Linux、SDK/PDFKitなし。RecoveryTestsの旧更新契約5ケースで、
新しいParser32／29に対し最新値31／28を要求する7assertionが失敗した。
旧SHA／旧版の再試行可否のassertionは通過し、Strict239の年度・空欄対照も成功。
テストを除外せず、最後まで実行を継続する。Actionsはまだ開始していない。
最終件数は完了後に記録する。
対処を決める前に観測を保存した。過去のParser更新記録と当該5ケースを照合する。


## 2026-10-14 239.1 Strict復元の実装・ローカル検証

利用者が全Strict差分を戻す方針を承認。通常・試験・返却の既定Reader／Parserを
固定239.1のPDF239経路へ切り替え、追加の表示・所属検査を復旧専用入口へ分離した。
旧13ソースは型名と固定失敗番号を逆変換すると元blobと全bytes一致した。
通常Parser32・試験／返却29で同じ内容の旧失敗を再解析し、行事4・XLSX6は維持。
現在機能の説明noticesだけは旧版の未実装説明を返さず、採否・授業値を変えない。
Strict成功のcaptureはcompleteにせず、ON時だけ復旧Readerで独立して再取得する。
R420／R408のみ旧unreadableを復旧候補にし、復旧Readerの文書不正・上限・中止をOCRで回避しない。

編集前にAGENTS、開発方針、ロードマップ、テスト保守・一覧を読み、
`test_catalog.py search PDFKitReader`とRecoveryPolicyの対応・既存テストを検索した。
UI失敗索引をnotification／background／NativeOCR／27で検索し、U75・U74・U73等の
最新観測と393の検証記録を再確認。製品UI・UI操作・SDK・workflowの変更はしない。
既存の保存・再起動・失敗保持ケースは処理経路が共通で十分なため期待値を変えない。
追加判定のReader／Parser対照だけを復旧専用入口へ移し、入力・期待値・検査条件は維持。
Strict本番入口の36表現・96ページの全文比較はそのまま残し、旧8行・非固定17件・保存、
旧年度・空欄・座標・日付・時刻、capture未昇格、候補限定と旧失敗再試行の対照を追加。

ローカルPython：187件、予定skip7、失敗0、24.799秒。
所有する公式Swift6.1.2 UbuntuコンテナでMaterial compilation 25.1秒、execution0.2秒。
commit／rollback／reload／failure／isolation／recovery／corruption、架空HTTPの
streaming／conditional request／304／変更／失敗／上限が成功。
前回のTLS clone失敗を読んでから、継承proxyとホストCAをread-onlyで渡して再開した。
TLS検証は有効のままで、依存取得は成功。前回中断は利用者の方針説明要求による
所有ローカル処理停止であり、テスト失敗やActions取消ではない。
Swift package／Apple PDFKit／全13チェック／公開はこの記録時点で未完了。
学校原本の再取得・直接テスト・外部送信・artifact・cache保存はない。
実際の3PDFの成功とAltStore実機更新は未確認で、CIから実機成功を推定しない。


編集中の239.1復元候補を、所有するswift:6.1.2-noble Dockerで検証した。
Python187件は25.860秒・予定skip7・失敗0。
SwiftはZIPFoundationのcloneでserver certificate verification failed（CAfile:none）となり、
テスト開始前に停止した。アプリのテスト失敗やSwiftコンパイル失敗として集計しない。
Dockerは--rm、コピーとコンパイルは所有する一時領域内で、原本PDFは使っていない。
実行ログを先に保存し、証明書・Dockerの既存記録と環境を照合してから再試行する。
TLS検証は無効にしない。製品コードをこの依存取得エラーの対処として変更しない。

## 2026-10-14 239.1から393.1に残るStrict差分の再確認

比較元bfc599fd5a552ced0c140497c703199547c30fd4、比較先8fdaac45467086c29115f95c04977fbc829d0fc5。
[現在版のStrict差分](strict-pdf-diff-239-393.md)へ21本体ファイルの全diffと追加共通判定2箇所を保存した。
全diffは172,379 bytes、SHA-256 e2bf1483208608db3267c66b49389a0f87f44934e4928b889e8bcda1e6201c1b。
所有する一時Git領域へのapply後、21ファイルすべてが配布ソースblobと全bytes一致した。
一時領域は削除済み。これは差分資料の完全性であり、実PDF復旧の実測ではない。

通常／試験／返却の現在Parserのguardも旧版とのdiffで再確認した。
背景以外にも表示範囲、描画状態、年度marker、空欄の役割位置、ラベルprefix、並記、
試験／返却の8→3行制限、固定クラス集合、返却日付昇順、単独時限の時間重複拒否等が残る。
239→380の旧監査には、その後限定修正したTr1／2やNormal単要素配列等の記述もあるため、
旧監査を現在版の条件表と混同しない。今回の3拒否より後の実資料の通過は未確認。
独立3設計36表現96ページの成功を、残存する全条件の互換性合格へ代用しない。
これらの個別比較と判断は未実装方針へ追加した。製品コード・テスト・Actionsは変更していない。

## 2026-10-14 393.1公開後の実機報告：通常R265・試験R267・返却R270

利用者が通常P12／R265、試験P23／R267、試験返却P12／R270と報告した。
原PDFが239.1から不変、AI／OCR OFFという既報は保持する。
今回の報告には追加の版番号・ページ番号・資料本文は含まれない。
直前に公開した393.1のsource8fdaac4と主作業7046f3dのコードは一致する。
枝番号が分かれたことは診断の進展であり、3PDFの復旧成功ではない。

現時点では各guardのどの入力条件に当たったかは未特定。
対処案を決める前に、描画順・path・文字範囲・背景色の集約とP23への伝播を読む。
通常のR265を文字描画後だけ、試験のR267を実際の色差不足だけと断定しない。
原本の取得・再ダウンロード・直接テストは行わない。

コードを確認した結果：PDFPathReader.swift:262のR265はtextSeen／stroke／thinRuleの複合guard。
textSeenはTj等のcallbackでtrueとなり、先行文字の位置や空文字かを区別しない。
同:267のR270はpaths.count == 1の要求。重ならない複数矩形も区別せず拒否する。
同:405〜420のR267の補助判定は、全背景を一つの明度区間へまとめ、白面も常に含める。
そのため、離れた暗いセルの背景を別セルの文字へ適用する過剰拒否が起こり得る。
R267はoverprint不明／有効や色の取得不能も含み、報告番号だけで色差不足とは断定できない。
同:424〜427のmode2はfillとstroke両方のcontrastを要求する。
一方、PDFContentVisibility.swift:87は白塗り＋可視な輪郭を許可する既存規則であり、
背景なしの対照はVisibility.swift:53〜69にあるが、背景との組合せは新対照に入っていなかった。
239.1の旧Readerは幅広い塗りを無視し、ページ全体の色差4.5の判定は存在しない。

次の案は[未実装方針](strict-pdf-regression-plan.md)へ保存した。
描画対象の位置と順序の対応、実際の背景ごとの色差、非重複矩形の一括塗りを優先する。
原文の抽出方式は維持し、直接取得文字をAI／OCRで置き換えない。
R265の各条件も区別し、今回の実資料のどの条件かを未確定のまま勝手に決めない。
これらは静的な実装上の問題と修正候補であり、実資料の正しい復旧を実測した結果ではない。
今回は文書のみ変更し、コード編集・新しいActions・配布は行っていない。

## 2026-10-14 文字より先の背景対応を393.1へ公開

source `8fdaac45467086c29115f95c04977fbc829d0fc5` の[全体393・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38436832427)で、
同じコミット・実行・試行の全13必須チェックと公開が成功した。
[0.1.393（393.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.393-build.393.1)は通常Release・Latestで、固定AltStore Sourceも更新した。
配布ソースと主作業のコード差分はゼロ。公開後の文書更新は主作業ブランチだけへpushする。

全文字より先に描かれた単一の不透明な背景矩形を、文字を隠す後塗りと区別した。
背景と後続の文字・罫線等の色差を確認し、同色・低コントラスト・透明・後塗りは拒否する。
先行する罫線の消去、複合path、未知／有効overprintも許可しない。
R126の複合条件をR263〜R271へ分け、R126を四隅の条件へ限定した。
通常Parser31・試験／返却28へ更新し、同じ原本の旧失敗を再解析する。
AI／OCR・エラーUI・正式保存・UIテスト・Runner・配布ゲートは変更していない。

配布前SDK26のNativeは555件（予定skip1・失敗0）、115.004秒。
配布ビルドのSDK27再検査も555件（予定skip1・失敗0）、86.808秒。
別のNative126ではSDK26.6／27.0の両方で555件（予定skip1・失敗0）。
旧239.1と修正版の全文比較は、独立した3設計・36表現・96ページで両SDKとも成功した。
Python187件（予定skip7）と通常UI4ジョブ・手動訂正6ジョブも成功した。
通知・27の実VoiceOver・追加文字サイズ・公開前のファイル選択UIも確認した。
既存UIの下位障害や警告の恒常的解消を、この一回の成功から断定しない。

認証なしで4添付を取得し、GitHubのdigestと実ファイルのSHA-256を全件照合した。
IPAは16,898,406 bytes、SHA-256は `7c627f4992915135dbc30c1a2c14c3b46458c8c90a4b1d3415b54bd1b09e3345`。
IPA内のsource・版393.1・最小OS26・iPhone SDK27.0とrelease.jsonの一致を確認した。
固定AltStore SourceはRelease添付とバイト一致。所有した確認用ダウンロードは削除した。
公開ジョブの所有ビルド領域の回収も成功し、Actionsの取消・artifact・cacheは使っていない。

392.1で利用者の3PDFにP12／R126が残った事実は保持する。
今回の背景条件が実資料の原因だったか、393.1で3種類を解析できるかは実機未確認。
AltStoreでの実機更新とOCR／モデル品質も別の未確認事項である。
更新後は各資料の「解析する」で確認し、失敗時は種類・P／R番号・ページだけを照合する。
学校原本・本文・画像・全文診断は取得していない。

## 2026-10-14 Native126の両SDK比較成功と配布前全検査開始

配布予定source8fdaac45467086c29115f95c04977fbc829d0fc5。
[開発126・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38435717614)の4ジョブ全成功。
SDK26.6は555件・予定skip1・失敗0、126.571秒。SDK27.0も555件・予定skip1・失敗0、94.578秒。
Native124の5assert失敗は元のR265／R267の拒否期待を維持して、入力の区切りと重複配置だけを修正した。
後塗り3モード、同色・低contrast・先行構造消去・複合fill・overprintの元対照が成立した。
36表現96ページ／3独立設計を通す文書全体oracleは旧239.1と修正版で両SDKとも全成功。
SDK26の旧版比較2.729秒・修正版2.962秒、SDK27は旧版2.331秒・修正版3.018秒。
取得文字／位置／順序／クラス・曜日／日付・時限・科目・教員・教室と文書全体の授業数を確認した。
学校原本の読み取り・復旧率・モデル品質の評価ではない。実資料3PDFはまだこの版で未確認。

同一sourceのpush125もPython187件（予定skip7）62.093秒・portable Swift482件60.963秒で全成功。
Native126のPython187件（予定skip7）73.707秒、portable482件47.216秒も成功。
新規レビュー26をfixture修正push前、27をNative126手動実行前、28をmain全検査前に使用し、
各CODE差分に確定blockerなし。新しいUI変更、SDK変更、期待値注入・条件緩和はない。
mainとの差分SHA1921ead00661f09d71dccc73fe935406873722b7e53f8c2bcbf9b9fd1c156d8fを保持し、
main8219fa5から8fdaac4へlease付き／forceなしで更新した。同一sourceの全13検査と公開を待つ。
Actionsは取消せず2分間隔で監視し、未実行／未完了を合格へ数えない。

## 2026-10-14 Native124の拒否対照が狙った箇所に届かない

[source4b2465f・開発124・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38432130056)。
SDK26.6のjob115416737850とSDK27.0のjob115416737884で、各555件・予定skip1・5assert失敗。
失敗は新規2ケースのみ。通常・試験・返却の36表現96ページを通す文書全体oracleは
239.1と修正版の両方で両SDKとも成功した。その他の拒否対照は失敗0。
SDK26の旧版比較2.470秒／修正版比較2.866秒、SDK27は2.553秒／3.133秒。
全体Nativeは26で118.912秒、27で124.109秒だが、5assert失敗のため全検査合格ではない。
同じ実行のPython187件（予定skip7）73.250秒、portable Swift482件73.245秒は成功。
前のpush123もPython187件（予定skip7）75.530秒・portable482件68.307秒で完了成功した。

失敗箇所を先に保存し、両ジョブの完了ログを取得してソースと照合した。
Visibility.swift:233の後塗りケースは通常Readerの3モードでR190となり、期待のR265に未到達。
textがETで終わりbackgroundがqで始まるのに空白を挟まず、ETqという不正な命令になる。
同:271の2入力は試験用ReaderでR106となり、期待R265／R267に未到達。
2つの文字列を同じ位置へ描いていたため、PDFKitの選択範囲の確認が先に拒否した。
製品の採用やStrictの条件を緩める不具合ではなく、新対照の入力構成の誤りとして扱う。
期待をR190／R106へ変えて通さず、命令を区切り、後続文字を重ならない位置へ置いて
本来のR265／R267の拒否とcapture未完了を確認する。文書全体oracleと製品コードは変更しない。
同じ不正入力を再実行しない。Native124は取消しなしで全ジョブの終端を確認し、mainは未更新。
今回の文書比較の成功を実3PDFの復旧率やOCR／モデル品質の合格とは扱わない。

Native124の入力修正はテスト1ファイルに限定する。ETとqの間に空白を入れ、
後続ABの座標を初回と別のy310へ置く。公開原本や文書全体の固定oracleから値を取らない。
背景後の低コントラスト文字は未被覆whiteでも読めない対照となり、
既存のwhiteを含むglobal intervalのR267を検査する。R265／R267とcapture未完了の期待は維持。
製品CODEは4b2465fと完全一致。新規review26へCODE差分のみを渡してからpushする。

## 2026-10-14 明示falseへのoverprint復元の追加修正（Native実行前）

新規レビュー22で、同一状態のOP／op true→falseがq／Qなしでは戻らず、
実効overprintが無効な背景までR271で拒否する過剰拒否を指摘された。
初期false・q／Q復元だけの対照では、この遷移を確認していなかった。
指摘を実コードと照合し、両チャネルが明示的な有効Boolean falseの場合だけ状態を解除した。
片側falseでは他側の有効／未知状態を消さず、q／Q復元と背景なしの既存処理を維持する。
同じ架空文字・罫線の対照を背景前・背景後文字前・背景後罫線前に追加した。
fixture helperの追加ExtGState引数は空が既定で、従来生成PDFのbytesを変えない。
修正後の全CODE差分SHAはd3ed221bdf17b1e733aecd5a9e7a40c7aeeb5f07c85ed4e5441e977cb097fc2e。
別の新規レビュー23へ渡し、指摘が未解決のままNativeやmainの配布を開始しない。

既に開始した[開発122](https://github.com/n624-dev/takupoke-ios/actions/runs/38430922640)は
source49841fd・試行1。Python187件（予定skip7）は58.880秒で成功、portable Swiftは実行中。
Nativeはpush実行の構成で予定skip。これはNative成功として扱わない。
Actionsを取消せず残りも確認し、次のソースの実行と混ぜない。
今回の修正前後のいずれも実機のR126原因特定や復旧率を示す結果ではない。

## 2026-10-14 文字より先の背景とR126の条件分離（公開前）

原資料の不変・392.1への更新後にもP12／R126という報告を基に、239.1の
幅広い塗りの扱いと現行の全原文字との重なり拒否を実コードで比較した。
全文字より前・単一矩形・塗りのみ・原文字範囲ありの背景へ限定し、
同色／低コントラスト・後塗り・薄線・不明な透明度／clipは拒否する。
背景外の白面も色の比較範囲へ含め、別セルの暗い背景を参照して明るい文字を許可しない。
固定番号の条件対応とParser31／28は互換性修正文書へ記録した。

Actions前の新規GPT-6.1 Sol／HighのCODE差分レビュー18で、背景が先行罫線を消す穴と
背景同色の後続罫線を採用する穴を指摘された。R268／R269で拒否し、両Readerの対照を追加した。
新規レビュー19で、複数subpathの偶奇相殺／逆向きwindingが背景色の根拠にならない穴を指摘された。
単一pathの矩形へ限定するR270と対照を追加した。いずれもCI実行前の指摘であり、
原資料の原因を特定した結果ではない。修正後は別の新規レビュー20へ渡した。

対象検索はPDFPathReader.swift／PDFContentVisibility.swift／strict_pdf_compatibility_fixtures.py。
Strict・復旧・試験／返却の既存対照は保持し、既存の文書全体oracleへ背景表現を追加した。
Linuxで所有する一時領域に生成した架空PDFは36表現・96ページ、独立した文書設計は3つ。
原本の取得・本文／名前のコピーはない。所有PDF・フォントは終了時に削除した。
Python187件・予定skip7は編集途中の検査で成功（22.973秒）。
公式Swift6.1.2の所有Dockerでは最初にpython不在でテスト開始前に停止したため、
pythonとzlib／SQLite開発ファイルを導入した。Foundation側482件・失敗0（62.892秒）が成功。
準備・依存取得・ビルド込み331.7秒。PDFKit条件部分はLinuxでは未実行でApple検証を待つ。
テスト一覧348ファイルと枝番号一覧は再生成する。実資料の解消・モデル品質は未評価。

最終作業ツリーのPython187件は予定skip7・失敗0（23.750秒）。

新規レビュー20では主要差分のblockerなし。任意指摘のoverprintについては、
単色プローブが合成状態を含まないため、新しく許可する背景と後続の描画だけを
有効／未知のOP・opでは拒否するR271を追加した。q／Qで元状態へ復元し、明示falseは保持する。
背景なしの既存読取へ追加拒否は入れず、OPMだけでは有効化されない。
q／Q復元・背景後の有効化・true／unknown拒否・false許可のNative対照を追加し、
最終差分は別の新規レビュー21へ渡した。枝一覧271箇所とテスト一覧348ファイルの確認、
枝一覧のPython2件（0.015秒）が成功した。Apple実行はまだ開始していない。

新規レビュー21はCODE差分SHA29002be2f284c32122423450c3fa7c0896f6c4df09f136e5a25ba0722f3e5afdで
確定blockerなし。DefaultGrayの初期解決候補は、主担当がPDFPathReader.readのscan直前の
fill／stroke applyDefaultとq／Qのcolors保存復元を確認した。初期色も解決する既存経路があり、
明示色操作時しか解決しないとの候補説明とは一致しないため、その理由でコードを追加変更しない。
最終CODE artifactとのコミット差分のSHA一致と、コミット内の空白検査を確認して開発CIへ進む。
配布前UIの索引はU69〜U75と392の確認範囲を読み、検索語はsettings／VoiceOver／通知／ACK／完了Button。
今回のUI／Runner差分はゼロで、392と同じ実操作・元条件を維持する。
索引の個別成功を恒常的解消と扱わず、新規失敗があれば次の試行前に原ログと比較する。

## 2026-10-14 392.1への更新後もP12／R126が継続

利用者が直前の配布版への更新後にもP12／R126と報告し、更新後の解析であることを再確認した。
通常・試験・返却の3PDFは以前から不変で、従来のAI／OCR OFFの報告を保持する。
古い表示・更新前の実行・原PDF変更を原因と扱わない。
配布source8219fa5、全体392・38408608816・試行1の全13成功と匿名IPA照合は完了済みだが、
その成功は実資料の復旧を証明していない。今回の限定修正では実機の問題は解消していない。
R126はまだ複数の条件をまとめた番号であり、残った実条件は未特定。
次の案を決める前に旧239.1と現在の該当Reader／文字範囲／描画順／拒否対照を照合する。
学校原本・本文・画像を取り込まず、元資料の再ダウンロードも行わない。

## 2026-10-13 R126修正とエラー表示の公開・匿名照合完了

[0.1.392（392.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.392-build.392.1)を通常Release・Latestとして公開した。
配布sourceは`8219fa5d85bca04ef20f2c8fd56fbe2c63e54a7e`。
[全体392・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38408608816)の同一source・同一試行で全13必須チェックが成功。
全12事前検査成功後に配布Runnerが開始し、公開前の同一run／attempt／commit照合も成功した。

修正点は次のとおり。

- R126：閉じた軸平行の塗り矩形について、全原文字との非重複を確認した装飾を
  罫線の太さだけで拒否しない。幅広／小さい装飾は罫線へ転用しない。
  元文字範囲不足・遮蔽・未知構造・色／透明度・上限の拒否は維持。
- 通常30・試験／返却27へParser版を更新し、同じSHAの旧失敗を再解析する。
  行事Parser4・XLSX6・Strict優先・OFF経路・AI採用条件は変更していない。
- エラー説明・前回正常結果保持の説明と、P／R／ページを別の標準UI要素へ分けた。
  改行による固定配置や内部分類名を表示せず、stage／cell／branchの保存と旧エラー復元は維持。
- テストのみ：標準コード欄の完全AXラベルに対応。実ACKの相対接触、
  現在の一意な完了Button、generic tapのindexed取得と、設定／VoiceOverの別Runnerを検証。
  元の実操作・入力全文・個別ACK・背景・再起動・保存・読み上げ・全選択照合は省かない。

Python187件・失敗0。Native SDK26の551件は予定skip1・失敗0（129.383秒）。
配布RunnerのSDK27ホストでも551件・予定skip1・失敗0（91.170秒）。
独立した3設計・元9PDFと非重複装飾18派生、27表現・72ページの全Parserが同じ全文正解と一致。
これは27個の独立した実資料やOCR復旧成功数ではない。既存の拒否対照を維持した範囲の検証である。
通常26／27のA・B、手動訂正全6ジョブ、通知、実VoiceOver27の18移動・3項目、
追加文字サイズ各3条件、実ピッカー3ケース（450.997秒）をすべて確認した。
同じ入力条件のU75は今回26 Aで通過し、過去の失敗を消さず恒常的原因は未確定とする。
全監視対象は取消しなしで終端まで確認し、386〜391の失敗を392の成功へ合算していない。

iPhone Release buildは329.4秒で成功。IPAのSDKはiphoneos27.0、最低OS26.0。
公開・所有build出力の削除stepも成功し、保存用artifact・Actionsキャッシュは使用していない。
認証ヘッダーなしで4添付を取得し、GitHub digest・release.json・IPA内source／版／SDK、
ReleaseのLatest／非draft／非prereleaseと、固定AltStore Sourceのbyte一致を確認した。

| 添付 | bytes | SHA-256 |
| --- | ---: | --- |
| altstore-source.json | 2,498 | `59f298f1d47f009a59b829bb03c518a73a190790e2291b09c50eecbdde4ca0d6` |
| icon.png | 130,461 | `7ed41c1462f9bd46427b11e1045caddd95c10bea459a5984298c60776ab6177f` |
| release.json | 709 | `1a87aa29cef1a7f0d40a530560bade406f662cffc54d8d72355e6f25aa4cc79a` |
| takupoke.ipa | 16,893,931 | `111d2bf21d0a7b789a845c197ea47df073ae470cce280b1b49628b4a9726893c` |

照合用の所有download領域は削除済み。古い公開dev-ios-37811661856-1-22c8ee2b5fa5は保持した。
実機導入・AltStoreからの更新と、利用者の変更されていない3PDFの解析成功は未評価。
原本・本文・画像を取り込まず、全CI成功や架空27表現を実資料の復旧率やモデル品質へ加算しない。
更新後の実機で各資料の「解析する」を確認し、失敗時は種類・P／R・ページだけで照合する。
mainは配布sourceへ固定し、公開後の記録更新は文書だけの開発branchへpushする。

## 2026-10-13 全体392の全12事前検査が成功

凍結8219fa5・38408608816・試行1の配布検査、Native、通常26／27 A・B、
手動26／27の各3ケース、計12事前検査がすべて成功した。
26 Aは元14件1413.250秒＋通知82.454秒。U75と同じ行・SDK・tap・10秒条件で成立した。
旧391の失敗を消さず、一回の通過を恒常的解消の証明にしない。
26 Bは元11件（予定VoiceOver skip1）・通知179.701秒・追加3サイズも成功。

26の手動は原本変更423.365秒、単項目794.103秒、3項目543.430秒で成功した。
U71候補は実26で全3項目の一回接触・個別ACK・4項目拒否と前回正常結果保持を確認した。
27も同じ全3ケースを通過。未評価だった26を今回確認した範囲であり、一般的原因は未確定。
配布ジョブjob115376640973が全12成功後に開始した。ビルド／公開／匿名照合はまだ未確認。
学校原本を取得せず、実際の3PDFの実機復旧やOCR品質をこの成功から断定しない。

## 2026-10-13 U75の原ログで失敗段階を訂正

通知Runnerの全文と凍結ea8401dの行94を照合し、初報のfixture-readyという推測を訂正した。
初回一回のcold起動・fixture-ready・Homeは成立。設定tabの実接触・選択・navも成立した。
通知Buttonの待機・行とlabelのframe取得後、実label中心(48,603.5)へ一回のtapを実行。
直後のscreen("通知")は10秒内にnavが成立せず、失敗階層も設定画面のままだった。
ApplicationChecks.swift:94は共通screen関数であり、launchReadyの待機ではない。
許可要求と新しい配信には未到達。起動再試行や権限経路の不具合と同一視しない。

U30／U63の実入力未反映、U06の照会失敗、U32／U35の許可要求、
U40／U41／U49／U59／U65の起動失敗と当時の操作を読み、停止段階を分けた。
現在のopenNotificationSettingsは今回のR126とRunner分割で差分ゼロ。
既に開始済み392のAも同じ通知行・SDK・接触・10秒条件なので、その結果を先に確認する。
新しい期限延長・接触点変更・許可注入を先回りして重ねない。

392の27 Bは元11ケースを6＋1＋3＋1に分割して各一回成功。
VoiceOverは56.351秒で元の実読み上げを確認し、通知157.770秒・追加サイズ3条件も成功。
4回Switch／UIと保存値・二回再起動の確認を維持した。Runner分割の一回の通過で、
U74の共通原因や恒常的解消・時間短縮を断定しない。26と公開はまだ未評価。

## 2026-10-13 旧391・通常26 Aの後続通知で追加失敗を観測

sourceea8401d・[全体391・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38400839141)は
取消しなしでfailureの終端まで確認。job115332787120の通常14件は1573.521秒・失敗0、
その後の通知1件は109.373秒・失敗1。ApplicationChecks.swift:94でXCTAssertTrueが失敗した。
先にU75へ観測を保存し、通知操作の到達範囲・旧起動失敗を全文とコードで照合する。
391の公開は依存skip。今回も学校原本や本文を取得していない。
既に走っている392のA経路は今回のRunner分割差分ゼロ。結果を確認し、待機延長や
起動の再送で救済しない。392の27 Aは元14件1777.415秒＋通知76.800秒で成功し、
27 B・手動27の全3ケースも成功。26の全結果と公開は別途確認する。

## 2026-10-13 全体392と開発121の実行記録

凍結source `8219fa5d85bca04ef20f2c8fd56fbe2c63e54a7e`の
[全体392・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38408608816)を監視中。
[開発121](https://github.com/n624-dev/takupoke-ios/actions/runs/38408301971)は成功した。
Python187件・失敗0（57.273秒）、portable482件・失敗0（74.845秒）。
任意Nativeの未選択skipは実UIや公開の合格へ代用しない。

全体392の配布検査もPython187件・失敗0（108.275秒）。
Native551件・予定skip1・失敗0（129.383秒）、手動3項目27は689.572秒で成功。
通常UI4ジョブ・残る手動訂正・公開は同じsourceでの実結果を別途確認する。
学校原本を取得せず、既存の元ケース・遮蔽拒否・全体の正式保存条件を維持している。
旧391はBのU74失敗を保持し、26 Aの残りも取消さず確認する。公開は385のまま。

## 2026-10-13 Runner分割の凍結sourceをmainへ送る前の独立確認

source `8219fa5d85bca04ef20f2c8fd56fbe2c63e54a7e`をmainへ送った。
別の新規GPT-6.1 Sol／Highが同じCODE4ファイルの固定差分
`a84b096489063daeb4a2b32edf5a506eeed8f884255482e751f6aa10d5f4e7aa`を確認し、
欠落・重複・期待値緩和・対象外変更の具体的ブロッカーはなかった。
主担当がbyte差分とdiff-treeを再照合し、非force・旧main leaseで更新した。
同じsourceの新しい全13必須検査と公開を確認する。個別成功を全体へ流用しない。
391の残り26 Aも取消せず監視する。現在の公開は385のままである。

## 2026-10-13 Runner分割候補のローカル検査と開発開始前レビュー

コード差分はmanifest、実shell、既存manifestテストとshell doublesの4ファイルだけ。
新しいshell testはinput-delivery元2ケースの独立実行と、それぞれ失敗した区間で
再試行なしに終了することを検証する。製品とSwiftケース本文は編集していない。
Aは従来2区間、Bは5区間、全選択・区間・追加文字サイズの実件数照合は維持する。
Linuxの全Python187件・予定環境skip7・失敗0（24.246秒）、catalog348登録、shell構文、
差分検査は成功した。分割の失敗・欠落・重複は拒否し、実入力の改善はまだ未評価。

新規GPT-6.1 Sol／Highが固定CODE4ファイル差分
`a84b096489063daeb4a2b32edf5a506eeed8f884255482e751f6aa10d5f4e7aa`を確認。
検査弱体化・意図外の製品変更・結果の救済・区間欠落の具体的ブロッカーはなかった。
因果・実改善は保証されない。主担当も固定差分との一致を確認し、開発pushへ進む。
mainへ進む前は別の新規担当で同じコード差分を確認する。

## 2026-10-13 U74全文照合とRunner分割の限定比較

391 Bの全文、Settings／VoiceOver／launchReady／Switch helperと当時のコード、
U43／U44／U45／U47〜U52／U55／U64／U66を照合した。
実0→1→0→1後、terminate／cold起動したpid41698の4回目1→0だけ45秒後も双方1。
実画像でもONのまま。観測frameと子control相対の0.1秒接触は以前と同じで、
query再構築済み。U43／U52／U55の再発を別条件と言い換えない。
VoiceOverはenable1・見出しへの実0.1秒接触後、発話観測0、最初の移動Code3・完了0。
旧U66の方式が再発。後処理のAXとsetter記録は取得不能で、setter不在は証明していない。
設定の製品Bindingと生成時診断を再読し、値注入や製品setter変更の根拠は得られていない。

次は操作点・接触時間・SDK・製品を変えず、長い通常Runnerから設定とVoiceOverを
それぞれ一回だけ別Runnerへ切り出す比較に限定する。同じ所有Simulatorと同じビルドを使う。
他の元ケースは設定の前後へ分け、元のケース名順を保つ。Aには区間を増やさない。
4回のSwitch／二度の保存・再起動、実VoiceOver移動最大60回と3項目読み上げ、
元のcase・通知・追加文字サイズ・各区間と全選択の厳密な完了照合を維持する。
失敗した区間を再試行しない。ケース途中の端末／Runner切替や状態の再注入も行わない。

U45は別Runnerと新しい端末へ移してもVoiceOver失敗だったため、端末分離を繰り返さない。
当時は見出し接触・実発話観測を導入する前であり、今回の比較は現在の操作を固定して
Runnerの継続状態だけを区切る。解消や最善を先に保証しない。設定case内部の再起動が
原因なら分割でも残り得る。元のケースはそれを失敗として検出する。
同じinput-deliveryの2ケースも別Runnerへ分かれるよう共通manifestで制御し、
小さい成功を包括検査の代用にしない。新しい合成入力や期待値の変更は加えない。

WebでAppleのXCUIVoiceOverService、Xcode27 release notes、Device HubとForumsを再確認した。
今回のCode3／再起動後Switchを解消すると明記された修正は見つかっていない。
他のタブ識別や多指入力の報告から同一原因を断定せず、SDKの往復もしない。
参照：[VoiceOver API](https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice)、
[Xcode27](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes)、
[Device Hub](https://developer.apple.com/videos/play/wwdc2026/260/)。
対応一覧はui_test_manifest.py／test-app-ui.sh、索引はRunner／新規端末／Switch／VoiceOverで検索。
現行完了照合・実shell doublesを更新して分割／重複・欠落・区間失敗を検証する。

旧389は取消しなしでfailureまで全結果確認。26 Bは931.266秒＋通知223.934秒と追加3サイズ成功、
26 Aは1526.068秒＋通知132.922秒成功。単項目27のU72失敗と依存skipは成功にしない。
旧390もfailureまで全結果確認。26 Aは1741.580秒＋通知68.519秒成功。
BのU73失敗で26 B／手動26／公開は未実行。391の原本変更27は224.046秒で成功した。
手動26のU71改善は依存skipのためまだ評価していない。最新公開は385のまま。

## 2026-10-13 全体391・通常27 Bで既往の2症状が再発

ea8401d420606680e8d296277600c2928b7aa002・[38400839141・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38400839141)、
job115308282486は元11件・失敗2・1234.173秒。
Settings.swift:36で実AI／OCR操作のUI／保存値未反映、VoiceOverでmoveForwardのCode3。
まずU74へ保存し、各ケースの操作回数・前後のstate・過去の同じ症状と実コードを照合する。
indexed query候補や以前の接触候補から、恒常的解消・同一条件でないことを推測しない。
通知／追加文字サイズ・対応26 Bは成功として数えず、残りも取消さず確認する。
全13未達で391は未公開。今回も学校原本・本文・画像を取得していない。

## 2026-10-13 一行candidateの全体391と開発120

ea8401d・[全体391・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38400839141)を確認中。
同じsourceの[開発120](https://github.com/n624-dev/takupoke-ios/actions/runs/38400450740)は成功。
Python186件・失敗0（63.221秒）、portable482件・失敗0（72.633秒、準備込み247.9秒）。
未選択Nativeのskipを公開合格へ代用せず、同じsourceの全13を確認する。
旧389の26 A／B、旧390の26 Aも取消さず終了まで確認する。
製品のStrict・error UI・SDKと、検査済みのmanual helperを追加変更しない。

## 2026-10-13 U73一行候補のmain前独立確認

sourceea8401d420606680e8d296277600c2928b7aa002をmainへ送った。
別の新規GPT-6.1 Sol／Highが固定CODE一行差分
17fe56ea61d3e06244cb6d7f5670f1f0a6d1a9c47ee88a93442205ebb839efd1を独立に確認した。
元の探索・待機・全包含・hittable・一回tap・後続検査に弱体化や対象外変更の指摘はなかった。
AX解決方式の効果や複数一致の同一性は実測前に保証しない。主担当が同じ差分を再照合した。
同じsourceの全13を確認し、旧389／390も取消さず全結果を確認する。

旧390の単項目27は527.855秒で元の入力・背景・復帰後の完了／ACK・レビュー・保存・
再起動まで成功。U72の現在要素取得候補が通過した範囲で、恒常的解消は未証明。
通常27 Aも元14件1781.201秒＋通知62.165秒で成功したが、BのU73失敗を相殺しない。
26 B・手動26は依存で未実行。U71の26での効果は新ソースの検証へ持ち越す。

## 2026-10-13 U73一行候補の開発push前確認

LinuxのPython186件は環境skip7・失敗0（20.537秒）、348登録と差分検査も成功。
既存の初期設定と全通常caseの後続screen／保存検査があるため、同型caseを追加しない。
新規GPT-6.1 Sol／HighがCODE一行差分
17fe56ea61d3e06244cb6d7f5670f1f0a6d1a9c47ee88a93442205ebb839efd1を確認し、
検査弱体化・操作省略・値注入・対象外変更のブロッカーはなかった。
複数一致／AX順序変動時の対象同一性は静的レビューだけでは保証できないとの指摘も記録する。
同じselectorの最初の要素を取る候補であり、後続画面を含む元のケースを実行して
検証する。対応場面や改善を実測前に保証せず、製品コードと公開ゲートは固定する。
主担当が同じ差分を再照合して開発検証へ送り、main前は別の新規担当で確認する。

## 2026-10-13 U73の全文照合と一行のquery候補

原ログ、Setup case／Navigation helper全文とc82cd3aの旧case、U05／U09／U10／U53／U70の
詳細と当時のコードを照合した。4資料の見出しは取得済み。初期設定から学校行事へ
移動するButtonの探索中、表示範囲外のため一回scrollした後のframe照会が停止した。
行139はtarget element.frameで、footerのhittableや余白取得ではない。
イベントButtonのframe値はこの区間に出ておらず、既取得frameの省略では対処しない。
このcase・helper・製品は今回のmanual修正と差分ゼロ。U72接触への失敗とは数えない。

候補はgeneric tapのlabel-prefix queryが選ぶ最初の要素について、firstMatchを
element(boundBy:0)へ変える一行だけ。既存section helperでも使用するindexed queryと比較する。
選ぶlabel・要素順・6回の有界scroll・5秒存在待機・全包含・hittable・一回tap、
後続の学校行事／戻る／Next／skip／設定復帰を維持し、固定画面座標を導入しない。
取得不能なframeは失敗のままで、viewport判定を削らずSDKや待機を変更しない。
firstMatchの探索方式との比較候補であり、下位原因や改善をまだ断定しない。
同じ既存caseとgeneric tapを通る全通常ケースで検出するため、同型ケースや
実装文字列だけの新テストを増やさず、両OSの全13チェックで効果を確認する。

## 2026-10-13 全体390・通常27 Bの初期設定が照会失敗

ca32c410dcf55c572b30c7d60512cb09726d0313・[38394647214・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38394647214)、
job115287057618はtestSetupCanBeSkippedAndOffersAllFilesで失敗した。
Navigation.swift:139にUI snapshot timeout。元11件・失敗1・1466.729秒。
まず索引U73へ保存。具体操作・既取得値は原ログとコードの全文を照合するまで断定しない。
通知／追加文字サイズと対応26 Bは今回成功として数えず、残りも取消さず確認する。
全13必須未達で390は未公開。Strictの原本や私的診断を取得していない。

## 2026-10-13 固定sourceの新390と開発119

ca32c41・[全体390・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38394647214)を確認中。
同じsourceの[開発119](https://github.com/n624-dev/takupoke-ios/actions/runs/38394434382)は成功。
Python186件・失敗0（33.133秒）、portable482件・失敗0（70.087秒、準備込み225.6秒）。
Native未選択はskipで、UIや公開の合格とは区別する。

旧389のNative551件・予定skip1・失敗0（116.307秒）、手動3項目27は440.506秒で成功。
3項目の一回の相対接触と個別確認／4項目拒否を通ったが、26のU71解消は未評価。
単項目27のU72により389は公開不可のまま。残りの両通常27と後続26は取消さず確認する。
製品のStrict・R126・エラー表示・取得・保存は固定し、helperの追加変更を重ねない。

## 2026-10-13 U72候補のmain開始前独立レビュー

sourceca32c410dcf55c572b30c7d60512cb09726d0313をmainへ送った。
別の新規GPT-6.1 Sol／Highが固定CODE差分
cb4816dc2e9f84d71b804c6f447e7920cae7b6b91a413e45cf5bacdaaa353ef0を独立に確認した。
存在待機・一意性・実frame／enabled／hittable各一回取得・全包含・一回tapは維持され、
対象外変更・検査弱体化・結果注入・救済的再試行の指摘はなかった。
主担当が同じ差分を再照合して開始。実機やUIの恒常的解消は静的レビューから断定しない。
旧389の残りも取消さず確認し、公開コードをca32c41へ固定して全13を確認する。

## 2026-10-13 U72の旧契約を対応させ、同じ検査を再確認

旧editor契約の添字表記をmatching queryへ、直接hittable文を実enabled／hittableの
元包含guardへ対応させた。現在の一意なButton・一回の属性取得・一回tapを
同じ既存editorケースで検査し、別ケースへの同型検査追加は撤回した。
LinuxのPython186件・環境skip7・失敗0（20.166秒）。最後の一意性のscope確認追加後、
同じproject契約17件・失敗0（0.272秒）も成功。348登録と差分検査も成功。

最初の新規担当は旧契約の残存を指摘し、その版のActionsは開始しなかった。
修正後は別の新規GPT-6.1 Sol／Highが固定CODE差分
cb4816dc2e9f84d71b804c6f447e7920cae7b6b91a413e45cf5bacdaaa353ef0を確認し、
元の存在／包含／enabled／hittable／一回tapの維持と、弱体化・値注入のないことを確認した。
主担当が差分を再照合し、開発検証へ送る。UIの効果・公開はまだ未評価。

## 2026-10-13 U72候補のローカル契約は旧文字列1件で失敗

未コミットのInput.swift／test_manual_ui_project.py候補をLinuxで検査したところ、
Python186件・環境skip7・失敗1（20.760秒）。
test_editor_uses_physical_clear_and_checks_full_replacement:61が
旧navigation.buttons添字表記を要求しており、新しいmatchingクエリで不一致となった。
Actionsはこの候補で未開始。新規の差分担当も同じ旧契約と旧直接hittable文の残存を指摘した。
まず観測を保存し、旧契約の全文を読んでから、同じButton所属／必須hittable検査へ
表記を対応させる。ケースの削除やUI結果の期待値変更は行わない。

## 2026-10-13 U72の全文照合：復帰後の完了ボタンframe再照会

原ログとInput.swift／OneCorrection.swift／Cases.swift全文、c82cd3aの旧Input.swift、
U02／U11／U17／U62／U67／U68の詳細と当時のコードを照合した。
最初の入力と新しい相対ACK接触はvalue1まで成立。実背景state3・復帰4と同じprocessを確認。
再入力のtypeText後、完了ボタンの存在待機とisHittable照会は終わり、
行96のnavigation.frame／done.frameでsnapshot再照会が停止した。
直前のframe値は未記録で、どちらの幾何条件も通過したとは扱わない。
その後の完了tap・二度目のACKへ未到達で、新しいACK接触の失敗とは数えない。

U02はkeyboard内の完了ボタンがhittable=false、今回はnav内の一意IDを探した後の照会停止。
U11は古い入力queryの停止で、現在IDの実要素配列取得を比較済み。
U62／U67／U68の診断や一致照会とは違い、今回のframeは所属確認に必要なので削除しない。
候補は45秒の元存在待機後、nav内の現在の実Button配列を取得し、一意な要素へ束縛する。
同じButtonのframe・enabled・hittableを一回ずつ読み、元の全包含条件を確認して一回tapする。
幾何／hittable・45秒・keyboard非表示・入力全文・確認解除・背景と保存の期待は固定。
取得不能や複数Buttonは引き続き失敗とし、firstMatchの繰返し探索をgeometryに使わない。
これは既存の入力／メニューの実要素取得方式と合わせる小さい候補であり、
AXの下位原因・効果は未確認。製品・SDK・ACK接触と公開ゲートは変更しない。

## 2026-10-13 全体389・iOS27単項目の照会失敗を観測

1b368f5fa6bd0f48b331ba4fdf0d8323b63c807f・[38390616754・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38390616754)、
job115273821054は単項目訂正504.261秒・1件・失敗1。
Input.swift:96でUI queryのsnapshot timeoutが発生した。観測をU72へ先に保存し、
具体操作・新しい接触への到達は原ログとコードを照合して判断する。
待機・SDK・期待値を緩めず、他の結果も取消さず確認する。389は公開不可。

旧388は最後の26 Aも元14件1547.592秒＋通知127.805秒で成功し、全ジョブ完了。
唯一の最終不合格は手動26の第2項目確認U71。公開ジョブは依存でskip、配布していない。
旧386／387／388の全結果を読み、成功を新389へ流用していない。

## 2026-10-13 U71候補の新しい全体389と開発118

1b368f5・[全体389・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38390616754)は確認中。
同じsourceの[開発118](https://github.com/n624-dev/takupoke-ios/actions/runs/38390390550)は成功。
Python186件（60.284秒）、portable482件・失敗0（47.972秒、準備込み145.5秒）。
未選択のNativeはskipで、手動確認操作の効果や配布合格には代用しない。
公開するコードは1b368f5へ固定し、旧388の全結果も取消さず確認する。
旧388の26 B・単項目も成功したが、26の3項目U71は不合格のままである。
同じsource／run／attemptの全13必須成功を確認するまで、新しい公開物は作らない。

## 2026-10-13 U71候補の固定差分を別担当でmain前確認

source1b368f5fa6bd0f48b331ba4fdf0d8323b63c807fをmainへ送った。
main前には別の新規GPT-6.1 Sol／Highが固定CODE差分
ad7a687ec27caeaafed83cf2dae0e3a649e445d1e84aefe9fb884c20bab4dfa2を独立確認した。
座標変換・一回接触・45秒の元待機にブロッカーや弱体化の指摘はなく、実行は主担当が行う。
主担当も同じbyte差分・空白検査・清潔な作業ツリーを再照合した。
ソースを固定して新しい全体検証を確認する。実UIの解消・公開はまだ未完了。
旧388の残りは取消さず確認し、個別成功と新ソースの合格を混ぜない。

## 2026-10-13 U71候補のローカル契約確認と開発push前レビュー

LinuxのPython186件は予定環境skip7・失敗0（20.252秒）。生成／一回接触の契約を確認した。
348登録の一覧整合性と差分空白検査も成功。手動確認の実UIでの効果は未評価。
既存ケースが同じ第2項目の入力・独立確認・保存を検出するため、ケースや期待値を増減しない。
新規GPT-6.1 Sol／Highが固定CODE差分
ad7a687ec27caeaafed83cf2dae0e3a649e445d1e84aefe9fb884c20bab4dfa2を確認し、
値注入・検査弱体化・意図外の変更・不正な座標変換・救済的再試行の指摘はなかった。
主担当が同じ差分を再照合し、開発検証へ送る。main前には別の新規担当で確認する。
製品のStrict・表示・取得・保存とSDK・公開ゲートへの追加差分はない。

## 2026-10-13 U71の限定候補：同じ実Switch中心への子control相対接触

U04／U19／U43／U52／U55／U62／U64の本文、U64の比較60と全体378の詳細、
760304f／917e807の実コード、今回のacknowledge・3項目case全文を照合した。
U62はtap直後の追加AX照会停止で、今回は必須value1待機まで進み、UI／保存がともに0。
U43等の再起動後4回目とも異なり、同じプロセスの第2項目の確認入力が未反映だった。
U19の画面座標0.1秒接触も失敗済みであるため、その条件には戻さない。

候補は現在のmanual専用helperだけで、既存の包含検証済みの実中心を維持し、
app画面からの絶対座標tapを、一意な子Switchに相対した一回0.1秒接触へ変える。
中心の位置・幾何helper・0から1の期待・45秒・個別ACK・最大3項目・4項目拒否、
原本変更／背景復帰／レビュー／保存／再起動の検査を変更しない。
同じanchor／接触方式は通常UIのU64比較で両OSが成功したが、手動確認での効果は未評価。
SDK・製品・R126の条件・fixtureの状態を変更せず、押し直しや値注入で救済しない。
既存の生成／操作契約だけを、一回の実接触と子control相対、固定画面座標の禁止へ更新する。
その変更は実UIでのvalue1・保存の検証の代用にならず、新しい全13必須検査で確認する。

## 2026-10-13 U71の原ログで具体操作を訂正

388・job115263683048の失敗はforeground待機でなく、第2項目の科目確認Switchの
value1待機だった。Input.swift:40はacknowledge関数。最初の索引見出しを訂正した。
11:19:16の実frameは子Switchが63×28、包含・hittable・row value0を確認し、
中心へ一回の画面座標tapを実行。45秒内にも期限後にもvalue0と保存ack=falseのまま。
科目のack Bindingイベントがない。第1項目の教室は同じ方式でONとBindingを実測した。
原文入力・キーボード解除の失敗やPDF解析失敗と混同しない。

検索語はacknowledge／Input.swift／Switch／Binding／value0／iOS26。
関連U04・U19・U43・U52・U55・U62・U64を読み、過去のtap／接触方式・
画面座標／子control相対・再照会の違いを照合する。待機延長や期待値注入では対処しない。

## 2026-10-13 全体388・iOS26の3項目訂正が待機失敗

f6e13a628d0cde9ffa50c1bad42e703225ada8c2・[38382434192・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38382434192)、
job115263683048はtestThreeFieldsRequireEachAcknowledgementAndFourRefusesで失敗。
Input.swift:40のXCTWaiter結果は2、期待は1。ケース321.968秒・1件・失敗1。
まず観測を索引U71へ保存し、原ログ全文・ケース全文・過去の関連失敗と旧コードを
比較してから対処を決める。原因・操作段階は未確定。条件を緩めず、残りを取消さない。

同じ388の27 Aは元14件2052.118秒＋通知77.128秒、27 Bは元11件1385.603秒＋
通知203.769秒＋追加文字サイズ3件が成功。新しいコード欄の完全表示期待も成功した。
手動27の3件、26原本変更も成功したが、26の3項目失敗を相殺しない。
全13必須チェック未達で、配布はまだ385.1のまま。元資料は取得していない。

## 2026-10-13 R126修正版の配布前全体388を開始

f6e13a628d0cde9ffa50c1bad42e703225ada8c2・[全体388・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38382434192)を確認中。
main開始前に、新規GPT-6.1 Sol／Highが固定CODE差分
8e3756b06b775e5355b2f5631ead36f9b11df3185ec048b9aed6660784ed9af6を確認し、
意図外の変更・検査の弱体化の指摘はなかった。開発前の担当は使い回さず、実行も委託していない。
主担当が同じ差分を再照合し、387のU70成功を実測してからmainを進めた。
AX期待一行以外の製品・helper・SDK・待機・公開条件は変更していない。

同じf6e13a6の[開発117](https://github.com/n624-dev/takupoke-ios/actions/runs/38378272395)は成功。
portable482件・失敗0（44.538秒）、Python186件（73.881秒）で、未選択Nativeはskip。
全体388ではPython186件（61.826秒）、Native551件・予定skip1・失敗0（96.334秒）を確認した。
全27文書・72ページは3つの独立設計の表現違いであり、27種類の実資料改善とは数えない。
全UI・公開は未完了で、旧実行の成功を388の必須チェックへ混ぜない。

旧386は最後の26 Bも成功し、追加の不合格はなかった。対応26 A・手動26・公開は
依存関係で未実行となり、実行全体は失敗。取消しも配布もしていない。
旧387の26 Bも終了まで確認する。状態確認は120秒間隔、完了ログは新規分だけを取得する。
34e75の文書転送はCLIの一時的なHTTP401で一度停止し、freshな呼出しで同じSHAを
非強制pushしてリモート一致を確認した。Actionsの失敗・取消しとは別の通信エラーである。

## 2026-10-13 既に開始済み387のUI全結果と限定修正の確認

71cdb45・38374819322の通常27 A（job115220966638）は元14ケース1678.724秒・失敗1。
唯一の失敗は未修正のU69 AX表示期待（96.605秒）。実コード欄は旧386と同じ標準の
「エラーコード、P12 / R126（1ページ目）」で、短い内容表示とコード欄は別に取得できた。
U70のRecoveryClosingは同じ製品・helper・操作・SDKのまま成功し、13ケースは成功した。
必須ボタンの照会や復旧／保持／モデル管理の条件を削らず、AXの恒常的解消は主張しない。
27 Bも元ケース・通知Runner・追加文字サイズまで全15完了が成功。残りの26 Bは取消さず確認する。
この387は未修正期待で公開不可。先に観測を保存し、準備済みf6e13a6のAX期待一行だけを
新しい全体へ送る。新規main前レビューは別担当で完了し、同じ固定差分を再照合する。
他の製品コード・helper・待機・SDKを追加変更しない。

## 2026-10-13 旧386の通常UI失敗全文とAX表示契約の照合

U69の実コードは標準LabeledContentで「エラーコード、P12 / R126（1ページ目）」と読み上げられる。
内容とコードは別要素として存在しており、製品の表示は承認方針どおり。
新しいUI期待だけを、実ラベルの見出し＋コード／ページの完全一致へ訂正する。
値だけを部分一致で通す、コードを省く、製品のアクセシビリティをテストの都合で変えることはしない。
短い内容との分離・内部名の非表示・前回結果保持・件数確認の元検証は維持する。

U70は復旧へ入る前の設定ボタンwaitForExistenceでsnapshot timeout。ケース全文とtap helper、
U05／U17／U62の詳細を読み、今回は製品の新エラー表示へ未到達、helper／操作／SDKも差分ゼロと照合した。
一度の存在再照会停止だけから操作点や余白・設定コードを原因と断定しない。
既に開始済み387の同じcaseを確認し、今回の修正は確定したAX表示期待の一行だけに限定する。
旧386と387の残りも取消さず、追加失敗があれば先に記録する。

## 2026-10-13 旧386の通常27 A追加失敗

7211993・38372705306・試行1、job115213800552は通常27 Aで失敗。
testFileFailuresKeepResultsAndStayInTheirOwnDetailsは80.436秒、コードの実AX labelが
「エラーコード、P12 / R126（1ページ目）」で値だけの期待と不一致（Settings.swift:212、U69）。
同じjobのtestRecoveryClosingKeepsFormalAndModelManagementIsAccessibleも207.575秒で失敗した。
まず観測を保存し、原ログ全文とケース・過去の関連記録を比較する。待機・SDKや条件を緩めない。
残りの386／387は取消さず確認する。配布は全13必須チェック成功まで行わない。

## 2026-10-13 新387のNative対処結果

71cdb45・[全体387・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38374819322)、
job115220966477のNativeは551件・予定skip1・失敗0、129.011秒（準備込み311.7秒）で成功。
元の2失敗対処、全27架空文書と全授業正解、既存の不可視・重なり・不明構造の拒否を含む。
開発38374494337のportable482件・失敗0（73.861秒、準備込み233.3秒）も成功した。
残りの全UI・公開は確認中であり、Nativeの成功を全13／実資料3種類の復旧へ代用しない。
旧386の残りは取消さず確認を続ける。公開sourceは71cdb45に固定し、追加コード変更はしない。

## 2026-10-13 Native対処の固定差分確認と次の全体検証

原文字範囲がない装飾の拒否と新しい色付き対照の限定変更を71cdb458f7d1cc49d3087a1d5244f83114038e45へ確定。
固定CODE差分fdec70a562b526f8d68897a4e661d26d9e0a4c8784a3920e581b8f98f5c218bfを、
開発push前・main push前にそれぞれ新規GPT-6.1 Sol／Highが確認した。使い回し・テスト実行委託なし。
ブロッカーや拒否／原文検証の弱体化の指摘はなく、実行前に同じ差分を再照合した。
開発38374494337と、同一71cdb45の新しいmain全体を確認する。
元386の全27文書正解と重なり拒否は成功したが、単独ReaderとJSONの2失敗を相殺しない。
元386の残りも取消さず、同じsource／実行／試行の全13成功だけで公開する。
branch-catalogの2テストと348登録・差分空白検査は成功。Native／UIの効果は次の実測で確認する。

## 2026-10-13 Native失敗2ケースの全文照合と限定対処

元Nativeログと2ケース、239／385の旧入力、PDFPathReaderとPDFTextGeometryのq／Qを照合した。
1件は新しい色付き装飾対照のglyph JSON（各196 bytes）の不一致。Qは原文行の区切りIDを増やすため、
装飾を文字の前に移したPDFでは絶対sourceLineが変わる。色と位置・順序の検証へ無関係なQを
新しい対照から除き、色を明示的に黒へ戻す。元の2入力と全文glyph JSON一致assertは維持する。
全27文書の装飾派生ではq／Qを残し、文字内容・位置・授業所属の全解析を引き続き検証する。
製品のsourceLine／sourceOrderや行区切りを変更・正規化しない。

もう1件は既存testNativeWhiteTextAndOpaqueRepaintUseRasterInsteadOfSelectableText:671。
原文字範囲を渡さない単独PathReaderで、文字より前の幅広黒塗りが許可された。
同じPDFを全文字範囲付きで読むStrict経路とcaptureは元の拒否検査を通ったが、
単独Readerに根拠がないまま装飾を許可するのは不適切。幅広／小さい装飾の許可には
原文字の非空の範囲を必須とし、従来の薄い罫線の扱いと全8元拒否入力は変更しない。
旧caseの拒否期待を外さず、根拠不足の許可経路を製品側で拒否する。
この対処で文字・座標・セル所属・SDK・UI・待機を追加変更しない。次の試行前に根拠をpushする。

## 2026-10-13 全体386 Nativeの失敗を観測

72119935904196f3c6caaf42d418ab34486f50c8・38372705306・試行1、job115213800448の
Native PDF・復旧は551件・予定skip1・失敗2（127.780秒、準備込み273.4秒）で終了した。
成功・公開可能とは扱わず、先に観測を保存してから失敗ケース全文と既往を照合する。
残りのUIは取消さない。開発38372700641はportable482件・失敗0（74.037秒）で成功したが、
Native失敗を相殺せず、元の入力・拒否・期待値を調べる。新しい配布は行っていない。

## 2026-10-13 修正版の固定差分レビューとActions開始

修正2テストの固定差分35363b0ab29581ec0dc19b71672045faa5364852deb7a8388ba2283c270d82cbは
新規GPT-6.1 Sol／Highがブロッカーなしと確認し、code7211993を開発ブランチへ送った。
main向け全CODE差分a8c254e25c2c27285caf2283c6a502e2592f69824fac69a985d9024d85dc2a67も
別の新規担当が確認し、既存の拒否・保存・再解析契約の弱体化や未解決の指摘はなかった。
差分を再照合した後、同じ72119935904196f3c6caaf42d418ab34486f50c8をmainへ送った。
開発38372700641と全体38372705306を確認する。全必須チェック成功前に公開しない。

通信エラーのGit転送は、ローカルのblob／tree／commitとnoreply作者・時刻をGitHub APIへ
そのまま送ってSHA完全一致を確認し、旧HEADとの一致と非force更新で置き換えた。
補助スクリプトにHEAD文字列を渡した一回はAPIの40桁検査で422になり、refは更新されなかった。
40桁SHAを明示して更新し、コード・作者・履歴を変えていない。TLSや認証も緩めていない。
旧失敗Actionsは全結果を確認済みで、一件も取消していない。以後の通常確認は120秒間隔。

## 2026-10-13 修正版ローカルの依存取得とGit転送の通信エラー

修正した2テストファイルのローカルSwift再検証はZIPFoundation取得中にearly EOFで停止した。
準備415.4秒、XCTest本体には未到達。ソース4e66fa9＋表示／版契約修正の作業差分。
所有コンテナは終了時に削除した。学校資料への通信やコードの採否失敗ではない。
文書54651b0のGit転送も停止し、30秒のlow-speed制限付き再転送が通信エラー128になった。
GitHub APIの参照取得は成功しているため、同じローカルGitオブジェクトをAPI経由で送る経路を検討する。
認証・TLS・ネットワーク方針を緩めず、コミットと作者の同一性を照合する。
Actionsは中止していない。Apple検証・修正後Swift成功はまだ確認できていない。

## 2026-10-13 旧開発Actionsの全結果を確認

4e66fa9・38370850106はfailureで全ジョブ完了。portable Swift482件・13assert失敗・46.477秒、
準備込み149.3秒。失敗7ケースはローカルと同じ表示／版契約のみで、追加の失敗はなかった。
Catalogue／Python186件・失敗0（86.998秒）は成功、未選択Nativeは予定skipで未実行。
取消しや公開は行わず、元の製品修正を固定し、2テストファイルの承認済み契約だけを更新する。
新しい試行の前に、失敗と該当旧コードの照合・対処根拠をpush済み。

## 2026-10-13 表示・Parser版契約を限定して更新する根拠

Diagnosticsの全表示assertとRecoveryTestsの版／同SHA再解析ケースを読んだ。
内部の検出行数はcellとして保存・復元するが、通常画面の本文へ表示する期待は削除し、
P17の保持と行数の非表示を検証する。stage.label期待はP番号／ページの表示と内部名の非表示へ変更。
Parser版の期待だけを承認済み30／27へ更新し、events4と旧成功／旧失敗の再解析・
新しい版の確定失敗が再試行ループにならない元の条件は維持する。
既存の塗り罫線版ケースに、直前29／26の同SHA P12を加え、今回の更新による再解析も検証する。
製品の判定・UI操作・待機はこのテスト修正で変えない。

## 2026-10-13 ローカル全結果：表示とParser版の旧契約

4e66fa9のLinux Swift6.1.2は482件・13assert失敗（7ケース）・64.389秒で終了した。
表示2ケースは内部stage名・検出行数の表示を要求し、Parser版5ケースは旧29／26を要求した。
採否・保存・構造・元の資料入力は他のケースで成功。実機やNativeの成功は未評価。
新規main前の差分担当もstage.labelの旧表示期待を指摘し、main開始はしなかった。
観測を保存してから該当2ファイル全文と過去のParser版更新記録を照合する。
失敗を資料の復旧失敗と混同せず、製品の修正範囲を追加拡大しない。

## 2026-10-13 表示仕様変更に対応する旧期待の照合

旧testFailureStagesSurvivePageWrappingAndContainNoSourceTextを全文照合した。
内部stageの保存とpage付け直しは引き続き必要だが、通常表示へstage.labelを含める期待は
利用者指定の「内部確認箇所を表示しない」と両立しないため、P番号とページの保持・内部名の非表示へ変更する。
stageとpageの元の完全一致、資料文字を含めない期待、全拒否入力は維持する。
同型の表示期待を全Swiftテストから検索し、意味の変わらない保存・拒否条件を変更しない。
観測を先にpushしてからこの根拠を保存し、製品ParserやSDK・UI操作を追加修正しない。

## 2026-10-13 ローカル表示契約の旧期待を検出

4e66fa9の候補をSwift6.1.2で実行し、PDFParsingTests.testFailureStagesSurvivePageWrappingAndContainNoSourceTextが
Diagnostics.swift:163の既存表示期待で失敗した。製品コードの短い内容／コード分離に対応する期待を
全文読んで比較する。試験全体はまだ実行中で、成功扱いせず観測を先に保存する。
開発ブランチの38370850106も取消さず全結果を確認する。mainへはまだ送っていない。

## 2026-10-13 R126修正の実装範囲と検証前の確認

利用者承認の範囲で、R126の矩形・全文字非重複検証から罫線の太さだけを分離した。
閉じた軸平行矩形と重なり拒否、可視性・透明・clip・処理上限、細い塗りの罫線化は維持。
通常Parser30・試験／返却27に更新し、同じSHAの旧失敗を再解析する。
通常／試験／返却の画面は共通の短い内容表示とコード／ページ欄を使う。
内部stage・cell・branchの保存は維持し、改行や内部確認箇所名で表示を組み立てない。

test_catalogでStrict・SpecialScheduleAnalysisView・ApplicationChecks+Settingsを検索。
UI索引をmaterial-state／状態／エラー／PDFAnalysisView／見出し探索で検索し、U05の不在要素、
U62／U17の重複診断照会、既存の詳細section探索の記録を確認した。
共通操作helper・SDK・待機・再実行・公開ゲートは変更せず、既存失敗画面caseへ
説明とコードが別要素である確認だけを追加した。通常・特別は同じ製品表示部品を使う。

独立架空27PDF（元9＋描画順の18派生、計72ページ）で元の全授業正解を維持する。
失敗していた「非重複の幅広装飾を必ず拒否」期待は変更仕様に該当し、成功対照へ移動。
薄い／広い塗りが実文字に重なる対照は描画順の両方で拒否し、captureがcompleteにならないことを要求。
自己交差する矩形は引き続きR126として拒否する。元9PDFの全文書検証・拒否条件は外さない。
実資料の復旧と画面・CIの成功は別。Appleの実行前に新規差分限定レビューを行う。

## 2026-10-13 R126候補のローカル実行環境不足

未コミット候補をSwift6.1.2公式コンテナで検証しようとしたが、python3がなく
tools/test-parsing.sh:52で停止。XCTest・製品Parserには到達していない。
テスト失敗や実資料の拒否として数えず、環境へPythonを導入して同じ条件で実行する。
Python186件・予定skip7・失敗0（19.752秒）、架空27PDFの18装飾派生で元文字・座標・順序の
一致と矩形描画をローカル確認済み。所有する生成資料は削除した。Appleの採否検証は未実行。

## 2026-10-13 利用者指定によるエラー表示方針の訂正

改行でまとめた文面ではなく、「内容」と「エラーコード」を別の表示要素に分ける。
「確認箇所：塗り図形」などの内部の分類名は通常画面に表示しない。
内容は短い失敗説明と正常結果の保持、コード領域はP／Rとページだけとする。
文字サイズに応じた自然な折り返しを使い、文面内の改行でレイアウトを固定しない。
失敗の内部stage・cell・固定branchと保存情報は消さず、解析修正の方針は変更しない。
下記の「行ごとの確認箇所」案はこの利用者指定で置き換え、未実装方針も更新した。

## 2026-10-13 R126の旧実装比較と次の修正範囲

239.1のPDFPathReader.paintは細い塗り矩形だけを罫線へ変換し、広い塗りは罫線として使わない。
現行R126は形状と文字との重なりに加え、幅／高さが罫線条件に合わないだけでも全体を拒否する。
形状・遮蔽の検証と罫線採用を分け、全文字／描画範囲に重ならない既知矩形だけを装飾として許可する。
広い矩形をセル境界に使わず、文字に重なる塗りや未知の表示状態は拒否し続ける。
R126の複合条件のどれが実資料に該当したかは未確定で、実資料の復旧保証にはしない。
対応テストはtest_catalogでPDFPathReader.swift／PDFParseError.swiftを検索し、
既存のfill描画順・重なり拒否・文書全体比較と、エラーの保存／表示契約を確認した。
エラーは行ごとの要約・確認箇所・ページ／P／R・保持案内へ整理する方針。
まだ製品コードは編集していない。未実装方針はstrict-pdf-regression-plan.mdへ保存した。

## 2026-10-13 実機3種類の共通拒否P12／R126

385.1の更新・手動解析依頼後、利用者から通常・試験・返却のすべてP12／R126と報告された。
原PDFは239.1から不変。R126はPDFPathReaderの塗り矩形検証の複合guardであり、
角・辺・幅／高さの支持範囲と文字への重なりのどれかは番号だけでは特定できない。
3種類の実機復旧は未完了。本文・画像・原本を取得せず、実観測を保存してから旧コードと照合する。
利用者はエラー文の読みやすい表示も要求している。表示の整理と解析条件の修正を区別する。

## 2026-10-13 385.1の固定詳細番号公開・全検査と匿名配布照合

[全体385・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38353061658)、
source c82cd3a433ee0c75925eb70ce98a3fccb62b8306は全13必須チェック・公開が成功した。
[0.1.385（385.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.385-build.385.1)は
通常Release・Latest、prerelease=false。固定AltStore Sourceと添付Sourceの内容が一致する。
IPA内のsource／version／buildとiphoneos27.0・最低iOS26.0も一致した。

- 配布Python186件・skip0・失敗0（47.262秒）。Native550件・予定skip1・失敗0（118.430秒）。
- 通常UIは両OSのA／B全4ジョブが成功。Aは各15完了、Bは追加サイズ3回を含め各15完了。
  26のVoiceOverのみ既存の予定skip、27では実VoiceOver64.642秒で成功。
  実通知Runner・追加文字サイズ・XLSX除外操作と再起動保存の元の条件を維持した。
- 手動訂正は両OSの全6ジョブ成功。27は単項目786.704秒・3項目459.252秒・原本変更312.516秒、
  26は単項目664.059秒・3項目554.837秒・原本変更460.864秒。
  単項目では復帰後に実取得したprocess IDが元IDと一致し、背景・入力／個別ACK・
  レビュー・採用・再起動保存まで確認。3項目の実previewと4項目拒否も維持した。
- 公開ジョブ115176556787はピッカーUI3件・失敗0（561.988秒）、ホスト550件・予定skip1・
  失敗0（89.989秒）、iPhone Release build（410.6秒）と公開直前の同一ソースゲートが成功。
  所有出力領域の削除ステップも成功。Actions cache・保存用artifactは作成していない。
- 開発ブランチ38352827447も同じコードで成功。Python186件・失敗0（58.835秒）、
  portable Swift481件・失敗0（73.728秒）。未選択Nativeのskipを実行成功へ数えない。

認証なしで4添付を取得し、GitHub配布digest・release.json・サイズとIPAの内容を照合した。
検証用の所有ダウンロード一時領域は削除済み。IPAは16,891,589 bytes、SHA-256は
`aa76810732ca05e1c4a02a1dd6b90c4fd98eb3826aa2356d35c5ae1c517ddbc5`。
他の添付はaltstore-source.json 2,519 bytes、icon.png 130,461 bytes、release.json 730 bytes。
更新文面は詳細番号の追加だけで、実資料の復旧を主張していない。
以前の公開dev-ios-37811661856-1-22c8ee2b5fa5は削除・置換していない。

修正点はStrict全262生成箇所の固定R番号と旧保存エラー互換、対応文書・整合性検査、
テストだけの診断後再照会2箇所の整理。解析条件・上限・順序とParser版29／26は382.1と同じ。
U67／U68の候補が今回の実操作で通った範囲を記録し、恒常的なAX原因解消とは扱わない。
過去のInvalid frame dimension警告の原因・一般的解消は引き続き未確認。

原PDFは不変、382.1の3種類P12は未解消。385.1の実機解析・AltStore更新は未確認。
同じSHAの旧失敗の自動再試行は番号追加では変更していない。
更新後に各資料で「解析する」を押し、種類・P／R番号・ページだけを確認する。
資料本文・画像・全文診断は不要。CI／架空PDFの成功を実資料の復旧やOCR品質へ換算しない。
Actions確認は120秒間隔に広げ、途中報告をせず、実行を一件も取消していない。

旧384・38350398047もfailureで全ジョブ完了。U68の単項目27のみ失敗、
全12事前検査は8成功・1失敗・3依存未実行、公開依存skip。26 A／Bの元ケース・通知・
追加サイズは成功した。383・384の残りから追加の失敗はなく、配布物は作っていない。
旧結果を385のゲートへ流用していない。

## 2026-10-13 旧383の全結果完了・U67候補の実操作成功

旧1f128eb・38347122608・試行1はfailureで全ジョブ完了。U67の3項目27のみ失敗。
全12事前検査は8成功・1失敗・3依存未実行、公開も依存skip。取消し・新配布はない。
残した26 Aは元14件1447.432秒＋通知86.621秒、26 Bも元ケース・通知・追加サイズまで成功。
27 Aは元14件1869.954秒＋通知71.493秒、27 BはVoiceOver・通知・追加サイズまで成功。
27単項目は710.437秒で成功。これらを新ソースのゲートへ流用しない。

U67候補1ead97bの384・job115141547791の元3項目27は567.596秒・失敗0、準備込み604.0秒。
取得済みwait-outcome=1を記録し、実preview headerと後続の閉じる・4項目拒否・正常結果保持まで成功。
元のpredicate・待機・個別ACK・後続検査を省略していない。
その一回から追加診断照会がAXの一般的原因だったとは断定しない。
384は別区間U68の単項目失敗で公開条件未達、残りも取消さず確認する。
最新c82cd3aの新385・38353061658は実測process値共用の候補として全13を確認中。

## 2026-10-13 U68の実測値共用候補・確認間隔の変更

候補差分はOneCorrection.swiftの復帰後process labelを一回実取得し、元の同じ期待IDとの
一致assertと診断で共用する2行→3行のみ。値の注入・比較条件の変更はしない。
新規GPT-6.1 Sol／Highが固定差分を確認し、確定ブロッカーなし。
CODE patch SHA25668228ea0c3a28e5e89323c1b10db830626f94529bf0f8e0b7227827d9a014781。
原プロセス一致・実背景・全文／ACK解除・レビューと保存の既存ケースで検出するため、
同型ケースを追加せず、期待値と合否を維持する。

利用者の指定でActions状態の通常API確認を2分間隔へ広げた。
同じ状態を再取得し続けず、新しい完了・失敗のログを読む。途中の利用者向け報告は行わない。
旧383／384の残りは取消さず確認する。候補からAXの根本原因・実機復旧を完了扱いにしない。

## 2026-10-13 U68原ログ全文の照合・観測段階の訂正

4ad15e5の初報をpush後、OneCorrection.swift全文と原ログの復帰後区間を読み直した。
05:28:24の実label取得は05:28:46に完了し、診断のexpected／observedは同じprocess IDだった。
その直後、同じlabelを元のXCTAssertEqualで再取得し、retry1／2を経て05:31:57に停止した。
初報の「診断print内の停止」は誤りで、実際は一致assertの二度目の照会である。U68索引も訂正した。
SDK原因や製品再起動は未証明で、同じIDの実観測を無視して原因を推測しない。

U17／U62の診断と必須照会の重複、U11の入力取得を含む既往詳細と当時のコードを比較した。
候補は復帰後の実process labelを一回取得し、その同じ値を診断と元の一致assertで共用する。
元の期待process IDを代入・注入せず、実背景state3／復帰4、同じprocess、入力全文／ACK解除、
レビュー背景復帰・再編集・正式保存／再起動の条件は維持する。
取得自体が停止する場合は引き続き失敗であり、重複照会を省く候補だけで恒常的解消を断定しない。
U67のpreview診断変更とは別の未到達区間を修正する。製品Strictは固定し、旧383／384は取消さない。
次の試行前にも新規GPT-6.1 Sol／Highの差分限定レビューを行う。

## 2026-10-13 全体384の単項目27：背景復帰後のprocess再照会で失敗（初報訂正）

1ead97b・38350398047・試行1、job115141547638、SDK27.0、U68。
入力・表示は173.534秒で完了。実背景state3、復帰state4を観測後、
診断用manual-process-launch labelの実取得は成功し、元IDと一致していた。
OneCorrection.swift:31の一致assert用の二度目の同じlabel照会でsnapshot timeout。
実ケース447.324秒・失敗1、準備込み498.9秒。初報は停止箇所を誤記し、全文照合後に訂正した。
U67候補のrequirePreviewの変更には未到達であり、その候補の効果はこの失敗から判断できない。
失敗観測を先に保存・pushし、既往の背景復帰／診断labelの記録とコードを次に比較する。
製品Strictは1f128ebと変更なし。新384のNative550件・予定skip1・失敗0も、今回の失敗を相殺しない。
残りを取消さず、新しい配布は必須検査が全部成功するまで行わない。

## 2026-10-13 U67候補のActions前確認

差分はReview.swiftの診断print一行のみで、製品Takupoke・Strict・fixture・workflowは
失敗ソース1f128ebから変更なし。markerを消費するtools／Pythonテストの旧形式依存は検出しない。
Python186件・予定skip7・失敗0・19.777秒、348登録・差分空白検査が成功。
Linux Swift6.1.2のXCTestでもXCTWaiter.Result.completed.rawValueを実コンパイルして値1を確認。
Appleの実操作はまだ未評価で、Linuxの型確認をiOS実行の成功へ換算しない。
新規GPT-6.1 Sol／Highが固定差分を確認し、確定ブロッカーなし。
CODE patch SHA256dd63c1829fc96746e1f5be7e1870f8ff0b2f97b7d8dac1f7f4da04ba821a02d8。
元predicate・20秒・completed・実headerと後続の検査は保持し、恒常的解消は未主張。

## 2026-10-13 U67の既往照合：待機後の診断一行だけを変更する候補

5bca6aeの観測をpush後、U62・U17・U11の詳細、4fb54a8とc60f872のInput.swift、
今回のReview.swift／Cases.swift／OneCorrection.swift全文とU67原ログの末尾を読んだ。
U62は実ACK後の診断frame照会、U17は診断exists、U11は古い入力要素の照会で停止していた。
今回はpreview=trueの元のpredicate照会の後、診断print内の同じstate.existsで停止している。
元predicateの成功値はログに出ていないため、preview成立済みとは断定しない。

変更候補はReview.swift:56の診断だけを、追加exists／labelの取得から、
既に取得したXCTWaiter結果の固定marker出力へ置き換える一行。
20秒の元predicate、outcome==completed、実画面のpreview header確認、3項目確認、
採用せず閉じる・再起動・4項目拒否・前回正常結果保持はすべて維持する。
入力／許可／処理結果を注入せず、SDK・操作数・待機・fixture・製品Strictを変更しない。
新しい同一ソースの全13を実行し、focusedや旧Native成功で公開条件を代用しない。
旧383の残りも取消さず確認する。今回の候補から一般的なAX原因解消を断定しない。

編集前にtest_catalogでManualAssistanceChecks+Review.swiftを検索した。
既存の3項目と単項目は実preview predicate・header・後続の拒否／保存を直接検証し、
追加の同型ケースや期待値変更は不要。差分だけのレビュー担当は再び新規作成する。

## 2026-10-13 全体383の3項目27：preview復帰のUI queryで失敗

ソース1f128eb、38347122608・試行1、job115131299235、SDK27.0。
U67として観測を先に保存する。ManualAssistanceChecks+Review.swift:56のrequirePreviewで
Failed to get matching snapshots: Timed out while evaluating UI query。
実ケース877.056秒・1件失敗、準備込み944.9秒。3項目の実入力・個別ACKとレビューを観測後の停止。
保存・再起動・4項目拒否の正常完了や、新しい配布は未達である。
下位原因は未確定。Native550件・予定skip1・失敗0と原本変更27の成功はこの失敗を相殺しない。
観測を先にpushし、その後で過去のquery timeout／preview／3項目の記録全文とコードを比較する。
他のActionsは取消さず残し、未実行を成功へ換算しない。

## 2026-10-13 全体383のNative：固定番号・旧保存・元拒否・架空9PDFが成功

ソース1f128ebf60204a906d6fe25add79d8b5ad35a696、
[38347122608・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38347122608)・job115131299213はsuccess。
Apple環境の550件・予定skip1・失敗0、本体108.505秒・準備込み247.8秒。
固定enumの全保存復元・旧番号なし復元・未知値拒否、既存6キー契約と文字排除が成功。
事前照合したM100／非一様変換の元拒否とR127、曲線／破線等の6ケースの番号と
水平線の正常対照が成功した。元の不可視・重なり・clip・構造拒否も保持した。
独立架空の通常／試験6ページ／返却の9PDFは、元の独立正解との全解析照合が成功。
実資料の3件の原因特定・復旧や、iPhoneの実際の表示をこの結果へ換算しない。
全体UIと公開はまだ進行中。Actionsを取消さず、同じソースの全13と公開後照合を待つ。

## 2026-10-13 改訂候補の開発CI完了・UI失敗索引の確認

[38346686997](https://github.com/n624-dev/takupoke-ios/actions/runs/38346686997)・563a72f・試行1はsuccessで全ジョブ完了。
catalogue/Pythonとportableが成功。Nativeは非dispatchの予定未選択skipで成功へ換算しない。
失敗した38345963532も全ジョブ完了しており、Actionsの取消しは行っていない。

全体UIの開始前にui-test-failures.mdをVoiceOver／0.1秒／通知／U66で検索し、
U66とU65の詳細、公開済み382での元ケース・追加通知／文字サイズの完了を再読した。
main708556からtests/ui・workflow・UI manifest・実行scriptの差分はゼロ。
今回の変更はStrict拒否の固定番号で、UI操作・SDK・待機・順序・全13ゲートは変更しない。
旧の成功を今回の成功に代用せず、新しい同一ソースの全体結果を確認する。

## 2026-10-13 固定番号のLinux再検証と全体公開検査への移行

改訂候補のLinux Swift6.1.2・x86_64全481件は失敗0、本体64.167秒・準備込み341.3秒。
5キー契約で止まった既存ケースは、branchを含む6キー完全一致・R084・元の本文排除と
座標再現まで成功した。他の既存拒否条件は維持し、番号以外を許可していない。
このLinuxではApple Nativeの条件付き部分を実行しない。Native番号・iPhone表示・実資料は未評価。
開発38346686997・563a72fのcatalogue/Pythonは成功、portableは進行中で取り消さず監視する。

新たなmainのActions前レビューも、新規GPT-6.1 Sol／Highがmain708556から全CODE差分を読んだ。
確定ブロッカーなし、CODE patch SHA2562828c86f12f459e0220b778eceee032b63794c1469e79efce074e935bb2b503f。
旧担当を再利用していない。製品条件を変えない固定番号追加とJSON契約のみである。
全13の公開条件を維持した同じソースの全体検査へ進む。実資料復旧や公開完了は未主張。

## 2026-10-13 固定番号契約の候補差分レビュー

製品コードは718b35eとbytes差分ゼロ。変更は閉じたJSONのbranch許可／具体番号assert、
Nativeの元guardへ到達する番号assert、一文の外部エラー説明のみ。
固定番号文書・348登録・差分空白検査が成功、文書整合Python2件も失敗0。
改訂差分も新規GPT-6.1 Sol／Highを作成して確認した。確定ブロッカーなし。
CODE patch SHA25612ca5caf8cde6c198c396fe5ec3ecb84126172703ce1503c53dc259cddfdb121。
旧レビュー担当は使い回していない。Linux全検査はこの候補で進行中、Nativeは未評価。
失敗した718b35eの開発Actionsは取消しなしで全ジョブ完了し、新しい候補を検証する。

## 2026-10-13 Native追加番号assertの事前照合

Apple未実行の段階で、既存M100／非一様変換の拒否例をguardの順序と照合した。
M100の例は線幅2、Identity変換なのでstrokePadのextentが2×sqrt(2)となり、
軸判定より先の線幅上限でR127に到達する。非一様拡大・shearも同じguardでR127になる。
新たに足した番号assertの先頭だけR128という予測は不適切で、全3例をR127にする。
元のPDF・不可視pixel対照・拒否・capture未完了は変更しない。
これは未実行の期待番号を事前照合したもので、Native失敗や成功を観測した記録ではない。
斜線だけの新しい別ケースでは線幅1が上限内なのでR128を維持する。
次の差分レビューにこの修正を含め、まだmainのActionsは開始しない。

## 2026-10-13 診断キー契約の比較と固定enumへの限定

718b35e・[開発38345963532](https://github.com/n624-dev/takupoke-ios/actions/runs/38345963532)・試行1はfailureで完了。
job115127329531、Ubuntu24.04のportableも同じ診断キー1件が失敗。
481件・失敗1・本体73.499秒・準備込み222.7秒。catalogue/Pythonは成功、Nativeは未選択skip。
全Actionsを取り消さず終端を確認した。mainの配布検査はまだ開始していない。

a14096fの観測push後、既存の診断キー完全一致・文字排除・座標再現テスト全文と
公開済み708556の同じテスト、固定番号の型・診断付加・Gridの失敗生成箇所を比較した。
今回の利用者指定は番号を失敗表示と保存へ付加することなので、JSONに固定enumのbranchを
追加する仕様と古い5キー契約の不一致がある。解析の内容・座標・拒否条件の変更ではない。
許可キーをbranchを含む6項目へ更新し、branchの具体的な固定番号と未知値を受理しないことを確認する。
既存の文字排除・geometryの許可キー・glyphの許可キー・元座標での拒否再現は維持する。
番号以外のキーを許可する緩和や、JSON検証の削除はしない。

差分レビューの限定範囲では、一覧の外部エラー説明にも誤解の余地が指摘された。
非PDFエラーを既存の診断helperが変換した場合、番号は変換箇所を示すと明記する。
元エラーの詳細まで番号から断定しない。製品コードは718b35eから変更しない。
次のActions前も新規GPT-6.1 Sol／Highの差分限定レビューを行う。

## 2026-10-13 固定番号追加のLinux検査：診断JSONの許可キーで失敗

ソース718b35e76430d916c06cce55d19855c9d54687ce。
Linux x86_64・Swift6.1.2 Dockerの全481件で失敗1、本体62.856秒・準備込み319.4秒。
PDFParsingTests.testTimetableGeometryReportReproducesFailureWithoutSourceText、
PDFParsingTests+Diagnostics.swift:51のJSONキー完全一致が失敗。
観測キーはbranch／page／geometry／code／stage／cell、検査の許可キーはbranchなしの5項目。
固定enum追加によるJSONにbranchがあることを既存契約ケースが検出した。
旧保存復元・新しい固定番号検査を含め他480件は成功した。Nativeと実機は未評価。
観測を先に保存・pushし、既存診断契約と当時のコードを比較してから対処を決める。
開発Actions38345963532のportableは進行中、取り消さず終端を確認する。

## 2026-10-13 Strict全262箇所の固定番号：公開前の変更確認

18ソースの固定番号metadataとPDFTextFailureの番号転送helperを除去すると、
編集前6dec659と全ファイルのbytesが一致した。guard・順序・上限を変更していない。
Optional固定enumを保存・表示し、旧番号なしのエラー復元を維持する。
番号・ソース・拒否条件の一覧はstrict-pdf-branch-catalog.mdで検索できる。
原PDFは不変と再確認済み。実機382.1の全3資料P12は未解消、下位原因は未知のまま。

Python186件・予定skip7・失敗0・19.849秒。固定番号一覧の整合、未登録・重複・未知番号の拒否を確認。
348登録のtest_catalog check --base6dec659と差分空白検査が成功。
Linux Swift全検査は実行中。Nativeと配布検査・実機表示はこれから確認する。
今回のActions前レビューは利用者指定に従い、新しいGPT-6.1 Sol／Highを作成した。
固定CODE patch SHA256 ccf53f87c32d908c35d4a31d4df88547ced09c7c59195b9418ce312e580626af。
全差分読み取りに確定ブロッカーなし。旧担当の使い回し・テストの委任はしていない。

## 2026-10-13 枝番号をStrict全体へ拡張する利用者指定

利用者は原PDFが一切変わっていないことを再確認し、P12だけでなく全拒否箇所への
枝番号と分かりやすい対応文書を指定した。通常・試験・返却のStrict Reader／Parserと
その共通判定の失敗生成箇所に、固有の固定enum番号を付ける。
未公開のP12だけの変更は置き換え、既存guardの分割も戻す。
本文・座標・フォント名・入力値を番号へ入れず、既存拒否条件・評価順をそのまま保持する。
P01〜P25の既存分類に追加する番号であり、学校資料を診断として収集しない。
旧239.1と同一の原PDFについて、実際の拒否を特定してから対応条件だけを修正する。

## 2026-10-13 382.1のP12下位原因を固定コードで区別する方針

4aa28b7の実機失敗観測をpush後、239.1／現行PathReader、Strict全差分監査、
既往の塗り罫線・輪郭境界・背景／変換の失敗記録を読み直した。
全3資料のP12だけから特定の描画条件を原因と決めることはできない。
今回も推測で許可条件を増やして公開する試行はしない。

解析の条件・順序・処理上限を変えず、P12の拒否箇所だけを固定enumの枝番号で表示する。
本文・画像・座標・色・フォント名・オペランド・ファイル情報は枝番号に含めない。
通常の失敗表示と既存の端末内保存に付加し、診断コピー／ログ／通信を新設しない。
旧保存エラーは枝番号なしで引き続き復元できるようoptionalにする。
明示的な「解析」は既存失敗を再利用せずReaderを実行するため、Parser版は変更しない。
これは原因特定の準備であり、実資料の復旧や修正完了とは記録しない。

編集前にtest_catalogでPDFPathReader.swiftとPDFParseError.swiftを検索した。
既存のNative拒否ケースで枝番号と拒否保持を確認し、portableで保存互換性・固定表示を検証する。
架空9PDFの成功、構造／不可視／上塗り拒否、全13配布条件は維持する。

## 2026-10-13 実機382.1でも3資料がすべてP12

利用者が更新後の通常・試験・試験返却すべてP12と報告し、版382.1を確認した。
0.1.382の自動検証・公開・匿名配布物照合は成功したが、実資料3種類の復旧は成功していない。
通常は380.1のP01からP12へ変わり、試験／返却はP12が継続した。
この変化だけでは下位分岐、字体境界、罫線、図形、clipのどれかを一意に特定できない。
今回実行した解析の報告として扱い、版や古い表示を再び原因候補にしない。
前回確認したAI／OCR OFFのStrict経路に絞り、観測を先に保存・pushしてから拒否履歴とコードを照合する。
旧239.1と同じ架空9PDFが両SDKで通った事実を、実資料の解消へ換算しない。
原本の再ダウンロード・テスト利用・本文／画像の公開や送信は行わない。

## 2026-10-13 Strict互換性修正版0.1.382の公開・匿名照合完了

ソース708556af1b039bd789996a69ee3bce9e0850c6bb、
[全体382・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38337201706)は同じ実行・試行・コミットの全13必須チェックsuccess。
通常26／27 A・B、手動訂正両OSの6ジョブ、Native548件（予定skip1・失敗0）、
通知・27のVoiceOver・追加文字サイズ・公開ジョブのファイル選択UI3件とiPhone SDKビルドを確認した。
公開job115117174230のPicker3件300.785秒・失敗0、ホストNative再実行548件・予定skip1・失敗0、
本体76.035秒・準備込み158.2秒、iPhone Releaseビルド301.6秒。重複実行を品質件数へ加算しない。
全Actionsを取消さず、公開と所有build出力の削除まで確認した。

[0.1.382（382.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.382-build.382.1)を
通常Release・Latestへ公開し、固定AltStore Sourceを更新した。
4添付を認証なしで取得し、GitHubサイズ／digest、release.jsonのハッシュ、IPAのsource／版／buildを照合。
IPA16,880,402 bytes、SHA256 `0475b533445f3fffa2295803f04370b521f4679fd87519d6bf0e2bfdacea0d27`。
SDK iphoneos27.0・最低OS26.0、更新文面と固定Source／添付Sourceのbytes一致を確認した。
所有検証ダウンロードは削除済み。既存の22c8ee2公開開発版と3添付は保持を再確認した。

修正点はstrict-pdf-compatibility-repair.mdへまとめた。製品の文字・原座標・順序・セル所属と
年／日付／時刻／役割の検証を保持し、過剰な描画拒否と全字体境界の過大判定を修正した。
239.1と修正版の同じ独立架空9PDFは両SDKで完全解析・独立正解と一致した。
U66は一回の見出し接触を変更した今回の全体でも成功したが、下位原因や恒常的解消は未証明。
実資料3種類の復旧、iPhoneへの導入・AltStore更新、OCR／モデル品質は未評価である。
公開後の文書のみを作業ブランチへpushし、配布済みsource／mainは固定する。

## 2026-10-13 全体382：全12事前検査が成功、配布ビルド開始

708556af1b039bd789996a69ee3bce9e0850c6bb・
[38337201706・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38337201706)の全12事前検査が成功した。
Native548件・予定skip1・失敗0、本体109.046秒・準備込み233.6秒。
通常27 Aは14件1388.436秒＋実通知1件52.288秒、27 Bは元11件939.237秒。
27 BのVoiceOverは51.283秒・実18moveと元の3項目読み上げ、別Runner通知と追加サイズ3条件も成功。
通常26 Aは14件1277.012秒＋実通知1件130.268秒。26 Bは元11件901.682秒・予定VO skip1、
実通知設定1件199.902秒、追加サイズ27.584／23.193／24.656秒で各失敗0。
手動訂正27は単項目914.352秒・原本変更296.049秒・3項目458.542秒、
26は単項目604.902秒・原本変更311.344秒・3項目535.034秒で各1件・失敗0。
全選択・通知・文字サイズの完了数と最終結果を確認し、旧結果やfocusedで欠落を補っていない。

公開job115117174230が開始した。iPhone SDKビルド・公開・全13合格・匿名添付照合はまだ未完了。
Sourceは固定し、Actionsの取消しやコード追加変更は行っていない。
実資料3種類・iPhone導入・AltStore更新・OCR／モデル品質はこれらの成功から完了扱いにしない。

## 2026-10-13 旧381の残りも取消しなしで完了

4fb4480・38332379818・試行1はfailure。U66の通常27 Bだけが失敗し、
残した26 Aは元14件1643.767秒＋実通知1件76.794秒でsuccessだった。
全12事前検査のうち7成功・1失敗・4依存未実行、公開も依存skip。
未実行の26 B／訂正26を成功へ換算せず、新しいIPA・Releaseを作っていない。
全Actionsを取消さず終端まで確認した。候補比較と新しい全体382はそれぞれ別集計である。

## 2026-10-13 U66の一回接触候補：既存設定→VoiceOver2件が成功

bf82e50affb30e40aeeef50e6b235cd4ccb6aba4、
[対象比較38335966194・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38335966194)・job115095987663はsuccess。
実SDK27.0／Runtime27.0で設定293.330秒、VoiceOver54.277秒、2件347.606秒・失敗0。
見出しの同じ観測点へ一回0.1秒接触した後、発話観測1、実move index0〜17の18回が完了し、
元の科目・教員・教室3項目を実発話から確認した。再送・値代入・読み上げの代替はない。
build62.8秒、boot53.4秒、UI準備込み423.0秒。開発38335900006もsuccess。
短い比較の成功を接触時間の因果・通常tapの成立・下位原因・全体の恒常的解消へ一般化しない。

製品Strictは両SDKの旧239比較が成功した1b09d2bとbytes差分ゼロ。
main4fb4480からコード差分は見出し接触の1行だけで、全13ゲートは変えていない。
この固定差分を再レビューし、新しい全体検査を行う。旧381の残る26 Aは取消さず監視する。

## 2026-10-13 U66接触候補のActions前確認

変更は観測した実見出し中央の一回tap→一回0.1秒接触のみ。
Python184件・予定skip7・失敗0・20.298秒、一覧346登録check --base4fb4480と空白検査が成功。
既存VoiceOverケースの実move／元の科目・教員・教室読み上げが候補を検出するため、
同型ケースや期待値変更を追加していない。Appleでの実操作は次の比較で評価する。
GPT-6.1 Sol／Highの差分限定レビューに確定ブロッカーなし。
固定patch SHA256 08e807cd92041457ccfa18a507b72d32a9cce532c76bf98699a240691f83d508。
接触方式でCode3を解消したとはまだ扱わず、Strictコードと配布条件は固定する。

## 2026-10-13 U66の既往失敗との照合・接触方式だけの候補

観測97860bcをpush後、U43〜U50／U52と対象50／51の全文、a87f9a9のVoiceOver本文を読んだ。
現在のVoiceOver本文はa87f9a9から不変で、今回もenable1→実見出しtap→発話観測0→move0の
AX Code3である。単独発話取得、見出しtap、発話待ち、新規Simulator分離はいずれも既往で
失敗している。同じ設定の再実行や待機延長・分離への往復を対処にしない。

U63／U64の実tab／Switchでは同じ観測点で一回0.1秒接触が成功したが、VoiceOverへの効果は
未評価。git履歴に見出しのpress導入はない。次の候補は見出しの同じ相対点での
一回tapだけをpress(forDuration:0.1)に置き換える。固定画面座標、入力やfocus値の代入、
再tap、命令再送、SDK変更、60move／実発話3項目／45秒の観測の変更は行わない。
AppleのVoiceOver操作案内はtouchによる項目選択、座標press仕様は指定時間の物理接触を説明する。
moveForward／currentSpeechの公式APIも確認したが、このCode3の解消保証はない。
タッチが短かったとの原因断定や最善の主張はせず、元の設定→VoiceOver2件で候補を評価する。

編集前にtest_catalogでApplicationChecks+Timetable.swiftを検索した。元のVoiceOverケースが
実サービスの移動・3つの読み上げを直接検査するため、新しい同型のケースは追加しない。
製品Strictと既存9PDF比較のcode、配布全13ゲートは固定する。失敗した381の残りも取消さない。
参照： https://support.apple.com/guide/iphone/iph3e2e2281/ios 、
https://developer.apple.com/documentation/xcuiautomation/xcuicoordinate/press(forduration:) 、
https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice/moveforward() 。

## 2026-10-13 全体381のVoiceOver命令送信で停止

4fb4480a0a7859a0273a94024919eaba0521f745・38332379818・試行1。
通常27 B・job115085118202はSDK27.0／Runtime27.0でVoiceOverケースが95.164秒の失敗。
AXVoiceOverAutomationErrorDomain Code3・Failed to send moveForward commandを観測した。
元11件は1219.128秒、他10件成功・失敗1。別Runner通知／追加サイズは未実行。
Native548件・予定skip1・失敗0と手動訂正27の3件は成功だが、公開成功へ換算しない。
失敗観測をU66へ先に保存し、対処案を決める前にpushする。
27 A等の残りは取消さず確認する。下位原因と次の対処はまだ未決定である。

## 2026-10-13 同じ架空9PDFを239.1と修正版が両SDKで完全解析

ソース1b09d2b4e5ba939f8a7796ef73c374c4d48f3666。
[比較dispatch38331543392・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38331543392)は全4ジョブsuccess。
SDK27 job115082159221、SDK26 job115082159350で旧239.1の3宣言・9PDFと、
現行の同じ通常／試験6ページ／返却の9PDFがReader→Parser→完全な独立正解の照合まで成功した。
資料・位置・値・期待値を変えず、前試行の過剰な輪郭拒否を実glyph境界の修正で解消した。
両SDKの現行全検査は各548件・予定skip1・失敗0。既存不可視・上塗り・clip・構造拒否も保持。
27本体98.851秒・準備込み198.7秒、26本体133.516秒・準備込み303.5秒。
旧版比較の準備込みは27で113.8秒、26で130.1秒。
同ソースの開発push38331497470もcatalogue／portable success、Nativeは意図した未選択skip。
全Actionsを取消さず終端確認した。所有比較資料・フォント・旧source・buildはRunner内で削除された。

架空の3独立設計・9表現について正しく解析9、読める問題での復旧失敗0、誤採用0、実行エラー0。
拒否の品質件数はこの正例9へ混ぜず、Native全件数を文書復旧率に換算しない。
実資料3種類・iPhone・AltStore更新・OCR／AI品質は未評価である。
同じ統合コード差分の公開前レビューと、未変更の全13検査を経て公開する。

## 2026-10-13 公開前UI条件の再照合

UI実行前にnotification／launch／VoiceOver／NSPOSIX／27 B／26 Bで失敗索引を検索し、
U65／U64／U63全文、通知の方針再評価と全体380の詳細結果を再読した。
SDK往復や順序・待機時間・操作の変更で救済しない。tests/ui、通常／手動UIスクリプト、
manifestとios-release.ymlは配布380のbfdf7c5からbytes差分ゼロである。
同じ全13条件を新しいStrictソースで検証し、focusedや旧成功で未実行を補わない。
統合コード差分のGPT-6.1 Sol／Highレビューにも確定ブロッカーなし。
SHA256: 42d36b428042695043caa42fa9ef9495ec0271e2ab125fcdc6bc27b9569ce689。
旧版比較と現行全Nativeの両SDK成功後、mainの全必須検査を開始する。

## 2026-10-13 実glyph境界への修正・Actions前確認

独立Noto subsetのFlags4／Encodingなし／FontFile2とMac cmap6を確認した。
前失敗の通常traceのファイル長14504は生成normal-1.pdfと一致し、塗りmode0の後の輪郭mode1である。
字体全体の境界の代わりに、明示された物理GIDの埋め込みCoreText path境界を別途保持する。
元文字・位置・ascent／advance・順序は変更しない。未対応は全字体境界、対応mapでGID0・
欠落・empty pathは輪郭時に拒否。ToUnicodeの意味を字体や描画一致から証明する処理ではない。

Linux Swift6.1.2：480件・失敗0・本体62.756秒・準備込み336.0秒。
Python184件・失敗0・OS依存skip7、共有Prompt7件とbyte／adapter照合も成功した。
一覧346登録、check --base7956fb2、差分空白とBash構文を確認。Appleの実path実行はまだ未評価。
GPT-6.1 Sol／Highの固定コード差分レビューに確定ブロッカーなし。
patch SHA256: 9980b36dea172be944812e53cb3aafe646a5244815b312151d4a236a52013052。
既存FontsのIdentity-H・2byte保証を主担当が再確認し、custom CMapを通さないことも照合した。
同じ資料・期待値で両SDKの239.1比較と現行全検査を実行し、その後に公開前の全13へ進む。
Actionsを取消さず、失敗した場合は観測を先に保存してから対処する。

## 2026-10-13 全字体の境界による過剰拒否の照合

7956fb2の失敗観測をpush後、239.1／現行の字体読取と罫線衝突、既存の輪郭拒否履歴を読んだ。
公開Notoから独立生成した通常PDFの埋め込みsubsetはTrueType、Encodingなし、Mac 1/0 cmap6。
字体全体のFontBBox [-1002 -1048 2928 1808]を全glyphへ使うと、描かない字形の範囲まで
罫線に衝突する。例えば左余白8pt・文字7ptでは左端が罫線から0.486ptとなり、
0.5ptの罫線範囲へ入る。元のglyphのadvanceや位置を動かす対処は行わない。
PDFコード→GIDが明示できる埋め込みTrueTypeだけ、実字形のCoreText path境界を使う。
Encodingなしのsymbolic字体は唯一のMac cmap0／6、CIDFontType2 Identity-HはCIDToGIDMapを
有界に読み、Unicodeの正解推定には使わない。ToUnicode・PDFKit照合は従来どおり必須。
未対応の字体では安全な全字体境界を維持し、GID0・欠落・範囲不明は輪郭で採用しない。
資料・位置・期待値・9表現を維持したまま、同じ比較と既存の拒否検査を次に実行する。

## 2026-10-13 旧版を通る架空3文書を現行がP12で拒否

ソースe5bfedf35dc2283463fba4814c58cddee238fbe0、dispatch38329077111・試行1。
SDK27 job115074437363、SDK26 job115074437655。両SDKで旧239.1の3宣言・9PDF比較は成功した。
現行は両方546件・予定skip1・失敗3。3つはStrictPDFCompatibilityTestsの通常・試験・返却。
返却・試験でvectorObjectsのunsupportedを観測し、通常も読取で停止した。
27本体77.858秒、26本体103.069秒。他のテストの成功を3文書復旧へ加算しない。
生成資料や独立正解を変更せず、失敗観測を先に保存・pushする。
次に拒否履歴とFontBBox／描画範囲の算出・罫線衝突判定を照合する。
今回の条件は前試行のテストcompile停止と異なり、現行製品Readerの実行時拒否である。
実資料の同じ下位原因の証明ではない。全ジョブは取消しなしで完了した。

## 2026-10-13 矢印ケースの型契約を維持する修正

失敗観測を042dba6でpush後、PDFPageLayout.arrowsが[PDFArrow]?であることと、
既存Native矢印検査のXCTUnwrapを確認した。新規ケースも配列をXCTUnwrapしてから参照する。
nilを空配列へ救済せず、矢印1本・x100.5／top120／bottom156とcompleteの期待値は維持する。
製品と架空資料、既存ケースは変更しない。過去記録にも同じNativeケースのoptional不具合はない。

## 2026-10-13 Native矢印検査のoptional配列でコンパイル停止

ソースb6e45de86be8d3f1920952de3b289149f9c77fe9、dispatch38328220618・試行1。
SDK27 job115071755176、SDK26 job115071755180。旧239.1の比較3宣言・全9PDFは成功した。
現行テストのコンパイルで、新規矢印ケースがoptionalなPDFPageLayout.arrowsへ
直接first／countを参照し、PDFTextGeometryTests+Visibility.swift:128／129で停止した。
現行のNativeテストは未実行であり、製品の復旧成功に数えない。
検査を除外せず、観測を先に保存・pushしてから型定義・既存の矢印検査を照合する。
portableとcatalogueは成功。残りも取消さず終端まで確認する。

## 2026-10-13 返却資料の旧注記条件との照合

失敗記録をb976c5dでpush後、239.1と現行のparseReturnPageの注記guardと、
既存SpecialScheduleTests+Fixtures、過去の返却専用時刻の確認記録を読んだ。
双方の製品条件は「同じ月の2日~5日」の末尾月省略を要求しており、今回の生成器だけが
末尾に月を重ねた「2日~4月5日」を出していた。製品条件は239.1から変わっていない。
新規の独立架空資料の記載を旧版が確認する同月範囲の書式へ修正する。
Reader・Parser・採用条件・assert・対象9表現は変更せず、同じ厳密な比較を再実行する。
これは実資料への修正でも、期待結果の注入・ケース除外でもない。

## 2026-10-13 239.1比較の架空返却資料でP05

ソース33237ec8fdb907d81ca475b6639b3705626be2b7、開発dispatch38327663809・試行1。
SDK27はjob115069986080、SDK26はjob115069986090。両方のNativeが旧239.1側の比較で失敗した。
27の旧版比較は3宣言中、通常と試験の2宣言が成功（各3表現）、返却の最初の表現でP05。
旧SpecialScheduleParser+Pages.swift:72でperiodHeadingのunsupportedを観測した。
現行側の全検査にはまだ進んでいない。26も同じ旧版返却ケースで停止した。
Actionsを取消さず残りのportableジョブも終端まで確認する。
観測を先に保存・pushし、次に旧／現行の返却注記条件と新規生成器を照合する。
実資料の失敗や修正版の誤採用・改善成功として扱わない。

## 2026-10-13 Actions前の最終差分レビュー

GPT-6.1 Sol／Highに固定コード差分だけを渡した。
最終patch SHA-256は6bafd5c49db4342c05e37173c9d191c016056173979b7096ad2a44f9653dcafc。
確定ブロッカー・期待値注入・検証弱体化は見つからないとの結果を主担当が確認した。
FontBBoxは保守的なので、白fillの密な輪郭文字は実際に重ならなくても拒否し得る。
この範囲外を合格扱いせず、実際のSDK比較と実機復旧はまだ未確認とする。
同じコード差分の開発pushを先に行い、独立架空資料の239.1比較を両SDKで実行してから
公開前の全必須検査へ進む。Actionsは失敗後もキャンセルしない。

## 2026-10-13 Strict互換性修正の開始前検証

239.1と380.1の全Strict監査を基に、Tr 1／2・Normal単独配列・nで破棄する曲線・
未使用のdash・文字と重ならない一意な塗り矢印への過剰拒否を修正する。
単に描画modeを許可するのではなく、原文位置とは別にFontBBoxとstrokeの範囲を検証する。
科目・教員・教室・年度・クラス・日付・時刻の推定やOCR／AIの接続変更は行わない。
実資料の具体的な拒否分岐と実機の改善は未評価。詳細はstrict-pdf-compatibility-repair.md。

編集前にtest_catalog.py searchでPDFTextGeometry／PDFPathReader／PDFSchoolParser／
SpecialScheduleParserの対応テストを確認した。LinuxのPython184件は失敗0、OS依存7件skip。
共有Promptのbyte／adapter検査と7件の契約検査、一覧check --base 0ef8c6a、Bash構文を確認した。
Linuxで生成した架空PDFは3設計・9表現・24ページ。生成成功はPDFKit解析成功に数えない。
生成器初回の直接Resources dictionaryへの対応不足は既に記録・pushした後に修正した。

Actions前の差分レビューでNative4関数の配置、Tr2の白fill＋黒strokeの過剰拒否、
Parser版の固定assert整合を確認した。配置をXCTest extension内へ修正し、
白fill後の可視strokeを認める共通判定と正例・不可視拒否を追加した。
既存の現在版assertだけを29／26へ更新し、旧28／25の同じSHAの失敗の再解析条件を追加した。
過去の拒否ケース・期待値、前回正常結果保持と同版の無限再試行防止は削除しない。
再レビューで指摘された白fillによるglyph同士の遮蔽には、全字体範囲と描画paddingを使った
有界な自己除外付き衝突検査を追加し、遮蔽や範囲不明では成功させない。
比較資料のSourceは独立設計で、期待値をReader・Parserの入力へ渡さない。
所有コンテナのPython・SQLite・zlibを準備後、Linux Swift 6.1.2で477件が失敗0。
これは最後のglyph遮蔽対策より前のスナップショットであり、最終コードの検証とは区別する。
学校資料・サイトへの通信、保存用artifact・キャッシュ、公開はまだ行っていない。

## 2026-10-13 ローカルSwiftコンテナの準備不足

Swift 6.1.2の公式nobleイメージ（digest 9096456b6dd5f3dcb1f64152601de3d96f40e48ac98354fefa9ffa9abf2dd6bf）で
未コミットの互換性修正を検証しようとしたが、Pythonがなくtest-parsing.shの計時呼び出しで停止した。
Linux・Docker、ローカル試行1。Swiftコンパイル／テストケースの実行前であり、製品の失敗ではない。
既存development.mdの準備済みホストSwiftは現在の実行環境に存在しないことを確認した。
観測保存後、Python・SQLite・zlibの開発依存を所有コンテナに導入して実行する。
サブエージェントのActions前差分レビューでは、追加Nativeケースがimport側の条件コンパイル節へ
置かれた点を指摘された。XCTest型のextension内へ移動し、開始前に再レビューする。

# 検証記録

## 2026-10-12 Strict全差分の再調査：エラー番号で限定しない

239.1のbfc599fから380.1のbfdf7c5を固定し、Strict関連18ファイル・124差分区間を照合した。
読み取り成功後の年度・参照セル・短い授業欄・最大行数・並記・クラス集合・日付／時刻も対象にした。
[全変更内容](strict-pdf-diff-audit-239-380.md)と[完全な生差分](strict-pdf-diff-239-380.md)へ保存する。
生差分は1,624行・99,133 bytes。所有一時Git領域で旧18ファイルへ適用し、
新18ファイルと全bytes一致を確認した。一時領域は削除済み。

Tr以外にもBM配列、inline描画、curve、dash、塗り矢印、背景／stroke条件が変わっている。
特別の4〜8行をP17で止める変更、短い欄の位置証明、固定class集合等もある。
描画矢印テストは旧行事Reader／visibilityなしの経路であり、対象3種の入口互換性の証明ではない。
静的照合・差分資料の検証は完了したが、旧／現行の文書全体の動的互換性比較は未完了。
今回の実資料の下位分岐は未特定。製品コード・テスト期待値・Actionsは変更／開始していない。


## 2026-10-12 実機報告の確認：380.1・今回の解析・AI／OCR OFF

利用者がbuild380.1で今回実行した解析と明言した。
通常P01・試験P12・返却P12の継続は、今回のStrictの失敗として扱う。
古い版や古いエラー表示を再び疑う根拠はない。追加の版・設定・再解析の確認は求めない。
直前の表示／キャッシュ仮説は今回の説明として撤回し、当該記録も訂正した。
239.1以後のStrict拒否条件と実際の呼び出し経路に調査を絞る。
Trの0／1／2許可を0だけへ狭めた導入コミットはa06c82bf0c7c0400d86ba7f4057689245a1ee81d。
その実差分と当時・現在のテストを確認した。現在のtestOnlyFilledTextModeHasAnIndependentGlyphExtentProofは
1〜7の一律拒否を期待しており、239.1で許可された描画方式との互換性を保証するテストではない。
塗り罫線の変更643be57はこのTrの拒否を変更していない。許可拡大はまだ行っていない。
新しい拒否条件が存在することと、実資料の下位原因がそこだという証明は区別する。


## 2026-10-12 表示／内部経路の再照合：設定OFFとエラーの粒度

利用者は380.1・今回実行した解析・AI／OCR設定OFFと確認した。
設定ToggleのAppStorageとLocalAIFeaturePolicy.enabledは同じuseAiFeaturesキーと
UserDefaults.standardを使い、別suite/defaultAppStorageはない。
Coordinator.startはenabledがfalseなら準備・OCR・モデル呼出し前に終了する。
Strict入口（通常MaterialWorker.analyzePDF／特別SpecialSchedulesModel.analyzeとStartup）は
この設定で分岐せずPDFKitReaderを呼ぶ。capture作成自体はOCR／AI実行ではない。

通常のエラー表示はmodel.timetableFailureを優先し、無ければDBのpdfParseAttempt.failure。
特別は保存したsource.failure。自動更新は同じSHA／同じParser版の既存失敗なら再解析を省く。
通常の明示的な「同じファイルを再取得」はrefresh→analyzeAfterAcquisition→analyzePDFで、
この省略条件を使わない。今回の報告は再取得前の古い表示ではなく、今回実行した解析の失敗である。
Aboutの版番号はサーバーからでなく端末Bundle.mainから取得する。
端末build380.1は利用者の申告で確認済み。古い版や古い失敗表示を今回の原因候補にしない。

PDFTextFailure.unsupportedは文字だけでなく描画state等もP01に集約する。
PDFPathReaderのP12もfill・curve・dash・gs・Tr・inline描画等の複数分岐を集約する。
番号と内部stageは対応するが、表示から下位原因を一意に特定できない。
239.1のPDFTextGeometry.operation(Tr)は0／1／2を許可し、380は0だけを許可する。
特別PDFには239.1で無かったverifyVisibility=trueのPathReader走査が常時追加され、
こちらも非0のTrをP12で拒否する。設定OFFでも適用される。
同じ描画mode差が通常P01／特別P12を生むコード経路は確認したが、
実資料がその命令を含むとの証拠はない。まだ原因確定・許可拡大・修正済みとしない。
字体のadvance／ascentだけでstroke輪郭の範囲を証明できない既存の拒否理由も保持する。
次の判断は今回のStrictの実拒否分岐と239.1との差に絞る。
PDF本文・全文診断・原本再取得は求めていない。


## 2026-10-12 0.1.380公開後も通常P01・試験／返却P12が継続

利用者が公開後に更新して確認したところ、通常時間割P01、試験時間割P12、
試験返却時間割P12が継続したと報告した。380.1で今回解析し、AI／OCRはOFFと確認済み。
下位分岐は未特定。
380の罫線修正は、この3資料を実機で復旧するには不十分だった。
公開IPAと検証済みbfdf7c5の一致・全13成功は確認済みだが、実資料の成功ではない。
同じエラー表示の継続を、同じ下位原因だと断定しない。

観測を先に保存・pushし、その後で239.1と380のReader／取得経路、
過去の色・塗り罫線修正の記録を照合する。原本は再取得しない。
根拠のない追加解除・同じ候補の再実行・UIテスト変更は行わない。

## 2026-10-12 Strict塗り罫線修正版0.1.380の公開完了

ソース`bfdf7c51b31d5331a9308ac8cb4ae28388aaa897`の[全体380・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38227922801)は、
同じコミット・実行・試行の全13必須チェックが成功した。Actionsの取消しはない。
Python184件、Native535件（予定skip1・失敗0）、通常26／27 A・B、
手動訂正両OSの6ジョブ、通知・追加文字サイズ・27のVoiceOverを確認した。
公開job114771899429のファイル選択UI3件、ホスト検査とiPhone Releaseビルドも成功した。
公開ジョブ内のNative再実行は535件・予定skip1・失敗0・116.894秒で、品質件数へ重複加算しない。
iPhone Releaseビルドは425.4秒、公開と所有出力の削除も成功した。

[0.1.380（380.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.380-build.380.1)を通常Release・Latestへ公開し、固定AltStore Sourceを更新した。
4添付（takupoke.ipa／altstore-source.json／icon.png／release.json）を認証なしで取得し、
GitHubのサイズ・digest、release.jsonのハッシュと照合した。
IPAは16,863,273 bytes、SHA-256は
`b21111aebd28bb7d54848d5a71f3af7d109bd2a5cf8b2bdf9b56685dbdab6a6b`。
IPA内のソース・版・build、SDK`iphoneos27.0`・最低OS`26.0`、更新文面を照合した。
固定Sourceと添付Sourceのbytesも一致し、検証用に所有した一時ダウンロード領域は削除済み。
既存の22c8ee2開発確認Releaseは保持している。

製品変更は、原文字に重ならない細い塗り罫線を実位置で検証して許可するStrict修正と、
同じSHAの旧P01／P12を新Parser版で再解析する経路。上塗り・交差・不明構造の拒否は維持する。
以後のUIテスト対処でStrict・OCR／AI・正式保存規則は変更していない。
U65のホーム起動は今回の全体26 Bで成功したが、SDKが下位原因との証明や恒常的解消ではない。
実資料3種類の復旧、iPhone実機への導入・AltStore更新、OCR／モデル品質は未評価。
失敗時の「観測を先に保存・push→過去の全文と当時のコードを照合→根拠ある対処」の手順は、
AGENTS.mdとテスト保守方針へ保存している。詳細と過去の失敗は索引へ保持する。


## 2026-10-12 全体380：全12事前検査が成功・iPhoneビルド／公開を開始

bfdf7c5・38227922801・試行1の通常26 A・job114756475831はsuccess。
実SDK27.0／Runtime26.5で元の14件1538.707秒、別Runnerの実通知配信1件110.034秒、各失敗0。
除外行245.031秒、試験復旧250.883秒、共通時刻83.297秒も元の条件で成功した。
全ケースの最終ログ・件数照合・所有領域の回収を確認した。

同じコミット・実行・試行の全12事前検査が成功した。
iPhone向けビルド／公開job114771899429が開始したが、公開完了と全13成功は未確認。
過去の失敗実行や比較結果を今回の必須成功へ混ぜず、取消しも行っていない。
実資料3種類／実機／AltStore更新は自動テストの成功から確認済みとはしない。


## 2026-10-12 全体380：通常26 Bも全検査成功

bfdf7c5・38227922801・試行1、job114755918577の通常26 Bはsuccess。
実SDK27.0／Runtime26.5で元の11件・予定VoiceOver skip1・失敗0・1090.380秒。
U65のホームcase65.738秒、設定case248.934秒の実UI／保存4操作も成功した。
別Runnerの通知設定1件159.523秒、追加文字サイズ37.095／26.502／27.691秒も成功。
全ケースの最終ログ、件数確認と所有領域の回収まで確認した。

全12事前検査は11成功、通常26 Aは進行中。全体合格・iPhoneビルド／公開は未完了。
今回のBではU65が再発しなかったが、SDKが下位原因だったとの証明はしていない。
source/mainを固定し、取消し・再試行・期待値変更は行っていない。


## 2026-10-12 全体380：手動訂正26の3ジョブが成功

bfdf7c5・38227922801・試行1の原本変更・job114756475846は331.297秒、
3項目・job114756475958は561.578秒で各失敗0。最終ログと所有領域の回収まで確認した。
3項目の個別確認と4項目拒否、原本変更時の採用拒否を元の条件で確認した。
単項目26・job114756475970も697.825秒・失敗0で成功し、最終ログと回収を確認した。
実背景復帰・未確認状態・訂正保存と再起動後の保持を元の条件で確認した。
全12事前検査は10成功。通常26 A／Bは進行中で、全体合格・公開は未完了。

通常26 B・job114755918577の途中ログでは、実SDK27.0／Runtime26.5で
直前case33.203秒→U65で失敗したホームcase65.738秒が成功した。
このcaseの成功をジョブ全体の成功や起動不具合の恒常的解消へ一般化しない。
main/sourceは固定し、Actionsは取消していない。


## 2026-10-12 全体380：通常27 A／Bとも成功・26の5ジョブを開始

bfdf7c5・38227922801・試行1の27 A・job114740329557は元の14件・2030.018秒、
別Runner実通知配信1件・63.990秒で各失敗0。
27 B・job114740329565は元の11件・1437.344秒、別Runner通知設定1件・181.331秒で各失敗0。
ホーム58.539秒・設定296.679秒、再起動後を含むUI／保存4操作を確認した。
VoiceOver67.771秒・元の18move／実読み上げと、追加文字サイズ35.498／34.112／33.488秒も成功。
両最終ログの元の全ケース、通知、サイズと終了まで確認した。

27の全5ジョブが成功し、全12事前検査は7成功。
対応26 B・job114755918577、26 A・job114756475831と、
手動訂正26（114756475846／114756475958／114756475970）が進行中。
通常26 A／Bは配布SDK27.0／実Runtime26.5を事前照合してから実行する。
前のU65失敗を今回の26 Bでも確認し、27や比較61の成功を代用しない。
全体合格・iPhone SDKビルド／公開は未完了。source/mainbfdf7c5固定、取消しなし。


## 2026-10-12 全体380：手動訂正27の3ジョブ成功

bfdf7c5・38227922801・試行1の27原本変更・job114740329589は386.011秒、
3項目・job114740329521は383.202秒、単項目・job114740329723は976.291秒で各失敗0。
元の実確認操作・各上限と拒否・原本変更・背景復帰・保存を最終ログで確認した。
全12事前検査は5成功。通常27 A／B、26側、iPhone配布ビルド／公開は未完了。
単項目は同じケースでも実行976.291秒・準備込み1035.7秒だった。
所要時間の変動を仕様の変更や性能改善率の証拠へ代用しない。
現ソースを固定し、結果文書だけを作業ブランチへpushする。Actionsの取消しはない。


## 2026-10-12 全体380：DistributionとNative535件が成功

bfdf7c5・[全体380](https://github.com/n624-dev/takupoke-ios/actions/runs/38227922801)・試行1。
Distribution・job114739903468はPython184件・63.160秒と方針検査7件・0.008秒で成功。
Native・job114740329387は535件・予定skip1・失敗0・120.358秒、build込み259.6秒で成功。
元の描画拒否条件と、文字に重ならない塗り罫線の保持、同じSHAの旧P01／P12再解析を確認した。
実資料3種類やOCR／モデル品質、iPhoneでの成功は未評価。

通常・手動訂正27は実行中。26側と配布ビルド／公開も未完了。
進行中の結果を「失敗なし」「合格済み」と断定せず、完了ログを確認する。
検査中のmainbfdf7c5と製品コードを固定し、結果文書だけを作業ブランチへpushする。
追加のコード変更・別条件の試行・Actionsの取消しは行わない。


## 2026-10-12 U65配布SDK比較61は既存2件とも成功

[比較61](https://github.com/n624-dev/takupoke-ios/actions/runs/38225555974)・1560d59・試行1はsuccess。
実SDK27.0／実Runtime26.5を事前に確認し、既存直前case→ホームcaseを元の順序で1回ずつ実行した。
直前case46.605秒、ホームcase60.977秒、2件合計107.583秒・失敗0。
両方で実processの一回起動と元の画面操作／期待値を確認した。再試行や値注入はない。
Runtime準備約126秒、build137.3秒、boot266.4秒、UI準備込み265.0秒で、
局所2件でも準備・照会に時間がかかる。時間短縮率やSDK不具合の機序は断定しない。

開発100も完了して失敗0、旧379も取消しなしで全完了し、U65で未公開。
main983e523以後の全コード差分は中立レビューで固定patchとの一致と重大問題なしを確認した。
今回の結果文書を反映してもコードbytesを再照合し、次の全体検査へ進む。
26 Bも配布SDK27.0＋実26.5を使い、元の全ケース・通知・文字サイズ・全13gateを維持する。
製品のStrict・起動処理・UI操作・期限・保存の期待値は変更しない。
局所成功は全体合格、下位原因の確定、恒常的な解消、元の3資料の復旧証明へ代用しない。


## 2026-10-12 全体379終端：取消しなし・11成功とU65失敗で公開skip

983e523・[全体379](https://github.com/n624-dev/takupoke-ios/actions/runs/38218043172)・試行1はfailureで完了。
26 A・job114720138675は元の14件・1484.348秒と、別Runner実通知1件・133.942秒で成功。
実SDK27.0／Runtime26.5を使い、起動・再起動・実操作・保存の各期待値を維持した。
他の11事前検査は成功、U65の26 Bだけ失敗。公開job114734902079は依存でskip。
全ジョブの最終結果・最終ログを確認し、取消しは行っていない。
新しいIPA・Release・固定Sourceは作成更新していない。公開版は368のまま。
実資料3種類／iPhone／AltStore更新は未確認。

失敗を先に保存・pushしてから過去の本文とコードを照合し、配布SDKでの既存2件比較61を開始した。
比較61の結果は未完了。開発100の成功や26 Aの成功をBの合格へ代用しない。
次の全体実行は局所比較と中立コード差分レビューの確認後に行う。


## 2026-10-12 U65候補：開発100成功・既存2件の配布SDK比較を開始

[開発100](https://github.com/n624-dev/takupoke-ios/actions/runs/38225366119)・1560d59・試行1は成功。
Python184件・40.366秒、Swift474件・45.760秒・build込み148.4秒で失敗0。
予定のNative省略はUIやPDF検査の代用にしない。
別Actions前にも中立コード差分レビューを行い、固定patchと実コミットの一致を確認した。
[比較61](https://github.com/n624-dev/takupoke-ios/actions/runs/38225555974)も1560d59・試行1。
既存の直前case＋ホームcaseを26・配布SDK27.0／実Runtime26.5で1回比較する。
起動／UIの本体と各期限は変更せず、局所成功も全13や原因証明へ代用しない。

失敗379の手動訂正26は原本変更335.916秒、3項目544.451秒、単項目652.074秒で全3成功。
全12事前検査は10成功・26 B失敗1・26 A進行中。取消しは行っていない。
379は公開不可で、IPA・Release・固定AltStore Sourceは作成更新しない。


## 2026-10-12 U65候補：通常26 Bも配布SDK／実26.5へ揃える

一覧をios-release／ui_test_manifestで検索し、U40／U41／U49／U59／U65の本文と
旧launchReadyを照合済み。失敗379は取消さず監視を続ける。
候補は通常26 BのRunner／SDKだけを既に26 Aで使うXcode27.0へ揃え、
同じ既存helperで実SDK27.0／実Runtime26.5を要求する。違うOSへの置換は拒否する。
27・手動訂正・Native・製品・UI操作・一回起動・各期限・公開gateは変更しない。

比較用home-launchは既存2件を元の順序で選択するだけ。
元の全体Bの先頭caseと失敗case、両方の実setUp／画面操作を変更しない。
既存のselector／結果契約へこの2件を加え、欠落・失敗・skip・重複・余分なケースの拒否を維持する。
ワークフロー契約はA／Bの配布SDKと実Runtime事前処理を両方検査する。
起動失敗の原因や効果は未評価。旧SDKへ戻す往復や起動の再試行で救済しない。
LinuxのPython184件・19.964秒・予定skip7、一覧342ファイルと差分検査は成功。
GPT-6.1 Sol／Highが固定patchと全コード差分の一致を確認し、重大な意図外変更・
検証の弱体化・値注入を認めなかった。Apple環境での効果は未評価。


## 2026-10-12 U65終端と過去の起動条件を照合

379の26 Bは元の11件・983.760秒・予定VoiceOver skip1・失敗1で終了した。
ホームcase以外の実行9件は成功。設定caseは263.900秒で再起動後も含む4操作が成功した。
通知Runnerと追加文字サイズは未実行。379は公開不可で、残る26 Aと単項目26は取消さない。
手動訂正26の3項目は544.451秒、原本変更は335.916秒・各失敗0で成功した。

U65を先に保存・push後、U40／U41／U49／U59の本文と旧2b94d1c／373da5fの
launchReadyを読み、今回の実コード／実ログと照合した。終了・SpringBoard・一回起動は同じ。
今回の失敗は成功した直前caseのprocess10358をterminateし、notRunningとSpringBoardを確認後の
次caseのsetUp内。SDK26.5／Runtime26.5で、U49と同じNSPOSIXErrorDomain Code3。
U49の同一case再起動、U59の最初のcaseと区別する。debugger-version欠落だけで原因を断定しない。

次候補は26 Bだけを配布と同じSDK27.0＋実Runtime26.5に揃え、
直前の既存testChangedAccountDataNoticeOpensSharedAcquisitionと
失敗した既存testHomeTimetableAndWeekCalendarを同じ順序で比較する。
26 Aでは既に対象57と全体378で、同じ配布SDK／26.5の起動・再起動成功を実測している。
手動訂正・27・Native・製品Strict・UI操作・期限・全13gateを変更しない。
単なるSDK往復や、focused成功を全体合格へ代用する対処にしない。
まだ候補は実装／評価前。次の試行前にこの根拠を作業ブランチへpushする。


## 2026-10-12 全体379：26 Bのホームcase起動失敗を先に保存

983e523・38218043172・試行1・job114718041872の進行中ログで
ホーム／時間割case20.503秒のfailedを確認した。Simulatorのアプリ起動で
NSPOSIXErrorDomain Code3と、process handleもlaunch errorも返らない記録がある。
最終ジョブ結果・他の失敗件数と下位原因は未確定。
先に[U65](ui-test-failures.md)へ観測事実を保存し、作業ブランチへpushする。
その後、同種の過去記録・当時のコードと今回のコードを照合してから対処する。
新しいコード変更／再実行はまだ行わない。main983e523と進行中のActionsは維持する。
個別の設定操作の成功でこの失敗を救済せず、全13合格前の公開は行わない。


## 2026-10-12 全体379：通常27 A／Bとも成功・26の5ジョブを開始

983e523・38218043172・試行1の27 A・job114707655192は元の14件・1801.662秒、
別Runner実通知配信1件・65.739秒で成功。各失敗0。
27 B・job114707655269は元の11件・1283.708秒、別Runner通知設定1件・177.691秒で成功。
設定caseは455.132秒で完了し、UI／保存値0→1→0→1と再起動後1→0を実ログで確認した。
VoiceOverは72.580秒・元の18moveと実読み上げ、追加文字サイズ29.386／29.066／32.438秒も成功。
途中ログは画像の途中のprefixで止まっていたが、完了後に後続ケース／通知／追加サイズと
末尾まで取得できた。途中prefixだけでハングや成功を断定しない。

手動訂正を含む27の全5ジョブが成功し、全12事前検査は7成功。
27 B成功後に26 B・job114718041872、27 A成功後に26 A・job114720138675を開始した。
手動訂正26の3ジョブ（114720138721／114720138752／114720138819）も並行して進行中。
全体合格・配布ビルド／公開は未完了。ソースmain983e523を固定し、取消しは行っていない。
これまでの成功を26の成功へ代用せず、全13の同一ソース・実行・試行の結果を確認する。


## 2026-10-12 全体379：Nativeと手動訂正27の3ジョブ成功

983e523・[全体379](https://github.com/n624-dev/takupoke-ios/actions/runs/38218043172)・試行1。
Distribution・job114707315692はPython184件・55.104秒と方針検査7件・0.008秒で成功。
Native・job114707655227は535件・予定skip1・失敗0・88.601秒、build込み191.0秒で成功。
塗り罫線と文字が重ならない正例、重なる描画／不透明再描画等の拒否、
同じSHAの旧P01／P12を再解析し、繰返し更新しないケースを実Apple環境で確認した。
元の3資料や文書全体の復旧率の測定へは代用しない。

手動訂正27の原本変更・job114707655443は395.180秒、
3項目・job114707655433は483.820秒、単項目・job114707655281は553.499秒で各失敗0。
各最終ログを確認し、実確認操作・背景復帰・上限拒否・原本変更拒否・保存を維持した。
全12事前検査は5成功。通常27 A／Bと後続26、配布ビルド／公開は未完了。
検査中のmain983e523を固定し、結果文書は作業ブランチだけへpushする。
取消し・過去の成功流用・追加のコード変更は行っていない。


## 2026-10-12 失敗履歴の再照合：同じ症状の再発と同一条件を区別する

利用者の指摘を受け、失敗索引U04／U19／U30／U43／U52／U55／U63／U64の本文、
354のソース5d378cd、378の実失敗ログ、比較60の両OSログ、379の実コード差分を再照合した。
U43／U52／U55は同じ再起動後4回目のAI／OCR未反映が繰り返し再発している。
条件の変更や個別成功を理由に「同じ失敗を繰り返していない」と一般化しない。
U64は26の初回0→1であり、同じ症状を別の操作段階で観測したもの。

354はapp.coordinateから保存した画面上のpointへの0.1秒press、
379は子native Switchのcoordinate(withNormalizedOffset:)から0.1秒pressする。
0.1秒という接触方式自体は既出。過去の失敗済み画面座標へ戻す変更ではないことを実コードで確認した。
378→379は同じコントロール相対座標のtapを0.1秒pressに変更し、他の条件は固定した。
比較60の26／27ではUI／保存値0→1→0→1と再起動後1→0、各setterを実ログで確認した。
比較成功は事実だが、機序や恒常的安定性の証明ではない。379の全体結果は未完了。
今回の確認で製品・テスト・ワークフローを編集せず、Actionsも取消さない。
この文書更新は作業ブランチだけへpushし、検査中のmain983e523を変更しない。


## 2026-10-12 U64比較60は両OS成功・全体378も全結果確認

[設定比較60](https://github.com/n624-dev/takupoke-ios/actions/runs/38212443898)・917e807・試行1は成功。
26・job114689430760は383.462秒、27・job114689431036は259.601秒、各1件・失敗0。
同じ実Switchの0→1→0→1と再起動後1→0を一回ずつ0.1秒接触で操作し、
各UI／保存値と再起動後保持を元の45秒以内で確認した。押し直し・値注入はない。
26は失敗378 Bと同じSDK26.5／Runtime26.5、27はSDK／Runtime27.0。
接触方式を変えた比較が通ったという範囲であり、Xcode不具合や機序の証明ではない。
元の全体UI・文字サイズ・通知への共通helper影響は次の全13検査で確認する。

[全体378](https://github.com/n624-dev/takupoke-ios/actions/runs/38207478769)は全ジョブ完了。
残る26 A・job114682824228は元の14件・1735.130秒と別Runner実通知1件・109.767秒で成功。
全12事前検査は11成功・U64の26 B失敗1。公開ジョブは依存でskip、公開物は作成されていない。
取消しは行わず、全完了ログのケースを確認した。公開版・固定Sourceは368のまま。
候補を全体検査へ進めるが、focusedや開発99の成功を全体合格へ代用しない。
Strict製品コード・公開gate・実行case・元の期待値を固定する。
元の3資料／iPhone／AltStore更新は未確認。


## 2026-10-12 U64比較：開発99成功・設定caseの両OS比較を開始

[開発99](https://github.com/n624-dev/takupoke-ios/actions/runs/38212354475)・760304f・試行1は成功。
Python184件・76.299秒、Swift474件・74.099秒・build込み238.5秒で失敗0。
予定されたNative省略は合格へ代用しない。
別Actions前にもGPT-6.1 Sol／Highが同じ固定コード差分を確認し、重大な問題を認めなかった。
[設定比較60](https://github.com/n624-dev/takupoke-ios/actions/runs/38212443898)・917e807・試行1で
既存testSettingsAccountDataAndFileDetailsを26／27各1回開始した。
917e807は760304fから文書だけで、実行対象コードとレビューpatchはbyte一致。
26は失敗378 Bと同じSDK26.5／Runtime26.5、27はSDK／Runtime27.0。
結果未完了。製品Strictは固定し、開発成功を画面や資料全体の復旧成功へ代用しない。


## 2026-10-12 全体378：手動訂正26の3ジョブ成功

841a389・38207478769・試行1の26原本変更・job114682824265は360.175秒、
3項目・job114682824338は374.578秒、単項目・job114682824186は629.832秒で成功。
各失敗0。実確認操作・背景復帰・保存と、各ケースの原本変更／3項目上限を維持した。
全12事前検査は10成功・26 B失敗1・26 A進行中。378は公開不可のまま。
26 Aを取消さず全結果を確認する。依存で未実行の通知／追加サイズは合格へ加算しない。


## 2026-10-12 U64候補：native Switchの同じ点で一回0.1秒接触

一覧をApplicationChecks+Settings.swift／Navigation.swift、失敗索引をU04／U43／U52／U55／
U63／U64で検索し、初回失敗と再起動後の失敗を区別した。
候補は同じ一意な実Switchと0/1から観測する点で、一回だけ0.1秒接触する。
一意性・所属・包含・hittable・既知状態のguard、元の45秒・UI／保存値・両方向の
再起動保持、実許可と正式保存の条件は変更しない。製品コードへの差分は0。
タブの接触比較は成功したが、Switchへの効果や原因は未評価。
既存の生成／操作契約テストは通常tap一回または厳密な0.1秒接触一回だけを許し、
他のpress時間・doubleTap・押し直し・外枠／固定画面座標・loopを拒否する。
UI・保存・再起動の期待値を新しい実装に合わせて変更しない。
失敗378と同じSDK26.5／Runtime26.5、既存の設定／ファイル詳細caseを小さく比較する。
LinuxのPython184件・20.576秒・予定skip7、一覧342ファイルと差分検査は成功。
GPT-6.1 Sol／Highがmain841a389以後の全コード差分と固定patchの一致を確認し、
意図外変更・値注入・実UI／保存値検証の弱体化を認めなかった。Apple環境の効果は未評価。

## 2026-10-12 全体378：26 Bの初回AI／OCR Switchが未反映

841a389・38207478769・試行1の26 B・job114680370204はfailure。
元の通常11件は893.871秒・予定VoiceOver skip1・失敗1。
設定／ファイル詳細caseの最初の0→1は74.956秒で失敗。初回起動と設定タブ移動は成功。
UI／保存0、子native Switchの一意性・所属・包含・hittable・0状態を確認後、
一回tapを実際に合成したが、45秒内にUI／保存の1はなく、期限後も双方0だった。
通知Runnerと追加文字サイズは未実行で、成功・失敗の代わりに数えない。
[U64](ui-test-failures.md)へU04／U55との差と未確定範囲を保存した。
378は公開不可。残る26 A・手動訂正は取消さず全結果を確認する。
タブの0.1秒接触比較の成功をSwitchの成功へ代用せず、同じ実点の接触方式を小さく比較する。
製品・Parser・Strict・45秒・UIと保存・再起動の期待値は変更しない。
公開版・固定Sourceは368のまま。378の公開proof処理は実行しない。

## 2026-10-12 全体378：通常27 A／Bとも成功し26を開始

841a389・38207478769・試行1の27 A・job114674309671は元の14件・1707.775秒、
別Runnerの実通知配信1件・76.498秒で成功。各失敗0。
27 B・job114674309673は元の11件・1015.107秒、別Runner通知設定1件・140.686秒で成功。
VoiceOverの実読み上げと追加文字サイズ25.438／24.814／26.668秒も失敗0。
手動訂正を含む27の全5ジョブが成功し、全12事前検査は7成功。
27 A成功後に26 A、27 B成功後に26 Bを開始した。26の手動訂正3ジョブも進行中。
失敗による取消しや未実行の成功扱いはなく、全体合格・公開は未完了。
ソース841a389とmainは固定し、この結果文書は作業ブランチだけへpushする。
公開版と固定Sourceは368のまま。元の3資料と実機導入は未確認。

## 2026-10-12 全体378：手動訂正27の3ジョブ成功

841a389・38207478769・試行1の27単項目・job114674309721は658.169秒、
3項目・job114674309730は558.365秒、原本変更・job114674309712は296.065秒で成功。
各ケース失敗0。実入力・独立した確認・4項目拒否・原本変更時の拒否・保存条件を維持した。
U62候補の診断照会削減を含むが、一般的な原因や他OSの合格は示さない。
全12事前検査は5成功。通常27 A／Bは継続中、26は依存待ち。
全体合格・公開は未完了で、Actionsは取消さず確認する。
この文書だけを作業ブランチへpushし、配布対象のmain・ソース841a389は固定する。

## 2026-10-12 全体378：Native535件と原本変更27成功

841a389・[38207478769](https://github.com/n624-dev/takupoke-ios/actions/runs/38207478769)・
試行1のDistribution・job114674065423はPython184件・56.697秒、方針7件・0.011秒で成功。
Native・job114674309806は535件・予定skip1・失敗0・93.492秒（準備込み200.9秒）で成功。
独立した架空PDFの後描画罫線、重なり・非矩形の拒否、旧P01／P12の同一SHA再解析を確認した。
原本変更27・job114674309712は296.065秒・失敗0で成功。
全12事前検査の3件が成功し、残りは実行中または依存待ち。全体合格・公開は未完了。
ソースとmainを841a389に固定し、Actionsを取消さず最後まで監視する。
実際の3資料・iPhone SDKビルド・この版の実機導入はまだ未確認。
公開版と固定Sourceは368のまま。結果文書は作業ブランチだけへpushする。

## 2026-10-12 U63一回の0.1秒接触：両OSの対象59成功

9ffdf0e・[38206034542](https://github.com/n624-dev/takupoke-ios/actions/runs/38206034542)・
試行1はsuccess。26・job114669629702は203.429秒、27・job114669629550は117.816秒。
それぞれ通常／行事のみの新しい起動から、実Image中央の一回0.1秒接触、native selected、
画面遷移、元の標準／最大／標準の表示・時刻・見出し条件が通った。
SDK27.0・26のRuntime26.5は失敗58と同じで、期待値・45秒・押し直し無しも維持した。
26の長い時間にはbuild127.3秒、boot175.6秒、UI準備を含む455.6秒があり、
テスト本体だけの時間・一般的な改善率と混同しない。
通常tapの成立や短い接触が失敗原因だった証明にはしない。共通helper全体も未確認。
[Development98](https://github.com/n624-dev/takupoke-ios/actions/runs/38205991702)は
Python184件・51.822秒とportable Swift474件・72.816秒（準備込み230.1秒）で成功。
任意Nativeの予定skipをSDK検証へ加算しない。両Actionsとも最後まで確認し取消しなし。
mainへの全コード差分は中立GPT-6.1 Sol／Highレビュー済みpatchと完全一致し、
意図外変更・検証弱体化・値注入の指摘なし。結果の文書以外コードを変えず、
同一コミット・実行・試行の全13必須検査を開始する。製品PDF・公開gateへの追加変更なし。
公開版と固定Sourceは368のまま。元の3資料・実機導入は未確認。

## 2026-10-12 U63次比較：同じ実点で一回の接触を0.1秒保持

一覧をApplicationChecks+Navigation.swift、失敗索引をU63／tap／selectedで再検索した。
標準tapと実Image中央tapの両方が26で未選択だったため、位置の変更だけは改善と扱わない。
次候補は同じ実Image中心で、一回の接触を標準press(forDuration: 0.1)へ変える一点だけ。
[Appleの座標press仕様](https://developer.apple.com/documentation/xcuiautomation/xcuicoordinate/press(forduration:))
に従う物理的な接触で、選択の代入、押し直し、時間切れの救済ではない。
接触が短かったことやSDKが原因であることは未確定で、効果は実測前には主張しない。
所属・可視・hittable、一回操作、元の45秒selectedと画面遷移、全13の公開条件を維持する。
同じSDK／Runtime・既存共通時刻caseを比較し、失敗した標準tapをそのまま再試行しない。
製品・Parser・通知・Strict・期待値は変更しない。実UIは未評価。
ローカルPython184件・20.218秒・環境限定skip7、一覧342登録と空白検査は成功。
中立コード差分確認で重大な懸念なし。成功しても通常tapの成立・原因の証明にしない。

## 2026-10-12 U63対象比較58：27成功・26同じ選択失敗

325674f・[38204887186](https://github.com/n624-dev/takupoke-ios/actions/runs/38204887186)・
試行1はfailure。27・job114666069823は108.648秒で成功し、通常／行事のみ両方の
一回の実tap・selected・表示・3文字サイズ条件を確認した。
26・job114666069709は82.609秒で失敗。SDK27.0・Runtime26.5、実Image中心
（観測された枠から算出）への一回tapを実際に合成したが、45秒内のselectedは未成立。
期限後の階層でもホームが選択されている。画面表示・時刻の検証へ進んでいないため未評価。
標準hit pointを変えるだけでは解決しない。候補をmainへ取り込まず全体Actionsも開始しない。
両ジョブを取消さず最後まで確認した。公開版と固定Sourceは368のまま。
同ソースの[Development97](https://github.com/n624-dev/takupoke-ios/actions/runs/38204645043)は
Python184件・63.752秒、portable Swift474件・73.365秒（準備込み234.0秒）で成功。
任意Nativeの予定skipをSDK検査の成功に加算しない。
WebでAppleのTabView/XCTest報告とXcode27公式Release Notesも確認した。
[Apple Forumsの報告](https://developer.apple.com/forums/thread/800367)は識別子が見つからない失敗で、
今回の存在・hittable・実tap後の未選択と同じ原因の証明にはならない。
[公式Release Notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes)からも
今回に対応する修正済み不具合は特定できなかった。未確認のSDKバグを理由に検査を外さない。
製品・Parser・更新文面は4fb54a8から差分0。元の3資料は実機未確認。

## 2026-10-12 U63対象の比較開始

ソース325674f・[対象比較58](https://github.com/n624-dev/takupoke-ios/actions/runs/38204887186)・
試行1で既存の共通時刻／行事のみ週caseを26／27とも一回実行する。
26は全体377と同じSDK27.0・Runtime26.5、27はSDK27.0を使用する。
コードpush前と対象Actions開始前にそれぞれGPT-6.1 Sol／Highへ中立なコード差分確認を依頼し、
実コミットの差分が確認用patchと一致し、意図外変更・期待値注入・検査弱体化がないと確認した。
共通helperに追加したImage条件の成立と他caseへの影響はまだ不明。
対象だけの成功を配布可と扱わず、必須全13検査を維持する。
同ソースの[Development97](https://github.com/n624-dev/takupoke-ios/actions/runs/38204645043)も監視する。
公開版と固定Sourceは368のまま。実資料3種と実機導入は未確認。

## 2026-10-12 U63候補：実native iconの中心を一回操作する

一覧をApplicationChecks+Navigation.swift／共通時刻case、失敗索引をtab tap／selected／
U30で検索した。標準hit pointの失敗に対し、同じbuttonに属する一意なImageの
包含・hittableを観測して、その実Image中心を一回だけtapする候補を実装した。
screen座標の固定値、旧外枠中心、押し直し、選択の注入は使わない。
元の45秒current native selected待機と画面遷移の確認は維持する。
既存の共通時刻／行事のみ週caseへ入る診断groupだけを追加した。
既存のselector検査の表で、一件完了と欠落・重複・失敗・skip・余分な結果の拒否を確認する。
通常case・shard・全13ゲート・SDKは変えない。一覧write／checkは342登録ファイルで成功。
ローカルPython184件・20.400秒・環境限定skip7と差分空白検査は成功した。
実UIの効果は未評価。GPT-6.1 Sol／Highの中立コード差分確認で重大指摘はなかったが、
共通helperのImage新条件が他caseでも得られるかは未知であり、focusedだけでは判断しない。
同じSDK／Runtimeの対象caseを26／27で比較した後、同一ソースの全13必須検査を行う。
製品・Parser・更新文面は4fb54a8から差分0。公開版と固定Sourceは368のまま。

## 2026-10-12 全体377完了：10事前検査成功・2失敗で公開skip

4fb54a8・[38197595058](https://github.com/n624-dev/takupoke-ios/actions/runs/38197595058)・
試行1はfailure。残り26 Aの元の通常14件は1824.553秒・失敗1で終了した。
行除外186.251秒、初回起動、年度、処理中保持など13件は成功。
共通時刻caseは時間割タブの一回tap後もホーム選択のままで、64.658秒で失敗した。
[U63](ui-test-failures.md)へ未確定範囲と候補を記録した。
26 Aの別Runner通知は未実行。通知の失敗や成功とは扱わない。
全12事前検査は10成功・2失敗（U62／U63）。配布ジョブはskip、377のIPA・公開・
固定Source更新はない。Actionsは一切取消さず全結果を確認した。
U62の候補c60f872は既にfocused9の26／27で成功したが、全体合格へ代用しない。
U63を記録・push後、実アイコン枠を使う一回操作を同じSDK／Runtimeの対象caseで比較する。
製品・Parser・更新文面は変更なし。通常Latestは368のまま、元の3資料は実機未確認。

## 2026-10-12 U62候補の手動訂正focused9：26／27とも成功

c60f872・[38202310519](https://github.com/n624-dev/takupoke-ios/actions/runs/38202310519)・
試行1はsuccess。既存3項目訂正の26は462.326秒、27は396.765秒、両方失敗0。
各項目の全文実入力、独立した一回の確認tapとvalue1、3項目採用・4項目拒否を維持した。
tap後の診断は段階とIDだけとなり、元の必須待機と成功assertへ進んだ。
変更は追加診断照会だけで、製品・Parser・操作点・期限・期待値は変更していない。
この個別成功はU62の一般的原因の証明や、配布前の全13必須検査の代用ではない。
現行377の26 Aは取消さず監視し、全結果を記録した後に同一ソースの全体検査へ進む。
公開版と固定Sourceは368のまま。元の3資料の実機解析は未確認。

## 2026-10-12 全体377の26 B・単項目とDevelopment96成功

4fb54a8・38197595058・試行1の26 B・job114650059023はsuccess。
元の通常11件は1176.620秒・予定VoiceOver skip1・失敗0、別Runner通知は221.638秒。
追加文字サイズ28.989／40.534／36.385秒も成功した。
単項目26・job114652344137は623.062秒・失敗0で成功。
事前検査は10／12成功・1失敗（U62）・26 A実行中。失敗後も取消さず監視する。
修正候補c60f872のDevelopment96・38202236405はPython184件・75.327秒と
portable Swift474件・56.202秒（準備込み174.0秒）で成功した。
任意Nativeの予定skipはSDK検査の成功に加算しない。
同ソースの手動訂正focused9・38202310519・3項目26／27は進行中。
コードpushとfocused開始それぞれの前に、中立コード差分確認を済ませた。
実UIの候補効果・公開は未完了。公開版と固定Sourceは368のまま。

## 2026-10-12 U62の最小候補：tap後の診断を段階とIDだけにする

一覧をManualAssistanceChecks+Input.swift、失敗索引をsnapshot／Input／U17／U11で
検索し、U62の失敗箇所と比較した。確認tap直後の診断だけから追加のframe／value照会を除く。
一回の実tap、実widgetからの操作点、45秒のvalue1待機とassertionは変えない。
既存3項目ケースが個別確認と4項目拒否、保存を通すため、新しい同等ケースは追加しない。
宣言・対応関係・実行方法も変わらず、一覧342登録ファイルのcheckは成功した。
初回のローカル184件では診断markerの不要な改名を契約が検出した。
markerを元のACK afterへ戻し、既存テスト・期待値は変更せず184件・19.340秒、
環境限定skip7・失敗0となった。差分空白検査も成功。
UIKitの実行はLinuxではできず、記載Swift設置先もない。実UIの改善効果は未評価。
製品・Parser・更新文面は4fb54a8から差分0。現行377は取消さず同じソースで監視する。
377の単項目26は623.062秒・失敗0で成功。事前検査9／12成功・1失敗、26 A／Bは実行中。
公開版と固定Sourceは368のまま。GPT-6.1 Sol／Highの最終コード差分確認は重大指摘なし。
実際のコード差分を確認済みpatchとバイト一致で照合した。次のActionsも事前確認する。

## 2026-10-12 全体377：26原本変更成功・3項目の診断AX照会失敗

4fb54a8・38197595058・試行1の原本変更26は255.928秒・失敗0でsuccess。
3項目26は339.171秒・失敗1、確認tap後の診断用frame再照会で停止した。
詳細と未確定範囲は[U62](ui-test-failures.md)へ保存した。
必須事前検査は8／12成功・1失敗、通常26 A／Bと単項目26は実行中。
全体は公開不可だが、Actionsは取消さず残るケースも最後まで確認する。
製品は変更なし。377の公開物・固定Source更新はなく、通常Latestは368のまま。
元の3資料の実機解析は未確認。次の試行前にこの失敗記録をpushする。

## 2026-10-12 全体377：27 A成功・26の全系統開始

4fb54a8・38197595058・試行1の27 A・job114643919495はsuccess。
元の通常14件は1675.564秒、別Runner通知1件は51.213秒で失敗0。
行除外の実操作・確認取消・103行保存・再起動保持は280.896秒で成功した。
年度選択237.999秒、処理中保持100.803秒も成功。boot325.3秒・build101.6秒。
27の通常A／Bと手動訂正3ジョブが全て成功し、必須事前検査は7／12成功。
26 A・job114652344006と手動訂正26の3ジョブが開始した。
26 Aは配布SDK27.0・実26.5の事前照合から実行し、まだ結果は未評価。
Actionsは取消さず全26・公開まで監視する。元の3資料の実機解析は未確認。
公開版と固定Sourceは368のまま。

## 2026-10-12 全体377：27 B成功・26 B開始

4fb54a8・38197595058・試行1の27 B・job114643919504はsuccess。
元の通常11件は1203.373秒、別Runner通知1件は139.377秒で失敗0。
VoiceOverと追加文字サイズ3条件（23.478／22.862／26.080秒）も成功した。
27 Bの成功後、26 B・job114650059023が開始した。
27 Aは実行中。必須事前検査は6／12成功であり、公開前の全検証は未完了。
製品と公開ソースは固定し、Actionsは取消さず全結果を確認する。
公開版・固定Sourceは368のまま。元の3資料の実機解析は未確認。

## 2026-10-12 全体377：手動訂正27の全3ジョブ成功

4fb54a8・38197595058・試行1の手動訂正27は全3ジョブ成功した。
原本変更は293.818秒、3項目の個別確認と4項目拒否は546.189秒、
単項目の未確認チェックと背景復帰は643.982秒、いずれも失敗0。
準備・ビルド・UI時間は別々に取得し、各ケースの実操作と完了を確認した。
必須事前検査は5／12成功。通常27 A・B、26の各画面検査と公開は未完了。
Actionsは取消さず、製品・公開対象ソースは固定したまま監視する。
元の3資料の実機解析は未確認。公開版と固定Sourceは368のまま。

## 2026-10-12 全体377：配布検査・NativeとDevelopment95成功

4fb54a8・38197595058・試行1の配布検査はPython184件・67.249秒と
公開方針7件・0.012秒で成功。Nativeは535件・予定skip1・失敗0、96.171秒で成功した。
Native準備・ビルド・検査は242.9秒。旧P01／P12の同一SHA一度の再解析ケースも成功。
Development95はPython184件・57.814秒、Swift474件・55.315秒で成功した。
任意Nativeの予定skipをSDK検査へ加算しない。
まだ全体の画面検証と公開は完了しておらず、必須事前検査は2／12成功。
元の3資料の実機解析は未確認。公開版と固定Sourceは368のまま。

## 2026-10-12 全体377開始：同一ソースの全13と公開まで監視

4fb54a8・[38197595058](https://github.com/n624-dev/takupoke-ios/actions/runs/38197595058)・
試行1を開始した。26 Aの元の全ケースと別Runner通知を配布SDK27.0／実26.5で比較する。
他の検査と公開条件は維持し、失敗後も取消さず全結果を確認する。
製品と更新文面は373da5fから変更なし。元の3資料の実機解析はまだ未確認。
同一ソースのDevelopment95・38197543550も監視する。
両開始前のGPT-6.1 Sol／Highコード差分確認、全未送信コミットの空白検査、
公開対象の固定とリモートHEAD確認を行った。全13と公開証跡の確認前は成功としない。
公開版と固定AltStore Sourceはまだ368のまま。

## 2026-10-12 全体26 Aを配布SDKへ合わせる準備

診断57のrows成功後、一覧をios-release、失敗索引をU59／U60／U61で検索した。
通常26 Aだけ配布用Xcode27.0へ合わせ、実SDK27.0と実Runtime26.5を事前確認する。
元の14件と別Runnerの通知は維持する。26 B・手動訂正・27・Native・全13ゲート、
各ケースの実操作・期限・期待値は変えない。製品の追加変更はない。
診断で使った準備処理を33行の共有helperへ移し、両workflowから呼ぶ。
既存の架空事前検査も共有helperを実行し、実SDK拒否・Runtime取得と拒否・
export回収の条件を維持する。workflow契約は26 Aの事前処理順序と、
26 Bの従来構成保持を確認する。対応一覧へhelperを登録した。
focused成功は原因の証明や全体検査の代用にしない。全体26 Aは未評価。
LinuxのPython184件・19.537秒・環境限定skip7、一覧342登録ファイルと
差分空白検査は成功。GPT-6.1 Sol／Highがmainからのコード差分を確認し、
意図外変更・検証弱体化の重大指摘はなかった。

## 2026-10-12 診断57：配布SDK27.0／実26.5のrows成功

ab42f32・[38196063295](https://github.com/n624-dev/takupoke-ios/actions/runs/38196063295)・
試行1はsuccess。実SDK27.0、取得・export回収後の実Runtime26.5を確認した。
既存rows一件は166.935秒で成功。初回起動、実Switch、確認取消と採用、
103行の除外保存、アプリ再起動後の保持という期待値を維持した。
build112.1秒・boot55.1秒・UI260.1秒。
初回と再起動後のpid70539／74581のinit／readyを確認した。
U59の原因確定や、Xcode26.6の不具合修正とは扱わない。
26 Aの全ケースと通知を配布SDKで比較する次の全体実行は未評価。
26 B・手動訂正の実行構成と全13ゲートは維持し、製品やUI操作は変更しない。
Development94はPython184件・59.655秒、Swift474件・45.221秒で成功。
任意Nativeは予定skip。元の3資料の解析、実機導入、公開は未完了。

## 2026-10-12 診断準備：取得物の形式より実Runtime状態を確認

U61の記録をpush後、一覧を診断workflow名、失敗索引をU61／U60／exportedBundleで検索。
取得直後のsimctl照会で利用可能な26系があれば不要なimportを省く。
未installの場合だけdmg一件を要求する従来import経路を使う。
所有export領域の回収後にも改めて照会し、実26.5という最終条件を維持する。
別版auto-install、欠落、取得失敗は拒否する。製品・UI・配布構成は変えない。
Linuxのrunner契約12件・14.060秒で失敗0。既存ケースへauto-installの架空条件を
加え、不要なimportなし・別版拒否・export回収を動作検査した。
Python184件・19.825秒・環境限定skip7、一覧341登録ファイルと差分空白検査は成功。
GPT-6.1 Sol／Highによるコード差分確認で重大指摘なし。
元のrowsケースは診断55／56でまだ実行できておらず、復旧品質・起動原因は未評価。

## 2026-10-12 診断56：版指定取得成功、旧形式の要求で事前停止

607631d・[38195655722](https://github.com/n624-dev/takupoke-ios/actions/runs/38195655722)・
試行1はfailure。26.5／23F77／arm64を8.52GB取得しInstalling／Doneとなった。
exportはexportedBundle形式だが、事前処理がdmg一件を要求して停止した。
取得後の実際のinstall状態を確認せず旧形式へ固定した実装の誤りである。
rowsの起動・保存・再起動は未評価。所有export領域の回収は完了。
詳細は[U61](ui-test-failures.md)。公開版・製品・UI操作は変更なし。
Development93はPython184件・54.444秒、Swift474件・56.056秒で成功。
任意Native jobの予定skipをSDK検査の成功へ加算しない。

## 2026-10-12 診断26.5 Runtimeの版指定準備

U60を記録・pushした後、一覧を診断workflow名、失敗索引をU60／runtime／SDKで検索。
Appleの[追加コンポーネント手順](https://developer.apple.com/documentation/xcode/downloading-and-installing-additional-xcode-components)
に従い、診断26／SDK27.0で26系Runtimeがない場合だけ26.5を一度取得・importする。
取得600秒・import180秒を上限とし、失敗を伝播する。
exportは所有TemporaryDirectoryへ限定し、成否にかかわらず回収する。
インストールしたRuntimeは使い捨てHosted Runnerの廃棄時に回収される。
既存26系が別版なら上書きせず拒否。取得後も実Runtime26.5を要求する。
配布構成・製品・fixture・UIの操作と期待値は変えない。

Linuxの実Bash事前検査を架空コマンドで確認し、指定版の一度の取得、
取得／import失敗、画像欠落、別版、import後の非availableを拒否した。
最終差分のrunner契約12件・13.170秒で失敗0。登録済みだが利用不可の26系も
取得せず拒否するよう中立レビューの指摘を反映した。最初のローカル実行は架空コマンドの
改行escape不足で失敗し、escapeを修正した。ネイティブ取得・UIはまだ未評価。
最終差分のPython184件・18.860秒・環境限定skip7、一覧341登録ファイルと
差分空白検査は成功。GPT-6.1 Sol／Highの修正差分レビューで重大指摘なし。
先行Development92はPython184件・46.685秒、Swift474件・73.929秒で成功。
任意Native jobは予定skipであり、SDK検査や配布前全体検査の代用にしない。

## 2026-10-12 診断55：26.5 Runtimeを用意できず、UI未実行

acf884a・[38195173505](https://github.com/n624-dev/takupoke-ios/actions/runs/38195173505)・
試行1は事前検査でfailure。実Xcode27.0／build27A266a／SDK27.0は一致したが、
26系の最高available Runtime26.5という条件を満たさなかった。
rowsの起動・保存・再起動は未評価。条件を緩めて別OSへ変更しない。
Runner版20261006.0244.1の公式搭載一覧にはiOS27.0のみがある。
詳細は[U60](ui-test-failures.md)。公開版・製品実装は変更していない。

## 2026-10-12 iOS26起動失敗：配布SDKとの一致を局所比較する準備

一覧を`application-relaunch-native-probe`で検索し、失敗索引をSDK／Debugger／
U40／U41／U49／U59で検索した。U59は初回setUp、U49は保存後再起動である。
配布IPAのXcode27.0と26側UIのXcode26.6が異なるため、診断workflowだけに
SDK27.0の選択を追加した。実SDK27.0と利用可能な26系Runtimeの最高版26.5を
事前確認し、条件を満たさなければUI実行前に失敗する。
通常配布構成と診断の既定SDK26.6は維持する。
既存rowsケースを一度だけ実行し、初回起動・実操作・保存後再起動を確認する。
製品・fixture・期限・期待値・公開ゲートは変更しない。
ツールチェーンの既知不具合や修正効果は未確認であり、比較成功も原因の証明とはしない。

Linuxのrunner契約12件・12.141秒、Python184件・18.873秒・環境限定skip7、
一覧341登録ファイルの整合性と差分空白検査は成功した。
実SDK／RuntimeとネイティブUIは未評価。
GPT-6.1 Sol／Highがコード差分2ファイルを確認し、重大指摘はなかった。

## 2026-10-12 全体376完了：11事前検査成功・26 A起動失敗で公開skip

373da5f・実行38188845694・試行1はfailureで全ジョブ完了した。取消しはない。
26 Aは元の14件・失敗2・1248.584秒。build106.2秒・boot394.8秒・UI1329.6秒。
最初のcaseのsetUpと次caseの起動で失敗し、通知区間は未実行。
failed processのpid18555／18577のinit-enter記録はなかった。
後続pid18848のseedは約1秒、次pid19687は約0.23秒で完了した。
これは最初のprocessの終了原因や、記録前の到達範囲を証明しない。
終了時serviceログは直前10分のみで、約20分前の失敗時刻を含まなかった。
下位codeの観測追加を、起動不具合の解消・原因確定とは扱わない。

26 Bは11件・予定VoiceOver skip1・1083.980秒・失敗0。
設定222.116秒・リンク82.637秒、別Runnerの通知1件・194.977秒も成功。
文字サイズ3条件各1件・30.766／24.291／27.254秒・失敗0。
build103.2秒・boot235.5秒。通知用の新規device boot60.2秒・UI250.6秒。
その他の11事前検査は成功したが、公開は依存条件でskipとなった。
376のIPA・Release・固定Source更新はなく、通常Latestは368のまま。
失敗詳細は[U59](ui-test-failures.md)。元の3資料の実機解析は未確認。

## 2026-10-12 全体376：通常26 Aの初回起動失敗を途中確認

373da5f・実行38188845694・試行1の26 Aの途中ログで、最初のcaseのsetUpにある
app.launchがtimeout、71.998秒で失敗した。除外操作と保存には到達していない。
直後の空データ設定caseもpid 0のbackground assertion取得失敗、15.105秒。
その後の年度入力・worker解除などは成功したが、起動失敗を救済しない。
詳細は[U59](ui-test-failures.md)。初期化の到達範囲と下位原因はまだ未確認。
末尾のlifecycle確認を待ち、製品・SDK・操作・期限の変更はまだ行わない。
全体376は公開不可だが、Actionsは取消さず残る26 A／Bを最後まで確認する。
27 A／B、手動訂正全6ジョブ、PythonとNativeは成功済み。
376の新しい配布物はなく、通常Latestは368のまま。

## 2026-10-12 全体376：手動訂正の全6ジョブ成功

26の3項目個別確認と4項目拒否は1件・359.332秒・失敗0で成功。
boot56.6秒・build257.9秒・UI405.0秒。
26の単一訂正・独立確認・背景復帰・再起動保存は1件・569.477秒・失敗0で成功。
boot131.7秒・build352.9秒・UI617.3秒。
26の原本変更拒否と前回正常結果の保持は1件・378.405秒・失敗0で成功。
boot130.3秒・build600.0秒・UI441.6秒。
同じ373da5f・実行38188845694・試行1で手動訂正26／27の全6ジョブが成功した。
残る検査は通常26 A／B。全13条件・公開可能はまだ未確認。
主担当による取消しや追加試行はない。学校原本は使っていない。

## 2026-10-12 全体376：27 B成功・26の全系統開始

27 Bは元の11件・1267.405秒・失敗0で成功した。
別Runnerの通知は1件・145.391秒・失敗0。文字サイズ3条件も各1件、
24.263／23.050／25.052秒・失敗0で成功した。VoiceOverも元の期待値で成功。
build102.2秒・boot121.1秒・元のUI1364.8秒・通知UI181.9秒。
同じ373da5f・実行38188845694・試行1の27側必須検査がすべて成功した。
26 Aに加え、26 B（job114624342154）と手動訂正26の全3ジョブが開始した。
26側・全13条件・公開可能は未確認。追加試行や取消しは行っていない。

## 2026-10-12 全体376：27 A成功・26 A開始

27 Aは元の14件・1584.490秒・失敗0で成功した。
年度入力171.880秒、worker解除108.277秒も元の期待値で成功。
別Runnerの通知は1件・52.436秒・失敗0で成功した。
build61.0秒・boot79.0秒・元のUI1704.7秒・通知UI65.8秒。
観測だけの変更による改善効果や、起動の下位原因の解消は証明しない。
対応26 A（job114624106481）が開始した。27 Bは引き続き進行中。
同じ373da5f・実行38188845694・試行1の全13条件と公開はまだ未確認。

## 2026-10-12 全体376：手動訂正27の全3ジョブ成功

単一訂正・独立確認・背景復帰・再起動保存は1件・696.802秒・失敗0で成功した。
boot208.2秒・build321.1秒・UI767.5秒。
同じ373da5f・実行38188845694・試行1で、手動訂正27の全3ジョブが成功。
通常27 A／Bは進行中。対応26側・全13条件・公開可能はまだ未確認。
個別成功を全体合格やOCR品質へ流用せず、Actionsを取消しなしで監視する。

## 2026-10-12 全体376：手動訂正27の2ケース成功

3項目の個別確認と4項目拒否は1件・393.318秒・失敗0で成功した。
boot73.3秒・build166.2秒・UI513.6秒。
原本変更拒否と前回正常結果の保持は1件・264.899秒・失敗0で成功した。
boot98.5秒・build312.8秒・UI318.7秒。
同じ373da5f・実行38188845694・試行1。単一訂正と通常27 A／Bは進行中。
全13条件・公開可能とは記載しない。主担当による取消しや追加試行はない。

## 2026-10-12 全体376のPython／Nativeと開発91成功

同じ373da5f・全体38188845694・試行1のPython184件は46.216秒・失敗0で成功。
Native PDF・復旧は535件・予定skip1・92.174秒・失敗0で成功した。
Swift packageの準備込み239.0秒。旧P01/P12の同一SHA再解析と罫線の回帰caseも成功。
開発91はPython184件・57.693秒、portable Swift474件・56.081秒、失敗0で完了した。
任意Native SDK比較は未指定の予定skipであり、全体のNative検査には含めない。
通常27 A／Bと手動訂正27の全3ジョブは進行中。これらの成功を全13条件へ流用しない。
公開処理は未開始。元の3資料の実機復旧・OCR品質の合格は未確認。

## 2026-10-12 起動観測ソースで全体376と開発91を開始

ソース373da5f50b421838bbd5f190a3cc39b3c222f978をfeature／mainへpushした。
開始前にGPT-6.1 Sol／Highが固定した2ファイルのコード差分だけを確認し、
mainのb9289aeとの差分も同一であることを再確認した。重大指摘なし。
未送信の各コミットと作業差分の空白検査も成功した。

[全体376](https://github.com/n624-dev/takupoke-ios/actions/runs/38188845694)と
[開発91](https://github.com/n624-dev/takupoke-ios/actions/runs/38188845455)は同じソース・試行1で進行中。
観測は補強したが、起動の下位原因と一般的な解消は未確認。
製品のPDF修正、元の全case・実操作・期限・期待値・公開ゲートは変更していない。
Focusedは今回追加せず、配布前の全検証を確認する。Actionsは失敗しても取り消さない。
376のIPA・Release・固定Sourceはまだ公開しておらず、通常Latestは368のまま。

## 2026-10-12 U58の下位エラー観測を補強

編集前にtest_catalogでtools/test-app-ui.sh／notification_service_traceを検索し、
UI失敗索引をlaunch／RequestDenied／NoSuchProcess／U40／U41／U49で検索した。
375の失敗U58は次の試行前にc7df8b9で記録・push済み。
U40の同一device長時間batch後と異なり新しいdeviceであり、U49の保存後再起動とも異なる。
SpringBoardと通知serviceは事後もrunning。アプリinit到達の証拠はない。
既存診断は下位NSErrorを固定語へ変換してcodeを落としていたため、下位原因を判別できない。

Apple Forumsの[750079](https://developer.apple.com/forums/thread/750079)と
[741154](https://developer.apple.com/forums/thread/741154)も同じ上位domain群を報告するが、
下位POSIX codeは153／111と異なり、Xcode15・別プロジェクトの事例である。
この一致を今回の原因やRosetta・SDK変更の根拠とはしない。

変更は既存の読み取り専用OSログ観測だけ。対象bundleに限ってrunningboardd／launchdも読む。
既存の固定語と件数上限を維持し、固定5domainのInt32範囲codeを1event最大8件追加する。
UserInfo・failure reason・bundle名・任意文字列は出力しない。
アプリ、fixture、実操作、SDK、期限、case選択、合格条件は変更していない。
同じ挙動を直したとの主張はせず、再発時に下位原因を判別するための観測変更である。

既存の観測contractと追加2件で、ネストしたcode、対象bundle／service限定、
未知domain・範囲外・過大値の拒否、最大件数、非公開文字列の非出力を確認した。
Linux Python184件（host依存skip7）、18.235秒・失敗0。
catalog341ファイル、差分空白も成功。Apple上の観測と全体検証は未実行。

## 2026-10-12 全体375完了：通知caseの初回起動失敗で公開不可

同じb9289ae・実行38182423428・試行1はfailureで全ジョブ完了した。取消しはない。
26 Aの元の14件は1542.733秒・失敗0。年度入力130.157秒・worker解除104.435秒も成功。
その後の別Runner・新規所有deviceで、通知caseの最初のapp.launchがタイムアウトした。
1件・83.592秒・失敗1。通知操作の前であり、許可要求の成否は未評価。
起動前のSpringBoard応答は確認できたが、アプリ初期化到達は記録から証明できない。
詳細は[U58](ui-test-failures.md)。製品コード変更や起動の再試行は行っていない。

その他の11必須検査は成功した。Python182件、Native535件（予定skip1）、
27 A／B・26 B、手動訂正の全6ジョブが成功。
通常の画面caseは両OSとも元のA14件／B11件の条件で成功している。
起動失敗を全体の合格へ流用せず、公開ジョブは依存条件でskipとなった。
375のIPA・Release・AltStore更新はなく、公開済みLatestは368のまま。
元の3資料のiPhone実機での解析と、新しい配布版の導入は未確認。

## 2026-10-12 全体375：26 B成功・残る検査は26 A

26 Bは元の11件・予定VoiceOver skip1・1137.308秒、失敗0で成功した。
設定case272.252秒・リンク105.317秒も元の条件で成功。
別Runnerの通知1件・245.747秒と、文字サイズ3条件各1件・35.929／25.284／30.073秒も失敗0。
build84.3秒・boot112.9秒・元のUI1261.9秒。通知用boot189.9秒・UI305.5秒。
26 Aの途中ログは11件まで成功。年度入力130.157秒、worker解除104.435秒も成功した。
途中成功を全体合格には流用しない。
同じb9289ae・実行38182423428・試行1の残る26 Aを確認し、公開処理はまだ開始していない。

## 2026-10-12 全体375：手動訂正の全6ジョブ成功

26の3項目個別確認と4項目拒否は1件・657.025秒、失敗0で成功した。
boot316.2秒・build188.8秒・UI744.3秒。正常な完了はUIの操作・元の期待値で確認した。
27／26の手動訂正6ジョブが同じb9289ae・実行38182423428・試行1で成功した。
残る検査は26 A／Bで、公開処理はまだ開始していない。
全13条件・公開可能とは記載せず、主担当による取消しもない。

## 2026-10-12 全体375：手動訂正26の2ケース成功

原本変更拒否と前回正常結果の保持は1件・325.708秒、失敗0で成功した。
boot179.6秒・build385.7秒・UI386.5秒。
単一訂正・独立確認・背景復帰・再起動保存は1件・576.718秒、失敗0で成功した。
boot129.6秒・build254.2秒・UI618.4秒。
同じb9289ae・実行38182423428・試行1。26の通常A／Bと3項目訂正は未完了。
全13条件・公開可能とは記載しない。主担当はActionsを取消していない。

## 2026-10-11 全体375：27 A成功・26の全系統開始

27 Aは元の14件・2193.879秒、失敗0で成功した。
U56の年度入力274.156秒、U57のworker解除127.228秒も元の操作・期待値で成功。
失敗時だけの追加診断は発火せず、原因解消や診断変更の改善効果は証明しない。
別Runnerの通知1件・79.213秒も失敗0。build98.8秒・boot74.6秒、
元のUI2470.1秒・通知UI110.8秒。追加の試行・待ち時間延長は行っていない。

27の通常A／B・手動訂正3ジョブがすべて成功し、対応26 Aと
26の手動訂正3ジョブが開始した。先行する26 Bも引き続き監視する。
同じb9289ae・実行38182423428・試行1の26側は未完了で、全13条件や公開可能とは記載しない。

## 2026-10-11 全体375：27 B成功・26 B開始

27 Bは元の11件・1014.788秒、失敗0で成功した。
設定case244.229秒、リンク71.795秒、VoiceOver61.514秒も元の期待値で成功。
別Runnerの通知1件・191.697秒と、文字サイズ3条件各1件・30.164／30.500／32.537秒も失敗0。
build71.7秒・boot47.0秒・元のUI1121.8秒・通知UI217.6秒。
原因・一般的な安定性の証明とはしない。
対応26 B（job114605192755）が開始した。27 Aは未完了。
同じb9289ae・実行38182423428・試行1の残りを確認し、全体合格・公開可能とは記載しない。

## 2026-10-11 全体375：手動訂正27の3ケース完了

単一訂正・独立確認・背景復帰・再起動保存は1件・863.199秒、失敗0で成功した。
boot103.1秒・build368.9秒・UI917.4秒。
27の手動訂正3ジョブがすべて成功した。通常27 A／Bは未完了で、
依存条件の26側もまだ開始していない。全13条件・公開可能とは記載しない。
27 Bの途中ログでは元の6ケースが成功している。途中ログをジョブ全体の合格へ流用しない。
同じb9289ae・実行38182423428・試行1を継続監視し、取消しは行わない。

## 2026-10-11 全体375：手動訂正27の2ケース成功

3項目個別確認と4項目拒否は1件・402.076秒、失敗0で成功した。
boot68.3秒・build202.4秒・UI438.1秒。
原本変更拒否と前回正常結果の保持は1件・289.440秒、失敗0で成功した。
boot116.5秒・build432.8秒・UI331.9秒。
同じb9289ae・実行38182423428・試行1。単一訂正と通常画面は実行中で、
全体合格・公開可能とは記載しない。主担当はActionsを取消していない。

## 2026-10-11 全体374完了・375のPDF検証成功

[全体374・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38178184681)は最終failure。
残っていた26 Bは元の11件・予定VoiceOver skip1・1249.763秒、失敗0で成功した。
別Runnerの通知1件・183.323秒と、文字サイズ3条件各1件・28.710／26.102／28.515秒も失敗0。
26の設定235.474秒・リンク80.805秒が成功したが、27 AのU56／U57は相殺しない。
全ジョブを最後まで確認し、主担当による取消しはない。依存条件により26 A・
訂正26の3ジョブ・publisherは未実行。374のIPA／Release／固定Source更新はない。

375は同じb9289ae・試行1で監視中。
DistributionのPython182件・80.316秒と独立したpolicy7件・0.011秒が失敗0。
Native535件・予定skip1・92.322秒も失敗0。build／test全体202.7秒。
重ならない罫線の取得、重なる罫線の拒否、同じ旧P01／P12の一回再解析を確認した。
実資料3種・全文復旧率・モデル品質の合格とは分ける。画面検証は未完了で公開しない。

## 2026-10-11 対象54成功・同じ候補で全体375

[対象54・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38181660895)は
元の2件・254.218秒、失敗0で成功した。年度入力151.676秒、処理中の画面保持と
実解除・正式更新・原本更新102.543秒。build64.2秒・boot79.8秒・UI330.0秒。
今回のfocusedではU56／U57が再発せず、原因解消・診断ログの効果は証明しない。
[開発90](https://github.com/n624-dev/takupoke-ios/actions/runs/38181496660)も成功。
Python182件・43.013秒、Swift474件・55.607秒、失敗0。Nativeオプションは予定未実行。

同じb9289aee8a1f4811b2155673ed29657dab556cd5を凍結してmainへpushし、
[全体375・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38182423428)を開始した。
製品・操作・待ち時間・合格条件を変えず、全体での再発時には追加した状態を観測できる。
開始前に同じ1エージェントがmainとのコード差分5ファイルだけを再確認し、
重大な意図外変更・値注入・検証弱体化は確認されなかった。
主担当が差分一致、clean、未送信5コミットの差分検査を確認した。
対象54の成功を全13条件の代わりにせず、374の残る26 Bも停止せず最後まで確認する。
公開版／固定AltStore Sourceは368のまま。実資料3種・実機導入は未確認。

## 2026-10-11 U56／U57：失敗時の状態だけを追加観測

元の年度入力とworker終了の操作・10秒・期待値は維持する。
待機結果をXCTWaiterで受け、completed以外は元と同じく明示的に失敗させる。
失敗したときだけ現在の年度値とkeyboard個数、workerのbusy／解放／完了を読む。
年度出力は16byte以内ASCII数字だけ。worker／surfaceは固定stateの完全一致だけを出力し、
未認識の文字列はunknownにする。非公開KVCは追加しない。元資料・本文・画像は記録しない。
これは観測不足を埋める比較で、製品修正や原因解消を示すものではない。
既存2ケースをupdatesとして選択可能にし、元のshard／gateは維持する。
既存ケースが同じ不合格を検出しており、重複する新しいシナリオは追加しない。
既存manifest契約で欠落・重複・失敗・skip・余分ケースを拒否する条件も確認した。

Linuxの全Python182件・17.753秒は失敗0、予定skip7。一覧341登録と差分検査も整合。
同じGPT-6.1 Sol／Highの1エージェントが5コードファイル差分だけを確認した。
指摘された未フィルタ出力とKVCを除き、修正差分の再レビューで重大問題は確認されなかった。
ソースb9289aee8a1f4811b2155673ed29657dab556cd5を凍結し、
[開発90](https://github.com/n624-dev/takupoke-ios/actions/runs/38181496660)と
[対象54](https://github.com/n624-dev/takupoke-ios/actions/runs/38181660895)を開始した。
対象54はiOS27／SDK27.0で既存2ケースを一回実行する。
Swift／実UIの結果は未確認。374の27 Aは最終14件・2失敗・1718.072秒。
失敗後AXログは4MiB超過のlimitedで原因特定できず、374の残りも取消しせず監視する。

## 2026-10-11 全体374：27 B成功と27 Aの別の失敗

27 Bは元の11件・1205.620秒、通知Runner1件・141.604秒、
文字サイズ3条件各1件・24.064／22.939／25.461秒が失敗0で成功した。
設定case307.683秒で、再起動後pid43818の実setter before1／after0も成立した。
VoiceOver57.449秒も元の期待値で成功。原因や一般的な安定性の証明とはしない。
対応26 Bが開始しており、完了まで確認する。
27の3項目訂正は1件・803.052秒、失敗0で成功した。
boot83.3秒・build358.7秒・UI857.0秒。26 Bのリンクcaseも80.805秒で成功したが、
残りは未完了。374の公開不可は変わらない。

27 Aの途中ログには年度入力71.211秒とworker終了67.670秒の2失敗があり、U56／U57へ記録した。
年度はキーボード表示・typeText後の値一致、workerは開始成立後の終了で失敗している。
最初の説明の「focus／開始失敗」を訂正し、どちらの原因も未確定とする。
既存対応一覧、年度／入力／busy／workerの失敗索引、U04／U05と既存入力記録を検索した。
今回不足している実入力値／keyboard個数、解放／完了値を失敗時だけ観測する。
操作・期限・gate・元の採用規則を変えず、2ケースだけを比較する。374は公開しない。

## 2026-10-11 全体373の監視完了・374の途中確認

[373・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38174507842)は最終failure。
残っていた26 Aは元の14件・1724.871秒、別Runnerの通知1件・79.566秒で失敗0。
373の全ジョブを最後まで確認し、主担当による取消しはない。
既知のU55／27 B失敗は保持し、依存条件で26 B・訂正26の3ジョブ・publisherは未実行。
373の新しいIPA／Release／固定Source更新はない。

[374](https://github.com/n624-dev/takupoke-ios/actions/runs/38178184681)は同じbd5ddb7・試行1で監視中。
DistributionのPython182件・114.769秒、Native535件・予定skip1・93.382秒が失敗0。
Nativeのbuild／test全体は233.4秒。同じP01/P12の一回再解析も成功した。
原本変更拒否27は1件・413.654秒、単一訂正27は1件・702.306秒で失敗0。
実資料3種・全文復旧率・モデル品質の合格とは分ける。残りは未完了で公開しない。

## 2026-10-11 対象53成功・同じソースの全体374へ

[対象53](https://github.com/n624-dev/takupoke-ios/actions/runs/38177340677)は
元の設定ケース1件・330.491秒、失敗0。4回の物理操作と0→1→0→1→0のUI／保存を確認。
再起動後の新pid29194で実setterのbefore1／after0、次の再起動でもOFFの保持が成立した。
build50.3秒・bootstatus73.8秒・UI402.7秒。query再取得の原因や安定性はまだ証明しない。
[開発89](https://github.com/n624-dev/takupoke-ios/actions/runs/38177159870)も成功。
Python182件・60.940秒、Swift474件・72.902秒、失敗0。Nativeオプションは予定未実行。

同じbd5ddb76b12440dfd7ab123df353fbf24efeedd7を凍結したままmainへpushした。
[全体374・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38178184681)で
元の全13必須チェックを確認する。開始前に同じ1エージェントがmain1606222との
コード差分1ファイルだけを再確認し、重大な意図外変更・検証弱体化は確認されなかった。
主担当がimmutable差分一致、clean、未送信11コミットの差分検査を確認した。
対象53の成功を全体合格に代用せず、373の26 Aも停止せず最後まで確認する。
公開版／固定AltStore Sourceは368のまま。実資料3種・実機導入は未確認。

## 2026-10-11 対象53：再起動後の設定queryだけを比較

ソースbd5ddb76b12440dfd7ab123df353fbf24efeedd7を凍結し、
[対象53・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38177340677)で
元の設定ケースをiOS27／Xcode27.0で実行する。
[開発89](https://github.com/n624-dev/takupoke-ios/actions/runs/38177159870)も完了まで確認する。
開始前の中立なコード差分レビューと差分検査を終え、製品と元の期待値は変更していない。
対象ケース成功を全13条件の代わりにせず、再起動後queryの原因・効果は未確認とする。

全体373の27 Aは元の14件・1768.421秒、別Runnerの実通知1件・65.414秒で失敗0。
資料詳細95.857秒も成功した。26 Aはその成功後に開始しており、取消しせず監視する。
27 B失敗による全体373の公開不可は変わらず、通常Release／固定Sourceは368のまま。

## 2026-10-11 開発88成功・全体372の26 Bリンク失敗

ソース1606222の開発88は2必須ジョブ成功。Python182件・91.530秒、
portable Swift474件・71.278秒で失敗0。Nativeオプションは予定未実行。
対象52は実2件・181.706秒・失敗0。資料詳細89.792秒、初期設定91.914秒で成功。
実footer2回の一意・表示枠・hittabilityと専用の一回操作を確認した。
build91.7秒・bootstatus96.2秒・UI281.9秒。成功から下位AX原因の解消は断定しない。
新ソースの全体確認では元のリンクケースも維持する。U54の製品原因は未確定で、
同じ操作点を往復する仮説修正は加えない。対象52の成功をU54や全13条件へ流用しない。
372の26 Bで元のリンク再起動ケースが176.396秒で失敗し、U54へ保存した。
独立した架空画像をハッシュ照合して確認し、原画像をGitへ保存しない。

公開検索でAppleのcontentShape／contextMenu契約とXcode27 release notesを再確認した。
[contentShape](https://developer.apple.com/documentation/swiftui/view/contentshape(_:_:eofill:))は
interactionとcontextMenuPreviewを区別し、preview形状はhit-testingを変えない。
今回に一致する公式修正・原因の根拠は見つからず、preview形状やSDKの変更はしない。
[XCTestのフォーラム809989](https://developer.apple.com/forums/thread/809989)は
asyncテスト失敗後のRunner再起動とretryの問題で、この同期リンクcaseの長押し不発は証明しない。
他環境の対処を根拠なく適用せず、対象52と26 Bの残りを取消しせず監視する。

## 2026-10-11 U55後：再起動後の同じIDのqueryを再取得

対応一覧とU43／U52／U55を検索し、最初の3操作は成立、再起動後の4操作目だけsetter未到達を確認。
同じcase内のai／storedをvarにし、既存の二回の再起動・設定画面入場後に同じIDでqueryを作り直す。
値は書き換えない。元の4回の物理tap、0→1→0→1→0のUI／保存、45秒、二回の
保存後再起動とOFFの復旧阻止を維持する。製品・操作点・SDK・VoiceOverは変更しない。
この候補は古いqueryを保持する条件だけの比較で、原因や効果はまだ未証明。
既存ケースが同じ失敗を検出しているため、重複シナリオや期待値の変更は追加しない。

Linuxのmanifest26件・1.937秒、全Python182件・17.192秒が失敗0、全体の予定skip7。
一覧341登録と差分検査も成功した。Swift／実UIはこのホストで未実行。
同じGPT-6.1 Sol／Highの1エージェントがimmutableな1コードファイル差分のみを確認し、
値注入・追加操作・重大な検査弱体化は確認されなかった。効果は差分だけでは証明できない。
373の残りは取消しせず監視し、次は同じ元の設定ケースだけをiOS27で確認する。

## 2026-10-11 全体373：再起動後のAI/OCR操作が再発

同じ1606222・試行1の27 Bは元の11件中1失敗、1379.984秒。
AI/OCR設定は最初の3回成功後、再起動後の4回目だけUI／保存値が1のままで失敗した。
古いプロセスのsetter3回は実行、新pidにsetter記録なし。U55へ保存した。
リンク27は87.469秒、VoiceOverは65.424秒・18move・元の読み上げ3項目で成功。
この成功を26のリンク失敗や再起動後Switchの合格へ流用しない。
失敗後のAX観測は4MiB超過でlimited。今回は失敗時刻が10分窓内だが原因は未確認。
通知／追加文字サイズ／26 Bは未実行。27 Aは取消しせず完了まで確認する。
次の比較前にU43／U52／U55とtest_catalogの対応を検索した。
同じIDのUI queryを新プロセス入場後に作り直す候補で、古いquery原因の仮説を小さく比較する。
既存4回の一回tap・両方の値・45秒・二回の保存／再起動・OFF時阻止を変えない。
製品・SDK・VoiceOver・操作点の変更は行わない。候補の効果は未確認。

## 2026-10-11 全体372の監視完了

[372・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38170244888)は最終failure。
残りの26 Bも完了まで確認し、こちらから取消操作をしていない。
実11件・予定VoiceOver skip1・失敗1、1295.583秒。リンクの再起動後追加だけが失敗した。
AI設定266.537秒を含む9件は成功だが、リンク保持caseや全体合格に流用しない。
26 Bの通知Runner／追加文字サイズ、26 A、訂正26の3ジョブは依存条件で未実行。
必須publisherもskip、新しいIPA／Release／固定Source更新はない。
最後のAX診断は4MiB超過でlimited、直近10分はリンク失敗時刻を含まない。
下位原因は証明できず、診断が実行できたことと原因特定を区別する。
373は別の1606222・試行1で監視中。同じ元の全13必須条件を維持する。

## 2026-10-11 全体373：同じ候補を全13条件で検証

対象52・開発88で確認した16062226956b3c4faa220fc802ef0cc60ec8a277をそのままmainへpushし、
[全体373・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38174507842)を開始した。
開始前に同じGPT-6.1 Sol／Highの1エージェントがmain bf1749aとの差分4コードファイルだけを
再確認し、重大な意図外変更・検証弱体化の新しい具体的な問題は確認されなかった。
immutable差分との一致と未送信各コミットのdiff-tree --checkを主担当が確認した。
製品PDF・VoiceOver・通知・配布shard／gateの変更はない。
対象52の成功は全体成功に代用しない。U54のリンクケースも条件を変更せず保持する。
現在の失敗から原因未確認の製品修正は加えず、新ソースの包括的確認で再起動を含む
元の機能保証を確認する。未成功なら公開しない。372も停止せず監視を継続する。
通常Latest／固定AltStore Sourceは368のまま。実資料3種は未確認。
373のDistributionはPython182件・60.915秒、別の公開方針7検査・0.006秒、失敗0。
一覧341登録も整合。原本変更27は実1件・348.017秒・失敗0で成功した。
bootstatus72.8秒・build148.1秒・UI478.0秒。元の原本変更拒否と前回正常結果保持を確認。
このログにInvalid frame dimensionはないが、一般的解消の証明とはしない。
Nativeは535件・予定skip1・失敗0、92.733秒。build／test全体240.8秒。
独立した罫線8条件の取得、文字と重なる描画の拒否、同じP01/P12の一回再解析も通過した。
実資料3種／時間割全文の復旧率／OCR・モデル品質の合格は示さない。
3項目訂正27は実1件・555.462秒・失敗0、元の各確認と4項目拒否を維持した。
bootstatus108.4秒・build318.3秒・UI610.6秒。warningなしは一般的解消の証明にはしない。
単一訂正27も実1件・691.537秒・失敗0。bootstatus174.2秒・build477.8秒・UI783.4秒。
未確認から開始する個別ACK、実背景復帰、編集で解除、採用・再起動の条件を維持した。
これで手動訂正27の3ジョブは成功。warningなしを以前の警告の解消とは扱わない。
通常27 A／Bと26側は未完了。

## 2026-10-11 対象52：資料詳細／初期設定の2件を先に確認

候補ソース16062226956b3c4faa220fc802ef0cc60ec8a277を凍結し、
[対象52・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38173617315)で
同じiOS27.0・Xcode27.0の既存2ケースを実行する。
[開発88](https://github.com/n624-dev/takupoke-ios/actions/runs/38173613582)も監視する。
U53に対して変えたのは本文viewportの対象文言再取得だけ。SDK・期待値・再試行を変えない。
対象52が成功しても配布前の全13検査には代用しない。mainはbf1749a・公開版は368のまま。
全体372の26 Bも取消しせず完了まで確認する。実資料3種は未確認。

## 2026-10-11 U53後：本文viewportから文言再照会を除く候補

編集前にtest_catalogでApplicationChecks+Navigation、失敗索引で
時間割ファイル／testFileFailures／snapshot／viewportを検索し、U05・U09・U53を確認した。
372は対象Buttonの存在確認後、viewport計算のlabel再取得で停止した。
本文のtap／visibleがfooter対象かを文言で読み直す処理だけを除き、bodyViewportへ整理した。
現行呼出しは本文の表示・操作用であり、次へは専用tapSetupNextで実枠・一意性・
hittableを検証して一回操作する。本文はfooterの実表示枠を引いたまま、
全包含・6回探索・待機値・hittability・1回tapと全ケースの期待値を維持する。
製品・SDK・VoiceOver・通知・配布gateは変更しない。AX下位原因や候補の効果は未確認。

既存の取得失敗分離と初期設定2ケースをfile-detailsとして個別実行できるようにした。
既存シナリオは十分であり重複追加しない。manifestの既存選択契約へこの2件を加え、
欠落・重複・失敗・skip・余分ケースの拒否を検証する。配布shardの選択は変更しない。
Linuxのmanifest26検査は1.953秒・失敗0。一覧341登録と差分検査は成功した。
全Python182件・16.981秒は失敗0・予定skip7。
同じGPT-6.1 Sol／Highの1エージェントがimmutableなコード4ファイル差分だけを確認し、
重大な懸念・検査弱体化は確認されなかった。全呼出しのfooter専用経路は主担当が検索した。
このLinuxホストにSwift compiler／Xcodeはなく、Appleでの操作確認は別のActionsで行う。

## 2026-10-11 全体372：通常27 Aの設定ボタン照会停止

同じbf1749a・試行1の27 Aは実14件・1失敗、1981.480秒。
時間割ファイルのtap前、Navigation.swiftの表示領域計算で文言再照会が停止した。
U53へ保存した。元の取得失敗分離ケース274.900秒は未完了で、成功扱いしない。
失敗後の新しい読み取り専用AX診断はAppleで実行でき、元の非0終了値も維持した。
4MiB超過でeventsはlimited。10分の観測窓は失敗時刻を含まないため下位原因は未確認。
27 Bの成功、全訂正27成功、Native535件はこの失敗を相殺しない。
残る26 Bは取消しせず監視し、372の公開・固定Source更新は行わない。

## 2026-10-11 U52後：失敗時のOSサービスを読み取り観測

変更前にtest_catalogでnotification_service_trace、UI索引でU43／U50／U52／
No speech／AXVoiceOverAutomationErrorDomainを検索した。観測待ちの比較はU52で失敗し、
待機値や操作を変える追加試行はしない。次は同じ入力2ケースの失敗後に、所有する
Simulatorのlaunchctl listと直近10分のlog showを読み、サービスの状態を採る。
サービス設定・入力の再送・期待値・元の終了コード・SDK・公開ゲートは変更しない。
成功時には追加観測を行わず、観測自体が失敗しても元のテスト失敗は維持する。

公開する内容は既知7サービス名、重複なしの稼働状態とint32終了値、固定語のイベント最大80件。
各イベントは最大24語。原文、任意識別子、学校資料、例外本文は出さない。
新しいAX観測ではstdoutを匿名の所有一時ファイルへ出し、health64KiB／log4MiBと
超過判定用1byte、stderr64KiBだけを読む。5秒／10秒で処理を制限し、ファイルは閉じる。
ディスクへの書込み量自体のbyte上限ではない。既存の通知観測経路は変更しない。
一覧にないサービス名や省略されたログから、不在・正常・原因を断定しない。

Linuxで観測専用10件・0.056秒、実行Runner契約12件・12.014秒が成功。
全Python182件・16.503秒、失敗0・予定skip7。341登録のcatalog、shell構文、差分検査も成功。
固定語の秘匿、重複・範囲外・巨大healthの拒否、実subprocessの出力読取り上限と
失敗コード保持、成功時未観測／失敗時の削除前観測を検証した。AppleでのOS観測は未実行。
製品PDF修正・元の入力2ケース・実資料3種の未確認は維持する。
Actions前に同じGPT-6.1 Sol／Highの1エージェントがコード差分だけを確認した。
最初のservice出力上限の漏れを指摘され修正し、修正後の差分を再確認した。
公開原文・期待値弱体化・終了statusの成功化の新しい具体的問題は確認されなかった。
凍結ソースbf1749a10a8dd65db970191e8e8876a01c0f08b5で
[対象51・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38168701834)と
[開発87・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38168697719)を開始した。
同じiOS27.0／Xcode27.0／入力2ケースを使用し、OS観測は失敗後だけ追加する。
前の全体371の残りも取消さず確認する。main／公開物は更新しない。
開発87は成功。実ログはPython182件・60.038秒、portable Swift474件・55.555秒、失敗0。
任意Nativeは予定skip。Apple UI・元の実資料3種の成功へ流用しない。
対象51もsuccessで完了。実2件・644.786秒、設定562.889秒・VoiceOver81.897秒、失敗0・skip0。
実Switch4回のUI／保存値、再起動後の保持、18回の実moveと元の読み上げ3項目を確認した。
見出しtapまで27.329秒、発話の観測1はその直後で、45秒の待機効果を証明しない。
今回は成功時のため新AX観測は実行されず、Apple失敗時の観測自体は未評価。
build54.3秒・bootstatus70.9秒・UI884.6秒。同じUI条件の対象50の失敗は解消済みとしない。
次の配布前Actions前にmain694a862から凍結bf1749aまでのコード差分だけを同じ
GPT-6.1 Sol／Highの1エージェントが確認。期待値・完了数・公開ゲートの弱体化や
原文の直接公開・失敗の成功化に新たな具体的問題は確認されなかった。
主担当もcleanup末尾で元statusを返す既存実装と、全13の条件維持を確認した。
同じ凍結bf1749aをmainへpushし、
[全体372・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38170244888)を開始した。
このソースの初回全13配布前確認であり、対象51の成功やOS診断追加を原因解消としない。
全13・公開ゲート・匿名配布物照合が完了するまで公開済みとは扱わない。
372の配布用検査は成功。実ログでcatalog341登録、Python182件・50.048秒、失敗0を確認した。
同じソースのNative SDK26も535件・予定skip1・失敗0、105.322秒（outer105.439秒）、準備込み279.3秒。
独立架空のfilled-rule正例・重なり拒否例と旧P01／P12の版更新時再解析も個別に成功した。
元の実資料3種やOCR品質の合格は確認していない。
原本変更27は実1件・308.227秒・失敗0で成功。bootstatus119.9秒・build284.7秒・UI361.2秒。
原本変更時に訂正保存を拒否し、前回正常結果を維持する条件を保持している。
3項目訂正27も実1件・769.083秒・失敗0で成功。bootstatus80.7秒・build152.2秒・UI810.4秒。
各項目の確認と4項目の拒否を維持した一回の結果で、前の371の期限超過の原因解消とはしない。
単一訂正27も実1件・506.415秒・失敗0で成功。bootstatus69.2秒・build221.3秒・UI557.3秒。
これで27の訂正3ジョブは成功したが、通常A／Bと26側はまだ未評価。
取得した訂正27のログでInvalid frame dimensionは見つからないが、解消の証明とはしない。
通常27 Bは11件・1057.362秒、別Runnerの通知1件・160.021秒が成功。
実VoiceOverは56.996秒で18回のmoveと元の読み上げ3項目を確認した。発話観測は1。
追加のOS文字サイズ3条件も実各1件・24.986／28.878／30.547秒、失敗0。
この成功で26 Bが開始した。27 Aと残りの26側はまだ完了していない。

## 2026-10-11 対象50：期限内の読み取り観測を追加

ソースa87f9a9499c1c40eed92e6ff2ac0b188008b32d8を凍結し、
[対象50・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38166330630)を開始した。
最終結果はfailure。設定151.508秒・VoiceOver93.000秒、実2件とも失敗、244.509秒。
VoiceOverは観測0のまま元のmoveへ進み、最初のAX Code3が再発した。
待機の効果は確認できず、見出し選択・初期化の下位原因は未確定。
設定は最初の3操作成功後、再起動後4回目の実tapだけUI／保存値が1のまま。
新pidのsetter記録がなく、各cold起動のSystem UI確認でも再発した。詳細は[U52](ui-test-failures.md)。
build66.0秒・bootstatus137.6秒・UI374.1秒。main／公開物は更新しない。
元の設定・VoiceOver実2ケースと、完了件数・欠落・重複の照合を維持する。
[開発86・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38166125303)は成功。
実ログでPython178件・56.532秒、portable Swift474件・42.761秒、失敗0。
任意Nativeは予定skip。これを実VoiceOver移動・全13・実資料解析の合格へ流用しない。
次の全体開始前にも、main694a862から凍結a87f9a9までのコード差分だけを
同じGPT-6.1 Sol／Highの1エージェントが確認した。直前の最終候補と同一で、
開始を止める新しい具体的問題はない。観測0でも元の実moveを検証し、
失敗救済・結果注入・期待値弱体化は確認されなかった。query成功や期限は前述の限界を持つ。

## 2026-10-11 U50後：発話の観測と実移動の判定を分ける比較

同じソースでもtouchまでの実処理時間が36.568秒／1.897秒と異なり、touchだけでは
最初のAX命令エラーを防げなかった。時間差の因果を断定せず、準備の観測を小さく比較する。
実touch1回後、currentSpeechの読み取りだけを45秒の開始期限内に100ms間隔で観測する。
AppleのError.errorDomain／noSpeechだけを発話未取得として扱い、他errorは即throw。
値は捨て、空文字も排除しない。観測成功でも見出し選択・準備完了とは証明しない。
期限内に取得できなくても0を記録して、必ず元の実moveと3項目検査へ進む。
No speechを正常発話に変換せず、move失敗の再試行・gesture再実行・値注入は行わない。
45秒は次の同期queryを開始できる期限で、処理中のAPIを中断する厳密な実行上限ではない。
job期限は延長しない。合法な初期無音を理由に、実移動を未評価のまま止めない。

Actions前に同じGPT-6.1 Sol／Highの1エージェントがコード差分だけを確認。
最初の案の見出し発話必須は、由来の同定不足とfalse failureの可能性を指摘され採用しなかった。
そのguard・contains判定を除いた最終差分には、元の実move／3項目検査の弱体化や
誤った成功救済・取得値の注入の具体的指摘はなかった。Code3への効果は未証明。

変更前にUI索引のU46〜U50／currentSpeech／No speech／moveForwardとtest_catalogを検索した。
既存manifest26件・1.744秒、catalog341・差分検査が成功。宣言名・対象選択・Runnerは変えない。
同じ契約のPython検査を追加せず、元の設定／VoiceOver実2ケースでApple APIの実行を確認する。
製品PDF修正・正式採用・保存規則・SDKは変えず、残りの371も取消せず監視する。

## 2026-10-11 全体371：同じ凍結ソースで公開前検査

対象49／開発85の成功とコード差分18行の中立レビュー後、凍結694a862をmainへpushした。
[全体371・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38163060293)は
694a862d7599fa678c28f1f29a71d9707137523bを検証する。
全13・公開ゲート・匿名配布物照合が済むまで公開完了とは扱わない。
失敗後も停止せず、依存関係による未実行は成功に数えない。
元の実資料3種のiPhone解析、OCR品質、Invalid frame dimensionの解消は未確認。
配布検査の実ログはPython178件・65.591秒・失敗0、catalog341登録も成功。
同じソースのNative SDK26は535件・予定skip1・失敗0、87.876秒（outer87.962秒）。
準備込み205.0秒。新しい独立架空のfilled-rule正例・拒否例と旧P01／P12再解析も個別に成功した。
対象49の実Xcodeは27.0／27A266a。Appleの2026-09-14の[公開記録](https://developer.apple.com/news/releases/?id=09142026h)
と一致し、27.1 betaの27A9269とは区別した。正式版であることはCode3の原因不在を証明しない。
原本変更27は実1件・319.899秒・失敗0。保存後の原本変更を拒否する既存条件を維持した。
単一訂正27は実1件・829.674秒・失敗0。有界な実操作と再起動後の保持検査を維持した。
通常27Bは実11件中10成功・VoiceOver1失敗、1513.845秒（outer1513.860秒）。
実tap完了後の最初のmove index0が同じAX Code3で失敗し、完了move0。ケース46.665秒。
対象49の短い成功は安定性を証明せず、371は公開不可。詳細は[U50](ui-test-failures.md)。
ビルド66.2秒、bootstatus60.5秒、UI1664.8秒。残りのActionsは停止しない。
通常27 Aは元の14件・1933.801秒と、別Runnerの通知1件・64.923秒が成功。
除外の選択・保存・再起動後の保持も同じソースで成功し、26 Aへ進んだ。
27 Bの失敗を理由に残りを取消さず、26 A・3項目訂正27の終端も確認する。
3項目訂正27はGitHubの45分job期限超過でcancelledになった。
check annotation原文を確認し、こちらから停止操作はしていない。詳細は[U51](ui-test-failures.md)。
job実時間は18:16:58〜19:11:58 UTC。case完了ログは取得できず、実行エラー／未評価とする。
この結果を期待値不一致や製品バグへ断定せず、期限を延ばして成功へ救済しない。
残っていた26 Aもsuccessで完了した。通常14件・1734.714秒と、別Runnerの通知1件・79.531秒が成功。
除外の選択・保存・再起動のcaseは182.345秒で成功。前の370の起動失敗を救済した実行ではない。
371の最終結果はfailure。27 BのVoiceOver失敗、3項目訂正27のGitHub期限超過を維持し、
依存で実行されなかった26 B／訂正26／公開は未評価。公開物は作成されず、取消操作も行っていない。

## 2026-10-11 対象49：実見出し選択後の移動が完了

凍結694a862d7599fa678c28f1f29a71d9707137523bの
[対象49・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38161656504)は成功。
元の設定442.714秒とVoiceOver93.579秒、実2件・536.292秒、失敗0・skip0。
元の選択・欠落・重複・厳密完了照合も通り、所有領域の清掃まで完了を確認した。
enable1、実見出しの物理tap1回、実moveの開始・完了は0〜17の18回。
元の架空科目・教員・教室3項目の読み上げ検査は実移動結果で成功した。
ビルド93.0秒、bootstatus54.1秒、UI760.5秒。
enableのログから実見出し照会・tap完了まで36.568秒。明示的なsleepは追加していないが、
照会と実操作の所要時間も変わるため、成功をtapの単独効果や初期化待ちの証明としない。

touch後の移動を初めて測定したこの条件では成功した。無操作の初期focusの修正や、
Code3の下位原因・恒常的な解消までは証明しない。currentSpeech実験3行は撤回済み。
同じソースで全13と公開ゲートを確認し、対象2件の成功を全体合格へ流用しない。
開始前にU40／U41／U49の起動系も検索して読み、VoiceOverとは別の失敗として維持した。
製品PDF修正は643be57から変更せず、実資料3種のiPhone成功は未確認。

## 2026-10-11 全体370の終端：26 Aも起動系で失敗

[全体370・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38156030685)は、
取消せずすべてのjobが完了するまで確認し、failureで終了した。
通常26 Aは元の14件中13成功・1失敗、1894.654秒（outer1894.673秒）。
除外確認・保存後の1回の再起動でNo such process／Failed to get launch progressとなり、
ケース213.588秒で失敗した。元のprocess終了とSpringBoard応答は確認済み。
初回起動・除外操作は成立したが、再起動後の保持確認は未評価。詳細は[U49](ui-test-failures.md)。
ビルド79.8秒、bootstatus190.0秒、UI1976.7秒。所有領域の清掃も実行完了した。

通常27 Aと手動訂正27の3件、配布・Nativeは成功、通常27 Bと26 Aは失敗。
対応26 B・手動訂正26・通知26 A・公開は依存失敗による未実行で成功に数えない。
全13成功とは扱わず、IPA・Release・固定AltStore Sourceは作成更新していない。
起動系の原因を製品やSDKへ断定せず、再試行やcase省略の救済は追加しない。
次のUI実行前にもU40／U41／U49を検索し、U46の移動エラーと混同しない。

## 2026-10-11 実touch後の移動条件：開発85

ソース694a862d7599fa678c28f1f29a71d9707137523bの
[開発85・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38161423028)は成功。
実ログでPython178件・64.873秒、portable Swift474件・56.838秒、失敗0。
任意Nativeは予定skip。実touch後のVoiceOver移動・読み上げ成功とは区別する。
同じソースの対象49で元の設定／VoiceOver2実ケースを確認する。

## 2026-10-11 初期取得撤回後の全体開始前レビュー

main2b94d1c→凍結694a862のコード差分18行だけを、同じGPT-6.1 Sol／Highの
1エージェントが確認した。一意な実見出しの表示領域確認と物理tap1回に限定され、
条件不成立は失敗になる。元の実move・最大60回・3項目検査の弱体化、結果注入、
再試行や意図外の実装の指摘はなかった。実見出し選択後の移動という検証範囲に整合する。
tapがVoiceOver選択を成立させることと、その後の移動成功は差分だけでは未証明。

[開発85](https://github.com/n624-dev/takupoke-ios/actions/runs/38161423028)と
[対象49](https://github.com/n624-dev/takupoke-ios/actions/runs/38161656504)は同じ694a862を検証する。
対象49の実移動と元の3項目が成功した場合だけ、同じソースで全13検査へ進む。
製品PDF修正は643be57から変えず、公開版は368のまま。実資料3種の改善は未確認。

## 2026-10-11 初期発話の独自前提の撤回と差分レビュー

不採用のcurrentSpeech取得と前後ログ3行だけを撤回した。
同じGPT-6.1 Sol／Highの1エージェントがActions前にこのコード差分だけを確認し、
元の実移動・3項目検査の弱体化、余計な変更の指摘はなかった。
見出しへの実tap、最大60回の実move、throw、元の3項目期待値を維持する。
touch後の移動成功とCode3への効果は未確認。初期取得の成功だけを求める検査ではない。

既存manifest26件の確認は選択・厳密完了・予定skipの契約を対象とし、今回そこは変更しない。
宣言・一覧・生成・Runnerは変えず、catalog341と差分検査も成功した。
新しい同型のPython検査は追加せず、元の2実ケースとVoiceOverケースで実移動を検証する。

## 2026-10-11 対象48：touch成立後の初期取得は不合格

ソース70cb0f5の対象48・試行1はfailureで完了した。元の2実ケースは設定317.960秒が成功、
VoiceOver47.495秒が失敗、計365.455秒。enable後1、見出し取得・包含・hittableと
物理tap1回は成立した。currentSpeechは9秒後にNo speech available、移動0回。
前の47と同じcom.apple.xctest.voiceoverservice Code3で、AX移動エラーとは区別する。
初期取得1回とtouchを改善成功に数えず、全体検査を開始していない。取消なし、清掃成功。
ビルド68.7秒、bootstatus87.9秒、UI481.6秒。詳細は[U48](ui-test-failures.md)。

初期currentSpeechを独自の必須条件にしたことで、後続移動を試せていない。
Appleの現在focus発話取得の説明は、元の移動検証に必須という契約を示していない。
初期発話が取得できないことから移動不可能とは断定できず、実移動結果の3項目検証が目的である。
この不採用のAPI取得と前後ログ3行だけを撤回し、実見出しtouch後の移動を直接確認する。
無操作で最初の移動が失敗したU46と同じ条件には戻さない。実move・throw・最大60回・
元の読み上げ3項目・SDKは固定し、skip・retry・期待値注入で救済しない。
変更前にVoiceOver／currentSpeech／No speech／U46〜U48とtest_catalogで関連を検索した。

## 2026-10-11 次の全体開始前のコード差分確認

main2b94d1c→実行候補70cb0f5のコード差分は実VoiceOverケース21行のみ。
同じGPT-6.1 Sol／Highの1エージェントが差分だけを再確認し、開始を止める重大な
実装不整合・成功データ注入・項目期待値の弱体化の指摘はなかった。
開始操作は「enable後、無操作で移動」から「実見出しを選択してから移動」へ意図して変更する。
有効化直後の自動focusや無操作の最初の命令成功を、このケースが証明するとは記録しない。
実際の項目touch後のVoiceOver移動と科目・教員・教室の読み上げは引き続き必須。
AX取得・発話取得・Code3への効果は未証明。対象48の厳密成功後にだけ、同じソースで全13へ進む。

## 2026-10-11 見出しtouch条件の開発84

ソース70cb0f5e3e59526e22a3643b1593b2a9e9ff6756の
[開発84・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38160104202)は成功。
実ログでPython178件・54.773秒、portable Swift474件・71.079秒（準備込み214.1秒）、失敗0。
任意Nativeは予定skip。実VoiceOverの見出し取得・発話・移動の成功とは区別する。
同じソースの[対象48](https://github.com/n624-dev/takupoke-ios/actions/runs/38160134344)で
元の設定／VoiceOver2ケースを確認する。製品PDFの限定修正は643be57から変えていない。

## 2026-10-11 U47後：実見出しのtouchを開始位置にする比較

VoiceOver有効化後、時間割navigation bar内の実staticTextを一意に取得する。
見出し・bar・appのframeを各1回読み、有限正寸法・表示包含とhittableを要求して、
その実要素中心へ物理tapを1回行う。初期発話を一度取得した後、元の最大60回の移動と
架空3項目の読み上げ期待値を、元の実移動結果だけで検証する。
表示位置の決め打ち、再試行、focus／発話注入、SDK・製品・採用規則の変更はない。

Actions前に同じGPT-6.1 Sol／Highの1エージェントがコード差分だけを確認。
親frameの有界性も追加した最終差分には重大な具体的懸念・弱体化・結果注入の指摘はない。
ただしAX見出しが一意になること、touch直後の発話取得とCode3への効果は未確認。
主担当は既存usableがnull／infinite／非正寸法／非有限座標を拒否することと、
製品のnavigationTitleが時間割であることを別途読んだ。AXの実成立はAppleで検証する。

既存manifest検査26件・1.654秒、catalog341・差分検査が成功。
宣言・選択・Runner・期待値は変更しないため一覧の再生成や同じ契約テストの追加は不要。
既存実VoiceOverケースで見出し取得・一回の実操作・実発話と元の読み上げを確認する。
前の開発83成功はこの追加touchのApple成功へ流用しない。

## 2026-10-11 対象47：初期発話取得は不合格

ソースb114a0fの対象47・試行1はfailureで完了した。元の2実ケースは設定300.740秒が成功、
VoiceOver70.403秒が失敗、計371.142秒。enable後isEnabled1だが初期currentSpeechに
com.apple.xctest.voiceoverservice Code3／No speech available、移動0回。
戻り値の破棄、元の最大60回・3項目期待値・throwは維持していた。
取得1回だけでは改善せず、全体検査を開始していない。未確認のfocus不在を原因確定しない。
ビルド66.2秒、bootstatus121.1秒、UI444.2秒。取消せず所有領域の回収まで確認した。
詳細は[U47](ui-test-failures.md)。

Appleの[VoiceOver操作](https://support.apple.com/guide/iphone/iph3e2e2281/ios)は、
画面の実項目へtouch／tapして選択・発話し、次の項目へ移動する操作を説明している。
次は有効化後の実見出しへの1回の物理tapで開始位置を選ぶ小さい比較とする。
実要素と表示frameを使い、画面座標を決め打ちせず、期待値やfocusを直接注入しない。
初期発話を3項目の成功へ含めず、元の移動結果で検証する。効果は未確認。
変更前にVoiceOver／currentSpeech／No speech／U46〜U47をUI索引で検索し、
test_catalogの同じ通常画面グループの対応ケースを確認した。

## 2026-10-11 初期発話取得の開発83

ソースb114a0f4a88a9a03e488ca4e9fc5c14f8e9473dfの
[開発83・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38158568258)は成功。
実ログでPython178件・90.075秒、portable Swift474件・75.639秒（準備込み239.8秒）、失敗0。
任意Nativeは予定skip。実VoiceOverの結果・Apple PDF535件・全体合格とは区別する。
同じソースの[対象47](https://github.com/n624-dev/takupoke-ios/actions/runs/38158591600)で
元の設定／VoiceOver2ケースを確認する。製品PDFの643be57からの変更はない。

## 2026-10-11 U46の比較根拠と公開前の失敗

Web検索でAXVoiceOverAutomationErrorDomain／Failed to send／moveForwardと
Xcode27 VoiceOver既知問題を確認した。APIの存在はAppleで再確認できたが、
今回のCode3に対応する公開済みの解消手順は見つからなかった。
Appleの[Xcode27 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes)の
Device HubのVoiceOver toggle不具合は別経路であり、現在のAPI有効状態1を説明しない。
複数processのstdout／stderrが遅れる既知問題も掲載されているが、Code3の原因とは扱わない。
公開の独立したbeta SDK例にはcurrentSpeechから始める読み上げ探索もあるが、
別betaでの型確認であり、この環境の修正成功の根拠へ昇格しない。

次の小さい比較は、AppleのcurrentSpeechで最初の実発話を一度確認してから、
元の最大60回の実移動と3項目の期待値を実行する。初期発話を3項目の成功へ流用しない。
初期取得のthrowは失敗とし、再試行・待機延長・環境分離・SDK切替は追加しない。
有効化フラグが実発話を証明しない観測が根拠であり、下位原因や効果は未証明。
変更前にtest_catalogでVoiceOver、UI索引でVoiceOver／moveForward／U43〜U46を検索した。

Actions前のGPT-6.1 Sol／Highの差分レビューは、初期発話の非空を追加必須とすると
合法な初期無音を誤って失敗へ変える可能性を指摘した。そのguardは削除し、
取得1回と固定phaseログだけの3行差分を再確認した。重大な懸念・結果注入・弱体化はない。
元の実move・3項目・throw・最大60回を維持する。取得と移動準備の因果は未証明。
Python178件・16.891秒、Apple限定予定skip7・失敗0。catalog341・差分検査も成功。
最後のguard削除は宣言・manifest・Python契約を変えず、Apple実UIで確認する。

## 2026-10-11 全体370：同じソースで公開前検査

観測46／開発82の成功後、コードを固定した2b94d1ce94944ad9877350a791ae7961fa1ba7c8を
mainへpushし、[全体370・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38156030685)を開始した。
全13・公開ゲートの成功と匿名配布物照合が済むまで公開完了とは扱わない。
失敗後もActionsを停止せず、依存関係による未実行は成功に数えない。
実資料3種の実機解析、OCR品質、Invalid frame dimensionの解消は未確認のまま。

配布Pythonは178件・36.298秒・失敗0、catalog341登録も成功。
Nativeの実XCTestは535件・予定skip1・失敗0、124.411秒（outer124.537秒）。
原本変更27は実1件・282.159秒・失敗0。原本変更後の送信と前回正常結果の置換を拒否した。
3項目27は実1件・418.903秒・失敗0、個別ACKと4項目拒否の既存条件を維持した。
単一訂正27は実1件・597.678秒・失敗0。27の手動訂正3ジョブはすべて成功した。
通常27Bの実11件は10件成功・1件失敗、1172.909秒。設定295.521秒は成功。
VoiceOver55.523秒はisEnabled1／最初のmove index0でCode3、完了move0件だった。
370は公開不可。Actionsは停止せず、残りを監視する。詳細は[U46](ui-test-failures.md)。
通常27Aは元の14件1811.776秒＋別Runnerの新規通知1件80.751秒、すべて成功。
対応26Aへ進んだ。27B対応26B・手動訂正26・公開は依存失敗による未実行であり成功に数えない。
以降の結果は完了ログを確認後に記録する。

## 2026-10-11 観測46の完了：再発なし、原因解消は未証明

ソース2b94d1ce94944ad9877350a791ae7961fa1ba7c8の
[観測46・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38154486014)は成功。
実ログの2件は設定477.538秒・VoiceOver57.121秒、失敗0・skip0。
欠落・重複・選択外なしの厳密な2件完了照合も通った。
再起動後を含むSwitch4回のUI・保存値は1→0→1→0、VoiceOver有効直後1、
実moveの開始・完了は0〜18の19回。元の架空3項目の読み上げ期待値で成功した。
SDK27.0／Runtime27.0、同じRunnerと元の順序。環境分離・期待値変更・救済なし。
ビルド88.0秒、bootstatus111.3秒、UI区間608.3秒、所有領域の清掃も成功。

Code3は再発せず、失敗回数は観測できなかった。ログの追加が改善したという因果も、
恒常的な解消も証明しない。同じ観測を無根拠に繰り返さず、公開に必要な全体を確認する。
開始前のmain643be57→実行対象2b94d1cのコード差分18行も、全体開始前に同じ
GPT-6.1 Sol／Highの1エージェントが再確認した。
固定数値ログとループ番号以外の変更、検証弱体化、結果注入の指摘はなかった。
全13・公開ゲートを同じソースで検証し、focused結果を全体の代わりにしない。

同じソースの[開発82](https://github.com/n624-dev/takupoke-ios/actions/runs/38154425577)も成功。
Python178件・51.663秒、portable Swift474件・58.353秒（準備込み191.5秒）、失敗0。
任意Nativeは予定skip。製品PDFのApple535件成功は前の643be57／両SDK80と区別する。

## 2026-10-11 U45後：環境分離を撤回し、未観測の移動回数だけを記録

効果が確認できなかった1c86938の実行環境分離を撤回した。
主担当が所有するtools／Python契約の4ファイルだけを導入前d1b659aへ戻し、
その後のコード変更がないことをgit diffで先に確認した。製品PDFの限定修正は維持する。
撤回した分離専用の合成case1件を除き、導入前の既存ケース全数へ戻した。
実VoiceOverのケース・3読み上げ項目、予定26skip、実Switch、通知・文字サイズは外さない。
Python178件・17.555秒（Apple限定予定skip7）・失敗0、catalog341・shell構文・差分検査が成功。

新しい変更は実VoiceOver caseへの固定数値ログだけ。
enable直後のisEnabledと、最大60回のmove開始・完了番号を記録する。
元のtry service.moveForward()とthrow、実utteranceの収集・3項目の期待値は維持。
語句や原文を新しいログへ出さない。状態注入・命令の再試行・固定待機は追加しない。
成功を目的とする候補修正ではなく、失敗した回数が未確定という具体的な不足を
一回で観測する目的で、同じ条件の全体検査を繰り返すことはしない。

GPT-6.1 Sol／Highの同じ1エージェントが差分だけを確認。
撤回と専用合成caseの削除は対応し、既存実ケースの削除・期待値弱体化・
失敗隠蔽に重大な懸念はない。最後の未完了番号はCode3と合わせて確認する。
追加型・catchは指摘後に不要として取り除き、最終差分も確認した。
enable直後の値が失敗時の状態を証明しない点、実SDKのコンパイルと
観測のタイミング影響は未知。観測の成功から原因確定や改善合格を断定しない。
Apple公式JSONとGitHub公開issueのerror-domain検索も確認したが、
後者は該当0件で、解消方法の根拠にはならなかった。

## 2026-10-11 診断45：VoiceOverのdevice分離は不採用

凍結1c86938の[診断45・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38152235655)は失敗。
設定1件298.766秒・失敗0の区間完了を厳密に照合した後、新しい所有27Simulatorへ移り、
同じビルドを再利用した。2回目のbootstatus109.1秒、次のVoiceOver1件は73.107秒で
AXVoiceOverAutomationErrorDomain Code3、Failed to send moveForward command。
元の実移動と架空3項目の読み上げ期待値は変えていない。
移動回数とenable後の実isEnabledは未記録であり、下位原因は未確定。
分離処理自体は通ったが解消しなかった。全体検査・公開は開始しない。
取消は行わずfailureの完了まで確認した。[U45](ui-test-failures.md#u45-新規simulatorでもvoiceover命令失敗診断45ios27)へ保存する。

途中取得の原ログは更新が遅れ、設定完了後に進まないと説明したが、最終ログでは
次区間が実行されていた。ログの古さと実処理の停止を区別する。
直接ログ取得は接続先で拒否され、認証済みメタデータとconnectorの最終原ログで照合した。
学校資料は扱わず、signed URLやサービス詳細を検証文書に転載しない。

Appleの[XCUIVoiceOverService](https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice)と
[enable](https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice/enable())、
[isEnabled](https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice/isenabled)、
[currentSpeech](https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice/currentspeech())、
[moveForward](https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice/moveforward())の
公開JSONを取得した。実在するAPIの型・availabilityは確認できたが、
Code3の下位原因や環境分離・固定待機で解消するという公式の根拠は見つからない。
Codeの整数だけからnotRunningやnoSpeechへ対応付けない。

## 2026-10-11 Actions前の差分レビューとVoiceOver環境分離

利用者の指示により、GPT-6.1 Sol／Highの1エージェントへコード差分だけを渡し、
実装・試験・外部通信を委任せず、Actions開始前に確認する。
43c8814→643be57のPDF差分には重大・具体的な懸念、失敗期待値の成功化、
結果注入は見つからなかった。既定falseの単独Reader拒否と版本更新の整合を確認した。
必須PathReaderや全glyph boxes受渡しの全体は差分に出ないため証明不能との限定がある。
主担当は既存呼出しの必須検証を別途確認し、架空Native検査の結果だけを記録する。

実行環境変更前にtest_catalogでtest-app-ui.sh／ui_test_manifest.pyと対応する
Python契約検査を検索。UI索引はVoiceOver／moveForward／U43／U40で検索し、
U44の再発、U43の2件失敗、U40の26後続Runner失敗を区別した。
変更はremaining→voiceover→notificationsのphase分割と、前区間成功後の
27 VoiceOver用の新しい所有Simulatorだけ。元の相対順、同じビルド再利用、
実ケース・操作・期限・読み上げ3項目・全選択の厳密な完了照合を維持する。
アプリ本体・PDF・通知許可API・読み上げテスト自体はこの追加変更では編集しない。
26のVoiceOverは元の予定skip、通知用のdevice分離も維持する。

エージェントはphaseの網羅・非重複、失敗時の非zero、清掃・非再試行に
重大な不整合は見つけなかったが、VoiceOverだけのprobeでは前区間が空なので
新device分岐を通らないと指摘した。この追加選択肢は削除した。
既存input-deliveryの設定→VoiceOverで実分離を通し、その後は全体を確認する。
focused成功から因果や全体成功を断定しない。後続27通知と文字サイズも同じ
新deviceを引き継ぐため、公開にはその全体結果が必要である。
Code3とdevice状態の因果、最善の方式、恒常的解消は未証明。

ローカルの追加失敗経路検査で、一度shellの既存失敗終了1を下位xcodebuildの
48と誤って期待し1件失敗。shellの既存のexit1は変えず、期待値をその契約へ修正した。
対象Runner契約13件と全Python179件（Apple限定の予定skip7）が失敗0。
全Python19.274秒、shell構文・catalog341登録と差分検査も成功。
実AppleのVoiceOver成功を意味しない。

凍結ソース1c86938の[開発81・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38152230276)は成功。
実ログでPython179件・47.413秒、portable Swift474件・43.911秒（準備込み154.3秒）を確認した。
任意Nativeの予定skipはApple PDFの成功に数えない。
公開368のd402ed5→1c86938の統合コード差分も同じエージェントが開始前に確認し、
重大な取りこぼし・相互作用の指摘はなかった。既存保存データの再解析とUI、
新deviceでの通知・文字サイズの実影響は全体検証が必要との限定を記録する。

## 2026-10-11 全体369：VoiceOver命令エラーとActions停止禁止

ソース643be57811899c025a4a44a42143af13e53659bbの
[全体369・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38149074887)は未公開。
配布Python178件、Native535件（予定skip1）、手動訂正27の3ジョブは成功。
27Bの通常11件は10件成功・1件失敗、1235.630秒。
VoiceOverのmoveForwardがAXVoiceOverAutomationErrorDomain Code3で失敗した。
設定の再起動後を含む実Switch操作4回はUI・保存値1→0→1→0で成功。
製品のPDF修正、VoiceOverの実移動・架空3項目の期待値、SDKは変えていない。
原因未確定・次の限定比較は[U44](ui-test-failures.md#u44-voiceover移動命令だけが再発全体369ios27-b)。

旧許可に基づく取消要求を新しい停止禁止指示の直前に送信し、runはcancelledとなった。
取消済み27Aの原ログも読み、13件の成功完了と、使い方ケース途中での取消を確認した。
残る使い方・通知の2件は未確認であり、取消済みジョブを成功として扱わない。
27Aと後続検査の未完了を成功に数えない。残りを調べる機会を失ったため、
以後は失敗後もActionsを停止しない。開始前には実行対象のコード差分を
GPT-6.1 Sol／Highの1エージェントが確認し、主担当が指摘を処理する。
自動開始するpushもこの対象とし、実装・テスト実行は主担当が行う。

## 2026-10-11 368公開後も通常P01・試験2種P12：塗り罫線の順序退行

利用者から3資料の解析失敗が継続したと報告された。前回の色判定修正は実資料を復旧していない。
P23の解消からP01／P12の具体的な分岐までは断定できず、CI成功を復旧成功と扱わない。
239.1のbfc599fと比較し、後から追加された次の一律拒否を確認した。
PDFDrawnTextReaderは文字取得後の全fillをP01、PDFPathReaderは文字描画後の全fillをP12にする。
文字に触れない細い矩形罫線にも適用される。239.1にはこの2条件がない。

修正はこの条件に限定する。通常の文字取得はfillの証明を必須のPathReaderへ延期し、
取得した全原文glyphの位置に対して、形・色・重なりを検証してから出力する。
単独のDrawnTextReaderは従来の拒否を維持する。PathReaderも全glyphのない後続fillを拒否する。
重なり・白文字・透明・広い塗り・未知形状・clip・命令上限の検査は削除しない。
失敗途中のcaptureはpartialのままにし、completeへ昇格しない。
通常Parser28／特別Parser25で旧27／24の同じSHAの失敗を再解析する。行事Parser4は維持する。

変更前にtest_catalogでPDFTextGeometry／PDFPathReaderの対応を検索し、既存の負例を読んだ。
新規Native2関数は、独立したABの架空PDFで前後の罫線描画・元の文字と座標・順序を比較し、
重なる細いfillと広いfillが取得未完了のまま拒否されることを確認する。
新規portable1関数は旧P01／P12の再解析と同じ版での無限再試行防止を確認する。
既存の拒否期待値は変更しない。既存の版固定assertionだけを正式な版更新に合わせる。
この修正だけで実資料3種の原因一致・文書全体成功を証明したとは扱わない。
ローカルPython178件は16.692秒・失敗0（Apple限定等の予定skip7）。
Catalogueの341登録と変更前43c8814からの整合性・差分空白検査が成功した。
記録されたLinux Swift設置先は今回の環境に存在せず、Nativeをローカル成功とは扱わない。
ソース643be57811899c025a4a44a42143af13e53659bbの
[Apple両SDK80・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38148677480)は全4ジョブが成功した。
SDK26／27は各535件・予定skip1・失敗0。追加Native2関数と再解析1関数の実完了も原ログで確認した。
XCTest本体は26が106.652秒、27が118.065秒、準備込み273.1／271.8秒だった。
追加Nativeの取得単体は8受理・6拒否で、時間割3種類の文書全体成功とは集計を分ける。
同じ実行のportable474件は59.055秒・失敗0。自動pushの[開発79](https://github.com/n624-dev/takupoke-ios/actions/runs/38148671130)
も完了し、portable474件・73.332秒・失敗0だった。任意Nativeのskipは実行成功へ加算しない。
原本の取得・直接試験・本文のコピーは行っていない。

同じソースをmainへ進め、[全体369・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38149074887)で
配布前の全13必須チェックと公開を検証する。UIケース・操作・期待値と準備条件を変更していない。
先行するNative80の成功でこの全体検証を代替しない。実資料3種の原因一致と復旧は未確認。
画面の関連記録はapp.launch／VoiceOver／Invalid frame／長押し／再起動後のSwitchで索引を検索し、
U40〜U43と再評価表を照合した。今回UI側は368の条件を固定し、解析の修正だけを検証する。


## 2026-10-11 iOS 368の公開物照合完了

[0.1.368（368.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.368-build.368.1)は通常Release・Latestで、ソースd402ed5c17080fd8b0010dcb20be5eb9eb0d4d19に一致した。
[全体368・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38139451725)の全13必須チェックが成功した。
IPA・AltStore Source・icon・release.jsonの4添付を認証なしで取得し、
API側の全サイズ・SHA-256とrelease.jsonのチェックサム3件を照合した。
Source全体を生成規則と照合し、固定URLも添付Sourceと全byte一致した。
IPA内部のコミット・version・build・iPhoneOS SDK27.0・最低iOS26.0、
権限・プライバシー宣言・公開ビルドの診断除外・共通更新内容も確認した。
IPAは16,863,334 bytes、SHA-256 `b246a4631ab29845edd170e6737ce6675bbbd4eaf86cf5246f91208e677cace8`。
Sourceは2,629 bytes、iconは130,461 bytes、release.jsonは840 bytes。
全体27 Bでも実スイッチ4回のUI・保存値1→0→1→0と、元のVoiceOver読み上げを確認した。
検証用の所有ダウンロード領域は回収した。保存用artifact・Actionsキャッシュは使用していない。
実機へのAltStore導入・更新と、利用者の実際の3資料の読み取りは未確認。
CI成功や架空資料の通過を実資料の復旧率・OCR品質の合格へ加算しない。

## 2026-10-11 起動ごとの入力準備・診断44と開発78

ソースd402ed5c17080fd8b0010dcb20be5eb9eb0d4d19の
[診断44・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38138647623)は、
iOS27の設定307.918秒・VoiceOver43.883秒、選択した2件すべてが失敗0・skip0で完了した。
欠落・重複・選択外も既存の完了照合で拒否する。
実操作後のUIと保存値は1→0→1→0で一致し、ケース中の再起動後のOFFも確認した。
Home一回・実foreground／frame確認・一回のcold起動はそれぞれ4回。
VoiceOverの実移動と架空3項目の読み上げは元の期待値で成功した。
Xcode27.0（27A266a）・Simulator SDK27.0／Runtime27.0。
ビルド53.7秒、bootstatus68.1秒、UI区間413.6秒、本体合計351.801秒。
準備と所有領域の回収も成功した。一般的な下位原因の確定ではない。

[開発78](https://github.com/n624-dev/takupoke-ios/actions/runs/38138646590)も同じソースで成功。
UbuntuのSwift473件・74.191秒、準備込み247.8秒、Python178件・63.440秒・失敗0。
任意Nativeは予定skipであり、Native PDF・復旧の配布検査の代用にはしない。
この比較で固定したSDK・順序・操作方法・期待値を維持し、同じ失敗条件を再試行していない。
変更したのは、準備成功をRunner内でキャッシュせず、各cold起動前に確認する条件である。
診断44は元の2件に選択を絞っており、前回全体367と実行ケース数は異なる。
その成功だけを準備変更の効果を確定する対照にはしない。
全体368では367と同じケース・順序・SDK・操作方法を使い、起動前の準備条件を変える。

同じソースの全体368は、診断の2件や過去の成功を流用せず、全13必須チェックと公開処理が成功した。
公開物の照合結果は冒頭へ記録した。実資料3種・実機の更新は未確認のまま。

## 2026-10-11 全体367の再起動後入力失敗

[367・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38135873350)、
ソース4c43707ad926e2370536084e7d93f126ef56edacは必須27 Bの2失敗で公開不可となった。
最初の起動56.310秒、リンク長押し74.740秒、他の7ケースは成功した。
AI／OCRの最初の3回はUIと保存値が一致して変わり、再起動後の4回目だけ1のままだった。
新しいプロセスでのsetter記録はなく、実tapが値の変更へ届いていない。
VoiceOverはAXのmoveForward送信失敗Code3で停止。何回目の移動かは原ログから確定できない。
元の11件は2失敗・1065.248秒。通知未返答と混同せずU43へ索引化した。

配布Python178件・61.857秒、Native532件（予定skip1）・88.375秒と、
手動訂正27の3ケース348.991／374.254／682.698秒、計5/12事前検査は成功した。
公開条件未達とソースを照合後、利用者の許可に基づき残りを中止した。新しいIPAはない。
リンク判定領域は26診断43と今回27の実操作で成功したが、全体合格と恒常的解消は未証明。

検索語は`Physical AI|Binding|U04|U19|VoiceOver|moveForward|prepareSystemUI`。
対応する失敗索引と詳細を再読し、保持した253原ログもVoiceOver domainで検索した。
253件の原ログが全て取得済みで、同じdomainの該当は0だった。対象外・削除済みは保証しない。
比較前に`ApplicationChecks`と`ui_test_manifest`の対応テストも検索した。

System UIの準備成功はRunner内で一度だけキャッシュされ、ケース中の再起動前には確認していなかった。
次はプロセス終了を確認した後、各cold起動前にHome一回と実foreground／frameの応答を確認する。
ターゲットアプリのlaunchは毎回一回、失敗したケースは再実行しない。
Switchの4回の操作と保存／再起動、VoiceOverの実命令と3項目の読み上げは既存ケースを維持する。
比較用選択へこの2ケースだけのinput-delivery組を追加し、欠落・重複・失敗・skip・選択外を拒否する。
公開の全13条件を減らさず、許可要求・45秒・SDK・順序・操作点・製品の解析規則は変更しない。
新しい準備の比較は下位原因の証明ではない。採否は実操作と新ソースの全体検証で判断する。

候補のLinux Python178件は16.716秒・失敗0・環境skip7、一覧341ファイル・差分検査も成功。
input-delivery選択の欠落・重複・失敗・skip・選択外拒否は既存のCLI契約検査へ追加した。
同じスイッチ／VoiceOverケースが今回の失敗を検出済みなので、その期待値・実命令は維持する。
ローカルSwiftは未設置で未実行。Apple環境の入力2ケースと全体検証はまだ未確認。


## 2026-10-11 リンク判定領域の診断43と開発77成功

ソースee9ef9f6430e8e09e8c7a734337284a095ac7ebdの
[診断43・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38135043792)は、
iOS26の`testLinkPreferencesSurviveRelaunch`1件・失敗0・skip0、95.367秒で成功した。
同じNative Buttonへ解除・再追加それぞれ2秒の長押しを一回ずつ行い、
実メニュー・保存・再起動後の保持を確認。既存のチェック、撮影、操作先は変えていない。
UIのビルド106.1秒、bootstatus125.5秒、テスト区間214.2秒。Xcode26.6（17F113）・Simulator SDK26.5／Runtime26.5で確認した。
所有Buttonのinteraction形状一行だけを追加した比較で、恒常的安定性や下位原因の証明ではない。
[開発77](https://github.com/n624-dev/takupoke-ios/actions/runs/38135042418)も同じソースで完了。
Ubuntu24.04のSwift473件・失敗0・72.767秒、準備込み220.2秒。
Python178件・失敗0・61.177秒、一覧341ファイルが成功した。任意Nativeジョブは予定skip。

次の配布前検証には、共通更新内容へリンク操作の変更を追記したソースを使う。
コード差分がee9ef9fと同じことを確認し、全13条件を新しい一回の実行・試行・ソースで照合する。
この診断や366の部分成功を全体合格へ流用しない。実資料3種・実機確認は未評価。


## 2026-10-11 全体366のリンク長押し失敗

ソースe4f2fbfefb24ad060e4ff2a4363f3ecc79f97a2cの
[366・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38130333787)は公開条件未達。
27通常Aは15件・失敗0、XCTest2区間の合計2389.425秒。
27通常Bは12件・失敗0、2区間1455.723秒、追加文字サイズ3条件も成功した。
実Allow・保存・再起動・配信を確認。前回の最初の起動失敗ケースは今回29.308秒で成功した。
順序・準備の根本原因や恒常的安定性、時間短縮の証明にはしない。

26 Bのリンク長押しは114.294秒で失敗。予定skip1を含む11件区間は失敗1・1334.036秒。
行とテキストが表示されている操作前画像、Buttonへの物理長押し一回、
操作後の白い画面、失敗時のBrowserView／Closeを確認した。
解除メニューがないため、保存・再起動へ進めない。通知停止とは別のU42へ記録した。
長押しが通常リンクを開く下位原因は未確定。画像・原ログ全文は公開記録へコピーしない。

配布Python178件・Native532件（予定skip1）・手動訂正27の3ケース・
26の原本変更275.777秒と通常27の2組、計8/12事前検査は成功した。
残りの26通常A・手動訂正2ケースと公開ジョブは、必須失敗とソース照合後に中止した。
過去や部分区間の成功で欠けた完了を補わず、Latestは355.1のまま。

次の対象検索は`ApplicationChecks`・`LinkRow`。
失敗検索は`LinkPreferences|長押し|解除メニュー`で、全体339・346と過去試行2件の記録を再読した。
Native所有Buttonの操作と、過去のテキスト座標操作の失敗を踏まえ、操作点の往復をしない。
メニュー所有ButtonへcontentShapeを明示する小さい比較を行う。
[AppleのcontentShape契約](https://developer.apple.com/documentation/swiftui/view/contentshape(_:eofill:))と
[interactionの契約](https://developer.apple.com/documentation/swiftui/contentshapekinds/interaction)は
hit-testingの定義であり、今回のOS不具合や修正成功の証明ではない。
WebのButton／contextMenu関連検索も行ったが、今回と一致する公式修正は確認できなかった。
既存ケースが今回の誤動作を検出済みのため、値・ケース数・期待結果を変えず実操作を確認する。

比較変更は`LinkRow`のButton自身へ`.contentShape(.interaction, Rectangle())`を一行追加する。
既存のlabel内形状、Native Buttonの2秒長押し、メニューの期待値、保存・再起動は維持する。
行の一部への操作点切替やSDK／順序変更ではない。既存のリンクUIケースが現在の誤動作を
検出しているため、同じケースの実操作で比較し、本文を期待値へ合わせる編集は行わない。
LinuxのPython178件は16.277秒・失敗0・環境条件skip7、一覧341ファイルと差分検査も成功。
ローカルSwiftは設置先が存在せず未実行。Appleのリンク実操作と全体検証は未確認。


## 2026-10-11 システム画面準備の診断42成功と開発76完了

e4f2fbfの[診断42・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38129691120)は
27だけで`testChangedAccountDataNoticeOpensSharedAcquisition`1件35.615秒・失敗0。
実Xcode27.0・build27A266a、SDK27.0、Runtime identifier iOS-27-0で実行した。
Home一回の後、SpringBoardの実foreground・有限の正寸法frameを3.712秒で確認した。
準備の後に対象アプリを一度cold起動し、更新案内の実操作が成功した。
予備の対象起動、許可・結果注入、再試行、期限延長は使っていない。
ビルド56.1秒、bootstatus84.8秒、テスト区間115.2秒。ケースの完了を選択1件と照合した。
この一回で初回起動timeoutの一般的解消や最善の準備とは主張しない。

同じコードe1cd6a1の[開発76](https://github.com/n624-dev/takupoke-ios/actions/runs/38129613269)も完了成功。
Python178件51.760秒・失敗0、portable Swift473件75.157秒・失敗0（準備込み222.2秒）。
e4f2fbfとの差分はローカルSwift未設置の記載訂正だけで、コードは同じ。
e4f2fbfをmainへ送り、同じソースの全13必須チェックと公開を引き続き確認する。

## 2026-10-11 U41後のシステム画面準備確認

編集前に`test_catalog.py search tests/ui/ApplicationChecks.swift`と、失敗索引の
app.launch／起動／Runner／iOS27検索を行い、U40・U41と元ログを確認した。
365の最初のapp.launchは失敗したが、後続10件は成功した。bootstatusだけでなく、
XCTestによるシステム画面の操作・観測も応答する条件を準備として追加比較する。
各Runnerで一度だけHomeへ移動し、SpringBoardの実foregroundと有限の正寸法frameを
45秒内に確認する。準備失敗は保持し、そのRunnerで再試行しない。
準備中には対象アプリを起動せず、既存の一度のcold起動・終了確認・foreground・fixture-readyを維持する。
ケース内の保存後再起動、通知実許可、配信と各期限も変更しない。

[Appleの状態待機API](https://developer.apple.com/documentation/xcuiautomation/xcuiapplication/wait(for:timeout:))と
[状態の更新契約](https://developer.apple.com/documentation/xcuiautomation/xcuiapplication/state-swift.property)を確認した。
これらは準備条件のAPI契約で、今回のOS停止や最善の対処を証明する資料ではない。
nil debugger warningは成功ログにもあり、Schemeや製品APIをその警告だけで書き換えない。
26のdevice分離は未評価のまま保持する。順序・SDK・既存device再起動の往復は行わない。
先に27の失敗ケース1件を既存のfocused経路で確認し、全体検証の代用にはしない。

対応する既存ケース`testChangedAccountDataNoticeOpensSharedAcquisition`は共通setUpを通り、
初回起動と更新案内の実操作を検証する。ほかの通常UIも同じ準備を通るため、
期待値だけの新規ケースやPythonのソース文字列検査は追加しない。
LinuxではPython178件16.255秒・失敗0（環境依存skip7）、一覧341ファイルと差分の空白検査が成功した。
記載されたSwift設置先は現環境に存在せず、構文確認は未実施。先の成功記載を訂正する。
UIKitの型検証・実操作はApple環境で確認する。
focusedの選択が失敗した1件だけで、通知区間の選択0件であることも確認した。

## 2026-10-11 全体365の最初のapp.launch失敗

710d0c4・38127078166・試行1の27 Bは、最初のケースのapp.launchが期限切れになった。
1件217.268秒・失敗1、後続10件成功、元の11件区間は1240.171秒・失敗1。
通知ケース・文字サイズ3条件・対応26 Bは未実行。26のdevice分離の効果は未評価。
debugger-version noURLは成功364にもあるため、今回の原因と断定しない。
ソースと必須27 Bの失敗を再照合し、公開不可の365の残りを既存許可に従って中止した。
開発75の成功と、全体365のPython・Native・手動訂正27の成功は保持するが、公開合格には流用しない。
詳細は[U41](ui-test-failures.md)。公開版は355.1のまま。順序・SDK・再起動の往復は行わない。

## 2026-10-11 過去試行の追加確認と開発75完了

原ログ監査対象154実行のrun_attemptを全件照合した（取得失敗0）。試行2は1実行だけ。
その試行1の失敗2件を再読し、リンク解除メニュー不在とACK状態未反映を確認した。
許可APIの停止や今回の起動失敗へ混ぜない。後続364も含む計256原ログの範囲とリンクは
[照合一覧](ui-failure-log-audit-20261011.md)へ追加した。対象外の過去失敗まで網羅したとは示さない。

710d0c4の開発75は完了成功。Python178件49.759秒・失敗0・skipなし、
portable Swift473件79.275秒・失敗0（準備込み237.1秒）を確認した。
任意のNative SDK比較は未指定の予定skipで、通常の全体365のNative検査を代用しない。
全体365はPython178件47.307秒で成功、Apple環境の必須検査は継続中。

## 2026-10-11 U40後の26通知device分離

編集前に`test_catalog.py search tools/test-app-ui.sh`で対応グループを確認し、
失敗索引をRunner／起動／notification／iOS26で検索した。U38・U39・U40と詳細を再読した。
U40の起動時process再開失敗は、27の許可未返答やU38のタブ操作停止と段階が異なる。
Webもsignal19／DTServiceHub／device-not-bootedで検索したが、今回の原因を確定する
公式報告は見つからない。外部CIの失敗後再試行を解消の根拠とせず、採用しない。

新しい比較では26の通知区間だけ、成功済み通常区間の所有deviceを閉じて削除し、
別の所有deviceを作成・bootstatus確認して同じビルドで一度実行する。
27のdevice共有と順序は維持する。26の通知だけの診断では前区間がないため分離しない。
ケース内の設定保存・再起動・実配信の確認は同じdeviceで続ける。
旧deviceの再起動、許可注入、失敗ケース再試行、待機延長、選択項目削減は含めない。
全区間と元の選択完了を照合し、分離準備の失敗では通知を開始せず両所有deviceを回収する。

Linuxで実shellのcommand-double検証を含むPython178件が成功（host依存skip7、失敗0）、
Bash構文・差分の空白・テスト一覧341ファイルの整合性も成功した。
対応テストは両OS・両shardの一回選択、ビルド一回、26のdevice変更と27の維持、
旧deviceの回収順序、新deviceのboot失敗時停止、通知失敗の非救済を検証する。
Simulator上の効果は未評価で、下位原因・一般的解消・最善の構成とは主張しない。

710d0c4の[開発75](https://github.com/n624-dev/takupoke-ios/actions/runs/38127077852)と
[全体365・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38127078166)を開始した。
製品コードは3e58684以後差分0。通知・起動・Info.plistは355の65767af以後差分0。
27 A→26 A、27 B→26 Bの依存と、同一ソースの全13必須チェックを維持した。
365の成功・公開はまだ示さず、mainのソースを検証中に変更しない。

## 2026-10-11 全体364完了：26 Aのアプリ起動失敗

83d3fb5・実行38122306542・試行1は11/12事前検査成功、26 A失敗、公開skipで終了した。
26 Aの通常14件は1707.475秒・失敗0。別Runnerの通知1件はapp.launch中に停止し、
process再開失敗の後、Xcodeの再起動後集計は0件だった。未完了ケースを成功扱いしない。
26 Bは12件（予定skip1）・失敗0、XCTest2区間の合計1163.456秒、追加文字サイズ3条件も成功。
両OSの手動訂正6件・Native532件（予定skip1）・配布検査177件は同じ実行で成功した。
詳細と次の比較範囲は[U40](ui-test-failures.md)、判断の限界は[方針再評価](ui-notification-reassessment-20261011.md)を参照する。
学校資料・画像・原ログ全文は記録へコピーしていない。公開版は355.1のまま。

## 2026-10-11 全体364の27側完了と26側開始

同じ83d3fb5・実行38122306542・試行1で、通常27 A/Bと手動訂正27の3ケースが成功した。
27 Aは元の15件を14件＋通知1件へ分け、XCTest時間の合計1712.944秒・失敗0。
27 Bも12件を11件＋通知1件へ分け、合計1448.702秒・失敗0、追加文字サイズ3条件も成功。
最終1件の集計を全件の成功として扱わず、各区間と結合ログの全選択完了を照合した。
実Allow、保存ON、Aの新規配信、Bの設定と再起動保持を確認した。
手動訂正は3項目509.596秒、原本変更441.651秒、単項目917.638秒・各1件・失敗0。
配布検査177件52.464秒、Native532件81.789秒（予定skip1・失敗0）も同じ実行で成功。
必須事前検査は7/12成功。対応27が成功した後に26 A/Bと手動訂正26が開始した。
全13成功・公開はまだ示さず、順序の因果や通知の一般的解消も断定しない。

## 2026-10-11 全失敗原ログとWebによる通知方針の再評価

U01〜U39と詳細記録を再読し、GitHubに残るfailure全147実行を日付限定なしで列挙した。
索引のcancelled・成功比較を含む154実行の最新試行から253失敗ジョブを全件再取得した。
取得エラー0。ビルド・研究・Picker・公開ゲートの拒否を通知未返答と混ぜない。
公開記録はジョブリンクと停止の分類だけに限定し、原ログ全文・本文・画像・抽出値をコピーしない。
削除済み実行、過去の全試行、索引外cancelledまでの網羅を示すものではない。

Appleの通知許可説明、Xcode27／27.1・iOS27 release notes、Forums、runner-images、
当事者のGitHub報告を再確認した。UserNotifications未提示・completion未到達の当事者報告は
あるが、最後へ移す方法の裏付けや、今回の下位原因のApple確認は得られなかった。
363では同じ先頭通知が27 Aで成功、27 Bで失敗しており、順序を原因と断定する説明を訂正した。
現在の364を比較案として監視し、追加のコード変更・診断実行は行わない。
成功しても同一ソースの配布検証成功と一般的解消を区別する。
詳細と候補比較は[方針再評価](ui-notification-reassessment-20261011.md)、
確認範囲とジョブリンクは[原ログ一覧](ui-failure-log-audit-20261011.md)を参照する。
今回の差分は文書のみ。製品全体は3e58684以後差分0を再確認した。

## 2026-10-11 通知を最後へ分離した全体364

ソース83d3fb579d0f2c187191bb5695c33f38d220e6efをmainへpushし、
[全体364・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38122306542)を開始した。
全必須検査と公開処理は同じソース・実行・試行で確認する。
363はcancelledまで確認済み。27 Aの先頭通知だけは実Allow・保存・配信まで
79.679秒で成功していたが、残るAは中止したため全体成功へ数えない。
初回通知の停止が常に起きるという結論でもなく、下位原因は未確定。


## 2026-10-11 他のケースの後に通知を独立実行する比較

対象一覧をtest-app-ui.shで再検索し、U37〜U39を確認した。
通知先行の363は不採用。通知以外を先に実行し、最後の独立Runnerで通知を実行する。
362の27 A・Bでは先行する他の画面ケースの後に実許可が成功していた。
これは固定sleepによる救済ではなく、元々必要なケースを実行する順である。
一回ビルド・一台の所有Simulator・各ケース一回・各区間と全体の完了確認を保つ。
先行区間と最後の通知区間のどちらが失敗しても後続を止め、成功した区間で救済しない。
新たな待機・OS要求・再試行・製品変更はない。下位原因の断定や一般的な解消は示さない。
Linux runner11件は8.845秒・失敗0、全Python177件は13.307秒・失敗0・予定skip7。
一覧341ファイル・check --base 6bc0307・Bash構文・差分空白検査も成功した。


## 2026-10-11 全体363の27 B失敗

通知を先頭の別Runnerへ移した2f68a90は、27 Bの最初の通知設定で失敗した。
1件100.948秒・失敗1。実SwitchのBindingとSDK同期戻りはあるが、Allow・callback・
保存ONはない。通知先行は不採用とし、U39を次のUI試行前にpushする。
対応26 Bを開始しない依存は実際に機能した。全13条件を満たさず未公開。
必須失敗と対象SHAを確認し、利用者が許可した公開不可の旧実行として残りを中止した。
363はcancelledまで確認した。成功していた4事前検査と開発73の成功は保持する。


## 2026-10-11 全体363の対象と順序

ソース2f68a90ffdc795d51eec3f9bebd259e15e89413fをmainへpushし、
[全体363・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38120972871)を開始した。
27A→26A、27B→26Bの依存順と通知区間のRunner分離をこのソースで検証する。
配布検査のPython176件は48.957秒・失敗0で成功した。全13成功・公開はまだ示さない。
[開発73](https://github.com/n624-dev/takupoke-ios/actions/runs/38120971077)の
Python176件も31.459秒・失敗0。portable Swift473件も73.615秒・失敗0、準備込み253.8秒で成功した。
任意Nativeの予定skipをApple SDKの検査成功へ数えない。
製品は3e58684と差分0。全体362と363の検査結果を混合して公開しない。


## 2026-10-11 通知ケースを別Runnerへ分離する比較

test-app-ui.sh／ui_test_manifest.pyの対応テストを検索し、U38の設定タブtap後の
Runner終了、U32・U37の通知要求後の未返答を区別して読んだ。
通知ケースを同一ジョブの最初のtest-without-buildingで実行し、残るケースは
次のRunnerで実行する。ビルド・所有Simulatorは一つで、ケースの再試行はない。
各区間の完了検査に加え、結合ログでも元の全選択・一回完了・正しい成否を検証する。
どちらかが失敗したら後続を実行せず失敗終了する。文字サイズ追加3条件を維持する。
実操作・共通45秒・製品コード・通常SDK・全13公開条件は変更しない。
Runner終了の下位原因は未確定で、分離の実効は次のApple全体実行で評価する。

Linuxでrunner10件（8.167秒）とmanifest26件（1.387秒）は成功した。
全Python176件は13.265秒・失敗0、ホストSwift不在の予定skip7だった。
一覧341ファイル・check --base 5ad3971・Bash構文・差分空白検査も成功した。
同じジョブ内の一回ビルド、全ケースの重複なし・漏れなし、通知先行、後続失敗停止、
完了不足・重複と非ゼロ終了での拒否、所有領域回収を検証した。


## 2026-10-11 全体362は26 BのRunner終了で未公開

全体362は完了し、必須検査12ジョブ中11成功・1失敗、公開ジョブは予定どおりskip。
通常27 A・Bは成功したが、26 Bは設定タブtap後のidle待ちからRunnerが再起動した。
Xcodeは通知設定ケースをfailing testとして終了した。後続の8件成功を全体成功へ数えない。
通知要求に進んだ記録がないため、27の許可要求未返答と同一原因としない。
失敗索引U38へ保存し、次のUI試行前にpushする。
新しいCI依存順は既に開発検査済みで、次の全体実行から27A→26A／27B→26Bを使う。


## 2026-10-11 CI順序変更の開発検査完了と通常27の結果

8d0fcb8の[開発72](https://github.com/n624-dev/takupoke-ios/actions/runs/38118395449)は完了した。
Python174件は50.093秒・skip0・失敗0、portable Swift473件は72.667秒・失敗0。
Swift準備・build・検査の区間は218.6秒。任意Native SDKは予定skipで、Apple環境の成功へ数えない。
27A→26A／27B→26Bの依存と27だけの診断既定は開発ブランチにpush済み。
製品は3e58684と差分0。実GitHubの新しい依存順で全画面を検証したという意味ではない。

別に、d2ccbd4の全体362では
[27A](https://github.com/n624-dev/takupoke-ios/actions/runs/38116598744/job/114402796672)が
15件・1748.158秒・失敗0、初回の実許可・保存・新規配信は66.681秒で成功した。
[27B](https://github.com/n624-dev/takupoke-ios/actions/runs/38116598744/job/114402796691)も
12件・1231.675秒・失敗0、通知設定145.970秒で成功、追加文字サイズ3条件も成功した。
同じd2ccの個別比較41の初回失敗は保持する。一回の全体成功を間欠停止の一般的解消としない。
362は順序変更前の実行であり、8dの依存順の実測へ流用しない。
残る全必須検査と公開処理は完了まで別に確認する。

## 2026-10-11 iOS27を先に検証する依存関係

利用者指定の27A→26A、27B→26Bを通常UIに実装した。
対応する27だけをneedsに指定するため、A・Bは並行し、27の失敗側では26を開始しない。
手動訂正26は通常27 A・Bと手動訂正27全3ケースの成功後に開始する。
Native PDF検査は従来どおりSimulatorと独立する。必須ジョブ名・全13条件・実操作は維持する。
通知の個別診断にはOS選択を追加し、既定を27だけにした。
matrix includeで対象外の26が追加される構成を避け、必要なOS値だけを展開する。

対象一覧をios-release.ymlとapplication-relaunch-native-probe.ymlで検索し、
U36・U37の未返答を再確認した。新しい検査で系統ごとの依存、公開への依存、
27だけの既定選択とincludeによる26の混入防止を確認する。
LinuxでPython174件・11.200秒・失敗0、ホストSwift不在の予定skip7だった。
最初のローカル契約検査はstepのalways清掃をjob条件と誤認したため失敗した。
4スペースのjob条件だけを照合するよう修正し、清掃のalwaysと通常の成功依存を維持した。
PyYAMLによる構造確認では全依存の存在・循環なし、従来のsteps・OS・SDK・期限・ケースの
完全一致を確認した。GitHub実行での開始順・成否と公開は別に確認する。

## 2026-10-11 所有画面指定ソースの検証結果

d2ccbd4の[開発71](https://github.com/n624-dev/takupoke-ios/actions/runs/38116200191)は完了した。
Python172件は50.634秒・skip0・失敗0、portable Swift473件は73.607秒・失敗0。
任意Native SDKジョブの予定skipをApple PDFKitの成功へ数えない。

[通知比較41](https://github.com/n624-dev/takupoke-ios/actions/runs/38116201187)も完了した。
26は2件・252.676秒・失敗0。27は初回配信98.378秒で失敗、次の通知設定266.544秒で成功。
全2件・1失敗、364.922秒。初回はSDK同期戻りあり・callbackなし、Allow・保存ONなし。
27のOSログ取得は終了0・423,231 bytes。次プロセスは実Allow・callback・保存を確認した。
画面指定だけで通知停止を解消したとは扱わず、U37へ記録した。
製品は3e58684と差分0、実操作・45秒・通常配布SDK27.0を維持した。

利用者の公開まで継続する指示に従い、同じソースの
[全体362](https://github.com/n624-dev/takupoke-ios/actions/runs/38116598744)を比較41完了前に開始した。
全必須チェックと実公開物の照合を別に確認する。現時点で362の公開完了を意味しない。

## 2026-10-11 所有SimulatorのDevice Hub画面を指定する比較

公開まで継続する利用者の指示を受け、通知停止の修正を続ける。
編集・UI実行前にtest-app-ui.shで対応一覧を検索し、DeviceHub／Simulator.app／U33〜U36で
失敗索引を確認した。従来はDevice Hub本体を開くが、所有deviceの画面は指定していなかった。

[ascelerateの実装](https://github.com/keremerkan/ascelerate/blob/main/Sources/ascelerate/Screenshot/SimulatorManager.swift)は
所有deviceのboot後、devices://device/open?id=UDIDを選択XcodeのDevice Hubへ渡している。
当事者の確認対象は27.1で、27.0での効果やAppleの安定した公開契約を証明するものではない。
[別の報告](https://github.com/getsentry/MobileBuildMCP/issues/535)のmanage/select経路は開けず、
本体起動だけでは画面が開かないという観測がある。異なるURLを同一視しない。

bootstatus後に、作成・所有しているSimulatorのUDIDだけを上記経路へ渡す。
製品・SDK27.0・許可状態・実操作・45秒・全13条件は維持する。
26の従来経路も維持する。画面指定コマンドが失敗したらUIを開始せず所有領域を回収する。
Linuxのrunner契約検査では、対象UDID・boot完了後／UI前の順序と、画面指定失敗を確認する。
Apple環境での実画面・通知停止への効果は未評価で、関連2ケースを両OSで実行して確認する。

Linuxのrunner8件は6.703秒・失敗0、全Python172件は10.910秒・失敗0。
このホストにSwiftがないため7件は予定skipで、Apple CIの実Swift検査へ代用しない。
一覧341ファイル・check --base 61246cc・Bash構文・差分検査が成功した。

## 2026-10-11 追加SDK比較ソースの開発検査

ソース4bba1b6の[開発70](https://github.com/n624-dev/takupoke-ios/actions/runs/38114821551)は完了した。
Python171件は57.869秒・skip0・失敗0、portable Swift473件は72.664秒・失敗0。
Swiftの準備・build・検査を含む区間は232.6秒。任意Native SDKジョブは予定skipで、
この実行でApple PDFKitやiPhone SDKを検証したという意味ではない。

[通知UI比較40](https://github.com/n624-dev/takupoke-ios/actions/runs/38114822271)も完了した。
27の実SDK27.1とRuntime27.0の事前照合・ビルドは成功したが、通知2件は失敗した。
90.421／115.772秒、計206.194秒。実要求の同期戻りあり・callbackなし、Allow・保存ONなし。
26は113.338／176.167秒、計289.505秒で2件成功。初回の実Allow・配信・保存・再起動を確認。
OSログ取得は27が409,568 bytes・終了0、26が919,956 bytes・終了0だった。
26のサービス健康照会はtimeoutだが、実UIの許可・配信検証は成功した。
Apple公表値から設置済み27A9269は旧beta、RCは別buildの27A9275と確認した。
通常配布SDK27.0・全13条件は変更せず、製品の通知・PDFコードも変更していない。
横断調査の根拠と適用範囲は[失敗傾向の記録](ui-failure-patterns-20261011.md)に残した。
失敗U36を保存した。旧27.1 betaへの切替は通常配布へ採用しない。
このコードpushの全Actionsは完了済みで、新しいIPA・Release・AltStore更新は作っていない。

失敗一覧の照合で、コミット末尾の空行による2実行の差分検査失敗も再確認した。
AGENTSとテスト保守方針に、作業差分だけでなく作成済みの各未送信コミットへ
diff-treeを実行する手順を明記した。実装の期待値・UI条件・CIゲートは変更しない。

## 2026-10-11: 通常配布を変えず27.1ツールチェーンを追加比較

dc64684でU35をpushしてから、一覧を`application-relaunch-native-probe.yml`、
失敗索引を`U35|27.1|SDK|再起動`で検索した。失敗した事前install／再起動を撤去し、
tools/test-app-ui.shを249037bとbyte一致する準備へ戻した。製品も3e58684と差分0。
診断workflowに27.0既定・27.1任意の選択を追加した。26は従来の26.6を使う。
27.1比較では実SDKの27.1一致と、既存runnerが選ぶ最大Runtimeが27.0のままであることを
開始前に確認し、SDK違い・Runtime不在／更新なら拒否する。追加SDKの実buildも出力する。
通常配布workflow・SDK27.0・公開ゲートは変更しない。

Linuxのrunner7件は6.049秒・失敗0。追加比較の前提検査を実shellで実行し、
SDK不一致・Runtime更新／不在を拒否し、26へ影響しないことを検証した。
全Python171件は11.144秒・失敗0・予定skip7。一覧341ファイル、YAML解析、Bash構文、
差分検査も成功。27.1での実UIは未評価で、安定版や配布採用済みとは扱わない。

## 2026-10-11: 再起動準備の比較39は不合格

両OSの39は完了。26は2件成功・27は初回許可1失敗、次の設定は成功した。
U35と[横断確認](ui-failure-patterns-20261011.md)へ実測を保存し、次の比較前にpushする。
初回テスト前の実install・所有device再起動は今回の未返答を解消せず、不採用とする。
製品コードは変更していない。公開条件を満たさず、iOSは355.1のままである。

## 2026-10-11: 再起動準備候補の開発Actions完了

b34bd1fの[開発検証69](https://github.com/n624-dev/takupoke-ios/actions/runs/38113397374)は
全ジョブ完了・成功。Python171件は34.160秒・skip／失敗0、Swift473件は
67.088秒・失敗0（準備込み207.0秒）だった。
両OSの通知比較39は同じb34bd1fで進行中。開発検証を実許可・全13公開検証へ代用しない。

## 2026-10-11: 初回テスト前の所有Simulator再起動を比較

7b76261で横断確認とU34をpushしてから、一覧を`tools/test-app-ui.sh`、
失敗索引を`U34|再起動|Device Hub|requestAuthorization`で検索した。
27だけ、ビルド・初回bootstatusの後に実アプリをinstallし、所有deviceを一度shutdown／bootし、
再起動のbootstatusが完了してから最初のXCTestを始める。26の準備は維持する。
初回installをOSに登録した状態での再起動を比較し、許可・保存値を注入しない。
ケース失敗後の再起動・再実行、押し直し、操作期限・SDK・製品変更は含めない。

Linuxのshell runner7件は6.822秒・失敗0。両OS・両shardで準備順・所有deviceと
実アプリの対象・実行前のbootstatus、再起動失敗時のUI未実行・回収を検証した。
既存通知probeはOS観測が最終shutdownより前にあることを維持する。
全Python171件は12.282秒・失敗0・予定skip7で、このホストのSwift未設置に由来する。
一覧341ファイル、Bash構文、差分検査も成功。Apple実OSでの効果は未評価である。
両OSの関連ケースを実行し、個別成功を配布前の同一ソース全13検査へ代用しない。

## 2026-10-11: 過去の失敗とWebの横断確認・診断38完了

利用者の指示でU01〜U33の全索引と関連する旧記録を比較した。
原ログ7ジョブを再照合し、停止段階・同一Runner／SDKでの成功と失敗・
一致するUserNotificationsのWeb報告を[横断確認](ui-failure-patterns-20261011.md)へ保存した。
38は全ジョブ完了、26は2件成功・27は2件中1失敗。U34へ記録し、次の比較前にpushする。
同じイメージ・SDKと変更のない製品通知コードで成功／失敗があり、
API変更を確定原因としない。許可注入や期限緩和で成功へ置き換えない。

## 2026-10-11: iOS27の初回通知許可と許可済み経路の区別

利用者のiPhone14・iOS27.0.1・355.1では、すでに通知許可済みで、
時間割変更の通知をONにできると回答があった。初回の許可画面は未確認である。
Appleの[許可要求の説明](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications)
と[API仕様](https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/requestauthorization(options:completionhandler:))
の最新Markdown本文を確認した。引き続き同じrequestAuthorizationを使用し、初回に画面を
提示し、以降は再提示せず実結果を返す仕様で、callback版も利用可能と記載されている。
iOS27専用の別APIやsceneから要求する必須条件への変更は、この仕様と確認済みの
iOS27／Xcode27 release notesでは見つからなかった。SDKヘッダ差分は未評価であり、
仕様に記載がないことをOS内部の変更・不具合がない証明とはしない。
製品はSwiftUIのWindowGroupとSceneManifestを持ち、MainActorで実要求を一回行う。
27の失敗では要求の同期戻り後にcallbackが未到達で、初回提示・Simulator側の問題は
候補として残る。推測で製品コードを変更せず、進行中の比較38の結果を確認する。

249037bの[開発検証](https://github.com/n624-dev/takupoke-ios/actions/runs/38112264081)は
全ジョブ完了。Python170件は56.028秒・skip／失敗0、Swift473件は
58.897秒・失敗0（準備込み186.5秒）。旧361はcancelledまで確認し、公開していない。
CI成功・許可済み実機の回答を、初回許可や実資料PDF3種類の成功へ代用しない。

## 2026-10-11: 公開不可が確定した旧361の中止許可

利用者が「確実に駄目な前のジョブ」のキャンセルを追加許可した。
旧361のソースaa73758と、通常27 A／Bの必須2ジョブの失敗をAPIで照合してから、
残りの実行へキャンセルを要求した。中止した検査を成功へ数えず、公開もしない。
訂正後249037bの開発検証と両OSの通知ケースの実行は継続する。

## 2026-10-11: 選択Xcode内の実在するフロントエンドへ訂正

U33を記録・pushしてから、一覧を`tools/test-app-ui.sh`、索引を`U33|Device Hub|Simulator.app`で
検索した。選択Xcode内のSimulator／Device Hubの実在を確認し、旧Simulatorにだけ
所有device IDの引数を渡す。Device Hubはアプリを開くだけで、旧引数を渡さない。
XCTestの対象は従来どおり所有device ID。Device Hub内で対象画面が選択されたとは主張しない。
どちらもない場合と起動失敗時はUIを開始せず、所有作業領域とdeviceを回収する。
Linuxのrunner6件は5.589秒・失敗0。各OSで異なるアプリ構成と引数、対象、失敗時の回収を
動作検証した。製品コード・全13チェック・45秒・一回操作は変更しない。
この訂正はU33への対応であり、以前からの通知停止の解消は別に検証する。

## 2026-10-11: Xcode27の起動アプリ変更を確認（U33）

利用者の指示で既知問題をネット検索した。Appleの[Device Hub案内](https://developer.apple.com/documentation/xcode/device-hub)
と[Xcode27 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes)、
[argentの当事者報告](https://github.com/software-mansion/argent/issues/406)を確認した。
Xcode27では従来のSimulatorの場所にアプリがなく、Device Hubへ変わっている。
aa73758の全体361の通常27 A／Bも、旧パスのファイル不存在で終了1だった。
この追加した起動処理は修正ミスで、元の通知許可停止の検証に到達していない。
361のPython169件とNative532件（予定skip1・失敗0）は成功したが、公開条件は満たさない。
Native本体105.042秒・準備込み229.3秒。開発検証のPython169件は46.228秒・失敗／skip0、
Swift473件は71.928秒・失敗0（準備込み224.9秒）で、全ジョブ完了している。
関連するiOS27 Simulatorの許可画面報告もあったが、AlarmKitの拒否応答の例であり、
今回のUserNotificationsのcallback未返答とは異なる。API名だけで同じバグと断定しない。
APNS token取得失敗も今回の端末内通知とは違う。検索だけでXcode更新の効果を保証しない。

## 2026-10-11: 所有Simulatorを画面付きで開く起動手順の候補

一覧を`tools/test-app-ui.sh`、失敗索引を`Simulator.app|open -a|frontend|GUI|許可画面|U32`で
検索し、U18・U21・U22・U24〜U32を確認した。従来はCoreSimulatorのbootとbootstatusだけで、
XcodeのSimulatorフロントエンドを明示的に開いていなかった。
今回の比較では選択済みXcodeからアプリの場所を解決し、自分が作成したdevice IDを指定して
画面を開く。製品のPDF・通知コード、45秒、一回の操作、実Allow・保存・再起動・配信の
検証は変更しない。OS応答停止の原因が画面セッションだったとは未確定で、追加診断はしない。
失敗した画面起動ではUIを開始せず、所有Simulatorと作業領域を回収する検査を追加した。
既存の4つのrunnerケースを別ファイルへそのまま移し、起動順・対象deviceを検証する。
Linuxの5件は5.502秒、残るUI契約24件は1.412秒で成功。全Python169件も
10.053秒・予定skip7・失敗0。skipはこのホストにSwift実行環境がないケースで、
Apple環境の成功へ数えない。一覧・Bash構文・差分検査も成功。
Swift/PDF・実通知許可はApple環境での検証が必要で、このローカル成功へ含めない。

## 2026-10-11: 標準タブ操作の比較でも27の通知許可が未返答（U32）

1e220d7の[開発検証](https://github.com/n624-dev/takupoke-ios/actions/runs/38110423916)は
全ジョブ完了・成功。Python168件は80.419秒・skip／失敗0、Swift473件は
43.555秒・失敗0（準備込み142.7秒）だった。
f4c656aの診断37は27が完了し、配信110.495／設定103.681秒、2件2失敗
（214.177秒）。標準タブ操作と設定画面の遷移は成功したが、許可は45秒内に返らない。
SDK同期戻りとOSサービスのrequest Authorizationは局所80秒ログに保持された。
OS取得は終了0・395,152 bytes。動的引数を落とした固定語彙だけでは、
内部の段階や接続errorが要求中かプロセス終了後かを十分に区別できない。
26も完了。配信123.004／設定195.243秒、2件成功（318.247秒）だった。
実Allow・callback・保存ON・再起動後の保持・新規通知配信を確認した。
利用者の指示で診断の追加を停止し、未コミットのOS書式・時刻の拡張4ファイルだけを
HEADへ戻した。既存変更・実行中Actionsは破棄・取消していない。
製品コードは3e58684と一致する。27の停止原因は未確定で、37は公開条件を満たさない。

## 2026-10-11: 全体360の完了（未公開）

9b3ac23の[360](https://github.com/n624-dev/takupoke-ios/actions/runs/38107075743)は全ジョブ完了。
事前12ジョブ中11成功・27 Bの通知設定1失敗。公開はskipで、360は未公開。
通常26 Bは12件・予定skip1・失敗0（1172.212秒）、追加文字サイズ3条件も成功した。
手動訂正6ジョブは成功。単項目26／27は691.168／813.240秒、原本変更26／27は
298.207／263.878秒、3項目26／27は529.624／691.116秒だった。
Native532件は予定skip1・失敗0、Python166件はskip・失敗0。
通知以外の成功を公開の全13成功へ代用しない。実行中のActionsは中止しなかった。

## 2026-10-11: 診断36完了とOSサービスへの通知要求（U31）

185a65fの[診断36](https://github.com/n624-dev/takupoke-ios/actions/runs/38109734983)は
両OSが完了し不合格。27は93.462／86.784秒、2件2失敗・180.246秒だった。
局所80秒OSログは取得終了0・393,226 bytesで、SDK同期戻りと未返答に加え、
usernotificationsd内のrequest Authorizationを保持できた。許可画面は45秒内に現れない。
一方、26の独立した通知設定では実Allow・callback・保存が成功し、同じような接続終了・
error語も残った。語だけで原因を断定せず、要求を受けた後の停止段階は未確定のまま。

1e220d7のタブ標準hit point比較は、この27の結果取得前にpush済み。
これは26のU30への候補で、27の許可停止を解消したとは扱わない。
既存のUI生成・登録・runner契約28件は6.290秒・失敗0。一覧・差分検査も成功。
製品のPDF・通知コードは3e58684と一致し、追加変更していない。

## 2026-10-11: タブの標準hit pointによる一回操作の比較

一覧を`ApplicationChecks+Navigation.swift`、失敗索引を`タブ|tab|U30|操作点|tap`で
検索し、U30と実操作点の公開仕様を再読した。U30をpushした後に編集する。
表示枠の中央への座標tapを、同じ実タブの`button.tap()`へ変更する候補比較とした。
Appleの[要素tap](https://developer.apple.com/documentation/xcuiautomation/xcuielement/tap/)
は現在のhittable pointを使う。中央点が実hit pointと一致するとは保証されない。
今回の原因が中央点だったとは未確定で、実際の両OSの結果で確認する。
表示枠・包含・enabled・hittableを確認し、一回だけ操作する。現在のタブの選択と
遷移先の画面、45秒、実Allow、保存、再起動、新規配信の期待結果は維持する。
製品コード・Switch操作・通知APIは変えない。
既存の通知2ケースが同じタブ操作と結果を直接検証するため、新しい期待値は追加しない。

## 2026-10-11: 診断36の初回タブ選択失敗（U30）

185a65fの診断36の26は完了し、配信88.320秒で失敗、通知設定144.637秒で成功、
全2件中1失敗（232.957秒）だった。最初の失敗は設定タブが選択されない段階で、
通知許可要求へ進んでいない。観測したタブバー(0,769,393,83)、ボタン
(272.25,773,95.75,54)と操作可能性から一回タップし、ホームの選択が残った。
正しい選択を45秒以内に確認できないため失敗した。一般的な原因は未確定。
次の独立ケースでは同じタブ操作と実Allow・SDK callback・保存・再起動が成功した。
OSログは取得終了0・890,980 bytes、80件内に許可の語が残り、U29の観測切捨て対策が
実際の成功例で働いた。許可後の接続無効化・終了に伴うerrorも含むため、語の存在だけで
原因や異常を確定しない。27の診断と360の残る手動訂正は継続監視する。

## 2026-10-11: 通知観測修正の開発検証完了

285e98eの[開発検証](https://github.com/n624-dev/takupoke-ios/actions/runs/38109825165)は
全ジョブ完了。Python168件は37.594秒・skip／失敗0、portable Swift473件は
75.225秒・失敗0（準備込み248.9秒）だった。任意のNative追加ジョブは予定skip。
185a65fでもSwift473件は68.462秒・失敗0（準備込み220.5秒）。
同ソースのPython168件成功後の末尾空行によるジョブ失敗は、285e98eで解消した。
両OSの通知2ケース診断36は185a65fで開始済み。285e98eとの差は末尾空行のみで、
製品・観測・UIケースの実行内容は同じ。実行中の診断は中止せず結果を区別する。

ネット上を`iOS simulator requestAuthorization completion not called notification alert
SpringBoard XCTest`と`iOS 27 Simulator usernotificationsd requestAuthorization hangs
permission`で検索した。Appleの[通知許可API](https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/requestauthorization(options:completionhandler:)/)
には実許可要求と返答の契約があるが、今回と一致するOS側原因の根拠は見つからなかった。
別のSDK世代や第三者の事例を今回の原因確定や修正理由には使わない。
開発CI成功を通知UI・全13公開検証・実資料・実機の成功に加算しない。

## 2026-10-11: 開発検証で新規テストの末尾空行を修正

185a65fの開発検証はPython168件が48.138秒・skip／失敗0で成功したが、
続く差分検査が新規の観測テスト158行目の末尾空行を拒否した。
追加前の`git diff --check`は未追跡ファイルを検査していなかった。
末尾空行だけを削除し、期待結果・観測処理は変えていない。
追加後の差分を検査し、修正コミットの開発検証も完了まで確認する。
両OSの通知診断は取消さず185a65fの結果として記録する。

## 2026-10-11: 通知要求の観測保持とテストファイル分割

一覧を`notification_service_trace`、失敗索引を`通知|request|U2[5-9]`で検索し、
U25〜U29の記録を確認した。次の比較は末尾だけの切捨てを改め、許可・通知・
エラーの記録を優先して80件以内に残す。選んだ記録は入力順を維持する。
固定語彙に否定の`not`を加え、framework型名の既知の語だけを分離する。
健康確認・所有記録・OSログの失敗を段階別に記録し、他の読み取りを継続する。
原文、任意の識別子、payload、例外のコマンド文字列は出力しない。
5／10秒、80秒、4MiB、80件、24語の上限、製品コード、UIの45秒と全13条件は維持する。

観測専用6ケースを`test_notification_service_trace.py`へ移した。
2ケースは新しい切捨て不具合と段階別失敗を検証し、既存4ケースの期待結果は維持した。
ファイルは通常UI契約687行、観測158行、観測実装164行となった。
最初の新ケースでは架空の識別子に既知語`Unknown`が含まれていたため1件失敗した。
任意語だけの入力へ修正し、期待値は変更しなかった。登録処理も`tests`キーの誤りを
`checks`へ修正した。340登録の一覧生成・整合性、Bash構文、差分検査は成功した。
ローカルPython168件は9.147秒・失敗0、Swift未設置のskip7。Appleでの実観測は未評価。

## 2026-10-11: 全体360の通知設定失敗と観測の切捨て（U29）

9b3ac23の360では通常26 Aは15件成功（1767.111秒）、27 Aも15件成功（1545.137秒）。
通知配信は26で101.008秒、27で51.544秒と成功し、実Allow・保存・再起動・配信を確認した。
27 Bは通知設定110.618秒で失敗、全12件中1失敗（1536.453秒）。360は公開不可。
実行中の通常26 Bと手動訂正は取消さず完了まで確認する。

要求の同期戻りと未返答を確認し、局所80秒OSログを取得した（終了0・332,389 bytes）。
しかし末尾80件はSpringBoardの画面照会・接続・表示で埋まり、許可・通知の記録が残らなかった。
原因の確定には使えない。次の観測は許可・通知・エラーを優先して上限内に元の順序で保持し、
健康確認・所有記録・OSログのどれか一つの取得失敗で残りを中断しない。
一覧を`notification_service_trace.py`で検索し、U21〜U29を再読してから編集する。
製品PDF・通知・保存規則、実操作、実許可、一回要求、45秒と全13公開条件を維持する。

## 2026-10-11: 通知観測35の完了・全体360を継続

ソース9b3ac23の開発検証はPython166件（43.272秒、skip・失敗0）、portable Swift473件
（44.798秒、失敗0、準備込み134.4秒）で成功した。
両OSの[通知診断35](https://github.com/n624-dev/takupoke-ios/actions/runs/38106669988)は
全ジョブ完了。26は2件280.890秒で成功し、実Allow・SDK callback・保存・新規配信を確認。
27は2件とも45秒内の許可完了がなく、98.863／91.982秒・全190.845秒で失敗した。
観測関数は成功した26でも削除前に呼ばれたが、OS取得はunavailable。
27もOS・所有記録の取得がunavailableで、提示・返答の下位原因は未評価のまま。

同じソースの[全体360](https://github.com/n624-dev/takupoke-ios/actions/runs/38107075743)は
この結果の取得前にmainへpushし開始済み。配布検査166件は33.533秒・失敗0、
残る全ジョブの完了を監視する。診断2件や過去の合格を公開条件へ借用しない。
PDF修正以後の製品コードは変えていない。通知テストの45秒・実操作・実許可と
全13必須チェック、保存用artifact・Actionsキャッシュの禁止を維持する。

## 2026-10-11: 成功時の通知OS観測と固定語彙の拡張

U27を保存・pushしてから編集した。成功した通知診断でもSimulator削除前に観測を実行する。
提示・待機・拒否の固定語彙を追加するが、OS原文や識別子は出力しない。
80秒・4MiB・80件・24語・コマンド時間の上限は維持する。製品・実操作・合格条件は不変。
両OSの架空シェル実行で、2ケースの完全終了後・Simulator停止前の観測が一回だけ
行われ、終了値と所有領域回収を維持する検査を追加した。
ローカルPython166件は9.364秒・失敗0・Swift未設置のskip7。関連32件は5.907秒で成功。
339登録の一覧、Bash構文、差分検査は成功した。Appleでの実観測はこれから比較する。

## 2026-10-11: 全体359の完了と通知要求の同期戻り（U26／U27）

[359](https://github.com/n624-dev/takupoke-ios/actions/runs/38077539018)の全ジョブが完了した。
事前12検査中9成功・3失敗、公開はskipで、359は未公開。失敗は26 Aと27 A／Bの通知許可。
27 Aは配信94.437秒で失敗、全15件中1失敗（1871.775秒）。
初期設定は26で63.866秒、27で75.428秒と成功した。Native532件（予定skip1・失敗0）と
手動訂正6ジョブも成功した。通知以外の成功を全体合格へ代用しない。

9d1eb79の開発検証はPython165件（70.807秒、skip・失敗0）、portable Swift473件
（74.477秒、失敗0）と成功した。両OSの通知2ケース診断34は26が281.769秒で成功、
27は初回配信150.763秒で失敗、設定は成功、全体353.754秒だった。
初回SDK同期呼出しの戻りは確認できたが、45秒以内のcallbackはなかった。
要求時刻の80秒OSログは取得終了0・76,108 bytesで、日時形式・局所取得は実Macで確認した。
終了時の3サービス稼働は要求時の健全性を証明しない。原因は未確定。

26の成功経路では観測関数が通常の清掃前に呼ばれず、終了trapへもSimulator IDが残らないため、
成功時OSログを取得できなかった。次の編集前に一覧を`notifications`で検索し、
失敗索引のU06／U08／U12／U21〜U27を再読した。
次は成功経路の読み取り専用観測と固定語彙の提示・待機状態を比較する。
製品PDF・通知・保存規則、45秒・実Allow・一回操作・全13公開条件は変えない。

## 2026-10-10: 通知SDKの戻りと要求時刻の局所診断（U25）

一覧で`notification_service_trace.py`を検索し、失敗索引のU06／U08／U12／U18／
U21／U24／U25を再読した。359の27 Bは通知設定98.613秒で失敗、全12件中
11成功・1失敗（1583.366秒）。初期設定75.428秒は成功し、表示枠の修正とは分ける。
359は未公開とし、残る実行中ジョブは中止しない。

要求直前のラベルでは同期SDK呼出しの戻りを証明できず、終了時の直前10分のログは
約22分前の要求を含まなかった。診断は架空アプリのコピーだけに呼出し直後の固定ラベルを
追加する。所有する最大64KiBの固定形式の記録から、未返答の要求を優先し、
要求5秒前〜75秒後の80秒以内のOSログを取得する。完了済みのfocusedでも実行して
コマンドの可否を確認する。古い記録・未来の時刻・symlinkは使わない。
OSログは4MiB・80件・固定語彙24語、コマンド5秒／10秒の上限を維持する。
実許可・保存・再起動・配信・45秒・一回操作と製品コードは変更していない。

補助テスト初回の31件では、古い時刻とした入力が7200秒以内だったため1件失敗した。
入力を正しい未来の時刻へ修正した。ローカル全Python165件は失敗0・Swift未設置の
skip7（8.565秒）、339登録の一覧・Bash構文・差分検査は成功した。
Apple上の両OS通知2ケースで追加観測する。原因の解消・公開合格には数えない。

## 2026-10-10: 全体358の完了（未公開）

ソース5cfc575の[358・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38075094896)は
全ジョブの完了を確認した。事前12検査中10成功・2失敗、公開ジョブはskipで、358は未公開。
失敗は27 Aの通知許可応答停止（U24）と27 Bの初期設定footerの枠取得（U23）だった。
実行中のActionsはキャンセルせず、失敗した2ケースを成功扱いにしていない。
Python163件は失敗・skip0（42.574秒）、Native530件は予定skip1・失敗0
（82.352秒、準備込み217.6秒）。通常26 Aは15件成功（1557.482秒）、26 Bは
12件・予定skip1・失敗0（1022.361秒）、追加文字サイズ3条件も成功した。
通常27 Aは15件中1失敗（1750.420秒）、27 Bは12件中1失敗（1122.375秒）。
手動訂正6ジョブは成功し、単項目26／27は782.434／828.177秒、原本変更26／27は
321.533／502.907秒、3項目26／27は474.634／395.553秒だった。
Simulatorの成功を実資料・OCR品質・実機導入の合格へ加算しない。

## 2026-10-10: 初期設定footerの未確定な表示枠（U23）

編集前に一覧で`ObservedScreenGeometry`と`ApplicationChecks+Navigation.swift`を検索し、
失敗索引を`setup|footer|Present setup footer|geometry`で検索した。U10は操作可能性の
受動照会、今回のU23は存在するボタンの表示枠取得の失敗であり、同一原因とは扱わない。
全体358・ソース5cfc575の27 Bは12件中11件成功・1件失敗（1122.375秒）。
初期設定ケース44.271秒で「Present setup footer must have finite positive geometry」が
失敗した。実通知許可・保存のケース139.715秒は成功したが、全体358は公開不可。
実際の枠の数値は未記録で、遷移・アニメーションの原因確定には使わない。

候補修正はテストの表示範囲計算だけに限定した。不在のfooterと、存在するが枠が
未確定なfooterを区別する。後者では表示範囲を未確定とし、既存の6回・各2秒の
待機内で再観測する。未確定時にスクロールせず、期限後は完全包含の検査で失敗する。
一意性、有限の正の寸法、操作時のenabled・hittable、一回の実操作は維持する。
純粋な寸法計算の2ケースで、不在、未確定、画面外、部分遮蔽、全遮蔽を検証する。
製品コード・PDF解析・OCR/AI・保存・通知の規則は変更していない。

LinuxのPython163件は失敗0・環境固有skip7（8.226秒）。文書に記載されたSwiftの
設置先もこの環境には存在せず、追加Swift2ケースと両OSのUIはActionsで確認する。
未検証の候補修正を解消済みとは扱わない。

## 2026-10-10 全体357の通知許可停止

[357・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38068857906)、
ソースc490e2dfcaf2a939c6ec10ec8928f12ffaf4db7fは事前12ジョブ中11成功・1失敗。
全ジョブを中止せず完了まで確認した。公開ジョブはskipで、357は公開していない。
Native530件・予定skip1・失敗0（116.927秒）、Python160件・失敗0。
手動訂正6ジョブ、通常26 A/Bと27 B（追加文字サイズ3条件を含む）は成功した。
26 Aは15件・失敗0・1416.003秒、26 Bは12件・予定skip1・失敗0・991.298秒。
27 Bは12件・失敗0・1249.037秒だった。

通常27 Aは15件中1失敗・2233.422秒。通知配信ケースだけが106.390秒で失敗した。
一回の実Switch操作は16:58:58にSDKのrequestAuthorizationへ進んだが、45秒内に
許可画面・Allow操作・実callbackはなかった。OFF・保存false・requesting=trueのまま。
期限後のアプリ画像とSystem画像は同一SHAで、可視の許可画面はない。
notification-native-request/callbackはgetNotificationSettingsの観測であり、
requestAuthorizationのauth-request/callbackとは区別して確認した。

次の比較前に`testChangedDataProducesOneLocalNotification|requestAuthorization|permission|iOS27`
で失敗索引を検索し、U18・U15・U08・U06・U12を読んだ。
今回はU20の操作前撮影停止ではなく、U18のOS要求後の停止がMainActor bridgeでも再発した。
Appleの[UI割込みの説明](https://developer.apple.com/documentation/xctest/handling-ui-interruptions)
は予期する許可画面を直接操作するよう案内しており、失敗済みのQA中継へ戻さない。
原因は未確定。製品PDF・通知の採用条件、45秒、一回の要求、実許可・保存・配信の検査を
変更せず、所有する架空Simulatorの通知サービスとOS要求経路を追加観測する。

追加観測はテスト失敗時の所有Simulatorだけを対象にする。launchctlの通知・表示・
登録サービスの実行／終了状態と、OSログの固定語彙だけを最大80件・各24語で記録する。
本文・識別子・ログ原文は公開しない。各コマンドは5秒／10秒、OSログ上限4MiB。
許可・設定・プロセスを変更せず、清掃前の失敗終了値も保持する。
通常経路への事前OS読出しや待機は追加しない。
既存の通知2ケース（保存・実配信・再起動を含む）を両OSのfocusedで比較する。
これは失敗原因を観測する診断であり、全体合格・改善済みとは扱わない。
診断ソース9e28e63の[開発検証38073320290](https://github.com/n624-dev/takupoke-ios/actions/runs/38073320290)
はPython162件・skip0・失敗0（52.173秒）とportable Swift471件・失敗0
（74.317秒、準備込み240.1秒）で完了した。任意Nativeジョブは予定skipだった。
Linuxで固定語彙の秘匿・処理上限・読取り専用コマンドと既存runnerの終了／清掃を
検証する28件は成功した。Swiftなし環境の結果はAppleでの実OS検証と区別する。

通常UIの準備も、依頼済みの同一ジョブ内ビルド再利用へ整理する。
`test-app-ui.sh|build|boot|notification|iOS27`で一覧・失敗索引を検索し、U21/U18と
ci-performanceの初回起動・コンパイル競合の記録を読んだ。現在は先にSimulatorを
起動してからSwiftコンパイルとテストを行っている。今回の比較では同じ所有宛先で
build-for-testingを完了してからboot/bootstatusへ進み、選択した全ケースと追加文字サイズを
test-without-buildingで実行する。条件・順序・OS・コントロール操作は変えない。
Appleの[コマンドライン手順](https://developer.apple.com/library/archive/technotes/tn2339/_index.html)
に従う。失敗したビルドの再利用を拒否し、所有するSimulatorと作業領域は回収する。
この準備順序の比較は通知停止の確定修正とは扱わない。
Linuxのrunner契約29件は成功し、両OS・両組の全選択、3文字サイズ、ビルド前の起動禁止、
ビルド失敗42の保持とテスト未実行・回収を確認した。Appleでの実測は別に確認する。

9e28e63の[通知2ケース診断38073321707](https://github.com/n624-dev/takupoke-ios/actions/runs/38073321707)
は完了した。26は2件・失敗0・199.700秒（69.192／130.509秒）。実Allow、SDK callback、
保存・再起動・新しい1件の実配信を確認した。
27は2件中1失敗・459.872秒。最初の配信ケースは実要求後に45秒内の許可画面・返答がなく
134.000秒で失敗し、続く設定ケースは実Allow・callback・保存まで進み325.871秒で成功した。
終了時のサービス観測はSpringBoard・lsd・usernotificationsdの稼働と終了値0を示したが、
要求時の準備完了は証明しない。OSログは取得不能／4MiB超過のどちらかで未取得だった。
U22へ記録し、一般的な原因解消とは扱わない。
1305b27のビルド／起動順序の比較は、この結果を取得する前に開始済みだった。
次の試行前にOSログを対象bundle・許可／接続エラーへ絞り、読取りの終了値・サイズを
分けて記録する。診断失敗・上限超過・非零終了を正常な空ログと扱わない。
観測器の比較変更はinfoを含む対象bundle・許可／接続エラーだけに絞った。
health/logの終了値・logのbyte数・固定語彙のエラーを残し、非零終了・上限超過・
不正JSON形式を区別する。原文・識別子・payloadは出力しない。
Linuxの既存29契約ケースを拡張し、7の非零終了、4MiB超過、不正形式の分類・
終了値とサイズ・秘密文字列の除外を確認した。製品と正常UI経路は変更していない。

1305b27の[準備分離後の通知2ケース38074085495](https://github.com/n624-dev/takupoke-ios/actions/runs/38074085495)
は両OSで完了し、26は2件・失敗0・336.778秒（162.441／174.337秒）、
27は2件・失敗0・217.227秒（64.758／152.469秒）だった。
各OSで実Allow・auth callback・保存・再起動・新しい1件の実配信を確認した。
ビルド後に起動する順序も実ログで確認した。ビルド26/27は93.8／58.1秒、
bootstatusは66.6／58.4秒、再ビルドなしの実行工程は403.7／297.3秒。
この一回の比較から通知サービス停止の一般的な原因解消や恒常的な短縮率は断定しない。
同じ1305b27の開発検証はPython163件・skip0・失敗0・43.212秒、
portable471件・失敗0・74.251秒（準備込み226.1秒）で成功した。
失敗時の観測器だけを修正した最終ソース5cfc575は、製品・正常UI経路が1305b27と同じ。
このfocusedを全体合格へ代用せず、同一最終ソース・実行・試行の全13検査と公開を確認する。

## 2026-10-10 可視色の互換性修正

最終ソース3e58684の[両SDK検証38064463486](https://github.com/n624-dev/takupoke-ios/actions/runs/38064463486)
は全4ジョブが成功した。SDK27とSDK26は各530件・予定skip1・失敗0で、
実行90.235秒／107.309秒、準備込み206.6秒／227.8秒だった。
追加したdevice色callbackの1,000,000命令上限・取消し検査も実行した。
portable Swift471件、Python160件は失敗0。開発検証38064461776も成功した。
この実行結果をUI・配布・OCR品質や実資料の成功へ加算しない。

同じソースの[全体356・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38064917285)
の通常26 Aは15件中1失敗だった。通知SwitchのOFF・保存false・前景を確認した後、
操作前の診断用app.screenshotが約54秒で期限切れになり、Switch操作へ進んでいない。
他の14件は成功。Native530件・予定skip1・失敗0（95.276秒、準備込み261.0秒）、
手動訂正6ジョブ、通常27 Aと26 Bも成功した。27 Bも中止せず完了し、成功した。
事前12検査のうち11成功・1失敗で公開ジョブはskipとなり、この356は公開していない。
公開の全体合格には数えず、別実行や失敗ジョブだけの再実行で代替しない。

次のUI比較前にtestChangedDataProducesOneLocalNotification／screenshot／Timed out／
通知許可で失敗索引を検索し、U17の診断AX停止とU18・U12の実操作後の許可待ちを読んだ。
今回の観測は操作前の撮影停止であり、U18のOS要求後の停止とは段階が異なる。
tapNativeSwitchは現在の実コントロールの枠と0/1で操作点を決め、画像を使っていない。
正常経路の診断画像取得を除き、失敗時画像・実tap一回・実Allow・45秒・保存・
実配信・再起動の条件を維持する。XCTestの撮影停止の一般的な原因は未確定。
新しい失敗は次の試行前に索引U20へ残す。

U20の記録を1dc5dffで先にpushした後、正常経路の診断撮影1呼出しを除いた。
実操作・許可・保存・配信の条件と失敗時撮影が保たれるPython契約も更新した。
ローカルPython160件は7件がSwift未設置のskipで失敗0（7.283秒）。
Swift部分の成功へ加算しない。一覧338登録と差分検査は成功し、宣言・対応関係の変更はない。
製品ソースは3e58684から追加変更していない。新しいソースの全13検査で両OSを確認し、
失敗ジョブだけの再実行や個別の成功で公開ゲートを代替しない。

239.1で存在しなかった黒色限定の拒否を、対応する白背景上の可視色判定へ変更した。
DeviceGray／RGB／CMYK、CalGray／CalRGB、検証できるICCBasedを対象とし、
Core Graphicsの色変換を使う。未対応の色設定は使用前に上書きできるが、実使用は拒否する。
文字の対応・位置・順序・セル解析は変更せず、白文字、透明・不可視、上塗り、
切れるclip、任意表示、構造不明の拒否を維持する。OCR／AIでStrictを代替しない。
ICCのN・成分数・入力長と色空間aliasの循環・深さ・件数を確認する。
対象PDFのcmapや学校原本を色の対照／テストに用いていない。

一覧のPDFContentVisibility／PDFPathReader／RecoveryTestsを検索し、可視赤文字を
隠れた文字の負例から独立した正例へ移した。架空A/B文字と罫線の原文・順序・座標、
Cal色、OS提供sRGB ICC色、未知の未使用色設定、使用中の未知／不正色を追加した。
通常Parser27・特別Parser24への更新で、同じSHAの旧P23を一度再解析する。
行事Parser4は変更しない。共通ReaderのP23はAI設定より前の処理である。
UI実行前の履歴をApplicationChecks／ManualAssistance／iOS 27で検索し、
U17～U19と詳細記録を確認した。今回UI操作・期限・許可確認の変更は行わない。

226cb5eの追加した命令上限テストは配置と行末の演算子の構文に不備があり、
38063908274／38063910154はビルドで失敗した。色の受理結果や閾値による失敗ではない。
3e58684でテストを同じXCTest extension内へ配置し、入力・上限・取消しの期待値を維持した。
push前のLinux実Swiftによる変更5ファイルの構文確認が成功し、上記両SDKでも成功した。

3898757の開発検証38063109731と両SDK検証38063111329は全て成功した。
SDK27は529件・予定skip1・失敗0（69.182秒、準備込み161.7秒）で、極薄CMYK、
白文字、可視色、ICC／Cal、元の順序・座標、全架空授業の対応が成功した。
SDK26も529件・予定skip1・失敗0。portableと一覧／Python契約も成功した。
色サンプルは元の文字・位置・フォントを含めず、対応する色定義だけを小さくPDF描画する。
ICCの非標準Range／異なる成分数のAlternateは定義を捨てて認めず、使用時に拒否する。
PDFにない指数表記を展開して値を保つFormatterも実Swiftで最小／最大値を検証した。
CGColor変換・単色塗りの失敗した方法は採用しない。
最終確認でdevice色callbackが既存engineの命令数計測を経由していないことを見つけた。
元のoperationを経由して1,000,000命令上限と取消しを保持し、専用のネイティブケースを追加する。

a864f11のSDK27は528件・予定skip1・失敗8（70.320秒）だった。
既存の白文字拒否と239のfont拒否は成功したが、新しい極薄CMYK2例で、
CGContextの単色塗りとPDF描画の結果が異なることを検出した。
判定を成分変換やCGColorの単色塗りから、同じPDF色定義だけを使う1pixelのPDF描画へ変更する。
元の文字・位置・フォント対応・全文画像は再生成せず、OCR／AIも呼ばない。
この比較の失敗を拒否成功へ数えず、閾値や極薄文字の負例は維持する。

239ソースbfc599fの同じ2つのCoreTextケースを再確認した。
いずれも当時の期待値はcharacterMappingであり、paintVisibilityへの変更は後の追加だった。
元の具体的なfont拒否を復元し、色の独立検証・capture未完了・選択経路の全授業一致を追加した。
これは未対応fontを受理する変更ではなく、239からの既存負例の目的の復元である。
DeviceCMYK白の定義を維持し、色の判定を白背景の1pixel描画へ変更する。
PDFのri／ExtGState RIの4種とq/Qの色状態を使い、単独CGColor変換の結果は採用しない。
極薄CMYKは独立した架空PDFの実描画と照合し、罫線だけが可視でも白文字を受理しない。

3f7d7dfのSDK27は527件・予定skip1・失敗6（73.781秒）だった。
追加した可視色・Cal・ICC・不正色のケースは成功した。一方、DeviceCMYKのゼロ成分を
CGColor.convertedで変換すると白の判定が変わり、既存の白文字拒否が4箇所で失敗した。
これは採用条件の不具合として直す。既存の白文字負例を外したり期待値を下げたりしない。
残る2失敗はCoreText生成PDFの先行P23が解消され、既存の未対応font拒否P01へ到達したためである。
色の検査が独立して成功することと、文字対応が未対応なら拒否することを別々に検証する。
色の単独変換だけを画面への描画と同一視せず、白背景への小さな描画で判定する。

62decb4の開発検証38061089643／38061090687は完了し、ビルドで失敗した。
Apple SDKではCGPDFStreamGetDictionaryのoptionalをunwrapしておらず、
CGColorの成分配列の型推論でcompiler診断が生成できなかった。
portableでも追加テストがexam／returnを持たないMaterialKindを使用していた。
製品の受理条件や期待結果は変更せず、SDKの型とテスト対象の種類を修正する。
未確認のコンパイルを成功として記録した箇所はない。

最初のLinux Swiftビルドでは新しい再解析テストのtuple配列の型推論が失敗した。
配列の型を明示し、入力・期待値・製品コードを変えずに修正する。

ローカルPython160件は7件がSwift非設置による予定skipで失敗0だった。
全160件の成功とは扱わず、Swift設置コンテナとApple SDKで追って確認する。
Appleの新しい色空間処理は上記架空資料で確認した。実機の3文書は未確認であり、
時間割全体の復旧率や実資料の成功へ加算しない。

## 2026-10-10 公開後の3種類のPDFでP23継続

利用者から通常・試験・試験返却の3種類ともP23になると報告された。
前回の表示条件の修正が実際の3資料の読み取りを解消したとは扱わない。
利用者は端末のbuildが355.1で、全て1ページ目と確認した。
最後に動いていた版は、利用者も239.1だと考えている。比較基準を239.1とするが、
過去の端末バイナリや資料を再取得して証明したものではない。
学校原本の再取得・直接テストは行っていない。

最新Release 0.1.355、release.json、固定AltStore Source、成功した全体355・試行1を
再確認し、配布ソース65767af0486d20be67507da014e97950e299d9bbの一致を確認した。
IPAも認証なしで再取得してストリームでハッシュ計算し、16,841,794 bytesと
SHA-256 `e9e42427bbd7e2c91c81dcd45321d94946b5bd75c94e622ea37635db96d311b4`
が一致した。IPAはローカルへ保存していない。現在HEADとの差分は文書だけである。
端末buildの申告は355.1だが、端末バイナリそのもののハッシュは取得していない。

P23はpaintVisibilityで、現在の文字・罫線・背景の色と対応する色空間の検査から出る。
以前正常だった239の読取器との差分に、この検査の追加がある。
非黒の文字・罫線／許可された全ページ白背景以外の塗り、未対応の色空間や
実使用Device色空間の未知Default変換など複数の分岐が同じP23になる。
3資料の具体的な拒否分岐は未特定であり、色や作成ソフトを推測で断定しない。
この確認では製品・テスト・採用条件を変更していない。OCR／AI改善より先に
Strictの退行を調査し、検査の一律解除や期待値変更で通さない。

追加の読取経路調査では、通常はMaterialWorker.analyzePDF→PDFKitReader.read、
試験・返却はSpecialSchedulesModelの解析→PDFKitReader.readSpecialとなる。
これらのStrict呼出しはAI設定に依存しない。後者のverifyVisibility=trueと、
通常を含むPDFPathReaderへのverifyVisibilityの適用は15ce2a2で追加された。
同じコミットで黒device color限定のPDFTextVisibilityが追加され、現在も文字show、
罫線／背景paint、文字描画callbackで非黒を拒否する。239の読取器にはこの条件がない。
PDFDevicePaint.spaceはdevice名またはdevice名へのaliasだけを認め、ICCBased／CalRGB等の
配列形式の色空間を、実際の描画より前のcs／CS設定時にも拒否する。
未使用DefaultRGBの回避と、未使用の任意cs／CSの拒否は別の問題である。

復旧はPDFRecoveryCoordinator.startのAI設定ON guard、最新のStrict失敗・SHA・Parser版を
確認するrecoverySourceを経て開始する。pending RecoveryJobの記録はOCR実行ではない。
P23はその前の共通Readerから出るため、OCR／AI実行結果がStrictへ混入してP23を生成する
経路は確認できない。一方、復旧開発中に共通Readerの合否条件が変更された事実は確認した。
既存のtestNativeWhiteTextAndOpaqueRepaintUseRasterInsteadOfSelectableTextには可視の赤文字も
拒否ケースとして含まれ、testUnusedDevicePaintDoesNotRejectBlackTextAndSavedColorRestoresも
赤のshowを拒否する。成功CIは現行の狭い条件を検証しており、239の可読色の互換性を証明しない。
具体的な3資料の分岐は未特定。未実装の調査・修正方針は[退行対応方針](strict-pdf-regression-plan.md)へ分離した。

## 2026-10-10 訂正入力直前の診断照会を削減

353の単項目27は679.908秒・失敗1だった。背景復帰後の実消去・空欄・確認解除・
キーボード確認は通過したが、Lifecycle.swiftのeditStageがAny.existsを照会して
約200秒停止した。次の物理typeTextより前で、今回の入力の全文検証にも進んでいない。
次の変更前にU17を保存し、`editStage|Any|AX|Lifecycle|消去|U17`でU01・U05・U11・
U17を検索し、353の実ログを読んだ。test_catalogのManualAssistanceChecksも検索した。
診断は既知の段階・IDだけを記録し、入力直前のexists・debugDescription等の
追加照会を除く。入力は現在の一意な要素配列を取得し、欠落・重複は拒否する。
既存単項目ケースの背景での同一プロセス・入力全文・確認解除・再編集・レビュー・
採用・再起動保存を維持する。45秒、物理操作数、原本確認、採用条件は変えない。
既存の生成契約17件が成功（0.271秒）、一覧335登録の整合性とdiff --checkも成功した。
所有するSwift6.1.2コンテナで変更したSwift2ファイルの構文確認とPython160件が
成功（15.895秒、失敗・skip0）した。Apple SDK検証とは区別する。
未実行のApple再検証を問題解消や公開合格に数えない。
ソース5d378cd8a91febf31a9c6d1378e91e20d371e635を作業ブランチへpushした。
[開発検証38038517893](https://github.com/n624-dev/takupoke-ios/actions/runs/38038517893)は
2ジョブ成功、portable Swift468件・失敗0（45.775秒）だった。
353の残りも監視しながら、修正をまとめた同一ソースの配布前検証へ進む。
通常4組が全て成功し、26の3項目検証も522.495秒・失敗0で完了した。
既存の成功ジョブをその公開条件へ流用しない。実行中の353は取り消していない。
353のNative521件は予定skip1・失敗0（103.886秒、準備・ビルド込み289.8秒）、
通常26 Aも15件・失敗0（1529.935秒）でジョブ完了まで成功した。
通常27 Bは12件・失敗0（1209.003秒）、追加文字サイズ3条件も成功
（22.690／21.198／23.345秒）した。352の通知待ち・起動失敗がこの実行では
再現しなかった事実と、原因の一般的な解消とは区別する。
通常27 Aも15件・失敗0（1919.058秒）だった。原本変更26／27は324.233／255.717秒、
3項目27は385.919秒、単項目26は617.897秒で成功した。
353は事前12検査中11成功・単項目27の1失敗で終了し、公開はskipだった。
ソース5d378cdをmainへ反映し、[全体354・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38040538159)
を開始した。前の成功ジョブを借りず、同じコミット・実行・試行の全必須検査と公開完了まで確認する。
354のDistributionはPython160件・失敗skip0（54.340秒）、Nativeは521件・
予定skip1・失敗0（99.414秒、準備・ビルド込み217.9秒）で成功した。
単項目26も641.843秒・失敗0で完了した。
通常27 Bは12件・失敗0（1085.308秒）、VoiceOverと追加文字サイズ3条件も成功
（22.973／21.083／24.197秒）した。通知許可・保存と再起動のケースも通過した。
他の画面検証と公開は監視中である。
通常26 Bは12件・予定VoiceOver skip1・失敗0（1197.260秒）、追加文字サイズ3条件も
成功（22.623／19.761／20.297秒）した。3項目27も794.144秒・失敗0だった。
通常27 Aは15件・失敗2（1829.693秒）。通知配信は実要求開始後の許可・callback待ち、
行除外は3行目の一回の実操作後の0→1確認で失敗した。公開には進めない。
次の試行前にU18・U19を保存した。実行中の残りは取消さず完了まで監視する。
単項目27は576.487秒、原本変更27は255.042秒で失敗0だった。U17の変更後の
全文入力・背景復帰・保存まで確認したが、354全体の合格には数えない。
U18・U19をpush後に`U18|U19|Switch|Binding|requestAuthorization|許可画面`で
U04・U08・U15と併せて検索し、354の失敗ログと対応テストを読んだ。
通知要求はnonisolated asyncから離れるMainActor境界をなくし、UIのactor上で開始する。
実callback、拒否・エラー、保存条件、一回のOS要求と45秒は維持する。
既存の本番bridge実行検査でSDK呼出時のMainActor所属を追加検証する。
Switchは観測した0/1と実trackの相対位置を保ち、イベント時の実コントロールに
一回tapする。画面座標を待機前に保持せず、押し直し・状態注入・期限変更はしない。
既存の実Switch契約と、103行の取消し・保存・再起動ケースを維持する。
所有するSwift6.1.2コンテナで変更したSwift2ファイルの構文確認とPython160件が
成功（15.406秒、失敗skip0）した。一覧335登録とdiff --checkも成功した。
Appleの再検証前で、通知待ち・Switch不発の原因解消はまだ確認していない。
ソース65767af0486d20be67507da014e97950e299d9bbをmainと作業ブランチへpushし、
[全体355・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38043348896)を開始した。
[開発検証38043346768](https://github.com/n624-dev/takupoke-ios/actions/runs/38043346768)は
2ジョブ成功、Python160件・失敗skip0（58.217秒）、portable Swift468件・失敗0
（73.222秒）だった。同じソースのDistributionもPython160件・失敗skip0
（31.983秒）で成功した。Appleの画面検証と公開は監視中である。
前の354の3項目26は611.663秒、原本変更26は263.252秒で失敗0だった。
354の手動訂正6ジョブは全て成功したが、通常27 Aの2失敗を補完しない。
通常26 Aも15件・失敗0（1666.017秒）で、103行の除外・取消し・再起動保存と
実通知許可・配信を通過した。354は事前12検査中11成功・通常27 Aの1ジョブ失敗で
終了し、公開ジョブはskipだった。全ジョブの完了を確認し、取消しは行っていない。
355のNative521件は予定skip1・失敗0（77.600秒、準備・ビルド込み180.4秒）で成功した。
これはmacOSのSwiftPM検査であり、iPhone SDK・IPAビルドは公開ジョブの完了まで未確認とする。
原本変更27は430.699秒、3項目26は472.063秒で失敗0だった。
通常27 Aも15件・失敗0（1432.804秒）だった。通知は実Allow一回、SDKの実callback、
UIと保存true、更新後の実配信を通過した（ケース65.948秒、request→callback約3.646秒）。
103行の除外・取消し・再起動保存も成功した（141.983秒）。
前回の失敗箇所を同じ条件の検査で通過した範囲と、一般的な原因解消を区別する。
残る7検査と公開は監視中で、現在の成功ジョブだけで公開合格にしない。
通常26 Bは12件・予定VoiceOver skip1・失敗0（1252.941秒）、追加文字サイズ3条件も
成功（22.892／18.653／20.193秒）した。単項目26は561.911秒・失敗0だった。
通常27 Bも12件・失敗0（1016.020秒）、VoiceOver（47.893秒）と追加文字サイズ3条件
（33.020／27.538／29.805秒）が成功した。通知の実Allow・2回の実request／callbackと
再起動後の保存も通過した。残る4検査と公開は監視中である。
通常26 Aは15件・失敗0（1963.115秒）、単項目27は601.284秒、原本変更26は
315.955秒、3項目27は609.292秒で失敗0だった。全ての選択ケース・追加文字サイズ・
VoiceOverと各ジョブの完了照合・所有領域回収を確認した。
同じ65767af・355・試行1の配布前12検査が全て成功し、11:02:17 UTCに
公開ジョブ114198364067が開始した。11:28:39 UTCに成功し、同じ65767af・355・試行1の
全13必須チェックが成功した。ファイル選択UI3件は471.089秒・失敗0、配布ジョブ内の
ホスト521件は予定skip1・失敗0（86.358秒）。iPhone SDKビルド、同一実行の公開ゲート、
添付照合と所有ビルド領域の回収も成功した。

通常Release・Latestの[0.1.355（355.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.355-build.355.1)
は11:28:34 UTCに公開された。draft・prereleaseはfalse、ソースは65767afだった。
公開APIのメタデータはGitHub connectorで取得し、添付は認証情報なしで全4件取得した。
全サイズ・APIのSHA-256、SourceとIPAの版・ソース・URLを照合した。
固定Latest Sourceのバイト一致、匿名Latestリダイレクトも成功した。
IPAは16,841,794 bytes、SHA-256は
`e9e42427bbd7e2c91c81dcd45321d94946b5bd75c94e622ea37635db96d311b4`。
Sourceは2,715 bytes、iconは130,461 bytes、release.jsonは926 bytesだった。
Info.plistのSDKはiphoneos27.0、最低OSは26.0。テストfixture・資料・ログ・モデル重みの
混入検査も成功し、匿名ダウンロード用の所有一時領域は回収した。
実機のAltStore更新、実際の3種類のPDFの復旧、OCR・モデル品質は未確認である。
CI成功をそれらの合格に加算せず、Invalid frame dimensionの一般的な解消も主張しない。

## 2026-10-10 メニュー操作待機とジョブ全体の予算

352の原本変更27は416.612秒で失敗した。2回の消去・全文入力・navigation完了は
通過し、2回目のレビューで開いた架空メニューの操作可能性検査で停止した。
一意な250×42のボタンが画面内に存在するが、enabledとhittableの個別値は
未記録で、アニメーション原因とは断定しない。次の変更前にU14を保存し、
`testChangedOriginal|メニュー|Navigation|hit region|iOS27`でU01・U02・U03・U14などを
検索し、352の実ログを読んだ。今回は消去ではなく、メニューの現在の操作可能性を比較する。
対象をtest_catalogのManualAssistanceChecks／ios-release.yml検索で確認した。
現在の一意なボタンの正寸法・画面内包含・enabled・hittableを既存45秒内で待ち、
成立した場合だけ一回タップする。不成立なら最後の観測値を記録する。
固定座標・押し直し・状態注入は使わず、原本変更前後の拒否と前回正常値保持を維持する。
既存の原本変更ケースが編集・再起動・レビューの両段階を実操作で検証するため、
ケースを追加せず生成コントロールの契約を既存Python検査で更新した。
352の通常27 Aは15件・失敗0（1637.989秒）でジョブも成功した。
実通知許可のrequest／callback記録を確認した。新しい353の公開条件には流用しない。

通常UIのジョブ総予算を45分から60分へ変更し、対応する既存manifest検査を更新した。
手動訂正ジョブ45分、操作45秒、ケース数・完了照合・失敗時の公開拒否は維持する。
変更前のmanifest検査は旧45分の固定値1件で失敗（26件、4.471秒）し、
更新後は26件成功（4.097秒）。一覧335登録の整合性とdiff --checkも成功した。
所有するSwift6.1.2コンテナでNavigation.swiftの構文確認とPython160件が成功
（15.682秒、失敗・skip0）した。Apple SDKでの型検査や画面操作の成功とは区別する。
新しいApple実行が完了するまで、メニューの問題解消や公開合格とは扱わない。
ソース4292872a695bc22b190ce98b5c27661a2f70e37cをmainと作業ブランチへpushし、
[全体353・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38036952573)と
[開発検証](https://github.com/n624-dev/takupoke-ios/actions/runs/38036951144)を開始した。
同じ352の原本変更26は1件・失敗0（407.889秒）、単項目26も1件・失敗0
（681.029秒）だった。27の失敗や26のジョブ中断をこれらの成功で補完しない。
353のDistributionはPython160件・失敗skip0（42.247秒）、開発検証は2ジョブ成功、
portable Swift468件・失敗0（46.037秒）だった。Apple画面の結果はまだ未確定である。
352は全ジョブが完了し、事前12検査中9成功・2失敗・1自動中断で公開はskipだった。
通常27 Bの12件は失敗2（1261.937秒）。通知は実SwitchとSDK要求記録まで進むが、
45秒内にcallbackもAllowも現れない。SpringBoardのAX照会はkAXErrorServerNotFoundで、
期限後の完全架空画面画像にも許可画面はない。別ケースは前プロセス終了後の一回のlaunchで
プロセスID取得が失敗した。次のケースの起動・検査は成功している。
次の試行前の索引へU15・U16を保存した。353はログ取得前に開始済みであり、
これらの原因を解消した比較とは扱わない。取消し・失敗の成功扱い・検査除外は行っていない。

## 2026-10-10 UI失敗索引と実行前の検索

`docs/ui-test-failures.md`に直近の消去探索停止・完了操作不可と、関連する過去の失敗を短く保存した。
AGENTSとテスト保守方針に、UI変更・実行前の検索、詳細確認、次の試行前の追記を必須として記載した。
索引作成後、`testChangedOriginalCannotSubmitOrReplaceLastGood|manual-clear|manual-edit-done|Invalid frame dimension`
をrgで検索し、U01・U02・U03を確認した。348の消去前停止と349の入力後停止を同じ原因としない。
今回の比較条件は693cf079のnavigation bar上の完了で、画面寸法警告の解消は主張しない。
350は索引作成前に開始済みで、事前検索済みとは数えない。次のUI変更・実行からこの手順を適用する。
文書のみの変更について、一覧335登録ファイルの整合性とgit diff --checkを確認した。
警告の追加調査前にも`PDFRecoveryView|Invalid frame dimension|画像プレビュー`でU03を検索した。
画像cropとhighlightには範囲・正寸法・有限値の拒否があり、画面の静的確認だけで原因を特定できなかった。
警告の解消は未確認のまま維持し、この調査では製品・テストの条件を変更していない。

## 2026-10-10 Strict解析の退行調査と曜日行の一括除外（検証中）

利用者は0.1.239から0.1.347への更新後、通常時間割P01・試験P12・返却P12の失敗を報告した。
239のソースはbfc599fd5a552ced0c140497c703199547c30fd4である。
22c8ee2の個別公開版から347まではPDF読取器の変更がなく、239から追加された
可視性検証の不要な拒否を調べた。学校原本は取得・直接テストしていない。
報告された3資料の失敗原因と、この修正での復旧は未確認である。

指定時と描画時を分けるdevice color・線幅、先行する白いページ背景、
表示を変えない閉じた構造タグ、ページ全体を包含する単独矩形クリップを直接取得で扱う。
未知の色変換、任意表示・置換文字、切れた文字・罫線、上塗り・不可視文字の拒否は維持する。
通常Parser26／Special23で旧失敗のキャッシュを再評価する。
表示・クリップ・タグの拒否は本文なしのP23〜P25で区別する。
字形が幅・上下寸法からはみ出す可能性を考え、取得文字が収まる狭いclipも拒否する。

初回Linux Swift466件は失敗0（本体62.075秒）。
後続ではclip比較のcallback名と件数変数の衝突をコンパイルが検出し、変数を分離した。
次の全変更468件では失敗10（61.096秒）。すべて旧Parser番号25／22を固定した期待値で、
新26／23の出力と不一致だった。版固定の検証を26／23へ更新し、
再認証結果は現行Parserへの更新を検証する。旧入力の拒否・再解析・保存内容の検証は維持する。
失敗を成功へ数えず、修正後のLinux Swift468件は失敗0（63.714秒）。
準備・ビルドを含む全工程は346.8秒で、所有した一時領域の回収も成功した。
Python159件は失敗・skip0（初回15.426秒、最新15.514秒）。行UI単独選択の成功・欠落・重複・失敗・skip・
選択外の契約を含む26件も成功した（4.307秒）。
ソースcd5052fのApple両SDK実行38020167906は521件・予定skip1、失敗8だった。
26は83.633秒、27は94.874秒で、両方とも同じ失敗だった。
6件は新しい拒否段階P23〜P25と旧期待値の不一致で、入力ごとに正確な段階へ更新する。
2件はCMYKの黒とDeviceGrayの黒の全画素比較で、色方式による描画差を確認した。
CMYKは同じ色方式の独立した標準命令を対照にし、全画素一致の条件は維持する。
比較失敗時は巨大な画素配列をログへ出さず、一致／不一致だけを記録する。
加えて未知のDefaultRGBが未使用でも全ページを拒否する実装を見直した。
実描画する色方式だけを確認し、未使用の未知DefaultRGBを含むGray描画の受理と、
未知DefaultRGBを使うRGB描画の拒否を別入力で検証する。
修正ソース982e297の[再検証](https://github.com/n624-dev/takupoke-ios/actions/runs/38020607674)は、
Apple 26／27とも521件・予定skip1・失敗0だった（111.330／69.376秒）。
準備・ビルドを含む263.6／161.8秒も別に記録する。
ソースcd5052fの[行UI](https://github.com/n624-dev/takupoke-ios/actions/runs/38020170389)は、
26／27とも実ケース1件・失敗0（179.789／199.246秒）で、101行の一括選択と103ID保存を確認した。
保存後の範囲表示まで加えたa6a0bdcの[最新行UI](https://github.com/n624-dev/takupoke-ios/actions/runs/38020700689)は26／27とも成功（143.480／234.275秒）だった。
この限定検証を配布前全体や、実際の学校PDFの復旧率・OCR精度の合格に数えない。

曜日だけの200〜300行を一つにまとめ、全101元行IDを選ぶ表示を追加した。
通常の不一致行、本文がある行、異なる曜日と行番号の空きをまとめない。
確認文も選択したID集合から範囲を作る。個別元行IDの許可・内容更新時失効・適用前照合・
前回正常結果の保持は変更しない。独立した架空XLSXのグループと部分除外拒否を追加した。
実UIは従来の個別2行に101行を加え、物理Switch・確認キャンセル・103行の保存・
再起動保持を検証する。既存の内容SHA・選び直し・年度変更・構造不正の検査も維持する。
ソースa6a0bdcをmainへ反映し、[配布前全体348・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38021457932)を開始した。
同じ実行のDistributionとNativeは成功した。Native521件は予定skip1・失敗0（82.037秒）だった。
27の原本変更ケースは1件・失敗1（本体201.614秒、Selected suite201.659秒）で、Input.swiftのclearボタン存在照会が
AXのsnapshot timeoutになった。clearの物理tap前の失敗で、PDF解析の失敗とは区別する。
直前にInvalid frame dimension警告があり、原因と解消は未確認である。
他のジョブも取り消さず完了まで確認し、事前12検査のうち11成功・原本変更27の1失敗だった。
通常UI4ジョブ、手動訂正の残る5ジョブは成功し、公開ジョブはskipになった。
この実行は公開合格には数えず、配布物は作らなかった。

編集欄だけを可視にしてから未取得のfirstMatchボタンを待つ順序を改め、
既存の有界な実スクロールで44pxのclearボタン全体を表示してから取得する。
その後に現在の入力欄を再取得する。固定座標・押し直し・状態注入・待機上限の変更はしない。
全消去、確認解除、実キーボード入力、全文置換の検証は維持する。
対応テストを一覧で検索し、既存の物理編集契約へ取得順序の検査を追加した。
Linux Python159件は失敗・skip0（14.836秒）、一覧335ファイルの整合性も成功した。
修正ソースe285172をmainへ反映し、[全体349・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38023085810)を開始した。
配布検査が成功し、同じソースの両OS・全13必須チェックを継続確認中である。
この実行のNative521件は予定skip1・失敗0（本体98.589秒）で成功した。
Python159件は失敗・skip0（39.432秒）、一覧335ファイルも成功した。
同じソースの開発用Swift468件は失敗0（56.028秒）で、開発用2必須ジョブも成功した。
前の348の3項目／4項目拒否ケースは26が507.832秒、27が550.923秒で成功した。
27のこの成功ケースにもInvalid frame dimension警告があり、警告だけでは失敗原因を特定できない。
公開は全12事前検査成功後に行い、以前の成功を公開ゲートへ借用しない。

349の原本変更27も失敗した（本体242.280秒）。取得順序の変更だけでは解決していない。
今回は44pxの実clearボタンの可視性・enabled・hittableを確認して一回tapし、
全文消去・確認false・実キーボード入力まで通った。
入力後のkeyboard toolbarの完了ボタンはAXに存在したが、isHittableがfalseで操作しなかった。
失敗時の本文は入力値と一致し、確認false・前回正常結果保持も観測した。
Invalid frame dimension警告は引き続き出ており、原因と解消は未確認である。
349も公開合格へ数えず、残りのActionsを取り消さず監視する。
349は全ジョブが完了し、事前12検査は11成功・原本変更27の1失敗、公開はskipだった。
通常26 A/Bは1558.289／1183.308秒、27 A/Bは1615.950／1137.580秒で成功した。
26 BのVoiceOverだけ予定skip1で、両BのOS文字サイズ追加3条件と27のVoiceOverは成功した。
手動訂正26の原本変更・1項目・3項目は336.278／856.157／482.778秒で成功した。
27の1項目・3項目は816.910／566.720秒で成功し、両方に画面寸法警告が残った。
失敗した原本変更27の原因の一般的解消・警告解消とは扱わない。349の配布物は作らなかった。

製品の入力終了ボタンを、入力中だけ表示する復旧画面のnavigation barへ移す。
従来と同じFocusStateの解除だけを行い、確認状態・Validator・採用・保存の規則を変更しない。
UIは同じボタンIDを実navigationから取得し、hittable、有効で有限の枠、navigationの包含を
確認して一回tapする。キーボード消失・全文一致・確認解除の検査は維持する。
既存の編集契約をこの配置へ更新した。現在のLinuxにはSwift compilerがなく、
Python159件のうち6件は未実行skip、残り153件は失敗0（7.422秒）だった。
これを全159件の成功やAppleでの操作成功とは扱わない。一覧335と差分検査は成功した。
新しい同一ソースのApple両OS・全13必須チェックで確認する。
693cf079の[全体350・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38025452042)を開始した。
DistributionのPython159件は失敗・skip0（46.934秒）、一覧335ファイルも成功した。
同じソースの[開発検証](https://github.com/n624-dev/takupoke-ios/actions/runs/38025452073)は2必須ジョブが成功し、
portable Swift468件は失敗0（42.560秒）だった。Apple側のUI操作成功とは別に扱う。
350の通常27 Aは15件・失敗2（1905.074秒）で、公開合格へ数えない。
通知は一回の実Switch操作後にrequesting=true、ONと保存falseのままで、45秒内に許可画面へ進まなかった。
System画像150,425 bytes・SHA e0f88d4c6e8224e45a146e65e36d8255f318d98fc55f46e99acd21f281963583
を照合して確認し、実ダイアログがないことを観測した。画像はGitへ保存しない。
行事は時間割の週表示後、注意文のfirstMatch.existsがAX照会で停止した。
失敗索引をSwitch／通知／permission／snapshot／AX／行事で検索し、U04・U05・U06と比較した。
実操作後の許可要求停止はU08、行事の存在照会停止はU09として、次の試行前に追記した。
通常26 Aは成功し、原本変更27も445.638秒で成功した。別の2失敗や全体成功へ流用しない。
新しいコードの編集・UI実行前にはU08・U09と関連する詳細を再確認する。
U08・U09をrequestAuthorization／requesting=true／firstMatch.exists／boundaryWeekで再検索してから編集した。
通知許可はSDKのasync経路から一回の実callbackをawaitする経路へ比較変更し、Bool・errorをそのまま使う。
拒否・エラー時の保存禁止、実Switch・実Allow・配信・再起動、共通45秒は維持する。
生成QAだけに要求開始とcallback到達を観測する固定ラベルを追加し、製品へ診断や結果注入を入れない。
実際のbridgeを抜き出して、即時・遅延・拒否・エラー・取消で一回の要求と実返答を検証するケースを追加した。
行事の既存ケースは年またぎ・ホーム・週全7日の注意文と授業の全条件を保持し、
不在要素のfirstMatch.existsを実在配列の一回観測に変更した。期待値・待機上限・操作は変えていない。
既存ケースが同じ存在／不在の条件を通すため、同じシナリオを追加して件数を増やさない。
ホストPython160件は7件未実行skip、153件は失敗0（7.367秒）。既存生成・登録26検査は失敗0（4.298秒）。
一覧335ファイルの整合性と差分検査は成功した。現在のホストにはSwift compilerがなく、
独立したSwift環境を準備中である。未実行のbridge検査を成功とは数えない。
350のNative521件は予定skip1・失敗0（88.303秒）だった。通知比較の効果は別の新ソースで確認する。
Swift6.1.2の独立環境で、変更したSwift3ファイルの構文確認とPython160件・失敗/skip0（15.360秒）を確認した。
実bridgeを抜き出した許可callback検査も実行し、一回の要求・即時/遅延・拒否/エラー・取消を確認した。
これは実OSの応答やSDKのiPhoneコンパイルの検証とは別である。
350の通常27 Bは12件・失敗1（1352.916秒）だった。通知の実AllowとONは成功していた。
失敗は初期設定の見出し探索中、footer「次へ」のisHittableを受動照会した時の操作点エラーで、
実Buttonのタップ時ではない。失敗索引へU10を次の試行前に追記した。
Navigationの編集前にunobscuredViewport／Activation point／次へ／hittabilityでU10を検索し、
一覧から対応する通常画面ケースとgeometry検査を確認した。
受動的なviewport計算は一回取得した一意なfooterの有限の表示枠と実viewportの交差を使い、
操作可能かどうかを照会しない。操作不可でも表示されているfooterは遮蔽として扱う。
実Buttonを操作する包含・enabled・hittable・一回tapと、有界6回の探索は維持する。
既存testSetupCanBeSkippedAndOffersAllFilesが全4資料の見出し、実Next、skipと再表示を通すため、
同じシナリオを増やさず、共通補助処理の変更は新ソースの両OS全体検査で確認する。
footer修正後も独立Swift6.1.2環境で変更4ファイルの構文確認とPython160件・失敗/skip0
（15.344秒）が成功した。一覧335ファイルと差分検査も成功した。
実OSの通知応答・行事AX・footer表示は、次の同一ソース全体検査で確認する。
修正ソース2f3c94e14fc6dae11f3b83e3a1e0b917fc6a3e3aをfeature・mainへ反映し、
[全体351・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38030340274)と
[開発検証](https://github.com/n624-dev/takupoke-ios/actions/runs/38030340542)を開始した。
同一ソース・実行・試行の全13必須チェック成功前には配布しない。
351の配布検査Python160件は失敗・skip0（43.111秒）、Native521件は予定skip1・失敗0
（76.078秒）だった。同じソースの開発検証2ジョブも成功し、portable Swift468件は
失敗0（55.488秒）だった。画面・配布の合格と実資料の復旧率は別に確認する。
350は全ジョブが完了し、事前12検査は10成功・通常27 A/Bの2失敗、公開はskipだった。
Actionsを取り消さず完了を確認し、350の配布物は作らなかった。
351の通常27 Aは15件・失敗1（1487.421秒）で、行事の全7日・年またぎ検証は成功した。
通知は実Allowを操作し、UIのON・保存true・requesting=falseまで進んだが、
QAボタン経由のinterrupt処理後、共通45秒の残り待機が0になった。
原本変更27は164.236秒で失敗した。実clearのbindingは9bytesから0bytes・確認falseだったが、
変更前に取得した入力のAX照会が停止し、空値を待つ期待が期限切れになった。
次の試行前にU11・U12を追記し、clear／消去／Allow／共通45秒で索引と詳細を検索した。
対応一覧はManualAssistanceChecks、ApplicationChecks+Notifications、test-app-ui.shで検索した。
入力の空値は現在のIDに合う一意な実要素から読み、実typeText前に現在の入力を取得する。
実消去・確認解除・全文入力と同じ45秒を維持し、古いAX型を固定しない。
通知は現在の一意な実Allowの有限の枠・包含・enabled・hittableを確認して一回だけ押す。
中継QAボタンを許可操作に使わず、許可待ちからUI/保存のONまで一つの共通45秒で検証する。
期限後の一致・二回目の操作・許可注入を成功にしない。
生成QAにはauth固定ラベルを追加済みだが、runnerの公開フィルターから欠落していた。
固定2ラベルだけを収集対象へ加え、架空collectorの実行検査で許可ラベルと除外を確認する。
既存の物理編集契約・通知生成/収集契約を更新し、同じUIシナリオは追加しない。
実OSでの改善確認は次の同一ソースの両OS全体検査で行う。
修正後の独立Swift6.1.2環境で構文確認とPython160件・失敗/skip0（15.680秒）が成功した。
既存生成/登録26件（4.341秒）と物理編集契約17件（0.226秒）も成功した。
一覧335登録ファイルとBash構文・差分検査は成功した。実UI成功とは別に扱う。
修正ソースb7653021c0d7f0e9378169249265f92ce6d18ad6をmain・featureへ反映し、
[全体352・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/38033516782)と
[開発検証](https://github.com/n624-dev/takupoke-ios/actions/runs/38033516731)を開始した。
351の残りの実行も取り消さず完了を確認する。別ソースの成功を公開判定へ流用しない。
352のPython160件は失敗・skip0（34.040秒）で、同じソースの開発検証2ジョブも成功した。
portable Swift468件は失敗0（64.419秒）だった。画面の操作・通知・配布の結果は別に確認する。
同じ352のNative521件は予定skip1・失敗0（100.896秒）だった。
手動訂正26の3項目/4項目拒否は511.390秒、27の単項目/背景復帰は1006.520秒で成功した。
両ジョブとも実ケース1件・失敗0をログで確認し、27では実背景state3を2回観測した。
352の通常26 Aは15件・失敗0（1992.802秒）だったが、ジョブはcancelledになった。
ジョブ開始16:11:32 JST、上限による中断16:56:42 JSTで、清掃中に45分の総予算へ達した。
テストの誤読・不一致とは分け、外側の完了照合が未完了なので公開合格に数えない。
通知は一回の実AllowとON/保存、行除外は103IDの保存/再起動、行事も成功していた。
次の試行前にU13を保存し、timeout-minutes／ジョブ予算／清掃で索引と詳細を検索した。
通常UIの準備・ビルド・検査・清掃の総予算だけを60分にする。
各操作の45秒、ケース数、各結果の完了照合、cancelledの公開拒否は変えない。
既存のworkflow登録・manifest・公開ゲートの契約検査で確認し、同じUIケースは追加しない。
一つ前の351は全ジョブ完了で事前12検査10成功・2失敗、公開skipだった。
351の通常27 Bは12件・失敗0（1097.798秒）、初期設定は71.965秒で成功し、U10の限定比較を確認した。
同じ27 Bの追加文字サイズ3条件も成功した。別ソースの結果を352以後の公開へ流用しない。

## 2026-10-09 通常Release・Latest公開：全体347

ソース`0e8e4dead6772bcbad71aff1010243d951315b6c`をfast-forwardでmainへ反映し、
[全体347・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/37984539555)の全13必須チェックが成功した。
配布検査はPython159件49.506秒・失敗0、一覧333ファイルも成功した。
Nativeは515件（予定skip1・失敗0、91.134秒）で成功した。
通常27 Aは15件1624.392秒、27 Bは12件1399.518秒で失敗0だった。
27 BはVoiceOverとOS文字サイズの追加3条件（22.847／21.466／23.575秒）も成功した。
27の手動訂正は全3ジョブ成功（原本変更478.353秒、1項目835.637秒、3項目578.083秒）。
3ジョブともInvalid frame dimension警告があり、原因・解消は未確認である。
26の手動訂正も全3ジョブ成功（原本変更291.018秒、1項目719.734秒、3項目554.022秒）。
26通常Aは15件1924.429秒・失敗0で成功した。
26通常Bも12件1542.395秒（VoiceOverの予定skip1・失敗0）と、
OS文字サイズの追加3条件（29.013／37.852／34.320秒）が成功した。
同じ実行・試行・コミットの公開前全12検査が成功した。
公開ジョブ114032021537は21:22:53 UTCに開始し、21:46:19 UTCに成功した。
標準ファイル選択UI3件（313.237秒）、ホストSwift515件（予定skip1・失敗0、88.547秒）、
iPhone SDKビルドと同じ実行・試行・コミットの公開ゲートが成功した。
全12検査成功後に公開Runnerを割り当て、公開後の所有ビルド領域の回収も成功した。
限定した両OSの成功や以前の全体結果を借用しない。実行中のActionsは手動取消していない。

[0.1.347（347.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.347-build.347.1)は
21:46:14 UTCに通常Releaseとして公開した。draft=false・prerelease=falseとLatestを確認した。
認証なしでIPA・AltStore Source・icon・release.jsonの全4添付を取得し、APIのサイズとSHA-256、
配布メタデータの版・ビルド・ソースを照合した。固定Latest Sourceは版固有のSourceと全バイト一致した。
IPAは16,826,839 bytes、SHA-256は
`6373d39218d9e959e6e70639abc5c5f158f4353db04a6d2419f8b6d3d75d7f24`。
Sourceは4,145 bytes・SHA-256
`7bb81155817a6ba40270cdd17423519ba7dbf3d1b5608c0927f809ec914d5796`。
IPAのInfo.plistはiphoneos27.0／SDK build 24A430／Xcode 2700／最低iOS 26.0だった。
テストfixture名・テストディレクトリとPDF・XLSX・DB・ログ・モデル形式の添付がないことを確認し、
匿名確認が所有した一時ダウンロード領域は終了時に削除した。
以前のdev-ios-37811661856-1-22c8ee2b5fa5は既存の公開Releaseとして保持する。
この版の実機導入・AltStore更新、OCR精度・モデル品質は未評価である。
過去の失敗を今回の成功で書き換えず、残るframe警告も解消済みとは扱わない。

## 2026-10-09 つまみ側の単一短押下：両OSの5ケースは成功、26ジョブは時間切れ

ソース0e8e4deの[開発検証](https://github.com/n624-dev/takupoke-ios/actions/runs/37980848873)は、
Python159件54.737秒／portable Swift464件67.489秒・失敗0で、2ジョブとも成功した。
[5ケース比較](https://github.com/n624-dev/takupoke-ios/actions/runs/37980850165)の27は、
5件・失敗0（799.230秒）。初回通知246.795秒、行除外135.001秒、リンク59.683秒、
通知・外観142.380秒、AI設定215.371秒だった。
実Allow・UI／保存ON・新規通知1件・revision・再起動保持を確認した。
AI設定は4回の実setter before／after・0／1保存とON／OFF両方の再起動保持が成功した。
Switchは観測した実範囲・現在状態から求めるつまみ側へ各一回0.1秒押下し、押し直しは行っていない。
27の所有領域回収も成功した。
26も5件・失敗0（789.499秒）。初回90.398秒、行除外184.336秒、リンク72.396秒、
通知・外観172.798秒、AI設定269.570秒で、実許可・配信・保存と4回切替・再起動保持を確認した。
ただし準備・ビルドを含むジョブは30分上限でcancelledとなった。
GitHub annotationが「The job has exceeded the maximum execution time of 30m0s」を記録しており、
手動取消ではない。Simulator起動253.5秒、UIビルドと検査は1268.6秒だった。
所有runnerログの削除stepは成功したが、終了処理全体の完了はこの実行では確認できない。
テスト本体の成功とジョブ中止を別集計し、両ジョブ成功とは記載しない。
同じ不変ソースで通常の配布前全13チェックへ進む。時間上限・検査条件は変更しない。
この限定実行の時点では配布前全体・公開・実機は未完了だった。後続の全体347は上記へ別記する。
旧方式の失敗を相殺せず、原因の確定や一般的な成功率・時間短縮率とは扱わない。

## 2026-10-09 外側Switchへのtapは不採用

ソース6d5ee1dの[5ケース比較](https://github.com/n624-dev/takupoke-ios/actions/runs/37978618022)は、
26が5件中4失敗（438.112秒）、27が5件中4失敗（524.579秒）だった。
両OSともリンクは成功したが、通知2件・行除外・AI設定は実UIの変更へ到達しなかった。
外側と子の0一致・完全表示・enabled／hittableを満たしても状態は変わらず、外側tap案は採用しない。
両ジョブの所有領域回収は成功した。開発検証は159件／464件・失敗0だが、UIの失敗を相殺しない。

外側tapを撤去し、観測した現在状態と子Switchの実frameからつまみ側を求める。
過去f18f9f8の読み取り専用hitTestと実touchは、この側で_UILiquidLensViewへの配送を確認していた。
つまみ側tapと子SDK tapの後にも未配送があるため、同じ側への0.1秒の一回押下を比較する。
旧97ebe9aの0.1秒押下は反対側トラックで26が失敗しており、今回と操作先が異なる。
その失敗を削除したり再実行だけで成功へ書き換えたりしない。
つまみ側の単一短押下の効果は未評価。全包含・enabled／hittable・一意性・0／1一致を維持する。
押し直し・状態注入・認識器追加・待機延長は使わず、実許可・保存・配信・再起動の期待値を保持する。
両OSの既存5件と、その後の配布前全13チェックで判断する。
Linuxの既存生成検査26件は失敗0（3.826秒）、Swift構文・一覧333ファイル・差分検査が成功した。

## 2026-10-09 初回許可は成功、許可済みの子Switch操作は失敗

ソース5fb25e6の[独立した通知2ケース](https://github.com/n624-dev/takupoke-ios/actions/runs/37976233485)は、
26が2件成功（293.008秒）、27が初回成功164.572秒／外観失敗95.127秒だった。
27の初回は実Alert・Allow・UI／保存ON・新規通知1件・revision・再起動保持まで成功した。
許可済みの別起動では、匿名の子Switchへ一回tapした後もBinding記録がなく、
UI／保存OFFのまま共通45秒で失敗した。実OS要求やcallback待ちには入っていない。
両ジョブの所有領域回収は成功した。失敗は相殺せず、公開へ進めない。

操作前の完全架空画像155,257 bytes・SHA-256
`ff95f45bf08641107e8eb35622fe345f7fd7b1053641ea0eaf49246a012fd242`
を照合し、Switch全体の表示と重なりがないことを確認した。画像はGitへ保存しない。
外側のラベル付きSwitchと匿名子Switchは0で一致し、子はenabled／hittableだった。
要素tapの成功はBindingへ届いた証明ではなく、根本原因は未確定である。

次の比較では、呼出側が実ラベルで選んだ外側SwitchへSDKのtapを一回だけ送る。
行全体のviewport／window包含とenabled／hittableも要求し、子の一意性・状態一致を維持する。
固定座標・押し直し・状態注入は使わず、実許可・保存・新規配信と再起動の期待値を維持する。
既存の通知2件・AI設定・リンク・XLSX行除外の5件を両OSで比較し、配布前は別途全13を要求する。
生成契約は外側への単一tapと両要素の安全条件を確認する。限定成功を全体や品質合格に数えない。
Linuxの既存生成検査26件は失敗0（3.769秒）、Swift構文・一覧333ファイル・差分検査が成功した。
Luna Highの公開調査では[標準switch style](https://developer.apple.com/documentation/swiftui/togglestyle/switch)に
親子AX要素やラベル部分のtap動作の保証はなく、今回と一致する既知問題も確認できなかった。
親のSDK hit pointが正しいという前提ではなく、実UIと保存の結果で比較する。

## 2026-10-09 診断37974710845の27は実行前に終了

ソース5fb25e6の[診断](https://github.com/n624-dev/takupoke-ios/actions/runs/37974710845)は、
27のSwiftビルド後、PickerTapChecks-Runnerの初期化中に終了した。
Xcodeは「Early unexpected exit, operation never finished bootstrapping」と
XCTWaiter(StallHandling) handleStalledWaitを報告した。テストセッションは222.290秒だったが、
ケース開始・完了の記録は0で、アプリ側診断もcapture-unavailableだった。
実行エラーとして分類し、通知や新しいmodal検出の合否には数えない。原因は未確定。
26は2件成功（263.220秒）、初回97.458秒／許可済み165.762秒だった。
実ダイアログ・Allow・保存・新規配信・再起動保持を確認した。

同じ不変ソースで[独立した実行](https://github.com/n624-dev/takupoke-ios/actions/runs/37976233485)を開始した。
前の失敗を成功へ書き換えず、別の実行として両OSの2ケース・実許可・保存・新規配信を検証する。
Luna Highの公開調査では、この内部frameと同じ条件に一致する既知問題を確認できなかった。
[旧Runtimeの別のbootstrap問題](https://developer.apple.com/forums/thread/822916)と
[macOSの型metadata問題](https://github.com/ml-explore/mlx-swift-lm/issues/539)は、
OS・SDK・失敗条件が異なるため今回の原因には採用しない。
押し直しや値注入、テスト省略、時間上限の緩和は行わない。実行中Actionsの取消も行わない。

## 2026-10-09 実ダイアログとactive状態が両立する27の検査修正

fb43b6fの[通知2ケース](https://github.com/n624-dev/takupoke-ios/actions/runs/37971894052)は、
26が2件成功（361.330秒）、27が初回1件失敗・外観1件成功（326.774秒）だった。
27の実BindingはONへ到達しrequesting=trueとなったが、scene=active・application=0だった。
失敗時のSystem画像257,383 bytes・SHA-256
`af6a3f400a03e5db3a1934132fe000043f5109d72e508aa4960bef6c66e30d34`
を照合し、実通知ダイアログとAllow／Don’t Allowが表示されていることを確認した。
画像はGitへ保存しない。次ケースの起動時にXCTest既定handlerが実Allowを操作していた。
これは初回ケースの救済ではなく、初回の保存・新規配信の検査は失敗として残す。

こちらがmodal検出にapplicationのinactiveを要求した前提が誤っていた。
実requesting=trueと、今回観測したSpringBoard上のアプリ名・通知に一致する一意のAlert、
一意でhittableな実Allowの表示を要求する。要素は各観測で取り直し、古いサーバの要素を保持しない。
その観測後だけ一回の補助操作で登録済みmonitorの実Allowを操作する。
許可済みならUI／保存ONを待ち、Switchの押し直しや許可注入を行わない。
共通45秒と最終ON・保存・新規配信1件・revision・再起動保持の期待値は維持する。
両OSの実許可検証は新しいソースで再実行する。

固定ログ補修f871a32の[開発検証](https://github.com/n624-dev/takupoke-ios/actions/runs/37972294255)は
2ジョブ成功、Python159件60.188秒／Swift464件70.411秒が失敗0だった。
今回の既存26生成検査、Swift構文・一覧333ファイル・差分検査も成功した。

## 2026-10-09 OFF経路の固定診断記録

観測用notRequestedは製品の実guardから更新されるが、固定診断ログの出力許可リストに
新しいstageが漏れていた。notification-settings-not-requestedを追加し、既存生成契約で
出力元と収集側を確認した。OS要求・許可・保存・UI期待値は変更していない。
既存26件が失敗0（3.826秒）、Swift構文・差分検査が成功した。
fb43b6fの両OS通知検証は引き続き監視する。配布前は補修を含むソースの全13を実行する。

## 2026-10-09 通知OFF時の画面照会も実行しない経路

ソース22e7a33の[通知2ケース](https://github.com/n624-dev/takupoke-ios/actions/runs/37966566030)は、
26が2件成功（252.671秒）、27が2件失敗（187.591秒）だった。
27のpid46999・49874は設定画面の実OS要求まで到達したがcallback記録がなく、
45秒の事前観測で失敗した。配信側の不要な要求を除いただけでは解消していない。
根本原因は未確定で、実行し直すだけで成功に数えない。

通知両方OFFの画面では拒否状態の注意表示も必要ないため、製品checkPermissionも
実際の2設定を判定してOSへ要求せず終了する。以前の拒否注意だけを解除し、別の失敗表示は保持する。
ONを含む場合は実OSの返答でのみ注意表示を更新する。ON操作の実requestAuthorization、
許可拒否時の保存禁止、通知の実配信、generation／入力／保護状態の検証は保持する。
この変更はOS応答の修復ではなく、不要な照会を処理経路から外すものである。

UI observerは実guardから終了した時だけnotRequestedを記録し、OSの0／2等を合成しない。
両設定と保存値がOFFであることを要求したうえで、実Native Switchへ一回tapする。
実requesting=trueとアプリのinactive／backgroundを観測した場合だけ一回の補助操作で
実Allow monitorを発火する。許可済みなら実UI／保存ONを観測するまで別の操作を行わない。
操作後の観測・ダイアログ・最終UI／保存は同じ45秒以内に収め、押し直しを行わない。
後の新規通知1件・revision・再起動保持と通常全27ケースの期待値は維持する。
未応答のOS照会を正常完了とは扱わず、不要な照会の不実行と実許可を別に検証する。

既存の製品gate動作テストへ実checkPermissionも組み込み、応答しないOSでも両方OFFは
要求0件で完了すること、2設定の4組合せと6状態でON時は実要求すること、
拒否注意の設定・解除と別の失敗保持を確認した。即時・遅延・逆順・取消のbridgeも保持する。
既存UI生成契約は観測追加を除くと製品とbyte一致すること、単一の実tap、
inactiveを伴う実要求だけで補助操作すること、45秒の共通期限を確認した。
Linux Python159件は失敗・skip0（14.692秒）、製品／生成Swift構文、Bash、一覧333ファイル、差分検査も成功した。
Apple実OSの検証と公開はこの時点では未完了である。

## 2026-10-09 Native要素操作の5ケースは両OS成功

比較ソースbcfe6b8の[5ケース](https://github.com/n624-dev/takupoke-ios/actions/runs/37962903664)は
26・27の両ジョブが成功した。本体725.458秒／713.427秒で失敗・skip0だった。
26の初回通知90.209秒、XLSX行除外140.641秒、リンク63.219秒、通知・外観155.264秒、
AI設定276.124秒。27の内訳は前の記録に残した。
実Native要素の一回tap、contextMenu所有Buttonの一回pressで、
UI／保存の各遷移、確認と正式保存、通知の実配信、再起動保持を確認した。
これらの操作を直した根本原因や一般的な成功率は未評価とする。

その後の通知OFF時改善ソース22e7a33の
[開発検証](https://github.com/n624-dev/takupoke-ios/actions/runs/37966541803)も2ジョブ成功、
Python159件44.818秒／portable Swift464件72.785秒が失敗・skip0だった。
同じソースの実OS通知検証は進行中で、全体と公開には代用しない。

## 2026-10-09 通知OFF時の基準データ更新をOS照会から切り離す

全体346は完了し、必須13のうち成功9・失敗3・公開skip1だった。
失敗は27 AのOS照会、27 BのAI操作、26 Bのリンク操作で、公開は行っていない。
手動訂正6ジョブは成功したが、27では3ケースすべてにInvalid frame dimension警告が残る。
警告の原因は未確定で、条件を緩めたり解消済みと扱ったりしない。

未応答だったpid24297では、通知が両方OFFの起動時にも最初の設定照会をしていた。
OFF時は送信候補を作らず、差分の比較基準を更新するだけなので、その更新をOS応答に依存させない。
製品applyは実`deliveryAllowed()`を使い、両方OFFならfalseで返し、基準保存を進める。
どちらかONなら従来どおり実OS応答のauthorized／provisional／ephemeralだけ許可する。
設定画面の実checkPermission、入力・年度・generation・保護状態の検証、取消と保存、
送信前の再検証は保持する。OSのauthorization値を合成・注入しない。
初回照会の根本原因は未確定で、この変更の実環境での効果はまだ評価していない。

既存bridgeの実ソース動作テストを保持し、新しいgateの実ソースもコンパイルして検証した。
OSが応答しない場合でも両方OFFは要求0件で終了すること、全4設定組合せ・
実境界の0／1／2／3／4／未知99でON時は要求1件、許可判定が変わらないことを確認した。
従来の即時・遅延・逆順・取消とオブジェクト同一性の検査も通過した。
Linux Python159件は失敗・skip0（14.762秒）、Swift構文・一覧333ファイル・差分検査も成功した。
新宣言を一覧へ登録し、通知関連の対応テストと実行コマンドを検索して確認した。
この動作テストはAppleサービスのavailabilityやSimulator・実機の合格に数えない。

## 2026-10-09 全体346でNative callbackも未応答

同じc4df343の27 Aは15件中1件失敗、本体1950.053秒だった。
初回通知のOS照会が45秒以内に完了せず、Switch操作前に失敗した。
アプリpid24297の要求ログは、起動時1791564378.372421、通知画面1791564400.159186、
画面入場は1791564400.1567411だった。どちらにもNative callback記録はなかった。
観測値はauthorization=pending・scene=active・application=0で、要求自体はOS境界へ到達していた。
明示的callback bridgeへ変更しただけでは未応答を解消していない。
他14ケースとXLSX行除外は成功したが、通知の不合格を相殺せず、公開は行わない。
原因と間欠性は未確定。今回のSwitch／contextMenu操作方法の比較を、その原因の修正とは扱わない。

比較ソースbcfe6b8の27は既存5件が失敗0（713.427秒）で成功した。
初回通知74.656秒、XLSX行除外148.500秒、リンク81.747秒、通知・外観145.644秒、
AI設定262.879秒。実Allow・新規配信・UI／保存・再起動保持、AIの4回の実切替を確認した。
26の比較と全体検証は未完了で、今回の限定した成功を一般的な品質合格へ広げない。

## 2026-10-09 実操作点に関する公開仕様の確認

利用者が許可したLuna Highの公開ネットワーク調査に続き、Appleの一次資料を確認した。
[isHittable](https://developer.apple.com/documentation/xcuiautomation/xcuielement/ishittable)は
システムが要素のhit pointを計算できるかを示す。
[要素tap](https://developer.apple.com/documentation/xcuiautomation/xcuielement/tap())と
[要素press](https://developer.apple.com/documentation/xcuiautomation/xcuielement/press(forduration:))は
その要素について計算したhittable pointへ実イベントを送り、
[座標tap](https://developer.apple.com/documentation/xcuiautomation/xcuicoordinate/tap())は
指定座標へイベントを送る。要素操作は表示範囲外なら自動スクロールを試みる仕様のため、
比較の前に行・control・viewport内の完全表示を引き続き要求する。
これらはSwitchのBindingやメニューが期待どおり動いたという証明ではなく、
今回の実UI・保存・再起動結果で確認する。座標の0.25が誤点だったとも断定しない。

公開調査では今回のList SwitchとcontextMenu長押しに一致する既知問題を確認できなかった。
[iOS27 Beta5の水平ScrollView内Buttonの報告](https://developer.apple.com/forums/thread/841926)は
hittableでもactionが来ないという投稿だが、別のView構成・beta buildで、
Apple確認済みの原因や今回の解決根拠としては扱わない。

## 2026-10-09 全体346の実操作失敗とNative要素による比較

ソース`c4df34387063afba7d1ada0062135cf9ce543f2b`の
[全体346](https://github.com/n624-dev/takupoke-ios/actions/runs/37957784144)では、
27 UI Bが12件中1件失敗、本体1248.774秒だった。
AI／OCRの最初のOFF→ON操作は、行・Native Switchの0、enabled・hittable・表示範囲を
確認した後、frame内の0.25位置へ一回tapしたが、45秒後もUI／保存が0だった。
このケースは通知許可用の補助Buttonを操作していない。
通知・外観の実操作と他の11ケースは成功したが、全体合格には扱わない。
完全架空の表示画像219,090 bytes・SHA-256
`5506591561b890ab06a8ed4b2abc71b257808ff62b650ac22c2f40a6dddd7d17`
を確認し、対象Switchが表示されOFFであることを確認した。画像はGitへ保存しない。

26 UI Bも12件中1件失敗・予定されたVoiceOver skip1、本体1407.320秒だった。
リンクの可視行と内側テキストの位置を確認して2秒の長押しを一回行ったが、
45秒以内にお気に入り解除メニューが存在しなかった。通知とAIの4回の操作・保存は成功した。
両Bジョブとも通常文字サイズの失敗で後続OS文字サイズの実行に進めておらず、
その再検査は未評価とする。他のジョブは引き続き完了まで監視する。

比較では、初回通知の観測した中央一回tapを維持し、それ以外のSwitchを
実Native要素の`tap()`一回、リンクを実contextMenu所有Buttonの`press(forDuration:)`
一回とする。SDKに実要素のhit pointを選ばせ、AX frameの割合から推測しない。
行・control・画面の有限な正の表示領域、enabled／hittable、Switchの0／1一致を維持する。
押し直し・値の注入・保存の期待値の緩和は行わない。過去の座標中央との比較は
dispatch先が異なり、根本原因の確定や修正成功とはまだ扱わない。

既存の通知2件、リンク、AI設定、XLSX行除外の5件を診断グループ`controls`として選ぶ。
既存26件の生成・選択契約を拡張し、欠落・重複・失敗・skip・選択外を拒否する。
通常27ケース・全13必須チェックは変更せず、この比較結果で代用しない。
Linux Python158件が失敗・skip0（13.546秒）、Swift構文・一覧333ファイル・差分検査も成功した。

## 2026-10-09 許可済みSwitchの観測待ちと両OSの通知2ケース

ソース`c4df34387063afba7d1ada0062135cf9ce543f2b`の
[通知2ケース](https://github.com/n624-dev/takupoke-ios/actions/runs/37955730259)は、
26・27とも失敗0で成功した。本体は264.616秒／253.621秒だった。
両OSで最初の実authorization=0から中央一回tap・一回の補助操作・実Allow・保存・新規配信、
後の実authorization=2からつまみ側一回tap・補助操作なしのUI／保存ONを確認した。
通知・外観の後続操作と再起動保持も通過した。観測したNative frame内の操作点と
既存の期待値は維持し、Switchの押し直し、許可や保存値の注入は行っていない。
26の前の失敗を、入力位置の変更やテスト条件の緩和で解消したとは扱わない。
別ジェスチャの干渉という根本原因の確定、一般的な成功率は未評価。

同じソースの開発37955719003も2ジョブ成功、Python158件（42.260秒）・
portable Swift464件（45.566秒）が失敗0だった。
両OSで成功した93b5dd0の初回通知、他4ケースの保持検証と今回の通知2ケースを確認し、
同じc4df343をmainへ反映した。配布前の[全体346](https://github.com/n624-dev/takupoke-ios/actions/runs/37957784144)
では全27通常ケース、文字サイズ・VoiceOver、手動訂正6ジョブを含む全13チェックを実行する。
過去の合格や今回の限定検証は公開ゲートに借用しない。
公開・全体合格・実機導入は、この時点では未完了である。

## 2026-10-09 製品bridgeの初回成功と許可済みSwitchの別失敗

ソース`93b5dd019a5b4d1dac4d20cbf0956d7307793510`の
[初回通知](https://github.com/n624-dev/takupoke-ios/actions/runs/37951791638)は
26が79.361秒、27が66.715秒で成功した。両OSの実許可・保存・再起動後の新規配信を確認した。
[関連6ケース](https://github.com/n624-dev/takupoke-ios/actions/runs/37951761364)は
27が全件成功（748.569秒）、26が1件失敗（659.391秒）だった。
26の初回許可は64.949秒で成功し、AI・OCRの4回の実操作・保存と再起動保持、
他の4ケースも成功した。開発37951611548はPython158件（44.355秒）、
portable Swift464件（73.614秒）が失敗0だった。

26の許可済み通知・外観では、OS取得はauthorization=2・activeで完了していた。
行とNative SwitchはOFFで一致し、測定範囲内のつまみ側へ一回tapした後、
BindingのON記録・保存ONがなかった。取得未応答とは別の不合格として扱う。
表示画像159,302 bytes・SHA-256 `f66a50c95131696406d556c9d5081337a71f15a314c344151c41dd52929101ee`
を照合し、Switchの位置とOFF表示を確認した。画像をGitへ保存しない。

許可済みの場合にも、Native Switch操作直後から許可ダイアログ用の補助Buttonを
3回操作していた。干渉が根本原因とは断定せず、この不要な後続ジェスチャを除く。
初回authorization=0だけ実ダイアログのmonitorを一回の補助操作で発火する。
その後は45秒以内にNative SwitchのON・requesting=false・UI／保存ONを
観測だけで同時に要求する。元のUI／保存の期待値を緩めず、実Switchの押し直しを行わない。
実際の0／2を順番に通す既存通知2ケースの診断グループを追加した。
選択外・欠落・重複・失敗・skipは拒否し、通常の27ケースや全13チェックには代用しない。
既存26件の生成・選択契約で新しい経路を確認した。
Linux Python158件は失敗・skip0（12.763秒）。Swift構文・一覧333ファイル・差分検査も成功した。

## 2026-10-09 OS設定取得経路の対照結果と製品への反映

同じソース`ff144ee6b0294b97c3c9cc09a65dbed2c0381876`で、
新規Simulatorの初回通知1ケースを両経路・両OSで比較した。
[コールバック経路](https://github.com/n624-dev/takupoke-ios/actions/runs/37948916190)は
26が63.233秒、27が58.280秒で成功した。実Allow・UI／保存ON・再起動後の
今回の配信1件とrevisionを確認した。27はOS callbackが要求から約0.003秒、
設定画面の観測完了が入場から約0.209秒だった。26のcallbackは約0.008秒だった。
[従来のasync経路](https://github.com/n624-dev/takupoke-ios/actions/runs/37949136078)は
26が147.331秒で成功、27は86.060秒で失敗した。27は再びauthorization=pending・
scene=active・application=0、取得開始のみで、Switchを操作する前に失敗した。
各OS・各経路1回の比較であり、一般的な成功率・速度向上率・根本原因の証明にはしない。
同じソースの開発37948899637は2ジョブとも成功、portable Swift464件が失敗0（73.5秒）だった。

この差を踏まえ、製品の設定画面と差分確認で同じOS callbackを明示的にawaitする。
MainActorへ隔離しないメソッドからOSの実オブジェクトをchecked continuationで返すだけで、
許可要求・保存・差分判定・取消後の世代検証は既存処理を維持する。
照会箇所数を増やさず、値の生成・キャッシュ・再照会を行わない。
一時的な経路選択とテスト独自のbridgeを削除し、以後のUIは実際の製品bridgeを使う。
隔離コピーへ固定ラベルの観測だけを挿入し、それを除くと製品ソースと完全一致する。

新しい境界処理には、製品メソッドの本文そのものをSwiftで実行する1ケースを追加した。
即時応答のraw値0／1／2／3／4／未知99、同時2照会の逆順応答、取消済み照会への
実応答を検証し、元のオブジェクトの同一性と各呼出し1照会を要求する。
これはOS境界stubによるtransport検査で、Apple SDKやUIの成功ではない。
Linux Python158件はskip・失敗0（13.073秒）。一覧333ファイルも更新した。
関連6ケースと初回1ケースを両OSの実製品経路で確認し、その後に全13チェックを行う。
比較成功だけでは公開せず、モデル品質・OCR文書全体の成功・実機導入にも数えない。

## 2026-10-09 二重取得除去の再評価とOSコールバック経路の比較

ソース`c407ad2`の[関連6ケース](https://github.com/n624-dev/takupoke-ios/actions/runs/37944069066)は、
26が6件・失敗0（729.975秒）、27が6件・失敗1（776.079秒）だった。
27の初回通知では設定取得に入った後、応答がなく96.451秒で失敗した。
後の通知・外観ケースでは同じ製品APIが約0.236秒で応答し、実許可・保存が成功した。
[通知1ケースの初回起動](https://github.com/n624-dev/takupoke-ios/actions/runs/37945117177)でも、
26は成功（129.079秒、OS応答約0.274秒）、27は97.211秒で失敗した。
27はscene=active・application=0・authorization=pendingで、応答完了／取消の記録がなかった。
二重取得除去だけでは解消しない。待機上限・Switch操作・許可・配信の条件は緩めない。
開発[37944067171](https://github.com/n624-dev/takupoke-ios/actions/runs/37944067171)は
Python157件とportable Swift464件が成功したが、関連UIの失敗を相殺しない。

公開資料の調査では、このiOS27 Simulator初回設定照会に一致する既知問題は確認できなかった。
Appleはasync版とcompletion-handler版を同じ設定取得操作として説明し、応答期限を保証していない。
awaitはタスクを中断して実行threadを解放するため、MainActorでawaitしたことだけから
同期ブロックとは断定しない。usernotificationsdに関する別条件の投稿も今回の原因の証明ではない。
参照：[設定取得](https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/getnotificationsettings%28completionhandler%3A%29)、
[Swift concurrency](https://developer.apple.com/videos/play/wwdc2021/10254/?time=2259)。

次の比較は明示dispatchした隔離テストアプリだけでcallback経路を選択する。
標準は製品のasync経路のまま、配布経路・製品ソースは変更しない。
設定画面と差分確認の2か所の照会を1対1で置き換え、OSオブジェクトをそのまま返す。
要求開始とOS callback到達を固定ラベルで記録し、ファイル書込をlockで直列化する。
callback到達とMainActor側の観測完了を区別し、値の注入・許可付与・再試行は行わない。
生成契約の既存ケースで、代替照会と観測を除くと製品ソースへ戻ること、
未知の経路・照会数の変化を拒否すること、公開ログは固定ラベルだけ通すことを検証する。
この比較の成功だけで製品修正・全体合格・公開完了とは扱わない。
Linuxの既存Python157件は失敗・skip0（11.812秒）。既存26件のUI生成契約、
両経路のSwift構文、Bash構文、332ファイルの一覧整合性と差分検査が成功した。
Apple SDKの型検査・両OSの実操作はこの比較のActionsで確認する。

## 2026-10-09 全体345の通知設定取得の再失敗

ソース`4ac4d77`の[345](https://github.com/n624-dev/takupoke-ios/actions/runs/37934716695)は、
通常27 Aの初回通知検証だけが失敗した。他14ケース、通常26 A/B、
手動訂正6ジョブ、Native515件（予定skip1・失敗0）、Python157件は成功した。
行除外の実確認・保存・再起動は両OSで成功したが、全体合格や公開完了には数えない。

Switch操作前のOS応答待ちで、authorization=pending・scene=active・application=0だった。
独立ログはnotification-settings-enterだけで、complete／cancelledはなかった。
これは343の応答後のtap不発とは別で、待機上限を伸ばして隠さない。
公開ジョブは全検査成功の依存条件で開始せず、IPA・配布物を作っていない。
27 Bは12ケース・失敗0、OS文字サイズ3条件、VoiceOverが成功した。
全体は11検査成功・27 A失敗で終了し、公開ジョブはskippedだった。
実行中のActionsは手動キャンセルしていない。

製品のcheckPermissionと追加probeが同じOS設定を別々に取得していた。
次の比較は、追加のOS要求を除去し、製品が実際に受け取った応答だけを
隔離アプリで観測する。製品のquery・許可・保存処理は変更しない。
観測は要求ごとのIDを持ち、離脱・取消・古い応答ではreadyへ戻さない。
OSの実応答、active状態、一回の実Switch操作、実Allow・配信・保存・再起動を維持する。
二重取得が根本原因とはまだ断定しない。両OSの関連6ケースと全13チェックで評価する。
27の手動訂正にはInvalid frame dimension警告が残り、未解消として扱う。
Linux Python157件はskip・失敗0。既存の生成契約検査で、観測コードを除くと
製品ソースと完全一致すること、OS要求数が増えないこと、挿入位置の欠落・重複を拒否することを確認した。
fixtureを通知専用65行へ分離し、登録一覧332ファイルと差分検査も整合した。

## 2026-10-09 全体344の公開待ち時間切れ

eb777ceの[344](https://github.com/n624-dev/takupoke-ios/actions/runs/37926050306)は、
公開前の全12チェックが成功した。通常26／27 A/B、手動訂正6ジョブ、
Native515件（予定skip1・失敗0）、Python157件を同じソースで確認した。
27 Aは15ケース・失敗0で、初回の実通知許可・配信と行除外の保存・再起動も成功した。
27の本体は1376.984秒、通知は83.592秒、行除外は130.714秒だった。
両OSのBでは文字サイズ3条件も成功し、27のVoiceOver実操作も成功した。
最後の27の3項目確認／4項目拒否は845.399秒で成功したが、
Invalid frame dimension警告は残っている。原因・解消は未確認。
公開ジョブが時間切れだったため、全13チェック合格としては記録しない。

公開ジョブは11:55:59 UTC開始、IPAビルド成功後の12:25:06から必須UIを待っていた。
12:41:18にcancelledで終了し、check-runのannotationは45分の最大実行時間超過を記録した。
手動でActionsをキャンセルしていない。公開は実行せず、Remove build outputsは成功した。
SDKビルド成功・UIの個別成功と、全13チェック成功・公開完了を区別する。

ce8894dでは全12検査成功後に配布Runnerを割り当て、同じ公開ゲートを通す構成を準備した。
Source・run・attemptの照合、全13チェックと45分の上限は維持する。
開発37930174628は2ジョブとも成功し、portable Swift464件（46.155秒）とPython157件が失敗0だった。
旧実行の全検査を確認した。新構成の全13チェックを実行し、以前の成功を借用しない。
新構成の実公開・全体時間は未評価。実機やOCR品質の合格にも数えない。

## 2026-10-09 関連6ケースの両OS確認

f8eaf1cの[37923990155](https://github.com/n624-dev/takupoke-ios/actions/runs/37923990155)は、
iOS26・27とも6ケース・失敗0で完了した。本体は645.783秒／620.152秒だった。
実authorization=0では中央一回tapからBinding・実Allow・UI／保存ON・今回の配信が成功した。
実authorization=2ではつまみ側一回tapからBinding・UI／保存ONが成功した。
AI・OCR設定の4回の実setter到達・保存と再起動保持、処理中の画面保持も通過した。
同じソースの開発37923973783もPython157件（skip0）・portable Swift464件が失敗0だった。
許可状態が旧失敗の原因だったとは断定せず、局所比較の成功として記録する。
通常UI全27ケース・文字サイズ・VoiceOver・全13必須チェックを次のmain公開経路で確認する。
関連検査だけで公開せず、OCR品質や物理端末の導入成功にも数えない。

## 2026-10-09 初回の通知許可と許可済み切替の比較

599e176の関連6ケース37920921771は27が全件成功、26は通知設定・外観だけが失敗した。
26の初回authorization=0は中央一回tapから実Binding・Allow・新規配信まで成功した。
後のauthorization=2では同じ中央一回tap後にUIと保存が0、Binding記録もないまま失敗した。
AI設定は実状態に基づくつまみ側へ戻して4回の保存・再起動保持が成功した。
通常全体343の許可済み通知を含むB組も、従来のつまみ側で両OSが成功していた。

OSの実応答を確認した後、初回許可0だけ中央、既知の許可状態の切替は従来のつまみ側を比較する。
ケース名で選ばず、未知の許可状態は拒否する。各点は観測したNative Switchの範囲から求める。
一回の物理操作、実許可・配信・UI／保存値・再起動の条件を維持する。
許可状態が未配送の原因だとは断定せず、この比較も関連6ケースと全体13チェックで判断する。
Linux Python157件がskip・失敗0、Swift構文・一覧331ファイル・差分検査も成功した。

## 2026-10-09 通知とAI設定の操作点を分離する比較

d8fb46eの関連5ケース37917748832は26の通知許可・今回の配信が成功したが、
AI・OCRの最初の中央tapでUI・保存値が0のまま失敗した。
通知は実BindingのON到達・実Allow・UIと保存値1を確認した。
AI設定には既存setterのbefore/after記録がなく、保存処理の失敗とは断定しない。
全てのSwitchを中央へ変更する比較は採用せず、成功済みの実状態から求めた
つまみ側操作を設定に戻し、通知許可の比較だけ中央に限定する。
一回操作・未知状態の拒否・全包含・実許可・保存・再起動の条件を維持する。
両OSの関連ケースを再確認し、成功後にも全体13チェックを必要とする。
27の同じ中央比較は5ケースすべて成功し、通知のON到達とAI設定の4回保存も成功した。
26の不合格を相殺せず、通知は両OSで成功した局所比較としてのみ扱う。
次の診断には通知設定・外観の既存ケースも追加し、関連6ケースを両OSで検証する。
通常の全27ケース・文字サイズ・VoiceOver・全必須ジョブは減らさない。
Linux Python157件はSwiftを有効にした実行でskip・失敗0、Swift構文と一覧331ファイルも整合した。
343はiPhoneビルドとホスト515件（予定skip1・失敗0）も成功したが、
公開ゲートは27 Aの不合格で拒否した。公開は実行せず、所有出力の後片付けは成功した。

## 2026-10-09 全体343の通知Switchと中央操作の比較

aee12b6の[全体37912704373](https://github.com/n624-dev/takupoke-ios/actions/runs/37912704373)は
iOS26通常Aが成功したが、27通常Aは通知Switchの有効化で失敗した。
27の設定読取りは入場から44.679秒で完了し、authorization=0・scene=active・application=0だった。
実Switchは0・enabled・hittableで、範囲300,177.333,63,28のつまみ側315.75,191.333へ一回tapした。
その後requesting・changes・savedはfalse、messageなし、実Alertなしのまま拒否された。
原本変更・行除外の保存と再起動を含む他14ケースは成功したが、全体合格ではない。
342の読取り未応答と343のSwitch不発を同じ原因として扱わない。

表示済みSwitchの画像はサイズ151871とSHAを照合して確認した。
同じ架空アプリの生成コピーだけで、実BindingがON/OFFのどちらで呼ばれたかを固定ラベルで記録する。
二つの元setter・Task・保存規則は、観測prefixを除くとbyte単位で変わらない。
欠落・重複した挿入位置を拒否し、collectorは固定ラベル以外、symlink、過大ログを拒否する。
新たなジェスチャ認識器・許可や設定の注入は加えない。
実Switch中央への一回tapを比較し、観測した0/1の一致・全包含・hittable・実許可と保存を維持する。
つまみ側の成功済み比較を一般的な解消と扱わず、この比較も実測後に判断する。
公開調査にある別コントロールやiOS27 Betaの事例は、今回の原因の証明には使用しない。
Linux Python157件がskip・失敗0。Swift構文・Bash・一覧331ファイルと差分検査も成功した。
両OSの関連5ケースを含む診断で実操作を比較し、全体13チェックの代用にはしない。

同じ343の通常26 Bと手動訂正6ジョブも成功した。
通常27 Bも12件とOS文字サイズ3条件が成功し、VoiceOverを実行した。
27の3項目訂正にはInvalid frame dimension警告が残り、解消済みとは扱わない。
通常26 Bは本体12件（VoiceOverの予定skip1）とOS文字サイズ3条件を通過した。
新しいportable Swift実行37917747733は464件・失敗0、Python157件・skip0・失敗0だった。

## 2026-10-09 全体342の通知読取りとactive遷移

b676328の37905575598はiOS27通常UI Aの通知設定読取りで失敗した。
操作前の表示はauthorization=pending・application=1・requesting=falseだった。
実全画面画像に許可Alertはなく、通知設定画面は表示されていた。
同じジョブの行除外・実保存・再起動保持と他の13ケースは成功した。
Native515件（予定skip1・失敗0）とiOS26手動3ケースも成功したが、全体合格ではない。

診断Viewは起動時に一度だけOS設定を問い合わせ、UIApplicationの状態を
再描画時に読むだけだった。Sceneのactive遷移を環境値として観測し、
activeでのみ問い合わせるtaskへ整理する。取消された問い合わせの結果は使用しない。
入場・実応答・取消の固定段階だけを所有ログで区別する。
許可・設定・完了値の注入は行わず、45秒の実応答、実Alert、実配信の条件を維持する。
この比較の成功や元の失敗原因の一般的な解消は、両OSでの実UI確認前には断定しない。
Linux Python156件と変更Swiftの構文検査が成功し、登録331ファイルの一覧は整合した。
通知状態の長い文字列を観測項目ごとの連結へ分け、同じ値と順序を保持した。

55cb6d5の[比較37909862093](https://github.com/n624-dev/takupoke-ios/actions/runs/37909862093)は
iOS26・27とも成功した。本体は98.602秒・248.739秒だった。
27の所有ログでactive時の設定問い合わせの入場と実応答の間は約0.12秒だった。
実Switchの一回操作、実AlertのAllow、UIと保存値のON、今回の実通知配信を通過した。
45秒の応答期限や許可・配信条件は変更していない。
起動時の処理順序に合わせた比較は通ったが、旧失敗の原因や全体合格はまだ断定しない。

許可されたLuna Highの公開調査では、この症状に一致するiOS27の既知問題は確認できなかった。
Appleの[通知設定取得](https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/getnotificationsettings(completionhandler:))は
非同期の結果取得を定義するが、完了時間を保証しない。
SwiftUIの[task](https://developer.apple.com/documentation/swiftui/view/task(priority:_:))と
[ScenePhase](https://developer.apple.com/documentation/swiftui/scenephase)の仕様も、
表示済み・inactive・問い合わせ未応答だけで描画前の検証を原因とする根拠にはしない。
通知センターや別APIの不具合報告は今回の通知許可の証明として使用しない。

生成器のSwift補間文字列はPythonのraw literalにし、invalid escapeのSyntaxWarningを解消した。
変更前後の生成文字列はbyte単位で一致し、SHA256は
8f4b7e8f57bc1f01ef6c1c7b2dc041eb918eab6626937de1f8b3c66cb05b0aebだった。
既存の生成・登録・完了判定25件がSyntaxWarningをエラーにした環境でも成功した。
期待値・原文・OCR経路は変更せず、一覧の再生成も不要だった。

342の通常UIは26 A/B・27 Bが成功し、設定SwitchのUI・保存・再起動は両OSで成功した。
手動訂正6ジョブも成功した。27 Aの通知読取り1件の失敗は保持し、公開は合格としない。
B組は26で41分03秒、27で38分10秒かかった。
試験／返却復旧ケース339.299秒・249.826秒を、32分54秒・31分29秒のA組へ移す。
全27ケースと文字サイズ3追加実行、VoiceOver、全必須ジョブ・公開条件は保持する。
一覧・ソース・完了ログの全宣言照合と27総数・重複拒否が欠落を検出する。
実装の割当変更だけで期待値編集を要求した14/13固定の検査はやめ、両組の実在を確認する。
省略による短縮ではなく配分の変更であり、実行後の時間はまだ未評価とする。

## 2026-10-09 ActionsのNode.js 24移行

checkoutは公式v7.0.1の3d3c42e5aac5ba805825da76410c181273ba90b1、
setup-pythonは公式v7.0.0の5fda3b95a4ea91299a34e894583c3862153e4b97へ固定する。
各SHAのaction.ymlでnode24を確認した。最低Runnerは2.327.1で、
現在のUbuntu・iOS26・27の実ログは2.337.0だった。
5 workflowのcheckout14箇所・setup-python5箇所を更新し、
開発用Pythonジョブも同じsetup-pythonで3.12を指定して実Actionを検証する。
キャッシュ、保存artifact、公開許可、必須ジョブ名、実行ソースの照合は変更しない。
進行中の通常配布342のソースを途中で変えず、先に開発ブランチで検証する。

既存の一覧14件と公開ゲートの各必須ジョブ・同じ試行／コミットの検査は、
今回変更していない登録と公開契約を検証できるため、不要な期待値編集はしない。
全Linux Python156件がskip・失敗0、一覧・差分検査も成功した。
上流Actionの実際の動作と警告の解消は、新しいActions完了後に別途確認する。

a672135の[37906640294](https://github.com/n624-dev/takupoke-ios/actions/runs/37906640294)は
開発2ジョブとも成功。新checkout・setup-pythonを使ったPython156件が成功し、
Node.js 20の警告はなかった。portable Swiftも成功した。
同時に自己のYAML変更だけで追加された手動診断37906640093は、
両ジョブqueued・steps空を直前に確認してから、許可済みの未開始取消だけを行った。
実行中の342と他の検証は取消していない。取消した診断を成功には数えない。
手動診断はworkflow_dispatchで必要なケースを選ぶ経路へ整理し、
開発の全workflow変更は軽いPython・Swift検査で確認する。
配布前の手動6ジョブ、全13チェックと同一ソースの公開ゲートは維持する。

## 2026-10-09 設定Switchの配送先比較と診断の撤去

ソースf18f9f8の[37904076875](https://github.com/n624-dev/takupoke-ios/actions/runs/37904076875)は
iOS26・27とも設定・資料詳細のケースが成功した。本体は251.249秒・233.182秒。
各OSでOFF→ON→OFF→ON、ON再起動保持、OFF操作、OFF再起動保持を確認した。
操作は観測した現在値から実Switchのつまみ側を選び、毎回1回の物理tapだった。
両OSとも実タッチは_UILiquidLensViewへ届き、Bindingのbefore/afterと保存値が一致した。
読み取り専用のhitTestでは反対側はUIViewのトラックへ届いた。
旧405d6f1の反対側操作は同じUISwitch内でもBindingが呼ばれない失敗があった。
この比較はつまみ側を選ぶ根拠だが、全体・実機の一般的な成功率は示さない。

観測用のUIGestureRecognizer、UIViewRepresentable、型名・座標ログと登録を削除した。
ジェスチャ配送への影響を断定せず、観測なしのソースを配布前の全体で再確認する。
collectorは固定したライフサイクルと0/1の設定観測だけを許可し、
撤去した型名ログ、任意本文、symlink、大きなログを拒否する実動作検査を保持する。
設定の実UI・保存・再起動の期待値は変更していない。
限定した成功を全13チェックの代わりにせず、通常の公開ゲートは維持する。
撤去後のLinux Python156件がskip・失敗0。変更Swiftの構文、Bash、
331登録ファイルの一覧整合性と編集前f18f9f8からの対象確認も成功した。

## 2026-10-09 重複検査の整理と実コールバックの検証

配送先観測405d6f1のiOS26は最初の3切替とON再起動保持が成功し、
再起動後のOFFで失敗した。実タッチは(315.6667,499)でUISwitchの子UIViewに届き、
Native isOn=1・isEnabled=1だったが、Bindingのbefore/afterは呼ばれていなかった。
AXの位置だけが誤っていたとは扱わない。
反対側のトラックではなく、観測した状態から現在のつまみ側を選ぶ比較を行う。
位置は実Switchのframe内から求め、一回のtap・UIと保存の一致・再起動保持を維持する。
診断では両候補の実UIView.hitTestと祖先型を読み取り専用で記録し、
観測を外した再確認も必要とする。原因の確定・改善成功はまだ未評価。
Linux Python156件がskip・失敗0、変更Swiftの構文・Bash・一覧検査も成功した。

入力とレビューの単独Swift検査もmodule-cache-pathを各検証の所有一時領域へ指定した。
同じTemporaryDirectoryで実行ファイルとモジュールを回収する。
入力・確認・レビューの期待値や実行ケースは変更しない。
対応する既存の手動系Python37件が、実Swiftコンパイラありでskip・失敗0。
一覧の対応関係・宣言・コマンドは変わらず、一覧更新も不要だった。

0.1秒の押下97ebe9aの[37899596901](https://github.com/n624-dev/takupoke-ios/actions/runs/37899596901)は
iOS27の設定ケースが成功したが、iOS26は最初の切替に失敗した。
改善として採用せず、元の1回のtapへ戻した。
架空アプリだけに、実タッチの配送先View、Switchの現在値と有効状態を記録する観測を追加する。
観測は所有する認識器だけを使い、直ちにfailedとしてジェスチャを成立させず、
touchの遅延・取消とコントロール／設定の変更は行わない。
各プロセス最大32件で、座標・UIKit型名・0/1だけを所有ログへ記録する。
本文やラベルは記録しない。実UIの影響はまだ未評価で、原因の解消とも扱わない。
実collectorの独立した架空入力で、許可した数値／型名以外の文字、
symlinkと65536 bytesを超えるログを出力しないことを検証した。
Linux Python156件がskip・失敗0、変更Swiftの構文・Bash・一覧整合性も成功した。

通知の読み取り専用観測を追加したfe1e064のiOS26は、実設定の応答、
実AlertのAllow操作、ONと保存、実配信が成功した。
同実行のAI・OCR設定は最初のOFF→ONでUI・保存値が0のまま失敗した。
実Switchの範囲(300,485,63,28)と操作点(347.25,499)は一致し、
架空画像に重なる操作物はなく、設定Bindingのbefore/after記録もなかった。
原因は未確定。位置・観測状態・一回の操作は維持し、押下を0.1秒にした比較を行う。
押し直しや設定注入はせず、45秒内のUIと保存値、再起動保持を要求する。
既存の全ケースと実runner検証で関連操作も検査し、期待値は編集しない。
絞った再検証と配布前全体の結果は別に記録する。

ソース698dac4の手動1項目[37895254420](https://github.com/n624-dev/takupoke-ios/actions/runs/37895254420)は
iOS26で成功。Simulator起動197.1秒、build-for-testing349.1秒、
test-without-building681.2秒、XCTest本体633.170秒だった。
段階別は入力と表示156.1秒、編集後の背景復帰65.8秒、レビューの背景復帰85.7秒、
再編集とレビュー130.3秒、保存と再起動129.9秒。
探索47回の観測時間合計は393.2秒で、最長は採用Buttonまでの8試行92.8秒だった。
同じOSの旧CI340は本体794.019秒だが、1回ずつの別実行で環境差がある。
改善幅を一般化せず、iOS27と配布前全体は引き続き確認する。

同じ実行のiOS27も成功。Simulator起動113.6秒、build-for-testing295.4秒、
test-without-building939.4秒、XCTest本体876.642秒だった。
入力と表示302.9秒、編集後の背景復帰50.7秒、レビューの背景復帰75.8秒、
再編集とレビュー164.2秒、保存と再起動202.5秒。
Invalid frame dimension警告は残り、解消済みとは扱わない。
CI340のiOS27で失敗した2回目の確認操作は今回通過したが、原因の一般的な解消は断定しない。
全6手動ジョブと配布前全体は最終ソースで別に確認する。

旧CI340は全ジョブが完了し、UI26 A/B・27 Aと手動27の1項目が失敗、
公開ゲートも拒否した。26 Bの失敗も状態見出し113.0に対して
viewport上端113.00000000000001を厳密比較した同じ演算誤差だった。
観測画素境界のLinux検査と、両OSでの対象の設定・資料詳細ケースは成功した。
旧失敗を成功へ書き換えず、新しい全体合格は未確認のままとする。

開発Swift追加19a40e0の[37897756279](https://github.com/n624-dev/takupoke-ios/actions/runs/37897756279)は
両ジョブ成功。Ubuntuの実Swift6.4で464件・失敗0、
本体56.43秒、取得・ビルド込み197.4秒。全Python154件も成功した。
Apple UI・iPhoneビルド・配布チェックの代わりにはしない。

診断workflowは登録済み5ケースから1ケースだけも選択できる。
通常shardとの混在や未知のケースを拒否し、runnerと外側workflowの両方で
同じ選択の完了を検証する。欠落・失敗・skip・重複・別ケースの混入を拒否する
実CLI検査を追加した。既定は従来の5ケース、公開ゲートと全体shardは変更しない。
Linux Python155件がskip・失敗0、Bash構文と一覧整合性も成功。
不要な関連外UIの再実行を減らす経路であり、全体成功や時間短縮率としては集計しない。

全体Linux Swiftは464件・失敗0、テスト本体59.464秒、
依存取得・ビルド込み360.7秒だった。最初の実行はSQLiteヘッダーの参照漏れで
ビルドを拒否され、実際の依存設置先をTKPK_ZLIB_PREFIXで指定して再実行した。
テストを外したり、期待値を変更したりしていない。
開発専用workflowへ全portable Swiftを追加し、対象ブランチの本体・テスト変更でも
Pythonと並列に検証する。所有scratch以外のビルド再利用・保存artifact・cacheは使わない。
mainの全13チェックと公開経路は変更しない。新workflowのAppleや配布の成功は意味しない。
既存のtest_each_required_job_is_individually_requiredと
test_job_metadata_must_match_the_same_attempt_and_commitが、
軽い検証の成功で必須ジョブや検証済みコミットを代用できないことを検出する。
この公開ゲートを変更していないため不要な期待値編集はせず、154件の実行結果を根拠とする。

通知のQAは、許可前に実OSのnotificationSettingsが応答し、アプリがactiveであることを
読み取り専用で観測する。応答前から止まる場合と許可要求後の停止を区別するためで、
許可・保存値・完了結果は注入しない。通知設定への移動も行内の固定割合をやめ、
実際のラベルの観測中心を1回だけ操作する。
Linux Python154件がskip・失敗0、変更Swiftの構文確認と一覧整合性検査が成功。
Apple環境での要求・実許可・実配信の成功はまだ未確認。

入力の同一再設定・生Unicode変更による確認解除は、既存Swiftの
`testManualInputIdenticalRebindPreservesThreeIndividualAcknowledgements`と
`testManualInputRawUnicodeChangeRequiresNewAcknowledgement`へ集約した。
この2ケースは本体のRecoveryManualInputで実行して失敗0。
Pythonは実際の背景処理・重い処理の中止・明示取消を引き続き実行する。
guard文が2個あるという検査は、実Viewの入力・確認Bindingを実行し、
別draft・draft消失・レビュー中の古い操作を拒否する動作検証へ置き換えた。
Linuxの実Swiftコンパイラを使った全Python153件がskip・失敗とも0。
UIKitのイベント配送や実機操作の合格とは区別する。

ソース698dac4のtest-toolsはPython152件がskip・失敗0だったが、
新規Swiftファイルの末尾空行を差分検査が拒否した。
未追跡ファイルをgit diffだけでは検査できなかった見落としを修正し、
stageした差分も確認した。修正0b74004の
[37895520748](https://github.com/n624-dev/takupoke-ios/actions/runs/37895520748)は成功。
一覧は宣言変更だけで更新し、末尾空行の修正では変更されなかった。

ソースbe3adf5の[診断37893441851](https://github.com/n624-dev/takupoke-ios/actions/runs/37893441851)は
iOS26の5ケースが成功、iOS27は5件中4件成功・通知許可1件失敗。
ホーム／時間割の詳細保持・実保存後の閉鎖とリンクの実長押し・再起動保存は両OSで成功。
iOS27はrequesting=true・Switch無効のままで、監視へのAlert通知がなかった。
失敗時の全画面画像にも許可Alertはなく、原因は未確定。
旧CI340にはrequesting=falseのまま操作が届かなかった別の失敗もある。
両者を同じ原因と断定せず、配布前全13チェックの成功にも数えない。

Windowsはmainのf920b6cの[37895742043](https://github.com/n624-dev/takupoke-win/actions/runs/37895742043)で
必須7チェックすべて成功。iOSの公開条件と実機確認は別に管理する。

## 2026-10-09 テスト保守方針と準備の再利用（Apple確認前）

[維持する方針](test-maintenance-policy.md)を利用者の追加指示に基づき保存した。
一律のテスト編集義務とソース本文のSHAを廃止し、既存ケースの十分性・環境・結果を記録する。
未登録コード・テスト、宣言や対応関係の不整合は保持する。
隔離Gitの14件で、本文や行番号だけの変更は一覧を古くせず、
宣言名・実行コマンドの変更は一覧更新を必要とすることを確認した。
既存ケースで十分な変更を、機械的なテスト編集で救済する経路は不要になった。

手動訂正UIの485行を起動・探索・入力・レビュー・背景復帰・3シナリオへ分割した。
単項目の長いシナリオは入力と表示、編集画面の背景復帰、レビューの背景復帰、
再編集、正式保存と再起動の段階に整理し、段階別の時間を観測する。
既存3ケースと86個の直接assertionは保持し、入力・確認・保存規則は変更しない。
新しいUI生成には全分割ソースを明示登録し、未登録ファイルを拒否する。

スクロールは観測frameから候補を並べ、必要な最初の非操作行までだけ子要素を照会する。
全候補に対する6種類の照会を避ける。操作行の拒否と有界探索は保持する。
横の操作点も固定した100ではなく、実際の非操作行と表示領域の交差部分の中心から求める。
実Swiftで既存21件と新しい候補順序・短絡／不適切な行の拒否2件、計23件が成功した。
今回の変更を検出する検査であり、UI操作やOCR品質の成功には数えない。

手動UI runnerはbuild-for-testing成功後に同一ジョブのtest-without-buildingを使う。
3ケースを単純にOS別2ジョブへ統合せず、現行6ジョブの配布前検証を維持する。
実runnerを実行する独立した架空コマンド検査4件で、同じ構成の使用、
ビルド失敗時の実行禁止、欠落した完了結果の拒否、所有一時領域の削除を確認した。
Linux Python152件（既存環境条件の3 skip）、変更Swiftの構文確認も成功した。
リファクタリング中のguardの括弧不足はローカル構文確認で発見し、push前に修正した。

手動実行／対象ブランチ専用のtest-tools workflowを追加した。
テストツール変更のLinux検査だけを実行し、公開権限・公開処理を持たない。
これは全13必須検証の代用ではない。準備と本体時間を分けるApple再計測は未完了で、
時間短縮率や新しい画面操作の成功はまだ報告しない。


## 2026-10-09 テスト一覧の初期実装と失敗調査（編集強制は後に廃止）

`tests/test-catalog.json`の明示対応から、検索可能な一覧と機能別の宣言一覧を生成する。
対応ソース・テストのSHAも保持し、宣言名・行・実行コマンド・必要環境を表示する。
一覧は成功件数や品質合格の記録ではない。独立検証の入口とXCTest宣言も区別して参照する。
pushのbefore、PRのbase、手動実行のHEAD親を比較し、未登録コード・古い一覧・
対応テスト未変更を拒否する。テストのコメント・整形だけの変更と削除だけでは通さない。
文書のみの変更はテスト編集を要求しない。取得・解析・保存をまたぐケースは複数対象で参照する。

Linuxで隔離Gitリポジトリを使う13件が成功した。
追加中の移動検証で、削除済みの追跡ファイルまで未登録コードに数える実装不備を発見した。
現在ファイルだけを登録検査し、以前の対応はGit比較で保持するよう修正した。
移動後も対応テスト更新が必要であることを検証してからpushする。
全Pythonと最終ソースのApple CIは別に確認する。

CI339のiOS26 Bは、可視のリンクを長押しした後にメニュー項目が存在せず失敗した。
画面階層には別NavigationBarとToolbarがあり、期待するメニューはなかった。原因は未確定。
公開ゲートは同じ実行のUI失敗を検出して拒否した。配布していない。
実行中の旧実行は監視を続ける。

CI339のiOS27 Bでは、状態見出しの上端113.0とviewportの上端113.00000000000001を
別の位置として扱い、可視項目を画面外と誤判定した。
実倍率から求めた物理画素境界の2 ULP以内だけ演算誤差を正規化する。
1画素と0.001画素のはみ出しを上下左右・倍率1/2/3で拒否し、空・非有限値・
不正倍率も拒否する実Swiftテスト3件がLinuxで成功した。
本体コード・確認・保存規則は変更しない。補助コードはテスト対象だけへ登録する。
全Python146件（既存の環境条件による3 skip）も成功した。

利用者から「実行前のpendingのActionsはキャンセルを許可」と指示を受けたため、
CI341は実行中ジョブが0で、配布チェック以外の12ジョブが未開始であることを
直前に再確認してキャンセルした。配布チェックの成功だけを全体成功に数えない。
演算誤差の修正を含む新ソースの全必須検証へ切り替える。
実行中のCI340は維持する。

CI340のiOS26 Aでは新規の行除外テストが成功したが、別の授業詳細テストが
最初のカード操作後に詳細を開けず失敗した。原因の確定や全体成功とは扱わない。
カードの全表示・有効状態を要求し、観測したカード中央を一回だけ物理タップする。
失敗時には実測frame・選択イベント・架空画面を記録する。
リンク長押しも、行に含まれる実テキストの観測領域へ一回だけ行い、
固定した行内割合とOS別の操作分岐を廃止する。
再起動診断にリンク設定を加えた5ケースを両OSで確認する。
診断成功は全13必須チェックの代用にせず、Apple環境の結果は未確認。

## 2026-10-09 時間割変更XLSXの行ごとの明示除外（検証中）

曜日不一致・未認識の曜日と、曜日の値／数式だけが残った行を、元の行番号・列名・記載を確認して除外する経路を追加した。選択した行だけを学年／クラス展開と「全」の対象収集より前に除外する。許可と正常結果を同じ保存処理で確定し、同じ内容の再取得・再起動では保持、内容更新・再選択・補完年度／Parser版の変更では解除する。古い内容に戻しても復活しない。曜日以外のエラーは除外対象行でも拒否し、全行除外の空結果では前回正常結果を保持する。XLSX Parser版は6。既存の曜日補正を維持し、旧保存データの新しい任意フィールド欠落も受理する。

公開テストは独立した完全架空XLSXだけを使う。初回Linux Swift460件では4失敗（うち2件は予期しないエラー）があった。既存の年なし日付の読み取りを早い段階で拒否した回帰を、除外操作に限った追加検証へ戻して修正した。見出し外の値は曜日確認前に拒否する。新規テストの解析日時重複と非決定的JSONの比較は、それぞれ新しい解析日時とキー順固定で修正した。期待値や正常保存の条件を緩めていない。

Linuxの最終ソースではSwift461件が失敗0（分割・整形後の再実行でも461件・失敗0）。「除外行のクラスを残った全指定の根拠にしない」追加テストを含む。Python133件（既存の環境条件による3 skip）、保存・架空HTTPテスト、変更したSwiftの構文確認、全27画面テストの分割表と宣言の照合、共有Prompt契約7件、差分の空白確認も成功した。Apple環境での画面・iPhoneビルドは最終コミットの全必須検証が完了するまで未確認として管理する。

新規画面テストでは完全架空のZIP/XLSXを生成し、本体の取得・SHA・解析・保存経路を使う。テスト用sandboxの所有XLSXだけ、使い捨てアプリコピーでFile Providerのアクセス許可境界を置き換える。本体の解析・保存条件は変更せず、入力結果・除外許可・成功結果は注入しない。実Button・実Switchの一回の物理操作で選択、確認キャンセル、確定、再起動後の保持を検証する。公開アプリにはこのfixtureと置換を含めない。

初回Apple CI開始後の確認で、既存の使い捨てアプリのURL一括置換がXLSXのXML名前空間も変更する問題を見つけた。標準の3名前空間だけを識別子として保持し、それ以外のURL置換と全通信を拒否するURLProtocolは維持した。標準識別子の保持と似たURLの拒否をPythonで追加検証する。修正前の実行を中止し、修正後の同一コミットで全必須検証をやり直す。中止を合格に数えない。

実機のOneDrive資料に対する除外・更新解除と、この版のAltStore導入／更新は未確認。CI・UI成功をOCR／モデル品質の合格とは扱わない。追加モデル配信は空のまま維持する。iOS27の確認訂正画面のInvalid frame dimension警告は本変更で解消したとは扱わない。

Actions待機中の追加依頼に従い、通常画面テスト1,270行、架空アプリfixture966行、復旧Builderテスト958行を役割別に分割した。長い式も110文字を目安に折り返した（文字列や必要な宣言は例外）。通常画面テストの各ファイルは最大341行、fixtureは最大376行、Builderは最大296行。通常画面27ケース（VoiceOverの条件分岐で宣言28個）・assertion310個、Builder51ケース・assertion239個を移動前後で照合した。入力・期待値・待機時間・一回の物理操作を維持し、同じXCTestCase・setUpを使う。分割ファイルの対象別登録と未登録ファイル拒否もPythonで検証し、最終コミットの全必須Apple CIを実行する。途中の実行は公開根拠にしない。

分割後の[CI338](https://github.com/n624-dev/takupoke-ios/actions/runs/37884065885)では、iOS26 Aの新規行除外ケースが、画面外のList行にあるSwitchの存在待ちで失敗した。Accessibilityログでは確認画面と除外ボタンが表示され、3行目の項目の途中までしかListが実体化していなかった。存在待ちの前に通常の有界スクロールで対象行を表示し、確定ボタンへ戻る際も上方向を指定できるよう修正した。全包含・実Switch数・0/1状態の一致・一回の物理タップ・保存と再起動検証を維持する。製品コード・正常保存の条件は変更しない。修正コミットで全必須検証を再実行し、途中の成功を代用しない。

各版のテスト・CI・実機確認の履歴です。過去の記述はその版の状態を表します。現在の機能と使い方は[README](../README.md)を参照してください。

CI339（dcaebf2）のiOS26/27 Aでは、新規行除外ケースが保存後の授業名確認で失敗した。
元の記載の選択・確認キャンセル・確定・2行の除外表示までは通った。
実Accessibilityには「変更後、架空科目C」があり、裸の「架空科目C」は存在しなかった。
見出しと値を組にした実ラベルを検証し、除外対象Bの否定検証も同じ実ラベルへ直す。
件数・保存・再起動・実操作の条件は維持する。
iOS27 Aの通知は、一回の実Switch操作後にrequesting=trueとなったが、許可要求が完了せず失敗した。
アプリ単独の画像にOSの許可Alertはなく、原因は未確定。
実Interruption monitorのAlertと、失敗時だけ隔離Simulatorの画面全体を診断へ追加する。
許可・通知設定の注入、待機時間の延長、製品の許可経路変更は行わない。
全必須検証を同じ新ソースで実行し、実行中のActionsはキャンセルしない。

## 2026-10-04 PDF端末内復旧・学校行事の年度別保持（開発中）

Strict失敗後の文字・座標再利用またはページ単位OCR、ルール復旧、端末内Provider、原文位置付きValidator、元PDFと全クラスのプレビュー、明示採用と正式保存までを接続した。構造提案は原文ラベルと有限cut IDだけを受け取り、独立した領域・全文分割・期間の検査後に原本から再構築する。追加モデルは実推論評価で品質未合格のため配信catalogを空に保持する。

検証対象 `07dc01940fee8d42aa705fd3d285f6e10625a4ea` の[最終CI28](https://github.com/n624-dev/takupoke-ios/actions/runs/37178413397)（実行回1）は、配布チェック、Native Mac、iPhoneビルド、iOS 26/27のUI各2組の全必須7ジョブが成功した。LinuxのSwift302件、Python58件、Native MacのSwift350件が成功。CIのPython58件、ファイル選択UI3件、SDK27のiPhone向けReleaseビルドも成功した。アプリUIは各OSでA13/B13の26項目を選択し、iOS 26は25件成功と既存方針のVoiceOver専用1件skip、iOS 27は26件成功。別途、各OSの文字サイズ設定3パターン、計6件も成功した。feature branchのため公開ジョブは予定どおりskipし、Release・AltStore Sourceは公開していない。

学校行事の年度別キャッシュは、内容の破損・型不正・symlink・サイズ超過・年度不一致を当該年度だけの失敗として扱い、正常年度と破損元bytesを保持する。ディレクトリや読取りのI/O・保護エラー、取消を正常な読込みへ変更しない。正常年度がある場合の利用可能状態と取得操作、別年度の取得成功後も残る警告、当該年度の検証済み原子的保存後の警告解消と実アプリ再起動を、両OSの実UIで確認した。

ホームは今日の学校年度、週表示は表示する全7日の学校年度が検証済み保存結果にあるかを確認する。過去年度だけの保存では未取得の案内を残し、当日の授業がないと断定しない。当年度に別日の行事だけがある正常応答では当日行事がないことと未取得を区別する。3月28日〜4月3日の週で片年度だけなら案内を残し、両年度の保存後に消えることを、実Library・Storeに架空資料を保存する5構成の実UIで両OS確認した。fixtureの保存・再読込みと実TimetableDayScheduleの独立ホスト確認も成功したが、公式Swift件数へは加算しない。学校APIやPDFの本番通信は使用していない。

3文書種別・並記授業の明示採用と実アプリ再起動後の保持、通常時間割の元PDF表示と閉じる操作、採用前に閉じた場合の前回正常結果、モデル管理、正式データ更新時のホーム／時間割詳細の閉鎖と処理中だけの詳細保持も成功した。採用UIはValidatorを通した完全架空のPreviewを使うため、生成モデルの実推論精度を証明しない。実Vision OCR、PDFKitの可視性・CropBox、年度表記の矛盾・不正数字、処理上限と取消、680セルの負荷対照は[設計・検証範囲](pdf-recovery.md)に記録する。

以前の[Native Mac331件](https://github.com/n624-dev/takupoke-ios/actions/runs/37142926132/job/111260935859)と[336件](https://github.com/n624-dev/takupoke-ios/actions/runs/37144449474/job/111265453545)、[CI23の343件・全7ジョブ成功](https://github.com/n624-dev/takupoke-ios/actions/runs/37154616177)はそれぞれのcheckpointである。CI17の詳細を開くUI失敗はCI23で解消を確認した。その後、[CI24](https://github.com/n624-dev/takupoke-ios/actions/runs/37174715452)では年度ラベルの桁区切りによる照合失敗、[CI25](https://github.com/n624-dev/takupoke-ios/actions/runs/37175871378)ではfixtureのAPI誤用によるコンパイル失敗、[CI26](https://github.com/n624-dev/takupoke-ios/actions/runs/37176295919)では空の変更解析を保存しようとするfixtureの起動失敗と、入力値のアクセシビリティ反映前の照合失敗があった。保存の非空条件を維持してfixtureを修正し、既存の一括入力後に実際の値の反映を待つようにした。CI26のOS27 Aは時間切れでcancelled、修正途中の[CI27](https://github.com/n624-dev/takupoke-ios/actions/runs/37178114336)はCI28に切り替えて残るジョブをcancelledとした。途中の失敗・取消を成功件数へ含めない。

物理iPhoneでのSystemLanguageModel・Core AI・llama.cpp/Metalの推論、メモリ・取消、実資料の復旧品質、実際のiCloud／端末バックアップ、今回のAltStore導入・更新は未確認。Linux CPUの実llama.cpp候補6件は本番Validatorで全件安全に拒否し誤採用0件だったが、実資料の精度や端末での品質を示すものではない。

## 2026-10-02 日時表示の日本時間への統一

取得・確認・元ファイル更新・解析の日時15か所を日本時間に統一し、アプリとUI検証用アプリの環境タイムゾーンも`Asia/Tokyo`へ固定しました。保存済み日時の瞬間は変更しません。

LinuxでSwift180件（海外タイムゾーンでの日付・年度境界2件を含む）、Python55件、差分の空白検査が成功しました。

コミット`bfc599fd5a552ced0c140497c703199547c30fd4`の[Actions](https://github.com/n624-dev/takupoke-ios/actions/runs/37001415484)は全必須ジョブが成功しました。macOSでSwift215件、Python55件、ファイル選択UI3件、iOS 26のUI17項目（VoiceOver操作1項目は既存方針で対象外）、iOS 27のUI18項目、両OSの文字サイズ設定3パターン、iPhone Releaseビルドを確認しました。同じ実行・再実行回・コミットの検証成功を照合後、[0.1.239（239.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.239-build.239.1)のIPA・AltStore Sourceを公開しました。所要時間は25分27秒でした。

実機での海外タイムゾーン設定とこの版のAltStore導入・更新は未確認です。

## 2026-10-02 メインカラーのデフォルト設定

設定のメインカラーに「デフォルト」を追加しました。未設定時は標準tintを使い、選択時には色の保存値を解除します。既存の青を含む7色は同じ保存値で保持します。週移動ボタンの控えめな背景と、リンク個別色・警告色・時間割の分類色は維持します。

保存値の解除・既存色・他の個人設定の保持をホストテストへ追加し、画面テストでは未設定での起動、緑の保存、デフォルトへの復帰、明示的に選んだ青を再起動後に確認します。LinuxでSwift178件、Python55件、Swiftの構文とメインカラーの型検査、差分の空白検査が成功しました。

[初回のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36970943484/attempts/1)ではSwift213件と配布ビルド、両OSのメインカラー画面テストが成功しました。iOS 26の既存のお気に入りテストは長押し後にブラウザが開き、メニュー項目を取得できず失敗したため、配布は停止しました。

同じコミット `bbd2bd7b7606e2135279d4b90bb61fd4e80fe501` の[再実行](https://github.com/n624-dev/takupoke-ios/actions/runs/36970943484/attempts/2)で全ジョブが成功しました。Swift213件（メインカラー4件を含む）、Python55件、ファイル選択UI3件、iOS 27のアプリUI18項目、iOS 26.5の17項目とVoiceOver操作1項目の対象外、両OSの文字サイズのOS設定3パターンを確認しています。初回のお気に入りの長押し失敗は再実行では再現しませんでした。

[0.1.238（238.2）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.238-build.238.2)を公開しました。4ファイルのサイズ・SHA-256、IPAのコミット・最低OS26.0・縦向き・公開版の診断とテスト用表示の除外、更新内容、固定URLと版固有AltStore Sourceの一致を確認しました。検証用の一時ダウンロードは削除済みです。今回追加した設定の実機確認と、この版のAltStore更新は確認対象です。

## 2026-10-02 バグ・セキュリティレビューの指摘修正（0.1.237）

コミット `e90eba6f4b90b75b1dd70b4ca10350d8100a454e` を基に、次の修正を実装しました。配布コミットは `96bf8fa4fbdf0a20639d092ec94fb8e2fe149ff6` です。

- 時間割の「今日」を表示・復帰時と15秒間隔で更新し、読み込み失敗にはエラーと再試行を表示します。日付だけの更新で表示週は変えません。
- 旧試験返却データの授業詳細も、時間割と共通の時刻補正を使用します。
- 通常授業のVoiceOverラベルは正式名称を優先し、既存の実際の読み上げテストに架空の名称対応表を追加しました。
- PDF図形の境界を一度だけ計算し、ページ内の内部処理量を合計1,000,000回までに制限します。塗りつぶし・線分の内部ループでも中止を確認し、最初のエラーを保持します。正常な矢印・罫線、曖昧な軸、内部中止、比較上限、複数描画間の累積上限の回帰テスト5件を追加しました。
- 認証コールバックを処理IDに紐付け、キャンセル済みの応答が次の認証の継続を完了させないようにしました。この競合の実機再現は未確認です。

LinuxでPython55件、Swift Packageの解析・保存テスト175件、`bash tools/test-materials.sh` の保存・架空HTTPによるPDF取得テスト、変更したSwift9ファイルの `swiftc -frontend -parse`、`git diff --check` が成功しました。PDF変更は別の読み取り専用レビューでも呼び出し元・描画形式・失敗時の旧正常結果保持を確認しました。

最初の解析テストはPATH上にSwiftがなく `FileNotFoundError: 'swift'` で起動できませんでしたが、ローカルのSwift 6.1.2を見つけ、必要な互換ライブラリを専用ディレクトリに配置して再実行しました。設置先と環境変数は[開発手順](development.md#このlinux環境のswift)に記録し、AGENTS.mdにも参照を追加しました。

LinuxではPDFKit・SwiftUI・AuthenticationServicesの実装が対象外です。その後の[232のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36946633735)で、新しいPDFKitテスト5件を含むSwift209件、ファイル選択UI3件、iPhone向けReleaseビルドが成功しました。

iOS 27のVoiceOverテストは、取得した読み上げ文字列が64文字で終わり、長い架空正式名の末尾が含まれず失敗しました。科目・教員の正式名への変換はログで確認できています。テスト用の正式名を略称とは異なる短い架空名に変更し、科目・教員・教室の3項目を確認する条件を維持して再実行します。公開前の検証で停止したため、232は未配布です。

[233のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36948490121)では、ファイル選択テストの画面階層取得のタイムアウトが発生し、同じコードの再実行でもキャンセル後の案内消失待ちで失敗しました。アプリ側のキャンセル・終了コールバックはログにあります。終了待ちを既存の画面テストと同じ `waitForNonExistence` に揃え、要素の照合には一意の識別子の最初の一致を使います。案内が8秒以内に消える条件は維持します。表示・終了アニメーションの完了と案内の画面への接続状態を、テスト専用ログに追加しました。公開版にはこのログを含めません。

[234のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36951180437)ではiOS 27のアプリUI2組が成功し、正式名称のVoiceOver確認も通りました。ファイル選択テストは、標準ファイル画面のタブと案内がある一方でキャンセルボタンがない状態で失敗しました。表示完了はログにあり、キャンセルのコールバックはありません。背景色テストが閉じる完了を待たずにアプリを終了していたため、案内消失を確認してから終了するようにします。また、同じRunner内のファイル選択UIとホストSwiftコンパイルを順に実行し、ピッカーは実行アーキテクチャだけをビルドします。失敗と負荷の因果関係は未確定です。テスト項目・待ち時間・公開条件は維持します。

234の最終結果では、iOS 26・27のアプリUI4組と配布スクリプト検証はすべて成功しました。ファイル選択の失敗により配布は停止しました。上記のテスト・実行順修正後も、LinuxのPython55件、BashとSwiftの構文確認が成功しています。

[235のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36953064246)では背景色テスト、4種類を繰り返すキャンセル、詳細画面・タブ切替後のキャンセルが通りました。最後のホーム復帰直後、テストがナビゲーションバーの無効なフレームから上端を無限大として保存し、スクロールと座標の比較に使って失敗しました。失敗時の画面階層ではバーが正常な座標です。テストは「ファイル選択」のバーを明示して、復帰後の有限の座標を5秒以内に取得してからスクロールするようにします。アプリ本体の動作と従来の画面内・タップ可否・案内消失の確認は維持します。

[236のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36954136312)では、キャンセルを繰り返した後のバー取得で、1回のアクセシビリティ照会が約5秒かかり、独自の5秒の期待値待機が期限切れになりました。失敗時の画面階層にはバー・タブ・次のボタンが正常な座標であります。ブロック述語内の `exists` による再照会を、XCTest標準の `waitForExistence` に置き換えます。バー・タブの取得期限は標準ファイル画面と同じ30秒とし、有限の座標、画面内の配置、タップ可否、キャンセル後の案内消失の確認は残します。これはテスト観測の待機の変更で、アプリの表示期限を保証するテストではありません。

最終の[237のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36955207969)は成功しました。Swift209件（新しいPDFKitテスト5件を含む）、Python55件、ファイル選択UI3件と遷移・配置検証、iPhone向けReleaseビルドが成功しました。iOS 27はアプリUI18項目、iOS 26.5は17項目成功・VoiceOver操作1項目対象外で、両OSの文字サイズ設定3パターンも成功しました。通常授業の正式名称のVoiceOver確認も通っています。

最後のUIジョブは02:41:46 UTCに完了し、公開前の照合は02:42:25 UTC、公開は02:42:38 UTCに完了しました。同じ実行・再実行回・コミットの必要な検証がすべて成功した後に、[0.1.237（237.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.237-build.237.1)を公開しました。4ファイルのサイズ・SHA-256、IPAのコミット・最低OS26.0・縦向き・公開版の診断とテストログの除外、更新内容、固定URLと版固有AltStore Sourceの一致を確認しました。取得したログと検証用ダウンロードは削除済みです。

画面上の日付切替、読み込み失敗からの復旧、認証キャンセル後の再試行、今回の版の実機・AltStore更新の確認は未完了です。PDFの処理上限・中止・罫線・矢印はMacの回帰テストで確認しましたが、実資料や実機での所要時間・中止応答は未計測です。

## 2026-10-02 OSの文字サイズ変更の実機確認

OSの文字サイズを大きくした時間割で、文字の拡大・カード幅・スクロールに問題がないことを実機で確認しました。確認したアプリ版・端末・OSバージョン・文字サイズの段階は未記録です。

## 2026-10-02 CI高速化の最終確認

- [最終CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36885432547)でSwift204件、Python55件、ファイル選択UI3件、iOS 26・27のUI検証4組が成功しました。各OSの既存項目と文字サイズのOS設定3パターンを維持しています。
- UTF-8以外の既定文字コードでの読み込み失敗を再現し、UTF-8を明示して回帰テストを追加しました。macOS向けのプロセス制御・Bash実行テストはmacOS・Linuxで実行します。
- 最後のUIジョブ完了は15:58:06 UTC、公開処理の開始は15:58:12 UTC、公開は15:58:25 UTCでした。全検証の成功後に公開しています。
- [0.1.231（231.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.231-build.231.1)の4ファイルのサイズ・SHA-256、IPA内のコミット `3e85f40d028d64393c406f1aebc162419e0250e5`・最低OS26.0・縦向き・公開版の診断除外、固定URLと版固有AltStore Sourceの一致を確認しました。検証用のダウンロードと今回取得したログは削除済みです。
- 全体は23分08秒でした。2回の分割版の測定結果とRunnerの使用時間は[CIの実行時間](ci-performance.md)に記録しています。アプリ本体の表示コードは変更していません。実機での文字サイズ変更とAltStore更新は引き続き確認対象です。

## 2026-10-01 CIの並列化とUI検証の分割

配布ビルドをUI検証と同時に開始し、公開前に同じ実行・再実行回・コミットの全検証の成功を確認します。UI検証は各OSで2組に分け、テスト宣言と完了結果を照合します。アプリ本体の表示コードは変更していません。

- [229のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36866156685)で4組のUI検証、Swift204件、Python54件、ファイル選択UI3件、iPhone向けReleaseビルドが成功しました。iOS 27は18項目、iOS 26.5は17項目成功・VoiceOver操作1項目対象外。両OSの文字サイズのOS設定3パターンも成功しました。
- 最後のUIジョブ完了は13:28:44 UTC、公開処理の開始は13:29:42 UTC、公開は13:29:54 UTCでした。全検証の成功後に公開しています。
- [0.1.229（229.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.229-build.229.1)の4ファイルのサイズ・SHA-256、IPA内のコミット `29122ad20ecfe49383de888e9ec485a5c444ea22`・最低OS26.0・縦向き・公開版の診断除外、固定URLと版固有AltStore Sourceの一致を確認しました。検証用のダウンロードは削除済みです。
- 所要時間とRunnerの使用時間は[CIの実行時間](ci-performance.md)に記録しています。実機での文字サイズ変更とAltStore更新は引き続き確認対象です。

## 2026-10-01 OSの文字サイズと時間割の配置

時間割グリッドの文字・カード幅・行高をOSの文字サイズに合わせて拡大します。標準以下では従来の標準サイズを維持し、大きい文字では横スクロールできます。標準の時限欄を基準にした画面幅の5分割を維持し、文字の収まりの判定にも描画と同じ拡大率を使います。

日付見出しの測定値を幅変更時に消していた問題も修正しました。見出しの自然な高さを測り、各日の外枠を同じ高さにそろえます。

- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36851802199)でSwift204件、Python29件、ファイル選択UI3件、iPhone向けReleaseビルドが成功しました。
- iOS 27の実アプリUI18項目が成功。iOS 26.5は17項目成功、VoiceOver操作1項目はiOS 27で実行しました。通常・変更・試験・返却の描画後のカード配置、休講、共通時刻、日付見出し、行事だけの週、文字サイズ変更と標準への復帰を確認しています。
- 両OSでシミュレーターのOS設定を最小・通常の最大・アクセシビリティ最大へ変更し、各1回の画面テストが成功しました。指定サイズとアプリが受け取ったサイズの一致も検証しました。
- [0.1.227（227.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.227-build.227.1)を公開しました。4ファイルのサイズ・SHA-256、IPA内のコミット `44ef6fa56461e162159dcedee556684b3beeb45d`、最低OS 26.0、縦向き、公開版の診断除外、更新内容、固定URLと版固有AltStore Sourceの一致を確認しました。検証用のダウンロードは削除済みです。

この版のAltStoreからの更新と、実機での文字サイズ変更は確認対象です。

## 2026-10-01 OneDriveの同期と学校アカウント認証の実機確認

OneDriveの実際の同期と、学校アカウントでの認証を実機で確認しました。ロック中の保存データ保護、iOSによる自然なバックグラウンド実行、通知のロック画面表示は引き続き確認対象です。通信失敗・権限失効・認証キャンセルなどの条件別の動作は、今回の確認には含めません。

## 2026-10-01 複数教員・教室と雨天時の名称照合

通常PDF・変更XLSXの表示で、カンマ区切りの教員・教室を個別に照合する処理を追加しました。登録のある名前だけ変換し、原文・区切り・未登録名を保持します。雨天時の教室は全角・半角の括弧をそろえて照合します。変更科目の末尾括弧は、全員を同じ種類の名称として確認できた場合だけ分離します。

- 追加した名称照合テスト9件がLinuxで成功。複数名・未登録名・区切りと空欄の保持、雨天時の括弧違い、クラス別規則の優先、曖昧な候補、変更前後と同姓教員の条件を確認しました。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36790495355)が成功。Swift204件、Python29件、ファイル選択UI3件、iOS 27のアプリUI15件が成功しました。iOS 26.5は14件成功、VoiceOver操作1件を対象外としています。
- [0.1.221（221.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.221-build.221.1)を公開しました。4ファイルのSHA-256、IPA内のコミット `9c5f12b33a3036a5bd826229a74d06aa032da678`・最低OS26.0・縦向き、固定URLのAltStore Sourceとの一致を確認しました。
- 0.1.221で、実際の学校ファイルの複数教員と雨天時の教室の正式名表示を実機で確認しました。

## 2026-10-01 設定・使い方の整理と画面テストの拡充

- 設定を「データ」「アプリ設定」「サポート」に整理し、学校行事を独立させました。リンク一覧・名称データ・授業時刻の取得情報は各詳細にまとめ、クラス選択は設定と時間割で共有します。
- 4種類のファイル詳細を「状態・操作・ファイル情報・解析結果」の順に統一しました。取得・解析のエラーは該当するファイルの詳細に表示します。
- 使い方を目的別の5ページに分け、初期設定とアプリ情報を整理しました。保存キー、解析・タグ付け規則、ファイル選択・認証の方式は維持しています。
- 実アプリUIテストを15項目へ拡充しました。iOS 26.5では14件成功、VoiceOver操作1件は対象外。iOS 27では15件すべて成功しました。具体的な確認範囲は[シミュレーター検証](simulator-verification.md)に記載しています。
- Swift 195件、Python 29件、ピッカーUI 3件、遷移・配置の検証とiPhone向けReleaseビルドが成功しました。公開テストは架空データを使用し、テスト用アプリの通信をすべて捕捉します。
- [PRの検証CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36748528274)と[配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36753370121)が成功しました。[0.1.220（220.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.220-build.220.1)の4ファイルのハッシュ、IPAのコミット・最低OS 26.0・縦向き・バックグラウンド登録、固定URLのSourceとの一致を確認しました。
- たくにんの同意画面とプライバシー説明も名称データ・授業時刻の表示に合わせました。109件のテストと型検査、[認証サービスのCI](https://github.com/n624-dev/takuma-gakunin-hono/actions/runs/36736543800)が成功し、本番HTMLの表示も確認しました。
- OneDriveの同期、学校アカウントでの認証、ロック中の保護と自然なバックグラウンド実行、AltStoreからの導入は実機で確認します。

## 2026-10-01 半期切替の実機確認

10月1日の半期切替後、保存データと選択情報が削除される動作を実機で確認しました。

## 日付別授業時刻・OS別シミュレーター検証（2026-09-30）

- 認証付きの授業時刻APIを追加し、リンク一覧・名称対応表と同じ学校アカウント取得へ統合。起動・復帰・バックグラウンドでは公開更新識別子を確認する。
- 通常授業・時間割変更へ日付別時刻を適用。試験・返却は解析済みPDFの時刻を優先する。週の各時限の左欄は、表示する授業の時刻が一致した場合だけ表示する。
- 授業時刻の保存は学校データと同じファイル保護・半期削除を適用。取得失敗・キャンセル時は保存済みデータを保持する。
- [PR #39のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36725806191)で、iOS 26.5のアプリUI8件、iOS 27のアプリUI9件、Swift195件、ファイル選択UI3件、Python29件とiPhone向けReleaseビルドが成功。iOS 27ではローカル通知の実配信とVoiceOver操作も確認。26ではXcode 27専用のVoiceOver操作1件を対象外とした。
- [シミュレーター検証](simulator-verification.md)に検証対象と実機確認が必要な項目を記載。CIには架空データと通信を遮断したテスト用アプリを使用した。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36728565646)でも同じ検証が成功し、[0.1.212（212.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.212-build.212.1)を公開。公開4ファイルのハッシュ、IPAのコミット・最低OS 26.0・縦向き・バックグラウンド登録、固定URLのAltStore Sourceとの一致を確認した。検証用のダウンロードは削除済み。

## 通知・バックグラウンド確認・VoiceOver（2026-09-30）

- 今日以降・選択中クラスの時間割変更、選択済み試験／返却PDFの更新・解析成功を通知の対象にした。初回取り込みは比較基準として保存し、初回セットアップで通知許可を求める。
- 差分判定・クラスと日付による絞り込み・再起動後の基準・解析失敗時の判定について、架空データのSwiftテストを追加した。
- 取得モデルと半期切替の処理を起動・復帰・バックグラウンドで共有。BackgroundTasksの終了要求をファイル取得・解析へ伝え、継続中の処理を待ってから復帰時の確認を開始する。
- 保存データのファイル保護を維持。ロック中で読めない場合はバックグラウンド確認を見送り、半期切替では通知の比較基準と通知センター内の通知も削除する。
- 通常／変更／試験／返却のカードと今日の予定へ、省略前の授業情報をVoiceOver用に渡す。表示文字・寸法・配置は維持。
- LinuxでPython29テストと差分検査が成功。[PR #38の最終CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36683477006)でSwift189テスト・UI3テスト・iPhone向けReleaseビルドも成功。通知・バックグラウンド実行・VoiceOverの実機確認は未実施。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36684960143)でも同じ検証が成功し、[0.1.197（197.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.197-build.197.1)を公開。公開IPAのハッシュ・コミット・最低OS・バックグラウンド登録、4つの添付ファイル、更新内容、固定URLと版固有AltStore Sourceの一致を確認した。検証用のダウンロードは削除済み。

## ファイル選択の背景（2026-09-30）

- 上部の案内の周囲を標準ピッカーの背景色に合わせる。透明なルートの場合は、モーダル表示用のシステム背景色を使う。角丸のガラス表示・寸法・選択とキャンセルの処理は維持する。
- [PR #37のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36659951865)で、iOS 27シミュレーターのスクリーンショットから背景画素を比較。ライトは両領域とも白、ダークは両領域ともRGB（28, 28, 30）で一致した。
- UI3テスト、標準ピッカーの寸法・遷移・結果の受渡し、Python29テスト・Swift182テストとiPhone向けReleaseビルドも成功。0.1.192の実機で案内の背景表示を確認した。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36660979734)でも同じ検証が成功し、[0.1.192（192.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.192-build.192.1)を公開。公開IPAのハッシュ・コミット・更新内容と、固定URLと版固有AltStore Sourceの一致を確認した。検証用のダウンロードは削除済み。

## ファイル選び直し・対応OS（2026-09-30）

- 0.1.178の実機で上部の空白が解消したことを確認。選び直しが反応せず、詳細から戻ると開ける症状を追加修正した。
- 修正前の実タップ検証で、ボタンを押してもUIKit側が更新されないことを再現。Stateを持つファイル一覧自身が要求IDを読み取り、背景のViewBuilderに隠れない位置でUIKitへ渡すよう変更した。
- 表示元は現在の親画面階層から確認する。背景の制御画面はタップを受け取らず、標準画面の準備中は時間だけで表示要求を終了させない。
- [PR #36のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36646862444)で、4種類を二巡する実タップと標準キャンセル、詳細・タブ・アプリ復帰後の選び直しが成功。ローカルStateとNavigationLinkを持つ架空の画面から本体の表示管理を使い、スクロール後はボタンの画面内座標も確認した。
- 同じCIで標準ピッカーの寸法、連続キャンセル、遷移中の要求、遅れた取消と選択結果の受渡しを検証。Python29テスト・Swift182テスト・iPhone向けReleaseビルドも成功した。
- 対応OSはiOS 26・27。XcodeのDebug／Release、SPM、配布Sourceと検証用アプリの最低OSを26.0にそろえ、IPA内の値を配布時に検証する。UI検証はiOS 27シミュレーターで実施した。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36648492386)も成功し、[0.1.188（188.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.188-build.188.1)を公開。公開IPAの検証、最低OS 26.0、コミット、更新内容、固定URLと版固有Sourceの一致を確認した。
- 0.1.188の実機でOneDriveの選び直しを確認。iOS 26の実機動作は未確認。

## ファイル選び直し・上部余白（2026-09-29）

- 0.1.172でキャンセルの実機動作を確認。案内下の空白と、選び直しが反応せず詳細から戻ると改善する症状は追加修正の対象。
- [修正前のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36575943581)で、SwiftUI接続を通した選択要求が、別のモーダルを閉じた後に再開しないことを再現。既存の単体ピッカー開閉テストではこの経路を検証していなかった。
- 表示待ち・表示中・終了中を区別し、表示元の準備待ちの要求を再開する。選択結果は要求ごとに扱い、遅れて届いた終了通知が新しい要求を消さないようにする。
- 案内とピッカーを同じコンテナ内の別領域に配置し、UIKitへピッカーの実際の矩形を渡す。
- [修正後のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36579764828)でPython29件・Swift182件、標準Filesを使うiPhone 16シミュレーター検証、iPhone向けReleaseビルドが成功。連続キャンセル・画面遷移からの復帰・古いコールバック・表示待ちの再開・上部安全領域を確認。テストはSwiftUIとUIKitの接続を通し、ネイティブのキャンセルコールバックを呼ぶ。画面上のボタンを物理タップする検証とOneDriveでの確認は含まない。
- 並列処理はUI検証約300秒、保存・解析テスト＋ビルド約500秒、全体約500秒。環境負荷で変動するため、直列時との差を固定値では保証しない。
- [最終コミットのCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36580471412)でもPython29件・Swift182件・UI検証・iPhoneビルドが成功し、[PR #35](https://github.com/n624-dev/takupoke-ios/pull/35)をマージ。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36581861562)でも全検証が成功し、[0.1.178（178.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.178-build.178.1)を公開。公開IPA・ハッシュ・コミット・更新内容・固定URLのAltStore Sourceを照合した。配布時の並列工程はUI約355秒、保存・解析テスト＋ビルド約617秒だった。
- ダウンロードした検証ファイルは削除済み。OneDriveで上部余白、詳細画面を経由しない4種類の選び直し、キャンセル後の再選択を実機で確認する。

## ファイル選択の案内領域（2026-09-29）

- 0.1.163の実機画像で、従来の下部バナーが項目数に重なっていることを確認。
- 上部に案内領域を確保し、その下に標準ピッカー全体をモーダル表示する構成へ変更。別ウインドウと下部バーの高さ推定を撤去。
- 5種類の画面寸法と複数の文字高で領域が交差しないテスト、および実際の標準ピッカーを開閉するシミュレータ検証を追加。
- 最初のシミュレータ検証で、iOS 27向けテストアプリのシーン対応不足と、ピッカーが表示方式を標準シートへ戻す動作を検出。テストをUISceneへ対応させ、ピッカーの公開プロパティでカスタム表示方式を維持するよう修正。
- 周辺と他画面のコードも確認し、自動確認中の選択の取りこぼし、ホームで読み込み失敗後も続く待機表示、リンク設定の再読み込み成功後に編集可否が復帰しない問題を修正。待機中の選択順とアクセス権保持・中止のテストを追加。
- 変更詳細の時刻をカードと共通化。試験・返却の連続時限、離れた時限、試験資料がない日の時刻について架空データのテストを追加。
- [PR #34のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36570299287)でPython27テスト・Swift182テスト、iPhone 16シミュレータで案内領域・折り返し・開閉、iPhone向けReleaseビルドが成功。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36571908717)も成功し、[0.1.172（172.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.172-build.172.1)を公開。公開IPAのメタデータ・ハッシュ・更新内容と、固定URLのAltStore Sourceが版固有のものと一致することを確認。検証用のダウンロードは削除済み。
- OneDriveで案内が項目数・下部バーに重ならないこと、4種類の選択・キャンセル・解析は実機確認待ち。

## 表示を維持したコード整理（2026-09-29）

- 0.1.161を基準に、行数の多いファイルを中心として24ファイルを確認。10ファイルから12ファイルへ既存処理を分けた。
- View型、Stateの所有者、ViewBuilder、modifier順、文言、寸法、色、保存形式を維持。移動前後の実装行と118個のメソッド・プロパティを照合し、Xcode・SPM・単独コンパイルの入力一覧を確認した。
- LinuxでPython27テストと差分検査が成功。[PR #33のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36446573595)でSwift177テストとiPhone向けReleaseビルドが成功。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36447198745)も成功し、[0.1.163（163.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.163-build.163.1)を公開。公開IPAの検証、更新内容、固定URLと版固有AltStore Sourceの一致を確認。
- 実機で表示と名称対応表の更新案内を確認。ファイル選択の案内は項目数と重なり、追加修正が必要。

## ファイル選択の間隔・更新と保存期限の再検証（2026-09-29）

- 設定の「リンク一覧」表記、ファイル選択右上への中止ボタン移動を追加。土日の指定行事の表示と授業優先のテストを追加。
- 実機のスクリーンショットで案内の表示を確認。下部の標準操作バーと密着していたため、案内をバーの上へ移動し、選択画面の追加下部余白を撤去。キーボードの上端も配置の上限として使用する。修正後の実機表示は未確認。
- 一覧・名称対応表の公開更新確認について、未取得・同じrevisionの200・異なるrevisionの200・条件付き304・失敗を架空URLで検証するテストを追加。
- 初回移行・10月・翌年4月の削除で、私有保存先を除去し、クラス・留学生表示・お気に入り・色・非表示、公開行事、外部の原本を保持するテストを追加。
- [PR CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36443967231)と[配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36444821555)でPython27テスト・Swift177テスト・iPhone向けReleaseビルドが成功。取得・解析失敗時の正常結果保持と、不正な対応表・一覧の更新拒否も検証した。
- [0.1.161（161.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.161-build.161.1)の公開と配布ファイルの検証が完了。
- コード確認：認証取消・取得失敗では保存値と更新あり状態を変更せず、各データの保存成功後にその更新状態だけを解除する。半期削除前に認証・ファイル処理を停止し、削除完了後に新しい半期を記録する。
- ホームからの実認証・更新案内の消去と、実機での半期切替・OneDrive権限喪失は未確認。自動テストとは分けて確認する。

## ファイル選択・ホームの更新案内（2026-09-28）

- 4種類の選択案内を別ウインドウに表示。選択・キャンセル・画面終了で破棄し、復帰時に選択途中なら再表示する。
- ホームでは取得済みの一覧・名称対応表の更新だけを案内し、共通取得画面へ進む。
- LinuxのPython27テストと差分検査が成功。[PR CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36400529231)と[配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36401001619)でSwift171テスト・iPhone向けReleaseビルドが成功。
- [0.1.155（155.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.155-build.155.1)を公開し、配布ファイル・更新内容・固定URLと版固有AltStore Sourceの一致を確認。
- OneDriveでのフォルダ移動・検索・キーボード・スワイプ終了と、更新案内からの認証は実機未確認。

## 時間割カードの高さ・時刻・文字（2026-09-28）

- 通常・変更・試験・返却のカード教科名だけ `・` を `•` に置換し、略称選択と文字幅測定にも適用。
- 基本高さ72pt、カード内時刻1行、行事カード14ptへ変更。時刻は表示幅に合わせて縮小し、同じ文字列・フォントサイズで高さを計算。左の時限欄の時刻は3行を維持。
- 文字量に応じた高さ拡張、結合カードと左欄の共通の高さ計算を維持。
- LinuxでPython27テストと差分検査が成功。[PR CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36372039613)でSwift171テストとiPhone向けReleaseビルドが成功。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36372323356)が成功し、0.1.152（152.1）を公開。公開IPA、更新内容、固定Source URLと版固有Sourceの一致を確認。実機の文字の収まり・結合カードの配置は未確認。

## Xcode 27への移行（2026-09-27）

- PRのビルド確認と配布を `xcode-27` runner・Xcode 27.0へ切り替え。最低対応iOS 16、Swift 5言語モード、画面・アイコン素材・解析・保存処理は既存設定を使用する。
- LinuxのPython27テストと差分検査が成功。actionlintは公式runner名 `xcode-27` の未認識警告だけを除いて成功。
- [初回PR CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36327821745)でXcode 27.0（27A266a）、Swift171テスト、iPhone向けReleaseビルドの成功を確認。新コンパイラが検出した2画面のCombine読み込み不足を明示importで修正。並行処理のSendable警告とZIP初期化の警告は残っている。[修正後のPR CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36328192790)でSwift171テストとiPhone向けビルドが成功し、Combineの警告解消を確認。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36328442774)が成功し、0.1.149（149.1）を公開。公開IPAのXcode 27.0（27A266a）・iOS 27.0 SDK・最低対応iOS 16.0、更新内容、固定Source URLと版固有Sourceの一致を確認。
- 実機では時間割の5日分の幅・折り返し、タブ・カレンダー、ライト・ダーク・クリアのアイコン、文字選択を確認する。現時点では未確認。

## 一覧のお気に入り欄（2026-09-27）

- 一覧タブ先頭のお気に入り欄を削除。カテゴリ内のリンク、星印、登録・解除操作、保存設定、ホームの表示は既存実装を使用する。
- 差分で表示欄と専用の参照プロパティだけの削除を確認。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36318634935)でPython27テスト・Swift171テスト・iPhone向けビルドが成功し、0.1.145（145.1）を公開。公開IPA、更新内容、固定Source URLと版固有Sourceの一致を確認。
- 実機の表示・操作は未確認。

## ホームの今日の予定（2026-09-27）

- 通常・変更・試験・返却の時刻判定と授業詳細を時間割と共用。架空データのテストで、日本時間の日付境界、授業の開始・終了、休講、試験／返却時刻、未解析、留学生向けの表示条件を検証。
- LinuxでPython27テストと差分の空白検査が成功。[PRのCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36315364403)でSwift171テストとiPhone向けビルドが成功。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36315710883)が成功し、0.1.143（143.1）を公開。公開IPAの配布検証、更新内容の一致、固定Source URLと版固有Sourceの一致を確認。
- 実機のレイアウト、詳細シート、クラス選択、今日の週への移動、日付更新は未確認。

## 時限欄とカード間隔（2026-09-27）

- 時限欄を同じSwiftUIフォントの自然幅で測定し、最大幅の切上げ値に左右1ptずつを加える。行事だけの週も同じ幅を確保する。
- 縦横の間隔を2ptへ変更。結合カードの高さ・位置計算にも共通適用する。
- スクロール内容の右端に2ptを追加し、平日5日分の幅計算でも差し引く。
- Python27テストと差分の空白検査が成功。[PRのCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36299325880)でiPhone向けビルドが成功。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36299552927)が成功し、0.1.137（137.1）を公開。公開IPAの配布検証、更新内容の一致、固定Source URLと版固有Sourceの一致を確認。
- 実機の文字の収まりと余白は未確認。

## 時間割の幅・週移動ボタン・メインカラー選択（2026-09-27）

- 週移動の3ボタンは標準のborderedスタイルを維持し、背景用のtintを解除。文字とカレンダーアイコンに保存済みのメインカラーを適用する。
- メインカラーは設定画面内のmenu Pickerへ変更。同じ保存キーと7色の順序を維持する。
- ScrollViewの表示領域を測定し、時限欄と隙間を除いた幅を5等分する。授業・日付・行事の幅と文字の収まり判定へ共通適用。土日や複数レーンでも5等分の幅を維持する。
- LinuxでPython27テストと差分の空白検査が成功。[PRのCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36297925222)でiPhone向けビルドが成功。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36298206153)が成功し、0.1.134（134.1）を公開。公開IPAの配布検証、更新内容と保存済み文面の一致、固定Source URLと版固有Sourceの一致を確認。
- 実機の背景・文字色・メニュー・5日分の収まりは未確認。

## 0.1.126：ライセンス・おすすめ・メインカラー・更新内容（2026-09-27）

- Swift164テストとiPhone向けビルドが成功。更新内容の生成・空欄・不一致・公開失敗処理を含むPython27テストも成功。
- [配布CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36261209479)が成功し、0.1.126（126.1）を公開。
- 公開IPAを取得して配布検証を実行。3件のライセンス本文がリポジトリの同梱文書と一致。
- GitHub Releases・AltStoreのバージョン説明が今回の更新内容と一致。固定Source URLと版固有Sourceの一致も確認。
- 実機でのライセンス画面・おすすめ・メインカラーの表示確認は未実施。

## 一覧の認証・非公開データの半期管理・規約（2026-09-26）

一覧と名称対応表の認証を共通化し、公開revision確認、学校ファイル・解析結果・ブックマーク・一覧・対応表の半期削除、初回移行時の削除、公開版の診断コピー除外、iOS専用規約の同梱を実装しました。仕様は[非公開データの管理](private-data-lifecycle.md)を参照してください。

- Linux: 配布処理25件、API31件、対応表生成器5件、認証サービス107件、Astro107件が成功。認証サービスの型検査・dry run、Astroの型検査・buildも成功。
- [iOS PR CI](https://github.com/n624-dev/takupoke-ios/actions/runs/36226314936): Swift163件、Xcode 26.3のiPhone Releaseビルド、IPA整合性検査に成功。配布検査は全文診断マーカー・診断コピー文言の混入を拒否し、同梱規約2ファイルも確認します。
- 本番: たくにんの `links.read` discovery・iOS clientの許可scope・法務v4.5の公開を確認。APIの未認証 `/links` は401（`If-None-Match: *` でも同じ）、両revisionは本文なし200と条件付き304、対応表ZIPは未認証401。Astro旧法務URLは認証サービスへ301転送。
- 認証サービス/API/Astroは各mainのActionsも成功。実データを使うMicrosoft認証・端末内削除は実機で未確認です。

実機では、更新初回にファイル再選択と一回の認証が必要です。学校ファイル4種類を選択し直し、一覧・名称対応表の片方の取得操作で両方が取得できること、再起動後の保持、個人設定の保持、公開版で診断コピーボタンがなくホームから規約を読めることを確認します。半期切替の境界と削除失敗時の停止・再試行は架空データテストで検証しました。

対応表の元CSVは指定リポジトリのコード上に取込仕様があることを確認しましたが、元CSV自体と出典は確認できていません。既存実データの再生成は行わず、出典を確認した作り直しは後日としています。

## 残りのSwiftコードとテストの整理（2026-09-26）

前回の3ファイルに続いて、本体全体をコード量の多い順に確認し、PDF読出し・試験／返却解析・時間割統合・名称対応表・取得／保存・各画面を責務別に分離しました。大きなテスト5ファイルも、同じXCTestCaseのextensionへ移しています。移動対象の本体最大行数は507行から221行、テストは782行から232行になりました。配置は[コードの構成](source-structure.md)を参照してください。

Linuxで実装行の照合、元のテスト名一覧、全SwiftソースのXcode/SPM登録、シェル構文、配布用Pythonテスト24件と差分チェックを確認しました。画面構造、文言、寸法、処理内容、テストの入力・期待値、条件付きコンパイルを維持しています。Swift SDKはこの環境にないため、[PR #14のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36213986403)でSwiftテスト145件とiPhoneビルドを確認し、すべて成功しました（コードの検証対象: `44391a3`）。分割前の配布ビルドと比べ、新しい警告メッセージも増えていません。今回の実機表示比較は未実施です。

## 大きなSwiftファイルの分割（2026-09-26）

アプリ本体の行数が多い順に、時間割画面（1,142行）、PDF解析（709行）、資料DB（647行）を責務ごとのファイルへ分割しました。時間割画面は同じView型のextensionを使い、状態の所有者、画面構造、表示文言、寸法、modifierの順序を維持しています。解析バージョン・保存形式・SQLも変更していません。

Linuxで分割前後の実装行を照合し、import・型の境界・必要なアクセス修飾子以外の変更がないことを確認しました。配布用Pythonテスト24件と差分検査が成功しました。この環境にはSwift SDKがないため、Swiftの既存テスト145件とiPhone向けビルドは[PR #13のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/36212478618)で確認し、いずれも成功しました（コードの検証対象: `91b39e4`）。今回の実機表示は未確認です。

## 時間割カードの位置・見出し・留学生表示（2026-09-24）

利用者から、3-ITの月曜7・8限と試験時間割の単独1限でカードが下へずれ、他の授業に重なるとの実機報告がありました。カードを各行の左上から配置し、描画を割り当てた枠内に制限します。日付見出しの固定高さとグリッド内のクラス名を外し、空欄記号を中央へ移します。「留」の直後に空白がない科目も、留学生向け表示がオフなら隠します。[PR #8のActions](https://github.com/n624-dev/takupoke-ios/actions/runs/36004594684) で配布用Pythonテスト24件、架空データを用いたSwiftテスト134件、iPhone向けビルドが成功しました。修正版の実機表示は未確認です。

## 連続時限カード・行事欄・クラス候補（2026-09-24）

利用者と確認した条件で、時間割変更の連続時限、通常・試験・返却の隣接する同一授業を1枚のカードにまとめます。授業カードの文字を中央に配置し、授業が1枠もない休業日は既存の8枠を1枚の行事カードにまとめます。添付済み変更XLSXにはカンマ区切りと全角 `～` の範囲表記が存在することだけを非公開で確認し、内容は記録していません。同日の行事は1欄で折り返し、APIタグの文字列は表示しません。指定された20クラスを資料の有無に関係なく選択でき、内部IDは表示時だけハイフン表記にします。[PR #7のActions](https://github.com/n624-dev/takupoke-ios/actions/runs/35999000504) で配布用Pythonテスト24件、Swiftテスト133件、iPhone向けビルドが成功しました。実機表示は未確認です。

## 一覧リンクの開き方（2026-09-24）

設定にHTTPSリンクの外部／アプリ内表示を追加し、長押しから設定と逆の方法で1回だけ開けるようにしました。アプリ内表示は `SFSafariViewController`、独自スキームは外部です。架空URLで振り分けをテストしました。Linuxでは配布用Pythonテスト24件と差分チェックが成功し、[PR #6のActions](https://github.com/n624-dev/takupoke-ios/actions/runs/35992698981) はSwiftテスト128件、iPhone向けビルドに成功しました。実機でのSafari画面・戻る操作・既定ブラウザ／対応アプリ起動は未確認です。

## 一覧タブ（2026-09-24）

公開 `/links` は開発環境から200で取得でき、`v1`、5カテゴリ・26リンク、ETagを確認しました。iOSには一覧タブ、検索、端末内の一覧キャッシュ、お気に入り・色変更・非表示・個別復元を追加しました。テストには独立した架空リンクのみを使用しています。[PR #5のActions](https://github.com/n624-dev/takupoke-ios/actions/runs/35989385613) は配布テスト24件、Swiftテスト127件、iPhone向けビルドに成功しました。実機の表示と操作は未確認です。詳細は[一覧タブの仕様](links-tab.md)を参照してください。

## 詳細画面と案内文の表記統一（2026-09-24）

利用者の指摘に基づき、通常時間割・時間割変更・試験時間割・試験返却時間割・学校行事の詳細で、授業・変更・行事の数を示す項目を「件数」に統一しました。学校年度と学期は別項目にし、補完年度にも「年度」を表示します。授業詳細の画面名と備考欄をそろえ、個別PDF・XLSXは「ファイル」、APIの行事は「学校行事」、試験・返却は正式な時間割名で案内します。時間割変更の単独時限は「1限」、連続時限は元の「1,2」を保持して表示します。解析・保存の形式と、連続時限の週グリッドへの反映規則は変更していません。

Linux Swift 6.1.2 で全Swiftファイルの構文解析、架空データの解析・保存テスト109件、差分の空白検査が成功しました。[iOS Actions 35958571333](https://github.com/n624-dev/takupoke-ios/actions/runs/35958571333) は配布テスト・iPhone向けビルド・公開まで成功しました。[Release v0.1.49-build.49.1](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.49-build.49.1) にはIPAとAltStore Sourceがあり、対象コミットは `f43f699` です。実機表示は未確認です。

## ファイル選択の表記・行事詳細・週移動の整理（2026-09-24）

ファイル選択画面の表記を「学校行事」「選択したファイル」「同じファイルを再取得」「解析する」にそろえ、学校行事の件数と年度の期間を詳細画面に移しました。フォルダ選択・候補一覧の操作を削除し、以前フォルダから選んだ資料の保存情報と再取得経路は残しました。週移動は、開いた学期と重なる週と、そこから保存済みデータで続けて進める週を同じ範囲で判定します。10月の学期から開いた場合の下限は9/28〜10/4です。カレンダーも前週・翌週ボタンと同じ範囲に制限し、週を選んでも学期の基準は変えません。これにより、10/12〜10/18以降から前週へ戻れなかった条件を解消します。

Linux Swift 6.1.2 で全Swiftファイルの構文解析、架空データの解析・保存テスト108件、Pythonの配布テスト24件、差分の空白検査が成功しました。[iOS Actions 35957286839](https://github.com/n624-dev/takupoke-ios/actions/runs/35957286839) は配布テスト・iPhone向けビルド・公開まで成功しました。[Release v0.1.47-build.47.1](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.47-build.47.1) にはIPAとAltStore Sourceがあり、対象コミットは `a35cbd5` です。実機での操作は未確認です。

## ファイル選択と解析画面の表示整理（2026-09-24）

利用者と確認した方針に従い、通常PDF・変更XLSX・試験PDF・返却PDFの一覧をファイル名と短い状態、詳細・選択操作へ整理しました。取得日時・サイズ・詳しいエラー・通常資料の再取得は詳細画面に移し、4資料の解析操作を右上の「解析する」に統一しました。フォルダ候補から選ぶ操作はフォルダ欄へ移し、行事APIも「詳細を見る」にそろえました。解析・保存の処理は変更していません。Linux Swift 6.1.2 で全Swiftファイルの構文解析と差分の空白検査、Pythonの配布テスト24件が成功しました。[iOS Actions 35880726381](https://github.com/n624-dev/takupoke-ios/actions/runs/35880726381) は配布テスト・iPhone向けビルド・公開まで成功し、[Release v0.1.44-build.44.1](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.44-build.44.1) にIPAとAltStore Sourceを確認しました。実機でのレイアウトと操作は未確認です。

## 試験・返却PDFの起動時確認日時（2026-09-24）

試験・返却PDFは起動時にブックマーク先を読み、保存済みコピーとSHA-256を比較します。従来は同じ内容なら保存日時も表示も変わらず、確認できたか画面から分かりませんでした。確認成功日時を別に保存・表示し、保存済みの解析結果と取得日時を維持するよう修正しました。旧選択でブックマークがない場合は再選択が必要です。Linux Swift 6.1.2 の解析・保存テスト106件、配布テスト24件、全Swiftファイルの構文解析が成功しました。[iOS Actions 35879584789](https://github.com/n624-dev/takupoke-ios/actions/runs/35879584789) は成功し、[Release v0.1.43-build.43.1](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.43-build.43.1) にIPAとAltStore Sourceが公開されました。実機での起動時確認は未確認です。

## 行事APIの条件付き更新（2026-09-23）

`/events` のレスポンスETagを年度別の保存結果と一緒に保持し、アプリ起動時に保存済み年度だけを `If-None-Match` 付きで確認する実装を追加しました。304は本文なしとして前回結果と取得日時を維持し、200は版・年度・日付・タグを検証してから原子的に保存します。旧保存結果にAPIのETagがない場合は通常のGETを行い、通信・検証に失敗したときは前回の正常結果を表示します。API確認後、元PDFのHEADを別のETagで確認します。Linux Swift 6.1.2 の解析・保存テスト105件、配布テスト24件、全Swiftファイルの構文解析が成功しました。APIのNodeテスト・型検査とWranglerのデプロイ準備検査も成功しました。[iOS Actions 35875344497](https://github.com/n624-dev/takupoke-ios/actions/runs/35875344497) は成功し、iPhone向けビルドは配布せず確認できました。APIの最初のプレビュービルドは `wrangler.jsonc` の `previews` ブロック不足で失敗しました。ブロックを追加した後の [API Actions 35876408245](https://github.com/n624-dev/takupoke-api/actions/runs/35876408245) と Cloudflare Builds のPRチェックは成功しました。[本番APIのActions 35877210860](https://github.com/n624-dev/takupoke-api/actions/runs/35877210860) とCloudflare Buildsも成功し、公開 `/events` は200で確認済みデータと一致、同じETagで304・本文0バイト、未提供年度で404を返しました。[iOS Actions 35877555840](https://github.com/n624-dev/takupoke-ios/actions/runs/35877555840) は成功し、[Release v0.1.42-build.42.1](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.42-build.42.1) にIPAとAltStore Sourceが公開されました。公開Sourceの版とIPAの参照先も一致しました。利用者から実機の「行事予定を更新」で「更新はありません」と表示されたとの報告がありました。起動時の自動確認、オフライン時の保存結果保持、実機の正確な版番号照合は未確認です。


[README に戻る](../README.md)

## 行事API・起動時確認・週表示の改修（2026-09-23）

学校行事の週表示元を年度別の行事APIに切り替え、確認済みのタグ規則を反映しました。旧行事PDFの解析・タグ付けコードは変更していません。前週の表示条件を学期と週の重なりで判定し、日付選択のカレンダーとスマートフォン向けのセル表示を追加しました。

起動時に、保存済み行事APIの元PDFのETagを学校サイトへHEADで確認します。現在のPDF本文を一度ストリームで確認し、APIの元PDF SHA-256と同じ応答からETagを記録しました。iOSのテスト・CIから本番URLへ通信しません。通常PDF・変更XLSX・試験・返却PDFは、選択済み原本のハッシュが変わった場合だけ再解析します。試験・返却の旧選択はブックマークがないため、再選択後から自動確認します。File Providerの読み取り失敗時は前回の解析結果を保持する実装です。

LinuxのSwift 6.1.2では、架空データの解析・保存テスト103件、配布テスト24件、Swiftの構文解析を確認しました。APIのNodeテスト・型検査とWranglerのデプロイ準備検査も成功しました。APIの[Actions 35871644753](https://github.com/n624-dev/takupoke-api/actions/runs/35871644753) は成功し、公開APIがETagを返すことを確認しました。iOSの[Actions 35871990169](https://github.com/n624-dev/takupoke-ios/actions/runs/35871990169) は iPhone 向けビルドと [Release v0.1.37-build.37.1](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.37-build.37.1) の公開まで成功しました。OneDriveの起動時アクセスと実機の画面表示は未確認です。

## SwiftUI 時間割タブ（2026-09-23）

追加実装では Astro の `docs/timetable.md` と画面コードを照合し、週末開始、学期境界、未設定クラス、固定の1年生2クラス選択、変更一覧の下書き適用、学校行事投影、留学生表示、通常時刻と試験・返却時刻の扱いを合わせました。試験・返却PDFは「ファイル」から選び、別の端末内SQLite領域に原本と解析結果を保存します。添付資料はリポジトリ外の一時領域でだけ解析し、表構造・日付・クラス・時刻の読み取りを確認し、作業用の派生ファイルを削除しました。Linux の Swift 6.1.2 で架空データの全92テスト、Python の配布テスト24件が通過し、SwiftUIの構文解析とXcodeプロジェクトへの追加登録も確認しました。SwiftUIの新規部分とPDFKitによる実機の読み取り、および今回の iOS SDK ビルドはまだ未確認です。利用者からは既存版の時間割タブが実機で表示できたと報告されています。今回の push 後は Actions を監視しません。

Astro 版のコミット `edfaf85` のクラス設定、週操作、通常／変更込み、授業詳細、変更一覧をコード上で照合しました。週グリッドと変更一覧は保存済み解析結果を読み取る構成です。前期4月1日〜9月30日、後期10月1日〜翌年3月31日の境界を明示し、学期不明の通常時間割は適用しません。変更は日付・クラス・時限で枠を置き換え、元の通常授業を詳細に保持します。学校行事の解析・タグ付け規則は変更していません。対応範囲と差異は[時間割タブの表示仕様](timetable-tab.md)に記録しました。

この Linux 環境の Swift 6.1.2 で `bash tools/test-parsing.sh` を実行し、`SchoolDateTests` と `TimetableScheduleTests` を含む83件が通過しました。日付・学期境界、週フィルター、変更時の置き換えと元授業保持を架空データで検証しました。Python の配布テスト24件も通過しました。

利用者の指定により、今回に限り push 後の Actions を監視しました。[実行35822048029](https://github.com/n624-dev/takupoke-ios/actions/runs/35822048029) は配布テストを通過しましたが、iOS ビルドで `TimetableView.changeDetail` の不透明戻り値に `return` がないため失敗しました。`return List` に修正しました。

修正後のコミット `82aa667` の[実行35822249025](https://github.com/n624-dev/takupoke-ios/actions/runs/35822249025) は配布テスト、iPhone 向けビルド、IPA と AltStore Source の照合・公開まで成功しました。[Release v0.1.28-build.28.1](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.28-build.28.1) は公開済みです。その後、利用者から時間割タブが実機で表示できたと報告されました。今回追加する学校行事・試験・返却の表示操作は未確認です。この実行の完了後に一時的な Actions 監視を終了しました。

## 配布基盤の初期実装

ローカルの Linux / Python 3.12 で以下を確認しました。

- 架空 IPA と Source の version / build・Bundle ID・サイズ・ダウンロード URL の整合。
- 不一致のメタデータ、シミュレーター向け IPA、未申告権限、署名プロファイル、余計な公開ファイルの拒否。
- ファイル改変の検出、アップロード・照合失敗時の公開防止。
- 古い版や最新の `main` ではないコミットによる配布の巻き戻り防止。
- PR からの公開処理の拒否。
- actionlint によるワークフロー静的検証、Bash 構文確認、Xcode プロジェクトの OpenStep 形式の読み取り。

iOS SDK によるコンパイルはローカルでは実施していません。テストの IPA は実行できない架空の ZIP であり、実機検証の代わりにはなりません。

## 初回 CI の失敗調査

ユーザーからの失敗報告を受け、[実行 35430150981](https://github.com/n624-dev/takupoke-ios/actions/runs/35430150981) のログを確認しました。対象コミットは `ac411d2` です。

- 配布テスト、iOS ビルド、IPA と Source の生成は成功しました。
- `Verify uploads and publish together` で、draft Release を `/releases/tags/{tag}` から取得しようとして HTTP 404 になりました。
- 認証済みの Release 一覧から対象の ID を取得し、`/releases/{release_id}` で draft と添付ファイルを確認するよう修正しました。
- タグ API が draft に対して 404 を返す条件と、対象 draft が見つからない場合の回帰テストを追加しました。
- 修正後のローカルテスト19件が通過しました。実際の失敗時の draft も ID で取得でき、CI が生成した IPA・Source・アイコン・チェックサムの検証が通りました。取得物は一時ディレクトリから削除済みで、Release 自体は変更していません。

API の取得対象は [GitHub Releases API の仕様](https://docs.github.com/en/rest/releases/releases#get-a-release-by-tag-name) に基づきます。修正後の結果は次節に記載します。

## 初回導入・実機起動の確認（2026-09-19）

修正後のActions成功と、AltStore Classicからの初回導入・実機起動を確認しました。

導入途中に `AltServer could not find this device` が表示されましたが、利用者が接続し直すことで解消しました。アプリ側の変更は行っていません。

端末モデル、iOS / AltStore / AltServer のバージョン、インストール済みの version / build は未記録です。記録更新のコミット `7d4bc34` を push し、次の版への更新を案内しました。

## 更新・データ保持の確認（2026-09-19）

上記の更新確認に対し、利用者から「メモが残っている」との報告を受けました。案内した Source 更新後も確認メモが保持されたことを記録し、①の必須の配布・更新経路を確認済みとして②へ進みます。正確な version / build の照合や Windows での編集・push は引き続き未記録です。

## 初期配布時の確認項目（2026-09-19時点）

CI はメンテナーが監視します。開発エージェントはこの実装の push 後の Actions を監視しません。

- [x] Actions の checks / release（ビルド・公開）が成功する（利用者報告）。
- [ ] Release の IPA・Source・アイコン・メタデータをダウンロードできる。
- [x] 固定 URL の Source を AltStore Classic に追加できる（案内した導入手順に対する利用者の成功報告）。
- [x] Source から初回導入し、アプリが起動する（利用者報告）。
- [ ] アプリ内と Release の version / build・コミットが一致する。
- [x] 確認メモを入力後、次の版へ Source から更新できる（案内した手順に対する利用者の成功報告）。
- [x] 更新後に確認メモが保持される（利用者報告）。
- [ ] Windows からも編集・push して同じ更新経路を使える。
- [ ] 実際の CI で公開準備が失敗した場合、前の配布が維持される。

## 資料取得の実装・検証

②として、フォルダ / 個別ファイルの選択、用途の明示的な指定、ブックマーク保存、調整された読み取り、端末内コピー、更新失敗表示を実装しました。解析はまだ実装していません。

この Linux デバイスの Swift 6.1.2 で、本体の保存処理を直接使うテストを実行しました。初回コピー中断からの復旧、保存と再読み込み、管理情報の書き込み失敗時の巻き戻し、失敗状態の記録、資料種別間の独立性、不要コピー・一時ファイルの回収、管理情報破損・不正パス・コピー欠損時に既存データを保護する動作を確認しました。配布の Python テスト19件と actionlint、Bash構文・Swift構文もローカルで確認しました。

追加した iOS コードはローカルでは SDK による型検査・ビルドを行っていませんが、次節の失敗調査で macOS CI の保存処理テスト・iOS ビルド・IPA生成の成功を確認しました。OneDrive のフォルダ選択・継続アクセス・取得失敗・中止は [資料取得の実機確認項目](materials.md#確認状況) に従って確認が必要です。公開テストに学校の実資料は使用していません。

## 資料取得版の Release 公開失敗（2026-09-19）

利用者の失敗報告を受け、コミット `fbcb9f0` の [実行 35438525503](https://github.com/n624-dev/takupoke-ios/actions/runs/35438525503) を調査しました。

- 保存処理テスト、iOS ビルド、IPA・Source 生成は成功しました。
- Release の作成・添付後、一覧から同じタグの draft を再検索する処理で `Expected exactly one matching draft release` が発生しました。調査時には該当 draft が存在しましたが、直後の一覧に現れなかった理由までは確定していません。
- 作成APIの応答に含まれる Release ID を保持し、以降の操作を直接の ID で行うよう修正しました。アップロード、添付の読み戻し、最終公開にもタグからの再検索を使用しません。
- 新規 draft が一覧に一切現れなくても公開できる条件を回帰テストに追加しました。取得先不一致、添付不足・サイズ不一致、ダウンロード失敗時に公開を止める検証などを含め、ローカルの配布テスト24件が通過しました。
- 今回の実際の draft から4添付をID経由で読み取り、IPA・Source・メタデータ・SHA-256を照合しました。Release の状態は変更せず、取得用の一時ファイルは削除しました。

IDを使う操作は [GitHub Releases API](https://docs.github.com/en/rest/releases/releases) と [Release assets API](https://docs.github.com/en/rest/releases/assets) に基づきます。修正後の公開処理はCI確認待ちです。push後の監視は引き続き利用者が行います。

## 資料選択の実機報告とWeb取得への変更（2026-09-19）

利用者から修正版への更新完了と、以下の実機結果を受けました。更新対象の正確なversion / buildは未記録です。CIの監視は行っていません。

- OneDriveはフォルダ選択画面でグレーアウトし、選択できなかった。
- 個別ファイルは一度の操作で取得できる場合と、「ファイル」で一度開いた後に取得できる場合があった。
- この時点ではOneDriveの「オフラインで利用可能」は無効。オフライン設定による効果は未検証。
- 正式なアプリ表記は「たくポケ」。画面・ホーム画面名・AltStore Source・Release名・文書を修正する。
- 学校行事PDFは利用者指定の学校公式の固定URLから取得し、毎回取得せず端末内に保持する。

選択コールバック時にアクセス権を取得し、元URLの読み取りが成功した後でブックマークを保存する順序に変更しました。OneDriveは個別選択を主な導線にし、フォルダ選択は対応サービス向けの折り畳み項目にしています。この変更で未ダウンロード資料の取得が改善するかは実機確認待ちです。失敗原因をキャッシュと断定していません。

学校行事は初回取得後にアプリ専用領域へ保持し、手動更新でETag / Last-Modifiedを使います。304では保存済みのコピー・最終取得日時を維持し、最終確認日時だけを更新します。旧版の資料情報を読み込めることもテストしています。

このデバイスのSwiftテストは架空応答で、分割受信、200の保存、条件付きGET、304の保持、更新されたPDFへの置き換え、404・HTML・空応答・サイズ超過・取得中の中止と後片付けを確認しました。通信はテスト用URLProtocolで捕捉し、架空の想定URL以外も拒否します。CIや自動テストでは学校サーバーへ通信しません。

配信情報を確認する調査としてHEADを1回だけ実施し、PDF応答とETag / Last-Modifiedを確認しました。PDF本文は取得していません。利用者から実装上必要な調査としての取得は許可され、CI・自動テストからのアクセスは行わない方針を明文化しました。

Microsoft公式資料によるオフライン機能と「ファイル」連携の確認結果・制限は [学校資料の選択・取得](materials.md#onedriveの準備) に記載しています。オフライン設定を必須条件や取得保証として扱いません。

本変更のiOSビルド・実機確認は未実施です。push後のCIの確認は利用者が行います。

## 修正版の取得・保持・継続アクセスの成功報告（2026-09-19）

利用者が更新後の案内項目について「すべて成功」と報告し、追加の継続アクセス確認にも成功と回答しました。対象の正確なversion / build、機種、iOSバージョンは未記録です。

- アプリ名が「たくポケ」と表示される。
- 通常時間割PDFと時間割変更XLSXを個別に取得できる。
- 学校行事PDFを「学校サイトから取得」で取得できる。
- アプリ終了・再起動後も3資料の保存状態が残る。
- 学校行事の「更新を確認」で最終確認日時が進み、最終取得日時は変わらない。これは画面表示の確認で、実機のHTTP応答を採取したものではない。
- 追加確認として、再起動後の「同じ資料を再取得」が成功する。PDFかXLSXを対象とした質問への成功回答であり、両形式それぞれの結果までは記録していない。

OneDriveのオフライン設定は変更せず試すよう案内しました。未ダウンロード状態そのものや、オフライン設定の有無による比較、通信断・権限失効・中止後の復旧は未確認です。学校サイトへの追加調査通信とCI監視は行っていません。

## XLSXの仕様確認と架空データの準備（2026-09-19）

ローカルの `denpa-schedule-csv` と `denpa-schedule-csv-dev` の変換コード本体が同一であることを確認しました。開発用checkoutには別内容のREADMEと追加テストがあるため、ディレクトリ全体は同一ではありません。未コミット変更はなく、開発ブランチのHEADがリモートにもあることを確認しましたが、利用者の削除条件「同一内容」を満たさないため削除していません。

[移植仕様](xlsx-specification.md) に日付、クラス展開、変更前後科目、教員、教室、備考と曖昧な入力の扱いを記録しました。既存の架空入力によるPythonテスト3件がこのデバイスで通過しました。さらに実資料を使わず作った9ケースについて、固定した参照コードから期待結果を生成し、照合コマンドで一致を確認しました。教師名・教科名には明確な架空値だけを使用しています。

これはSwift移植に向けた準備であり、SwiftのXLSX解析や実資料の解析結果比較はまだ実施していません。参照コードのCLIは実行せず、既存の出力や学校資料を変更していません。新しい比較ツールはPython標準ライブラリのみを使用します。今回の変更後も既存の配布テスト24件と差分の空白チェックが通過しました。アプリ本体とCI設定は変更していません。

## 実機確認テンプレート

個人名、メールアドレス、Apple ID、シリアル番号や UDID は記録しません。

```text
確認日:
iPhone モデル / iOS バージョン:
Windows / AltStore Classic / AltServer バージョン:
対象 Release:
初回導入: 成功 / 失敗
起動・バージョン表示: 成功 / 失敗
更新前の version / build:
更新後の version / build:
Source 経由の更新: 成功 / 失敗
個人設定の保持: 成功 / 失敗
エラー・制約（個人情報を除く）:
```


## XLSX解析のSwift実装（2026-09-19）

保存済みの時間割変更XLSXを解析する処理と結果確認画面を追加しました。元資料の取得とは別操作とし、日付に年がない場合の補完年を利用者が明示します。解析結果は元資料のSHA-256・補完年・解析バージョンとともに保持し、解析失敗や新しい資料の取得だけでは前回結果を消しません。資料が異なる場合は前回結果であると表示します。

このLinuxデバイスのSwift 6.1.2で確認した範囲は次のとおりです。

- 固定したPython参照結果9ケースを圧縮XLSXに変換し、inline strings / shared stringsの両形式で読み取る。通常7ケースは10フィールドの一致、境界2ケースは意図的な拒否を確認。
- 日付、うるう日、補完年、Excelシリアル値、空行、重複レコード、学年・クラス展開、列別名、変更前後科目、改行・全角文字の正規化を検証。ICUの `\v` がPythonと異なるため、垂直タブを明示して改行を保つよう修正。
- 破損ZIP・CRC不一致、欠落シート、不正XML、DTD、外部参照、数式、結合セル、1904年起点、不正なshared string番号、重複要素、サイズ・文字列参照展開の上限、中止を検証。
- 正常結果の再読み込み、新しい資料取得後の前回結果維持、失敗記録、保存失敗時のメモリー・ディスク両方の巻き戻し、正常な再解析による復旧を検証。
- 既存の資料保存・Web取得テスト、配布Pythonテスト24件、Swift構文、Xcodeプロジェクトの構文・ソース登録、plist、actionlint、Bash構文を確認。

解析テストは8件のXCTestメソッドに複数の架空入力を含めます。実際の教師名・教科名・学校資料は使っていません。学校サイトへの通信は行っていません。SwiftPMの依存取得とテスト用XLSXは作業用一時ディレクトリ内で完結し、終了時に削除します。

ZIPFoundation 0.9.20をコミット固定で追加し、MITライセンス表記をアプリへ同梱しました。このデバイスではzlib開発ファイルをユーザー領域に配置し、既存のランタイムを利用しました。ダウンロードしたdebは削除済みです。アプリ専用領域のファイルメタデータ利用について `C617.1` をプライバシー宣言に追加しました。

iOS SDKによる型検査・ビルド、実資料での実機解析、実機での中止・失敗後の保持は確認待ちです。CI監視は行いません。実機では [XLSX解析の確認手順](xlsx-specification.md#実機での確認手順) に従って確認してください。

なお、参照用の `denpa-schedule-csv-dev` は、追跡ファイル全体がGitHub mainと一致し未コミット変更がないことを確認したうえで、利用者の指示により削除済みです。通常側の配置済みコードは変更していません。比較データ再生成には残してある通常側のコード、または固定コミットのGitHub checkoutを使えます。

## 実資料で報告された解析エラーと警告付きプレビューの修正（2026-09-19）

利用者から、更新後の実機で見出しより前の数式を未対応として拒否したことと、同じエラーが二重に表示されたことが報告されました。提供されたXLSXをリポジトリ外で読み取り、見出し前の数式・表内の曜日数式・学年欄の文字列識別子への対応を修正しました。元資料は変更していません。

学年欄の `AI` は既存変換処理と同じ識別子として保持することを利用者に確認しました。曜日の計算結果が月日と一致する場合だけ通常の解析結果として採用します。不一致・欠落の場合は停止しますが、利用者の要望により、警告を確認して閲覧用プレビューを開けるようにしました。正常な解析結果とプレビューは別の型で扱い、プレビュー経路は保存処理を呼びません。

このLinuxデバイスで確認した範囲は次のとおりです。

- 公開用の架空データによる解析テスト12メソッドが通過。固定Python参照結果との比較は10ケースをinline / shared stringsの両形式で検証し、8ケースで全項目一致、2ケースで意図的な拒否を確認。
- 見出し前の数式とタイトル結合、月日と一致する曜日数式、欠落・不一致の曜日、補完年、主要列の数式の拒否を検証。
- プレビューで前回正常結果・直近の失敗記録・保存JSONのバイト列が変わらないこと、中止時の保持、新しい資料には以前の確認を流用できないことを検証。プレビューでも不正な日付・主要列の数式・結合セル・1904年起点を拒否。
- 解析バージョン1の正常結果と従来のエラー状態を、バージョン2でも読み込んで保持することを検証。
- 添付資料を使用する非公開の一時テストで、Swiftと固定Python参照実装の全レコード・全10項目・並び順が一致。資料、期待結果、私用テストコードは公開リポジトリやCIへ追加せず、一時ディレクトリ内の比較用出力・ビルド・依存checkoutは終了時に削除。
- 資料保存・復旧・Web取得の既存テスト、配布Pythonテスト24件、Swiftソースの構文確認、差分の空白確認が通過。学校の本番URLへの通信は行っていない。

エラー表示の重複を防ぐ条件と警告確認ダイアログを追加しました。SwiftUI画面のiOS SDKによる型検査、修正版の実機解析、警告ダイアログのキャンセル・確認・プレビュー終了の操作は確認待ちです。CIは監視しません。次の実機確認では、まず同じ資料を再解析し、自分のクラスの内容を元資料と照合してください。

## AIクラス識別子の統一

上記の数式対応版について、利用者から実機で解析できたと報告されました。続いて `1_AI` と `AI_1` が別々に表示されたため、資料の2列の記載と既存変換処理を確認しました。利用者から両者が同じクラスであり、今後の `AI_2` なども含め `AI_数字` に統一する方針が示されました。

解析バージョン3では、学年・複数クラスを展開した後にAIの識別子を統一します。`class_name` と `canonical_text` のクラス部分をそろえ、元の記載を持つ `raw_text`、行順、件数を維持します。旧版の保存結果もクラス選択・絞り込み・表示では統一しますが、再解析に成功するまでは保存内容を書き換えません。

Linux / Swift 6.1.2の解析テスト14メソッドが通過しました。追加の架空XLSXで、両表記のAI_1・AI_2、学年範囲、複数クラス、「全」の従来の対象、行の保持を確認しました。バージョン1・2の結果では、同じ表示名で両方の行を選べることと、保存JSONのバイト列・失敗記録が変わらないことを確認しました。固定Pythonの架空比較データ10ケースも照合し、意図的なAI表記の差分だけを明示した対応表で検証しています。

SwiftUIソースの構文と差分の空白を確認しました。この追加修正のiOS SDKによるビルド・実機での表示確認は未実施です。CI監視や学校の本番URLへの通信は行いません。実機では更新後にクラス選択が `AI_1` / `AI_2` にまとまることを確認し、保存済みXLSXを再解析してください。

## PDF記載名と正式名称の保持

PDF解析の準備として、利用者から同時刻に並記された授業と教室の空欄の意味を確認し、[PDF解析の仕様確認](pdf-specification.md) に記録しました。略称の変換前に授業を分け、空欄を保持する方針です。

続いて、利用者の指定により `takupoke-astro` のコミット `edfaf85bdc3b66e9bd19b5a8ec6f365a1a742a8a` を読み取り、一覧では短い名称、詳細では正式名称を優先する実装を確認しました。参照用の一時クローンは削除済みです。学校の本番URLへの通信は行っていません。

科目・教員・教室の記載名と正式名称を別々に保持する `TimetableLessonNames` を追加しました。正式名称がなければ詳細でも記載名を使い、保存する原表記は一覧向けの整形で書き換えません。所在地・階数を含む正式名称も保持します。

Linux / Swift 6.1.2で、架空データの名称テスト3件と既存解析テスト14件、合計17件が通過しました。両方の名称のJSON往復、正式名称が一部または全部ない場合、複数の授業間で空欄の教室・教員を混同しないことを確認しています。テスト用のビルド・依存checkout・一時出力は終了時に削除しました。

この型はiOSターゲットとSwift Packageに登録していますが、PDF読み取り、実際の対応表による変換、資料保存領域、SwiftUI画面との接続は未実装です。CIは監視しません。

コミット `202195f` のpush後、利用者から成功報告があり、続いて以下の2点について実機で問題がないと報告されました。

- アプリが起動し、ホームのコミットが `202195f` になっている。
- 保存済みの資料と、前回のXLSX解析結果が引き続き表示される。

この報告により、当該更新の実機起動・対象コミット・既存データの保持を確認済みとします。PDF解析、記載名と正式名称の画面上の使い分け、Liquid Glassの表示はまだ実装・実機確認の対象になっていません。

## PDF解析・結果確認画面（2026-09-20）

通常時間割と学校行事を保存済みPDFから解析する処理を追加しました。PDFKitで文字位置、Core Graphicsで罫線・矢印を読み取り、共通のSwift処理へ渡します。結果は資料のdigest・解析日時・バージョンとともに保存し、解析失敗・保存失敗・新資料の取得だけでは前回正常結果を消しません。

Linux / Swift 6.1.2で確認した範囲は以下のとおりです。

- 架空データのSwiftテスト23件が通過。うちPDFの6件で、結合セルの時限展開、並記授業と空欄、共通・詫間の抽出、年度境界、期間表記と月をまたぐ矢印、曖昧な対応の停止、旧結果保持と保存失敗の巻き戻しを検証。
- 既存の資料保存・復旧・Web取得テストが通過。配布Pythonテスト24件、Swift構文、Xcodeプロジェクトの構文・ソース登録、actionlint、Bash構文、差分の空白を確認。
- 提供された前期PDFを非公開で位置情報へ変換し、同じSwift解析処理で601件を取得。正解CSVとクラス・曜日・時限・科目・教員が全件一致（比較時は空白・Unicode互換表記を正規化）。教室は593件が同様に一致し、8件は確認済みの略称・正式名の違い。今回の出力では略称を保持するため、その8件を自動で正式名に置換していない。適用開始日・終了日や参照CSVの加工注記は一致対象に含めない。
- 後期PDFも同じ処理で579件を取得。後期用の正解CSVはないため、全項目の正解照合済みとは扱わない。
- 開発調査で一度取得した学校行事PDFを再利用し、共通・詫間の153項目を取得。参照CSVの直接抽出分81件のうち79件は同日の抽出内容に含まれることを確認。残る2件は現在のPDFでは高松欄にあるため、利用者の確認により詫間の予定には含めない。参照CSVが含む休業の平日展開など54件は今回の出力と別の処理であり、135件との単純な総数一致は検証基準にしない。
- 文字による終了日、月をまたぐ休業の矢印、両者の整合を検証。矢印は先端の日を含む期間として扱うことを利用者に確認済み。行事の分類・日別の休講展開・時間割への反映は未実装。

実資料・対応表・抽出した位置情報・私用の比較用コードは公開リポジトリ・CIに含めていません。公開テストは独立に作成した架空の図形と名称を使います。CI・自動テストは学校サイトにアクセスしません。 調査用の一時ディレクトリ（取得したPDF、抽出結果、比較用コード、読取ライブラリ、ビルド出力）は削除済みです。利用者の元資料と参照ZIPは保持しています。

このLinux環境ではPDFKitそのものは動かせません。macOS向けに、架空PDFを生成してPDFKitの文字・罫線・回転・矢印を検証する2件を追加しましたが、こちらは未実行です。非公開のLinux比較には別のPDF読取ライブラリで取得した座標を用いており、PDFKit経路の検証完了を意味しません。

新規の結果確認画面は標準ナビゲーションとLiquid Glassの解析ボタンを使用します。GitHub公式runner一覧でXcode 26.3の搭載を確認し、Actionsの `DEVELOPER_DIR` を更新しました。iOSビルド・実機のPDF解析・Liquid Glass・中止・失敗後の保持は確認待ちです。CIは監視しません。次の実機確認は [PDFの確認手順](pdf-specification.md#実機での確認手順) に従ってください。

正式名称の対応表は別サービスのOIDC・Worker・非公開R2から配信する方針となりました。配信URL・client登録・ZIP/schemaは未決定で、今回のアプリへ仮設定や対応表は組み込んでいません。

## 実機PDF解析の書式判定エラーへの対応（2026-09-20）

利用者から、通常時間割・学校行事の両方で「1ページ目：未対応のPDF書式」のエラーが出ると報告されました。従来のエラー文は文字インデックスの対応、年度、時限、罫線などの複数の失敗箇所で共通のため、この報告だけで原因を一か所に確定することはできません。LinuxではPDFKitを動かせず、実機の障害を再現済みとは扱いません。

文字列と `characterBounds(at:)` の別々の取得をやめ、同じUTF-16文字範囲の `PDFSelection` から文字・位置を取得する方式へ変更しました。選択された文字との一致と有効な座標を確認し、見える文字を読み飛ばさず停止します。ページ回転の変換と、年度・表構造の検証条件は維持しています。原因候補への修正であり、実機で解消したかは再確認が必要です。

年度見出し・時限見出し・表の罫線などの確認箇所を、本文を含まない固定ラベルとコードでエラーへ付与します。ページ番号を付け直す処理でも確認箇所を失わず保存し、旧版のエラーも引き続き読み込めます。解析バージョンは2とし、バージョン1の正常結果は新版の再解析成功まで保持します。

- LinuxのSwiftテスト25件が通過。確認箇所・ページ番号の伝達、旧エラーの読み込み、旧解析結果の再読み込みと失敗時の保持・新版への切り替えを検証しました。
- 既存の資料保存・復旧・架空HTTP応答のテスト、Swiftソースの構文、差分の空白確認が通過しました。
- macOS向けに、独立した架空PDFの空白・改行をまたぐ文字位置と0/90/180/270度の回転を検証するテストを追加しました。既存の2件と合わせたPDFKitテスト3件は、このLinux環境では実行できません。iOSビルド・修正版の実機解析も確認待ちです。
- 元の添付PDFの回転・見出し位置・描画形式を非公開で確認しました。元資料は変更せず、学校サイトの再取得やCIからの本番通信は行っていません。調査用のライブラリ・モジュールキャッシュを含む専用の一時ディレクトリは削除済みです。

更新後は、両方の保存済みPDFで「解析」を押してください。再取得は不要です。再発時は新しい「確認箇所」とコードを報告してもらい、実資料の本文や個人情報を公開せず次の調査に使います。CIの監視は行いません。


## 解析完了後の文字順の誤りと行事分類（2026-09-20）

利用者から、前回修正後に実機でPDF解析が完了したと報告されましたが、続いて通常時間割の名称と行事本文に文字順の誤りがあると報告されました。「解析が完了すること」と「結果が正確であること」は分けて扱い、実資料の正確性を確認済みとはしません。

従来のセル本文は、文字の中心Y座標の差が2ポイント以内なら同じ行とし、中心X座標で文字を並べ直していました。この方法では小さい文字・英数字・重なる選択矩形による順序の変化や、近接した別行の混合が起こります。解析バージョン3ではPDFKitが返す行とUTF-16の文字範囲を保存し、行を分離したまま上から下へ配置し、行内は文字範囲の順序を使います。行・範囲が欠けたり重なったりする場合は推測せず停止します。旧版の保存結果は削除せず、文字順の誤りが含まれる可能性と再解析の必要性を画面に表示します。

- Linuxの架空Swiftテスト29件が通過。近接した複数行、同じ中心位置・異なる高さの文字、本文と異なる描画順、行・文字順の欠落や重複、行事タグ、未判定・分類競合、旧データの読み込みを確認しました。既存の保存・復旧・架空HTTP応答テスト、Swift構文、差分の空白も通過しました。
- 公開するPDFKitテストは、件数だけでなく架空の科目・教員・教室の値と文字順のメタデータも照合するよう強化しました。LinuxではPDFKitテストを実行できず、iOSビルドと今回修正の実機確認は未実施です。
- 非公開の比較では、別ライブラリの行・文字位置を共通Swift処理へ渡し、前期601件のクラス・曜日・時限・科目・教員が正解CSVと一致しました（空白・Unicode互換表記は正規化）。対象クラスの38件も一致しています。後期579件、学校行事153件を取得し、報告された2日付の行事はそれぞれ2行を保持、曜日振替の指定も独立した行として取得しました。この比較はPDFKit経路の実機検証の代わりにはなりません。
- 学校行事PDFは今回の開発調査のため手動で1回取得し、再利用しました。CI・自動テストから学校サイトには通信していません。実資料・抽出結果・私用比較コードは公開リポジトリに含めません。

参照ZIPと、既存Web版 `takupoke-astro` のコミット `edfaf85bdc3b66e9bd19b5a8ec6f365a1a742a8a`、ローカルの既存API仕様を参照しました。CSVの分類は授業なし91件・曜日振替7件・行事37件で、補講日が複数分類にあるため、そのままタイトルから再現できる分類規則とは扱いません。

利用者の確認に基づき、休業・祝日を「授業なし」、曜日授業指定を「曜日振替」、補講日を独立タグにし、指定された校内行事と未判定の行事も区別します。補講日は統合時に基本時間割を使わず、時間割変更の授業だけを扱う方針です。今回はタグの保存・表示までで、時間割統合は未実装です。体育祭・体育大会・文化祭と準備日を校内行事に含めることも利用者に確認済みです。分類の詳細は [PDF仕様](pdf-specification.md#行事タグと統合時の扱い) に記載しています。

更新後は両PDFを再解析し、通常時間割の科目・教員・教室、改行を含む行事本文、各タグを元PDFと照合してください。保存済みPDFの再ダウンロードは不要です。CIは監視しません。

調査用の一時クローン、取得した学校行事PDF、抽出結果、比較用コード、ライブラリ、ビルドとモジュールキャッシュは削除済みです。元の添付資料と参照ZIPは保持しています。

## 通常時間割の対応付けエラーと行断片への対応（2026-09-20）

利用者から、学校行事は解析できた一方、通常時間割では「1ページ目：表の内容を一意に読み取れません」と報告されました。学校行事の本文・タグの正確性まで確認済みとは扱いません。従来の共通エラー文では通常時間割の停止箇所を特定できず、今回の実機エラーの原因は未確定です。

通常時間割の同じ行が複数の文字列断片として渡される架空の例を追加し、従来の処理では行数が増えて停止することを確認しました。解析バージョン4では、上端・下端が一致し、横に重ならない断片だけを行単位で結合します。断片内の文字順は維持し、近接する別行や重なる文字列を無条件に結合しません。学校行事の行分け・分類・期間の処理は変更していません。

通常時間割のクラス・学年・授業欄・並記授業ごとの確認箇所を追加しました。授業欄で停止した場合は、上から何番目のクラスか、曜日・時限、取得できた行数も表示します。診断には資料本文・科目名・教員名を含めません。前回正常結果は再解析成功まで保持します。

- Linux / Swift 6.1.2の架空データによる解析テスト32件が通過。行断片の結合、重なりの拒否、近接した別行の保持、学校行事側の処理が変わらないこと、診断位置と保存形式を確認しました。
- 既存の資料保存・復旧・架空HTTP応答テスト、Swift構文、差分の空白確認が通過しました。
- 今回は実資料の追加取得や正解CSVとの再比較を行っていません。学校サイトへの通信、実資料・実名の公開テストへの追加も行っていません。テスト用の一時ビルド・依存checkout・出力は終了時に削除しました。
- LinuxではPDFKitを実行できないため、実際のiOSでの解消は未確認です。原因候補への修正と診断の追加として扱い、CIは監視しません。

更新後は保存済みの通常時間割PDFで再度「解析」を実行してください。再取得は不要です。停止した場合は、新しい「確認箇所」のP番号と「対象」の位置・行数を調査に使います。

## P17の再発と通常時間割の改行表示（2026-09-20）

通常時間割でP17が再発し、停止位置がクラス行・曜日・時限まで報告されました。行数を表示する段階より前に止まっているため、文字列断片の重なりまたは行への対応判定が対象です。実資料の当該位置を非公開で確認しましたが、LinuxでPDFKitの選択矩形は再現できず、実機の根本原因は断定していません。

バージョン4は同じ高さの断片でも横方向に重なると拒否していました。通常時間割の解析バージョン5では、断片の左右の端と境界文字の端が左から右へ進み、UTF-16の読み順も一致する場合に限り、境界の重なりを許容します。包含・同位置・読み順の逆転は引き続き拒否します。文字列の位置・読み順の問題をP20、複数の行への対応候補をP21として区別します。

利用者の指定により、通常時間割の一覧・詳細ではPDF由来の改行を表示時に除きます。保存済みの科目・教員・教室・元のセル本文は変更しません。画面幅による折り返しは維持します。

- Linux / Swift 6.1.2の架空データによる解析テスト34件が通過。境界が重なる行断片の結合、読み順の逆転の拒否、近接した別行の保持、表示用の改行除去と原表記の保存を検証しました。
- 資料保存・復旧・架空HTTP応答のテスト、Swift構文、差分の空白確認が通過しました。
- 別ライブラリから得た位置情報を共通Swift処理へ渡し、前期601件のクラス・曜日・時限・科目・教員が正解CSVと一致することを確認しました（空白・Unicode互換表記と曜日形式を正規化）。後期は579件を取得しました。これらはPDFKit・iOS経路の確認ではありません。
- 実機での解消と表示は確認待ちです。CIは監視しません。

途中で学校行事の追加タグと候補一覧の依頼を受け、開発調査として学校PDFを手動で1回取得しました。その後、利用者が別途API化を検討し、今後の指定まで学校行事を変更しない方針になったため、追加タグ・集中講義の再分類・行事の改行表示変更は取り消しました。既存の分類・抽出・休業期間の処理に差分がないことを確認しました。学校行事の解析バージョンは4のままとし、通常時間割だけの修正で学校行事に再解析を求めないようにしています。

今回の実資料・抽出結果・比較用コードは公開リポジトリに含めていません。CI・自動テストから学校サイトへの通信もありません。調査用の一時ディレクトリ、取得したPDF、ライブラリ、ビルド・モジュールキャッシュは削除済みです。元の添付資料と参照ZIPは保持しています。

## P20再発時の本文なし診断（2026-09-20）

利用者から、同じ通常時間割セルでP20が再発したと報告されました。前回の境界判定の修正では解消していません。Linuxの別ライブラリによる正解比較が通っても、PDFKitの文字列断片・選択矩形の問題を再現したことにはならないため、今回の変更では判定条件を緩和していません。

P20・P21の失敗時に、当該セルの本文を含まない位置・読み順の情報を保存し、画面の「診断情報をコピー」で取り出せるようにしました。文字列を持たない専用の型を使い、位置はセル内の相対座標、行番号・読み順はセル内の連番へ変換します。最大256文字分に制限し、総文字数も保存します。ページ・セル位置・エラー種別を合わせることで、本文なしの仮の記号で同じ判定を検証できます。

- Linux / Swift 6.1.2の架空データによる解析テスト36件が通過。本文・ファイル名・digest・ページ全体の文字オフセットを含まないこと、公開するJSONのキー、位置情報によるP20の再現、件数制限、旧エラーの読み込み、診断の保存・再読み込み、正常結果の保持を確認しました。
- 資料保存・復旧・架空HTTP応答のテスト、Swift構文、差分の空白確認が通過しました。テストが所有するビルド・依存checkout・一時ファイルは終了時に削除しました。
- 学校資料の追加取得・学校サイトへの通信・実資料の新しい公開テストへの追加は行っていません。学校行事の解析・タグ・表示、および両PDFの解析バージョンは維持しています。
- コピー操作はiOS 26以降で標準Liquid Glass、旧OSでは標準ボタンを使用します。iOSのビルド・実機でのコピー操作は未確認です。CIは監視しません。

P20の原因特定と解消は実機の診断情報を受け取ってから継続します。更新後、保存済みの通常時間割を再解析し、エラーの下の「診断情報をコピー」で取得した内容を非公開の開発相談へ送ってもらう必要があります。

## 実機診断によるP20の再現と文字位置取得の修正（2026-09-20）

利用者から通常時間割の本文なし診断を受け取り、文字を仮の記号に置き換えた非公開の再現処理でP20が発生することを確認しました。診断にはセル幅を超える文字の矩形があり、別の文字列の範囲を包含していました。従来は `PDFSelection.bounds(for:)` の選択矩形を文字の位置として使っていたため、過大な矩形の中心がセル内に入ると、その文字列を当該セルに取り込む構造になっていました。実機の選択矩形に問題があることは確認できましたが、修正後のPDFKit実行はまだ確認していません。

通常時間割の解析バージョン6では `PDFPage.characterBounds(at:)` で同じUTF-16範囲の文字単位の矩形を取得します。ページ文字列と選択文字列の一致、ネイティブの行と読み順、ページ回転の処理は維持します。合成文字は範囲内の矩形をまとめ、空・無効・無限の矩形や範囲外アクセスは拒否します。セルの境界や包含・逆順の判定条件は緩和していません。学校行事は従来の選択矩形を使う経路と解析バージョン4を維持します。

- Linux / Swift 6.1.2の架空データによる解析テスト38件が通過。独立した架空の隣接セルで、過大な選択矩形によるP20と、文字単位の矩形で正しい科目・教員・教室が取得できることを検証しました。UTF-16合成文字の範囲、無効な範囲・矩形の拒否も確認しています。
- 既存の資料保存・復旧・架空HTTP応答のテスト、Swift構文、差分の空白確認が通過しました。
- macOS向けの架空PDFテストは通常時間割と学校行事の両経路で空白・改行・0/90/180/270度の回転を検証するよう更新しました。LinuxではPDFKitを実行できないため、これらのネイティブテスト・iOSビルド・実資料の修正後の解析は未確認です。CIは監視しません。
- 実機診断を使った再現処理・入力・出力は公開リポジトリやCIに含めず、専用の一時ディレクトリから削除しました。学校PDFの取得や学校サイトへの通信は行っていません。公開テストは実機診断の座標や実資料の文字列を流用していません。

更新後、保存済みの通常時間割PDFを再解析し、科目・教員・教室も元PDFと照合してください。再取得は不要です。再発時は更新後の診断を取得し、解析バージョン6の文字位置を調査します。

## 通常時間割の全文診断コピー（P01の追加調査）

文字単位の矩形へ切り替えた版で、実機から「文字と位置の対応（P01）」が報告されました。利用者の指定に基づき、本文を含む全読み取り結果の手動コピーを追加しました。解析規則・通常時間割バージョン6・学校行事バージョン4は変更していません。P01の原因と実機での解消は未確認です。

- Linux / Swift 6.1.2の解析テスト41件が通過しました。P01を含む停止箇所の履歴、無効な座標、履歴の上限、旧データとの互換性、前回正常データの保持、全文のZIP圧縮・展開後の一致を架空データで検証しました。
- 資料の保存・復旧と架空HTTP応答のテストが通過しました。Swift構文と差分の空白確認も通過しました。
- macOS向けに架空PDFの全ページ・全文・空白・罫線と中止時の診断を確認するテストを追加しました。PDFKit専用テストは計4件です。Linuxでは実行できず、iOSビルド・実機のコピー操作・全文診断の処理時間は未確認です。CIは監視しません。
- 実資料や実機の診断内容は公開テストへ追加していません。学校サイトへの通信は行っていません。テスト用の一時ディレクトリは処理終了時に削除しました。

更新後、保存済みの通常時間割PDFを再解析してください。処理が終わったら「読み取り結果をすべてコピー」を押し、`TAKUPOKE-PDF-FULL-ZIP-1` の行を含む全文を非公開の開発相談へ貼り付けます。本文・教員名などが含まれます。アプリを終了すると全文診断は消えるため、再度コピーするには再解析します。上限や中止による省略は診断内の `incomplete` に記録されます。学校行事は再取得・再解析する必要はありません。

## 全文診断追加後のmacOSコンパイルエラー修正

[失敗したActions実行](https://github.com/n624-dev/takupoke-ios/actions/runs/35484499497)のログを確認しました。`02383a4` はIPAのビルド前に行う保存処理テストのコンパイルで停止しており、この変更のIPAは公開されていません。

`PDFDiagnostics.swift` でCoreGraphicsを読み込んでいなかったため、macOSではCGRectの `isNull`・`isInfinite`・`isEmpty` を使用できませんでした。また `map(Double.init)` の変換候補が一意に決まりませんでした。CoreGraphicsを利用できる環境では明示的にimportし、変換を `[Double]` 型と `Double($0)` で指定しました。診断の内容・解析規則は変更していません。

修正後、Linux / Swift 6.1.2の解析テスト41件、資料保存・復旧・架空HTTP応答のテスト、Swift構文・差分の空白確認が通過しました。テストの一時ファイルは削除済みです。macOSでの再ビルドとiPhoneでの動作は未確認で、push後のCI監視は行いません。


## 描画命令による通常時間割の文字位置取得（2026-09-20）

提供された全文診断をリポジトリ外で読み取りました。PDFKitの全文に挿入された改行と文字位置インデックスが対応せず、インデックスの差だけを補正しても、選択矩形・文字矩形にセルをまたぐ範囲が残りました。このため、通常時間割バージョン7ではCore Graphicsの描画命令から文字の位置を計算します。学校行事はバージョン4の経路を維持します。

- Linux / Swift 6.1.2で、PDFからローカルに取得したフォント情報・描画命令を本番と同じ文字位置計算へ渡しました。罫線の取得は別ライブラリを使用しています。前期601件、後期579件を解析できました。後期は、描画命令から得た文字と提供されたPDFKitの全文診断の文字の種類・個数が一致しました。
- 前期の正解CSVと、クラス・曜日・時限・科目・教員が全件一致しました（空白・Unicode互換表記・曜日形式を正規化）。教室は593件が一致し、8件に表記差が残ります。前回も記録した略称・正式名の差を含み、自動変換は追加していません。後期の正解CSVはないため、全項目の正解照合済みとは扱いません。
- 架空データの解析テスト49件が通過しました。追加8件は文字対応表、サロゲートペア、文字間隔、TJの移動、行送り、描画行列、保存・復元、本文の欠落・重複・変更、中止、不正な状態の拒否を検証します。
- macOS用に、独立して作成したPDFのフォントリソース・TJからPDFKitReaderまでの接続と、文字対応表の欠落・置換文字・外部描画の拒否を確認する2件を追加しました。PDFKit専用テストは合計6件で、Linuxでは実行していません。
- 保存・復旧・架空HTTP応答のテスト、全Swiftファイルの構文確認が通過しました。Appleの宣言を確認し、Core Graphicsの非Optional戻り値の取り扱いも修正しました。ただしmacOSでの型検査、iOSビルド、iPhone上の解析と表示は未確認です。CIの監視は行いません。
- 診断データ・実資料・派生データをリモートへ送らず、公開するコード・テストに含めていません。学校サイトへの通信も行っていません。調査用の一時ファイルは削除済みです。元資料は保持しています。

次の実機確認は、アプリ更新後に保存済みの通常時間割を再解析し、元PDFと照合することです。正常なら全文診断の再送は不要です。

## 描画命令対応後のiOSコンパイルエラー修正（2026-09-20）

利用者の失敗報告を受け、[失敗済みのActions実行](https://github.com/n624-dev/takupoke-ios/actions/runs/35505056621)を確認しました。`f220acd` は `PDFTextGeometry.swift` の透明度検証で、`guard` の2つ目の条件に `try` がなく、iOSビルドが停止しました。この実行のIPAは公開されていません。

`ca` と `CA` は別々の条件式なので、それぞれに `try` を指定しました。受け入れるPDFの条件と解析バージョンは変更していません。Linux / Swift 6.1.2で実コードの条件式を取り出し、型を合わせた検証用関数による最小例で修正前の同じコンパイルエラーと、修正後の型検査成功を確認しました。Core Graphics部分全体の型検査を代替するものではありません。iOSでの再ビルドと実機動作は未確認で、push後のCI監視は行いません。診断データ・実資料は使用・送信していません。

修正後の架空データによる解析テスト49件と差分の空白確認が通過しました。検証用の一時ファイルは削除済みです。

## SQLite保存基盤・移行候補の検証（2026-09-20）

GRDB 7.11.1をコミット固定で追加し、Linux / Swift 6.1.2 / SQLite 3.45.1で検証しました。診断データや実資料は使用・送信せず、独立した架空データだけを使っています。

- `tools/test-parsing.sh`：62件通過。うちDB・移行の新規テスト13件。
- 旧JSONの内容・原本コピーの一致、同一枠の並記授業、適用範囲の未確認状態、取得・解析失敗の保持を確認。
- 旧解析と現原本のハッシュが異なる場合、旧解析をファイルなしの来歴へ結び、現原本へ付け替えないことを確認。
- コピー後・登録後・再読込後の例外で、所有候補だけを片付け、旧JSONと別処理のファイルを保持。DB登録中の例外では全体をロールバックし、再試行可能。
- 読めないJSON、欠損ファイル、パス逸脱・シンボリックリンク、領域重複、移行準備中の元データ変更を拒否。
- 存在しないDBの暗黙作成・将来スキーマへの上書きを拒否。資料種別付き外部キー、不変行、参照中原本の削除拒否を確認。
- 解析器版・入力条件を含む一意制約、移行検証での複数解析の拒否、授業行の欠落・索引列と保存内容の不一致検出を確認。
- `tools/test-materials.sh`：既存保存・復旧と架空HTTP応答による通信テスト通過。
- `python3 -B -m unittest discover -s tests -v`：配布テスト24件通過。公開操作はモックであり、実際のRelease作成ではありません。
- XcodeプロジェクトのOpenStep構文、依存リビジョンの一致、`git diff --check` 通過。

候補作成はまだアプリから呼びません。現在の保存先はJSONのままです。保存先切替・採用版・通常のDB更新・回収は未実装。ハッシュ再計算、原本欠損を含む切替条件、強制終了からの再開、ロック・容量不足・iOSファイル保護は今後の検証対象です。例外注入を電源断・プロセス強制終了の検証として扱いません。

iOS SDKによるビルド、CI、Windows、実機は未確認です。push後のCI監視は行いません。

## SQLite基盤追加後の利用者確認と方針変更（2026-09-20）

SQLite基盤追加（`5a6287c`）後、案内したCI成功・保存済み資料と解析結果の保持・PDF／Excelの解析と表示について、利用者から「全て成功」と報告されました。正確な実機OS・version / buildやCI実行番号は未記録です。アプリはJSON保存のままであり、DB切替やDBの実機保存を確認したものではありません。

続いて、開発版ではデータ移行は当面不要で、保存し直す処理でよいとの指定を受けました。設計書・開発方針・ロードマップ・READMEを更新し、旧JSON移行の接続・追加開発を必須作業から外しました。この変更は文書のみで、アプリの保存処理や端末データを変更していません。

## SQLiteによる通常保存・再読み込みへの切替（2026-09-20）

アプリの保存先を新しい `SchoolMaterialsSQLite` ディレクトリに切り替えました。旧JSONは取り込まず、資料を再取得・再解析します。新規作成は専用の準備ディレクトリで初期化・再読込を検証してから配置し、既存DBの欠損・破損・非対応スキーマを空DBで上書きしません。資料取得、変更確認、解析結果、失敗記録は同じDBのトランザクションで保存します。

- Linux / Swift 6.1.2で `tools/test-parsing.sh` の76件が通過。DBテストは27件で、通常保存の追加14件を含みます。
- 全資料種別の保存・再読込、レコード順序、再解析と入力条件変更、304時の更新確認情報、同一内容の再取得と解析元の対応を確認しました。
- 保存中の例外によるロールバック、メモリとDBの一致、失敗後の再試行、別接続の古い状態からの上書き拒否、授業行破損時の読み書き拒否を確認しました。
- 解析失敗時に前回正常結果とその原本を保持。成功後も開いているPDFを保護するため不要ファイルは次回起動時に回収します。現原本と正常解析が参照する原本は回収対象外です。
- 初期化中断後の専用ディレクトリ回収、再起動時の不要ファイル回収、旧JSONを読み込まない切替、欠損・破損DBと欠損原本の拒否、二重オープンが処理中ファイルを回収しないことを確認しました。排他ロックの実行検証はLinuxのみです。
- `tools/test-materials.sh` の既存保存・復旧・架空HTTP応答テストと、Python配布テスト24件が通過。配布操作はモックで、Releaseの実公開ではありません。
- Xcodeプロジェクトの構文、Swift構文、差分の空白確認が通過しました。公開テストには独立した架空データのみを使用し、診断データ・実資料の使用やリモート送信、学校サイトへの通信は行っていません。

iOSビルド、今回のCI、Windows、実機は未確認です。ファイル保護・バックアップ除外は実装しましたが、iOSでのロック中の挙動、容量不足、強制終了からの復旧は未検証です。例外注入をプロセス強制終了の検証として扱いません。採用版・適用期間・完成時間割の統合は今回の保存先切替に含みません。push後のCI監視は行いません。

更新後の実機では、通常時間割PDFと変更XLSXを選択し直し、学校行事PDFを手動取得して解析してください。その後、アプリを終了して開き直し、資料・解析結果が保持されることと、資料の更新・再解析が成功することを確認します。旧JSON側の保存データは削除しません。

## 通常時間割の教室名にある重複濁点の限定補正（2026-09-23）

利用者からSQLite切替後の案内した確認について「全て成功」と報告がありました。一方、通常時間割の一部教室名に重複した濁点が見つかりました。提供された非公開診断と元PDFをローカルで照合すると、PDFの文字対応表で当該文字コードが半角濁点に対応し、描画命令でそのコードが連続していました。抽出器が重複を作ったものではありませんでした。

利用者の指定に従い、通常時間割の解析バージョン8では、並記授業を分割した後の教室名に限り、半角カナの直後で同じ半角濁点・半濁点が連続するときだけ重複分を1つにまとめます。科目・教員、異なる記号の並び、半角カナから離れた記号は変更せず、元セル本文 `sourceText` は補正前の文字を保持します。学校行事の解析バージョン4は維持します。保存済みの旧解析結果は書き換えず、保存済みPDFの再解析で新しい教室名を取得します。

独立して作成した架空の時間割で、教室名だけの補正、科目・教員と `sourceText` の保持、連続3個・半濁点・適用外の境界を確認しました。Linux / Swift 6.1.2の解析テスト77件が通過しました。PDFKitを使うiOSでのバージョン8の動作はまだ未確認です。非公開診断・元資料・その派生データは公開リポジトリやCIへ含めていません。

## 設定タブへの資料取得集約と試験PDFの全文診断（2026-09-23）

利用者から試験・試験返却PDFの実機解析失敗が報告されました。原因はまだ確定していません。「設定」→「ファイル選択」に通常時間割・変更・学校行事・試験・返却の取得操作をまとめ、試験・返却には解析失敗後も使える「読み取り結果をすべてコピー」を追加しました。全文、文字・行の位置、罫線、解析段階と失敗箇所を資料種別付きで圧縮してコピーします。最新の診断だけをメモリに置き、利用者の手動操作でクリップボードへ渡します。

Linux / Swift 6.1.2の解析テスト93件と、Pythonの配布テスト24件が通過しました。新しい架空データのテストでは、試験・返却の両種別について、ZIP診断から全文・位置情報・失敗箇所を復元できることを確認しました。変更したSwiftファイルの構文確認と差分の空白確認も通過しました。iOS SDKによる今回のビルド、設定タブとコピー操作の実機確認、PDFKitによる診断内容の確認は未実施です。Actionsの監視は行っていません。学校の実資料・診断内容はテストやリポジトリへ追加していません。

## 試験・返却PDFの選択保持と全資料の自動解析（2026-09-23）

利用者から、試験・返却PDFを選んでも「未選択」のままになる実機結果と、非公開の全文診断を受けました。両診断ではファイルのコピーとPDFKitによる全文取得は成功し、通常時間割用の描画命令リーダーが文字位置の段階で停止していました。提供資料に、そのリーダーが拒否するタグ・クリッピング命令があることをローカルで確認しました。診断内のPDFKit文字選択・位置・罫線を既存の試験解析器へ渡す非公開の一時検証では、両資料とも授業枠を解析できました。実資料や派生した検証用ファイルは公開物へ入れず、一時領域から削除しました。

試験・返却にはPDFKitの文字選択を検証する読み取り経路を使い、選択した原本を解析前に保存するよう変更しました。解析失敗時も選択状態と前回の正常結果を保持し、専用の結果画面から再解析・元PDFの確認・全文診断のコピーができます。通常時間割PDF、変更XLSX、学校行事PDFも取得・再取得の直後に自動解析します。年なしの変更日は、利用者が指定した学校年度、または操作日の日本時間の学校年度を使い、1〜3月を翌暦年に変換します。変更解析のバージョンを4へ上げ、旧正常結果は再解析まで保持します。学校行事の解析・タグ付け規則は変更していません。

Linux / Swift 6.1.2の公開用架空データテスト96件が通過しました。選択した試験資料と解析失敗の再起動後の保持、前回正常結果の保護、成功後の古い原本の回収、旧保存形式の読み込み、学校年度境界と1〜3月の変換を確認しました。全Swiftファイルの構文確認と差分の空白確認も通過しました。iOS SDKビルド、修正版の実機解析と画面操作、Windowsでの確認は未実施です。Actionsは監視していません。

## 補助テストのコンパイル指定修正（2026-09-23）

利用者からの確認依頼で、コミット `5244ad5` のActions実行が失敗していたことを確認しました。iOSビルドに入る前の `tools/test-materials.sh` で、新たに `SchoolDate` を参照する `ChangeNormalizer.swift` をコンパイルしながら `SchoolDate.swift` を含めていなかったのが原因です。補助テストのソース一覧に追加し、Linux / Swift 6.1.2で同スクリプトの資料保存・Web PDF検査が通過しました。iOS SDKビルドと実機の確認は引き続き未実施です。

## Actions確認方針の変更（2026-09-23）

修正コミット `0eb5b30` の[Actions実行](https://github.com/n624-dev/takupoke-ios/actions/runs/35863421726)は成功しました。利用者の指定により、コード変更を含むpush後は該当コミットのActionsを完了まで確認し、失敗時は修正後の実行も確認します。文書修正だけのpushは監視しません。過去の各記録にある「監視しない」は当時の運用を記録したものです。iOS実機での動作確認は別に扱います。

## 試験・返却の授業詳細と選択設定の保持（2026-09-23）

方針更新コミット `8df4e0f` の[Actions実行](https://github.com/n624-dev/takupoke-ios/actions/runs/35863962237)は、配布用テスト、iOSビルド、IPAとAltStore Sourceの公開まで成功しました。利用者から、試験・返却の解析結果で科目・教員・教室のラベルが見えないことと、更新後にクラス選択が外れる可能性を報告されました。

試験・返却の解析結果詳細と週グリッドの授業詳細へ科目・教員・教室のラベルを追加し、解析結果一覧にも教員・教室を表示しました。PDFの1〜3行目をその順に対応させる規則は利用者に確認済みです。元のセルの行分けも詳細で確認できます。架空PDFの3行セルを使う解析テストを追加し、Linux / Swift 6.1.2の全97件が通過しました。

クラス選択が消える経路は、時間割画面の表示時と資料の読み込みで候補が一時的に空になった際、保存値を候補で絞って書き戻していた処理でした。この書き戻しを削除し、資料にない保存済みクラスも表示するようにしました。変更一覧のクラス・表示範囲、通常／変更込み、留学生表示、通常PDFと変更XLSXの解析結果フィルター、変更解析画面の補完年度も利用者の選択を保持します。Swift全ファイルの構文解析と差分の空白確認が通過しました。コミット `da472f0` の[Actions実行](https://github.com/n624-dev/takupoke-ios/actions/runs/35866376333)は配布テスト、iOSビルド、IPAとAltStore Sourceの公開まで成功しました。修正版の実機操作は利用者による確認待ちです。

時間割変更XLSXの括弧内から教員・教室を抽出する変更は、利用者の指定により、正規表現・名称対応表の準備まで保留しています。今回のコードでは既存の変更解析規則を変えていません。

## 名称対応表の公開更新確認と認証取得（2026-09-24）

公開の架空データだけを使い、対応表ZIPの形式・SHA-256・CRC・重複規則・SQLiteの旧版保持と、架空URLによるETag条件付き確認・取得時のrevision不一致拒否をテストに追加しました。Linux上ではPythonの配布テスト24件と `git diff --check` が通過しました。この環境にはSwiftコンパイラとiOS SDKがありません。最終コードの[macOS Actions実行](https://github.com/n624-dev/takupoke-ios/actions/runs/35966804289)では、除外なしでSwiftテスト121件が全件通過し、iPhoneビルドも成功しました。API側の[Actions実行](https://github.com/n624-dev/takupoke-api/actions/runs/35964958404)も成功しています。

途中で既存のCoreText製合成PDFを使うPDFKitテスト2件が失敗し、一時的に除外を試しましたが、利用者の指摘を受けて除外を撤回しました。通常時間割用の厳格な描画命令リーダーはその合成PDFのフォントを拒否するため、2件のテストは拒否も検査し、配置・回転・解析はPDFKit文字選択経路で確認します。通常時間割用の描画命令リーダーの成功経路は、明示的なToUnicodeを持つ別の架空PDFテストで維持しています。最終実行では問題の2件も実行・成功しています。OIDCの学校アカウントによる実機操作は未確認です。公開リポジトリに学校の実資料や実際の名称対応表は含めていません。

## 時間割の半角カタカナ表示とアプリ名（2026-09-24）

時間割タブの表示文字列だけに半角カタカナの全角変換を加え、保存値と名称対応表の照合値は維持しました。アプリの `CFBundleName` を「たくポケ」に変更しました。LinuxでPython配布テスト24件、Info.plistの読み込み、差分の空白確認が通過しました。[PRのActions実行](https://github.com/n624-dev/takupoke-ios/actions/runs/35970373934)ではSwiftテスト122件が全件通過し、iPhone向けビルドも成功しました。このPRからのIPA公開は行っていません。実機での表示とiOSサインイン確認文の変化は未確認です。公開テストには架空の文字列だけを使用し、実資料や名称対応表は含めていません。

## 時間割の小型表示と変更欄の表示分解（2026-09-24）

利用者から、前回の縦結合カードの表示崩れが実機で直り、表示がよくなったとの報告を受けました。今回、時限・日付見出しを中央にし、1クラスの平日5列を標準幅のiPhoneに収める寸法、中央の省略記号、教室名だけの半角カナ縮小を加えました。行事APIの件名を日付下へ表示し、試験・返却の未解析警告は維持します。返却PDFの1枠内に横罫線で分かれた2授業を別々に解析し、保存済み原本の旧版は起動時に再解析します。留学生向けの完全一致対応表は指定クラスに限って適用します。

変更XLSXの変更前が空欄なら通常授業の科目名を表示だけ補い、対応表に一致する末尾の括弧は変更前・変更後それぞれ科目・教員・教室に分けます。添付済み実XLSXの見出し7列をローカルで確認し、独立した教員・教室列がないことを確認しました。実資料の内容は公開テスト・リポジトリへ入れていません。LinuxではPythonの配布テスト24件、shell構文、差分の空白確認が通過しました。[PR #9のActions](https://github.com/n624-dev/takupoke-ios/actions/runs/36015938845)ではSwiftテスト139件が全件通過し、iPhone向けビルドが成功しました。今回の画面と返却資料の実機動作は未確認です。

## 時間割グリッドの余白と見出し高さ（2026-09-25）

利用者から、前回配布版の表示が良好との報告がありました。今回、日付見出しを週内の最大高さへそろえ、カード内の重複した時限番号と資料種別を削除しました。カード固有の時刻も左端と同じ3行へ変更し、グリッド内側の左右余白をなくして、1クラス・平日5列の必要幅を354ptへ縮めました。表示中の全日が授業のない行事カードだけなら、左の時限・時刻欄を隠して行事カードを必要な高さへ縮めます。「行事メモ」は日付見出しの下からだけ外し、週の行事欄には残します。2クラスや同じ時限に複数授業がある週は列が増えるため、横スクロールを維持します。Linuxの配布テスト24件と差分検査が通過し、[PR #10のActions](https://github.com/n624-dev/takupoke-ios/actions/runs/36019299349)ではSwiftテスト140件が全件通過、iPhoneビルドも成功しました。実機表示は未確認です。

## 変更カードと特別時間割の時刻確認（2026-09-25）

利用者が提供した試験・返却PDFをローカルで画像化し、各ページの時刻欄と返却PDFの注記を目視で確認しました。返却PDFの専用時刻は初日に限られ、残り4日は通常授業時刻です。試験PDFと返却PDFでは午後の一部時限の時刻が異なります。確認用画像とPDFの内容は公開物へ追加せず、一時ファイルは削除しました。提供されたv5診断は両資料とも解析成功ですが、この日付別時刻の意味までは検証していなかったため解析版を更新しました。

変更カードは休講・補講・変更の種別を区別し、変更科目は同じクラスの通常PDFにある一意の略称を1行表示候補として使うよう修正しました。返却の時刻は初日と通常授業日の間で切り替え、結合セルの時刻を各時限の端から算出できるようにしました。架空の科目・教員・日時による解析テストを追加しています。Linux環境にSwiftコンパイラとiOS SDKはありません。Pythonの配布テスト24件と差分の空白確認が通過しました。最初のPR実行ではSwiftUIの型エラーでiPhoneビルドが失敗し、修正後の[PR #12のActions](https://github.com/n624-dev/takupoke-ios/actions/runs/36093739002)ではSwiftテスト145件とiPhone向けビルドが成功しました。実機での表示と時刻は未確認です。

## 縦向き固定・クラシックアイコン・File Provider監視

- 画面方向をPortraitのみとし、単色化したWeb版クラシックの前景をIcon Composer形式で登録した。
- 起動・復帰時と表示中の通知で4種類の選択済みPDF/XLSXを確認する。バックグラウンド移行・選び直しで古い監視を無効にし、処理中の通知を保留する。
- 案内文にOneDriveのオフライン指定、Appのバックグラウンド更新、低電力モード、同期の制約を追記した。
- Linux: 配布テスト24件と差分の空白検証は成功。素材の透明背景・単色化を画像で確認した。
- CI: `04551d5` のActions `36217600473` でSwiftテスト152件（監視の追加7件を含む）、配布テスト24件、iPhoneビルドが成功。`.icon` のactoolコンパイルと、完成したアプリのPortrait・アイコン設定も確認した。
- 実機: 端末を横にしても縦向きを維持すること、アイコンの各外観、OneDrive側の変更後に復帰／表示中で更新されること、オフライン時に前回の解析結果を保持することは未確認。


## 起動後にファイルの処理中表示を繰り返す報告への修正

- 利用者から0.1.96で「ファイル選択」に処理中→完了→処理中が繰り返される報告があった。実機の通知ログは未取得のため、具体的なFile Provider通知の種類までは断定していない。
- コードでは、内容・属性通知をすべて再取得へ直結し、実際の読み取り側は登録済みFile Presenterを指定していなかった。読み取りの自己通知を除外し、同一ファイル・同一内容世代の属性通知で再取得を開始しないようにした。
- メタデータの確認は本文をダウンロードしない。世代識別子が使えない場合は、日時・サイズで同一扱いせず既存のSHA-256確認を行う。起動・復帰時の確認は維持する。
- 100回の同一内容世代の属性通知、実際の内容変更、ファイルの置き換え、識別子未提供、自己操作の通知除外と他プロセス相当の書き込み通知をテストに追加した。
- Linux: 配布テスト24件と空白検証は成功。CI: `efe9e63` のActions `36219765751` でSwiftテスト155件とiPhoneビルドが成功。Mono設定を加えた `6dbd3d7` のActions `36220220741` も成功。文字位置を調整した `3ed3b12` のActions `36220697339` も成功。OneDrive実機で繰り返しが止まることは再確認待ち。

- 同じ修正で、アイコンの「たく」「ポケ」を中央へ寄せ、赤い輪と鉛筆もつながりを保って配置を調整した。文字と輪の間隔・鉛筆の右端の余白を確保した。通常／ダークの色指定を分け、ダークでは背景を黒に近い色、「たく」を利用者選択の温かみのあるグレー（#B6AC96）にする。文字2レイヤーのLiquid Glassは無効にし、輪と鉛筆では維持した。素材の合成画像はローカルで確認した。OSによる各外観の描画は実機確認待ち。

- クリア表示で「たく」が透明になるとの利用者報告を受け、文字2レイヤーにMono用の不透明な白塗りを明示した。従来は通常の濃い茶色からの自動変換に任せていた。LinuxではOSによるクリア描画を再現できず、修正後の明暗クリア表示は実機確認待ち。

- 「ポケ」が左寄りに見えるとの指摘に合わせ、塗り部分の横方向の重心も確認して右へ15px調整。通常／ダークの合成画像で文字と輪・鉛筆の間隔を確認した。


## 0.1.102の更新確認ループ継続報告

- 利用者から、0.1.102でも「ファイル選択」で処理中→成功→処理中が繰り返されると報告された。前回の修正では実機の症状は解消していない。
- 内容の世代識別子が取得できない場合に毎回再取得する経路を確認したが、実機の原因と断定しない。自動で監視を停止する仕様は採用せず、内部イベントの診断コピーを追加した。
- 「中止」が一瞬で消えるとの報告に合わせ、診断コピーと「自動確認を中止」を常時表示した。中止後に待機済みの更新や遅れた監視通知で再開する経路を止め、次のバックグラウンド復帰で再開する。
- 診断の並行記録・件数上限・固定フィールド、保留要求と遅延通知の中止、資料が変わっても中止を維持し復帰後に再開するテストを追加。Linuxの配布テスト24件と差分検証は成功。SwiftとiPhoneビルドはCIで確認する。
- アイコンは鉛筆を含む外形を基準として全レイヤーを左48px・上2px移動し、1024px素材の左右余白を108pxずつにそろえた。形状と選択済みの色は維持。素材の比較画像をローカルで確認した。
- ループの根本原因の特定には、次の配布版で利用者から更新確認の診断を受け取る必要がある。実機での中止操作とアイコンの表示は未確認。


## 0.1.104の実機診断に基づく読み取り後の比較基準の修正

- 実機診断では4種類すべてで、取得できたメタデータが異なるとの判定と、読み取った内容のSHA-256が同一との判定が反復していた。監視の再登録や世代情報の取得失敗は起きていない。本文の再解析ループではなく、取得・比較のループである。
- 通常PDF・変更XLSX・試験／返却PDFの両取得経路に、読み取り成功後の世代記録を追加した。ファイルハンドルを閉じてから、協調アクセスの内側で記録する。その後に他者が書き換えた内容まで既読として扱わない。エラー・中止時は記録しない。
- メタデータ取得・比較を、成功後の基準更新と同じロックで保護し、取得だけを先に終えた古い値を後から比較基準へ戻す経路をなくした。
- 架空ファイルの同一内容での置き換え→読み取り成功→遅れた通知10回では更新せず、その後の外部書き込みは検出するテスト、失敗した読み取りでは新しい世代を既読にしないテストを追加した。OneDriveそのものの再現テストではない。
- Linux: 配布テスト24件と差分検証は成功。SwiftテストとiPhoneビルドはCIで確認する。実機でループが止まること、変更時だけ再解析されることは再確認待ち。
- アイコンは文字各行の横中心と2行全体の縦中心を素材の中央へ固定。輪の大きさと鉛筆の角度を調整し、円形・角丸、大きな表示・60px表示を画像で確認した。画素検査で円形外への欠けと文字への重なりがないことを確認。通常・ダーク・Monoの配色と効果指定は維持。OSの光沢・クリア表示は実機確認待ち。

## 2026-09-26 画面構成・初回案内・法務ページ表示

- 利用者確認：ファイル選択が消えたのは0.1.112への更新直後のみ。承認済み初回移行の削除と一致。今回、保存形式・半期削除条件は変更しない。
- 一覧の更新結果・更新操作を設定へ移し、共通の処理中表示を中央揃えに変更。ホームは見出しだけにし、アプリ情報・ライセンス・共有を設定内へ移動。
- 空の初回状態でのセットアップ、あとで設定、設定からの再表示を実装。4種類のファイル選択を用意。
- 操作画面内の説明を整理し、OneDrive等の手順は「使い方」へ集約。iOS同梱の公開文書を実際の処理内容中心に改稿。
- たくにんへの法務リンクをSFSafariViewControllerへ接続。認証サーバーではMarkdownを見出し・リスト・表・インライン書式・リンクに変換。
- Linux：配布・公開失敗処理25テスト成功。認証サーバー109テストと型検査成功。iOS SDKビルドは今回のActionsで確認する。実機の配置・セットアップ操作は未確認。
- Actions `36228669231` では新規画面のXcode対象登録漏れを検出。修正後の `36228903315` でSwift163テスト・iOS SDKビルド・配布検証が成功。
- 公開文書の再照合：iOSの認証結果・利用者識別子の確認、表示中も含む半期削除、保存先のバックアップ除外・ファイル保護を確認し文言を合わせた。たくにんは戻り先URL・同意記録・D1復元履歴の説明を修正。本番のHTMLでも見出し・リスト・表・コード書式の変換を確認。

## 2026-09-26 規約への入口・ブラウザ初期値

- たくにんの利用規約とプライバシーポリシーを「このアプリについて」へ直接配置し、アプリ側の文書画面内からリンクを除去。たくにんの文書だけシート表示に変更し、一覧のブラウザは全画面表示を維持。
- リンクの開き方は未設定時に「アプリ内で開く」とし、保存済み設定は保持。設定のセットアップ・使い方・アプリ情報に「サポート」の小見出しを追加。
- 留学生向け授業の表示切替を「クラス」の選択画面へ移動。同じ保存キーを使用し、既存の選択と時間割への反映を維持。
- ホームに一覧と共通のお気に入り抽出とリンク行を使用して表示。非表示・色・お気に入り解除・ブラウザ設定は同じモデルと保存キーを参照。追加の通信・キャッシュは作らない。
- 差分を確認。iOS SDKビルドはActionsで確認し、実機でのシート表示・閉じる操作は未確認。

## 2026-09-26 ライセンス個別表示・おすすめ・メインカラー

- 3件のライセンスを個別の一覧と詳細へ分離。分割前の同梱文書と著作権表示・本文が一致することをローカルで確認。
- Astroのおすすめ条件と3段階の並び順、既存APIの返却項目を確認。API変更なしでホームへ表示し、非表示設定を反映。架空データで並び順・非表示条件を確認するテストを追加。
- 標準tintを設定の7色から選び、保存する。初期値の青にはSwiftUIのシステム色を使用。リンク個別色・警告色・分類色は変更しない。
- Linuxで差分と登録ファイル、配布テスト25件を確認。Actions `36235582963` でSwift164テストとiOS SDKビルドが成功。実機のライト／ダークでの色・Liquid Glassへの反映・個別画面への遷移は未確認。

## CIの並列実行

UIシミュレーター検証と、保存・解析テスト＋iPhoneビルドを並列に実行します。両方の成功後にIPAを生成・公開します。失敗・中止時には並列処理を停止し、各処理の一時データを片付けます。並列開始と失敗伝播はPythonテストで確認します。


## 2026-10-08: AI・OCRの初期OFFとStrictのみの動作

ソース`14e3e32de6839426109363860ce17bfc7276e9fc`の[配布前Actions](https://github.com/n624-dev/takupoke-ios/actions/runs/37645923631)は同一実行・同一試行の全13必須ジョブが成功した。ネイティブPDF・復旧494件、iOS 26/27の画面4分割、原本変更・1項目訂正・3項目個別確認と4項目拒否の6ジョブ、iPhoneビルドを確認した。設定OFFの開始拒否とON/OFF/ONの保存、Strict優先、前回正常結果の保持を含む。

[公開Actions](https://github.com/n624-dev/takupoke-ios/actions/runs/37662294496)も成功し、[開発版](https://github.com/n624-dev/takupoke-ios/releases/tag/dev-ios-37645923631-1-14e3e32de683)を公開した。公開SHA-256一覧とGitHub配布ハッシュを照合し、IPAの配信内容を保存せずハッシュ計算した。IPA SHA-256は`5687fe950bd1b8363bb99e2b41c9482dc809d94a80db8bf3be349f9683ed621c`。正式版`v0.1.239-build.239.1`・main・固定AltStore Sourceは変更していない。追加AIモデル、独立した文書全体のOCR品質、iPhone実機への導入確認を示すものではない。

## 2026-10-08: 通知許可のUI参照切れと再検証

ソース`3bd6340`の[検証実行37694375217](https://github.com/n624-dev/takupoke-ios/actions/runs/37694375217)では配布テスト、ネイティブPDF・復旧、iPhoneビルド、iOS26 UI Bが成功したが、iOS27 UI Bの通知ON検証が失敗した。許可ボタンを探す際にSpringBoardのリモート要素が`kAXErrorServerNotFound`となり、時間割変更スイッチのON確認に進めなかった。この実行は成功扱いにせず取消し、ビルドが作った所有確認済みの非公開draft406221241だけを削除した。公開版は変更していない。

ソース`1924ac6`は、通知許可をXCTest標準のUIInterruptionMonitorで扱い、アプリへの操作で許可画面を解決する。許可済みの場合は操作のないナビゲーションタイトル部分へ触れ、スイッチを二重に押さない。アプリ本体の許可・保存規則と、ON・再起動後保存・通知送信の期待値は維持する。LinuxのSwift構文確認とPython122件（3件skip）が成功した。[同一ソースの再検証37698656382](https://github.com/n624-dev/takupoke-ios/actions/runs/37698656382)は進行中で、全13必須ジョブの成功前には配布しない。

## 通知許可UIの修正確認と、依存取得だけの限定再試行

実行[37698656382](https://github.com/n624-dev/takupoke-ios/actions/runs/37698656382)、ソース`1924ac62ca0356fde4d403158fe93acf2ab40ec2`のiOS27UI B（job113056787500）は13項目すべて成功し、OS文字サイズ3条件も各1項目成功しました。通知許可では標準AlertにUI interruption monitorが実際に応答し、`testNotificationControlsAndAppearance`が成功しました。前の直接SpringBoard検索の失敗を、アプリ側の通知設定変更や待ち時間延長で隠していません。

同じ実行のiOS26単項目訂正（job113056787486）は、ZIPFoundationへのGitHub443接続が失敗し、`xcodebuild`が依存解決段階でexit74となりました。XCTestは始まっておらず、訂正操作の合否とは別です。残るジョブは確認中で、全13チェック成功・公開可能とは記載しません。

この取得失敗への変更は、生成したUIプロジェクトへ既存の`Package.resolved`をコピーし、所有する一時SourcePackages/PackageCacheに限定して依存解決を最大3回行います。テスト本体は1回のままで、テスト失敗は再試行せず伝播させます。依存解決の取消130/143は直ちに終了し、3回失敗した場合も最後の失敗コードを保持します。永続Actions cache/artifactは使いません。LinuxのPython125件（環境固有3件skip）、Bash構文、差分空白検査は成功しました。新しい取得経路のネイティブ確認はまだ完了していません。

## 確認訂正入力のタップ範囲とフォーカス

実行37698656382のiOS26原本変更（job113056787538）と3項目訂正（job113056787536）は、長押し後に入力欄の右側を実際にタップするとキーボードが閉じ、`hasKeyboardFocus`を失った。入力全体の置換や確認チェックの期待値は緩めない。iOS27原本変更（job113056787480）は成功したが、26の失敗を相殺して全体成功とは扱わない。

標準TextFieldの表示領域をRectangleのタップ範囲とし、ネイティブの編集ジェスチャと同時に既存FocusStateへ対象項目を設定する。初期OFF・実行中の無効化、本文変更時の確認解除、独立した原本確認は維持する。Linux Swift構文確認とPython125件（3件skip）が成功。ネイティブ26/27の再確認は未完了。

## XCTest終了後の診断待ちの限定

iOS27原本変更の実ログではXCTestが404.229秒で成功した後、XcodeのSimulator診断収集が600秒待ってタイムアウトした。自動診断は`never`とし、所有するxcresultの失敗メッセージと既存の時間・サイズ上限付きコレクターは保持する。UIテストは1回の実行と厳密な完了件数確認を維持する。OS全体の診断収集待ちを、読み取りやUIの不合格と混ぜない。

## 2026-10-08: iOS26の編集メニューと実入力フォーカス

実行[37704217046](https://github.com/n624-dev/takupoke-ios/actions/runs/37704217046)、ソース`cfbc31aa6b2ba7839b9d5127e3b3263df4899341`の26単項目訂正（job113074910311）は、依存解決・ビルド後のXCTestで失敗した。長押し後、右側へのタップが編集メニューを閉じ、入力欄のfocusedがtrueからfalse、キーボードが表示から非表示となった。Rectangleのタップ範囲・同時ジェスチャだけではこの操作を解決できていない。全13チェック成功とは扱わず、実行を取消した。

UI検証の置換操作は、編集メニューを閉じた後にフォーカスが失われた場合だけ、実際の入力欄を1回タップし直す。フォーカスとキーボードの実在を確認してから削除・入力する。値の注入、確認チェックの自動化、テスト本体の再試行は行わない。入力全文の一致、独立した確認、バックグラウンド復帰・採用・アプリ再起動後の保存を維持する。焦点を絞った両OSの単項目検証は配布前全13ジョブの代用にはしない。ネイティブ確認は未完了。

## 2026-10-08: 入力の全文置換を保った選択操作

ソース`e65c37fcdc5d02860f9e54e5a3ce196e32d33f7d`の単項目検証[37706668488](https://github.com/n624-dev/takupoke-ios/actions/runs/37706668488)、iOS26 job113082554517では、実タップによるフォーカス復帰は確認できた。しかしカーソルは先頭のままで、本文の全文一致検証が「訂正文＋元の全文」を検出し失敗した。この条件も成功・配布可能とは扱わない。

修正する検証操作は、表示された最初の文字を長押しし、標準の「すべてを選択」を要素種別に依存せず物理タップする。広い入力欄の空いた中央・右側を選択操作に使わず、選択できない場合に推測した位置から削除しない。選択メニューが見つからない場合は、完全架空QA画面の階層を上限12000文字で記録して失敗する。入力値の直接注入、期待値の短縮、採用チェックの省略は行わない。両OSでのネイティブ再検証は未完了。

## 2026-10-08: 画面テスト再読・修正後のiOS開発版公開

ソース`22c8ee2b5fa5139895a6ac84a6bae767c9ca71c8`は、変更した5ファイルの全文2,780行をレビューし、workerのタイムアウトを正常終了と取り違える懸念を修正した。Linux Python130件とSwift構文確認、[focused実行37808331012](https://github.com/n624-dev/takupoke-ios/actions/runs/37808331012)の初回起動・通知・処理中の画面保持・設定保存/再起動の4ケースが両OSで成功した。実Switchの状態に基づく1回の操作と保存確認、実workerの解除記録とcompletion成功、処理中の既存データ保持を要求する。

[全体実行37811661856](https://github.com/n624-dev/takupoke-ios/actions/runs/37811661856)は同一ソース・同一試行1の全13必須チェックが成功した。Native PDF・復旧505件（評価専用1件skip）、iOS26/27の画面各A/B、文字サイズ追加各3回、両OSの単一訂正・原本変更拒否・3項目個別確認/4項目拒否、iPhoneビルドを確認した。iOS26のVoiceOver操作のみ計画skipで、iOS27では実操作が成功。単一訂正は編集とレビューで実背景state3を確認し、同一プロセス・全文・個別ACK・レビュー、採用後の再起動保存を維持した。学校原本を使わず、完全架空の資料で実行した。

[公開実行37824028785](https://github.com/n624-dev/takupoke-ios/actions/runs/37824028785)も成功し、[開発確認版](https://github.com/n624-dev/takupoke-ios/releases/tag/dev-ios-37811661856-1-22c8ee2b5fa5)を公開した。添付は`takupoke.ipa`・`INSTALL.txt`・`SHA256SUMS`の3件で、途中の`release.json`は残していない。IPAと導入手順を認証なしでストリーム取得し、SHA256SUMSと一致した。IPAは16,794,385 bytes、SHA-256 `3039654254167cdeb009e7fdcf1c043a80b530f545fed3feeb5d2c1cf841d1c7`。正式版`v0.1.239-build.239.1`、main、固定AltStore Sourceは変更していない。

iOS27の手動訂正ではInvalid frame dimension警告が残り、原因・解消は未確認。追加AIモデルの品質合格、独立した文書全体のOCR品質、iPhone実機への導入確認も示さない。今回の公開後は改善を継続し、改善が完了するまで追加配布しない。

Swift設置コンテナのPython160件は失敗0・skip0（17.693秒）で成功した。
# 2026-10-13 Strict互換性資料の生成時エラー

現行Linux上で新規の完全架空PDFを生成した際、ReportLabのResourcesが直接dictionaryだったため、
生成器のxref限定処理が`Independent generator resource shape changed`で停止した。
ソースは未コミットの`tools/strict_pdf_compatibility_fixtures.py`、Actions開始前のローカル生成。
製品Parserの実行・実資料の取得・採否評価には到達していない。
観測を保存した後、既存記録を検索し、直接dictionaryとxrefの両方を正しく扱う変更を検討する。
## 2026-10-16 OCR本文の明示選択訂正：実装と配布前の確認範囲

編集前HEADは4a0294f086fa8999d1b663b4dcc5fade7348111f。
Strict239.1・全Strict入口／経路・Parser33／32・R423予約・RecoveryValidator.swiftを変更しない。
変更する本体はRecoveryManualAssistance.swift、PDFRecoveryCoordinator.swift、PDFRecoveryView.swiftのみ。
高信頼でも誤読する本文を、既存のOCRプレビューで利用者が明示選択し原本照合できる。
見出し／未知所属／空欄は対象外、必須の低信頼欄と過去訂正を含め最大3欄。
元PDF／document／取得記録／元grayscale rasterのSHAを検証し、保持した原画像を使う。
OCR・新render・外部送信を追加せず、全ACKと別の全体採用を必須とする。
従来のManualAssistanceSchema1の既定経路・既存監査は維持し、明示選択だけschema2で再検証する。

テスト一覧のRecoveryManualAssistance検索と、失敗索引の手動訂正／contextMenu／ACK／再起動を確認した。
N18の詳細と既存U07・手動入力の過去詳細を照合し、元の1件の背景保持・編集・正式保存・再起動を保持した。
その成功後、launch()の既存--reset-fixtureが独立した架空初期状態を作ることをコードで確認し、
新しい別段階で2／3欄の明示追加、以前の入力保持、全ACK解除、4件目拒否、保存3件と再起動を検査する。
OSごとの3ケースと全13必須チェックは減らさない。新UIは標準contextMenuを使う。
新規Swift4ケースは高信頼本文、必須低信頼とのunion、原raster不一致／取消、隣欄へ跨る文字を検査する。

Linuxのmanual系Python37件、失敗0・予定skip4、1.893秒。Swift／Xcodeは設置済みとされる2箇所にもなく、
新SwiftケースとApple UIを実行したとはしない。一覧421ファイル・check --base 4a0294f・空白検査は成功。
新規GPT-6.1 Sol／Highレビュー15は提示したコード差分のみでblockingなし。
新しいApple実行・13必須チェック・実機確認・追加モデル品質合格は未達である。

### 従来型Vision screenの結果と境界指標の制限

ソースf8df9708670b02c1fe2f696853b6a97089fd5054、
[研究38938197150](https://github.com/n624-dev/takupoke-ios/actions/runs/38938197150)、
job117098899710は17:14:56〜17:17:25UTCに成功。288実API、native／文字枠エラー0。
同じ既使用144架空値の元墨+2px画像と正確なnearest4倍を比較した。
原crop内の枠包含込み指標は3→35/144、自身native0.85の一致0→24、誤読0→2、改善34／悪化2。
包含外の観測が元133件／4倍96件あり、この数を文字認識の改善とは呼ばない。
条件を変えない診断としてraw top1単一観測の文字だけを数えると121→114/144、自身0.85誤読1→2。
枠のclamp・epsilon・条件緩和はせず、4倍を製品へ採用しない。
元frame SHAを旧manifestへ照合し、288原出力から全field・summary・pairedを再計算して一致した。
報告された元JSON SHAは1a305d3188176ea2c885d3442cc81a204e86a128403585a31e8562b41d15633a。
そのJSON bytesの独立再構成や実取得／文書全体の所属合格は主張しない。

同じf8df970の[開発CI38938197052](https://github.com/n624-dev/takupoke-ios/actions/runs/38938197052)は必須2job成功。
Swift500件・失敗0（50.183秒）、Python250件・失敗0（60.904秒、予定skip21）。任意Native PDFは未起動skip。
全f8df970の実行は取消せず完了確認した。本体208ファイル不変はこの研究ソースの記録である。

## 2026-10-18 変更一覧の正式名称表示・除外経路の調査

編集前eb4f7c7。変更一覧の前後をdetailSubjectへ切り替え、変更前が空欄の場合も
通常授業を現在の名称対応表へ通して正式名称を表示する。対応がない場合は元の名前を使い、
複数の通常授業は元の順序で重複を除く。時間割グリッドの略称・原文・保存結果は変更しない。

実コードのbeforeSubject／一覧summaryをSwiftで実行する回帰検査を追加した。
明示前後・通常授業からの補完・重複・未対応名・空欄・元の略称保持を独立した架空名で確認。
MappingRulesTestsのクラス別照合・正式名称と原文の保持、TimetableNameTestsの
未対応／空の正式名称のfallbackは既存ケースを使用し、重複テストは追加しない。
テスト一覧を編集前に検索し、writeとcheck --base eb4f7c7を実行した。
UI失敗索引をTimetablePresentation／変更一覧／教科名／正式名称で検索し、直接の既往項目はなかった。
除外調査はU19／U49／U05と396.1の実記録を照合し、
[現状と関連問題](change-row-exclusion-audit-20261018.md)へ分けて記録した。除外の修正・解消報告ではない。

Debian13／公式Swift6.1.2、同一版SQLite3.53.4のheaderと共有libraryで、
解析・保存・名称等の全504件が失敗0（118.896秒、準備・ビルド込み359.5秒）。
SwiftUIを省いた実表示メソッドの追加検査1件も成功（2.828秒）。
Python全259件が成功・予定skip2（85.562秒）。Source説明更新後の配布検査も成功した。
LinuxではSwiftUI・File Provider・PDFKit／Visionを実行しておらず、Apple側と実機の結果は別に記録する。
Strict PDF本体・全入口／経路・共有取得・Parser版・追加モデルは変更していない。
配布向けの全15チェックと公開確認はまだ開始前である。

## 2026-10-18 409のリンク長押し失敗：N44の比較根拠

409／2ccd0ba／job117482754365の最初の解除で失敗。88.793秒でメニューButtonの45秒待機が失敗。再起動・再追加へは進めなかった。
一回の2秒長押しは19:36:09.774Zに要求され、19:36:12.247Zにidle待機へ戻った。
その後、対象メニューの確認前にapp.screenshot・base64出力・app.debugDescriptionを行い、
実メニューの45秒待機の前に約13秒の診断処理が挟まっていた。

独立した架空画面の操作前151850bytes・操作後56041bytesを、ログのサイズとSHAで照合した。
操作後画像は白い画面だが、その後のapp AXは元の一覧・お気に入り付きrowを返し、BrowserViewはない。
U42は初回のブラウザ遷移がAXでも確認され、U54は再起動後の追加で失敗した。
現LinkRowはbf1749aからbytes不変で、interaction形状の過去案も既に含む。
同じ形状・操作点への変更を往復せず、今回の白い画像と元AXの不一致を調べる。

次は既存のNative Buttonへの一回の長押し直後に、同じメニューButtonの存在を45秒で確認する。
その間のapp撮影・AX全体照会を除き、失敗した場合だけアプリとSystem画面・AXを記録する。
撮影による表示干渉が原因と判明したわけではなく、観測が過渡状態へ介入する条件を減らす比較である。
同じ行・テキスト・viewportの完全表示、有効・hittable、2秒一回の長押し、実メニュー一回tap、
45秒・お気に入り解除・実再起動・再追加の期待値は保持する。期限切れ後に現れても成功にしない。
本体のLinkRow・解析・Strict・表示の振る舞いは変えない。焦点検査だけで全15成功を代用しない。

候補は本体を変更せず、リンクUI検査の観測順序だけを変更した。
実際のlinkContextActionをSwift6.1.2で実行し、存在／不在の両方で一回のpressの次が
45秒のメニュー待機となること、成功時に撮影／全AXが挟まらないこと、期限切れを必ず失敗とし、
不操作のrow／メニューをtapしないことを依存stubで確認した。UIKitの入力成功の証明ではない。
関連Python27件・失敗0。一覧write／check --base c683734も成功。
両OSの本体・Strict・全経路は不変。新しい26の実操作を単独で確認した後、全15条件で確認する。
409は残りも取消さず完了まで確認し、成功した旧jobを次のsourceの合格へ加算しない。

焦点実行39064952158／7828256は26.6 SDK・Runtime26.5を選択した比較である。
409の通常26 A／Bは配布SDK27.0・Runtime26.5であり、同一条件の再現検査とは扱わない。
焦点結果にかかわらず、次の正式検査では既存workflowのSDK27.0による26 A／Bと
全15条件を維持する。SDK・アプリ・操作・待機条件は変更しない。

観測順序変更後のLinux Python全260件は失敗0・予定skip2（57.282秒）。
本体229ファイルを編集前eb4f7c7とbytes比較し、名称表示の2ファイル以外227ファイルが不変だった。
焦点26.6の結果は配布27.0の代用にならないため、正式な全15条件の検査も独立して開始する。
焦点検査・旧409の結果を正式検査の合格へ加算せず、いずれも取消さず終端まで確認する。

409／39060029511・attempt1は全jobの終端を確認した。26BのN44以外の事前13条件は成功し、
配布buildは依存skipで公開していない。失敗後も取消しは行っていない。26Aは103行の初回除外を含む
既存シナリオを通過したが、実File Providerでの利用者報告の解消を示すものではない。

焦点39064952158／7828256・attempt1は26.6 SDK／Runtime26.5で1件・失敗0。
実解除・再起動・再追加まで96.550秒で完了した。観測順序を変えた一回の成功であり、
SDK27.0でのN44の一般的な解消や本体LinkRowの修正を意味しない。
正式410／39065168877・source79dcf62では全15条件を独立して検証中。
Distribution260件（予定skip21）・Native580件（予定skip1）は失敗0。

## 2026-10-18 正式410.1の全15成功・固定Source更新

[39065168877・attempt1](https://github.com/n624-dev/takupoke-ios/actions/runs/39065168877)、
source `79dcf62530da6b62004ebc7bbd145b32d803751f`、main pushによる正式410。
Distribution・Native・両OS通常UI4組・手動訂正8件・配布buildの全15必須条件が同じsource／run／attemptで成功。
全jobの終端と保存用Actions artifactが0であることを確認した。取消し・旧成功の流用はない。
Python260件・予定skip21・失敗0、Native580件・予定skip1・失敗0。
配布buildでもNative580件・予定skip1・失敗0、実ピッカー3件とiPhone SDK27のRelease構築が成功した。
26 A／Bは配布SDK27.0・Runtime26.5、27はSDK27.0・Runtime27.0である。
リンク検査は27が157.527秒・26が88.675秒。観測干渉の比較一回が通過した結果を、恒常的な原因解消とはしない。

本体229ファイルのうち変更は正式名称表示の2ファイルだけで、他227ファイルはeb4f7c7とbytes不変。
Strict・全入口／通過経路・共有取得・通常Parser33・特殊32・モデル構成は維持した。
原文と保存結果を変更せず、未対応の正式名称は原名へfallbackする。
行除外の「中止」・年度や古い失敗表示の指摘は[未修正の調査結果](change-row-exclusion-audit-20261018.md)として残す。
学校資料・削除済み添付は再取得していない。

[0.1.410（410.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.410-build.410.1)を通常Release／Latestとして公開。
4添付を認証なしで取得し、APIのsize／digestと各SHA-256、IPA内部の版・build・sourceを照合した。
IPAは17,058,335 bytes、SHA-256 `9634fa9a5981edcb3c1d3be7e22adf38ee3c312f8fb3c33f6546a578edb83ce0`。
固定Sourceの実bytesはRelease添付Sourceと一致し、旧408.1とSource／Bundle ID・最低OS・権限が同じ。
更新内容2項目の一致と410への版上昇を確認し、所有する取得用一時ディレクトリは回収した。
AltStore実機の更新操作・学校資料の全項目精度は未確認。CIと匿名配布照合の成功を代用しない。

Windowsも正式名称に対応した10448を公開し、全8チェックと6添付を照合済み。
Windowsは除外確認の画面・選択・具体的失敗理由をすでに保持する一方、年度と古い失敗の表示には共通課題が残る。
Windowsの検証件数・配布と未修正範囲はWindows側の `documentation/formal-change-names-20261018.md` に記録した。


## 2026-10-19 正式413の終端とN49比較候補

3e172c29f0b782dab9a0fed20eebc0e8c1a04618／run39159687367・attempt1は全終端failure、13事前gate成功・通常26 Bの通知設定caseだけ失敗、公開は依存skip。保存用artifact0。全非空の新完了ログを一回保存した。N48の26通知行・実配信は今回成功したが、別ケースのN49失敗を救済しない。

失敗事実を先にN49へ記録し、U77と400〜401、U63比較58/59、U30の詳細・過去tab helperと現コードを照合した。初回設定tabの一回0.1秒接触後もHomeのままであり、通知許可待ちではない。通常アプリにない対話QA overlayを設定の外から設置していたため、実checkPermissionの既存begin観測前だけpanelをpassiveにする比較候補。原因・恒常的解消は未証明。タブ操作点・時間・回数、45秒selected、実許可と保存・配信の条件は維持する。

対象一覧をApplicationFixture+NotificationPermission.swiftで検索し、対応する既存の通知設定／配信caseを使用する。新仕様・製品変更ではなく、既存caseが入力未反映を検出しているため重複caseを作らない。fixtureのSwift構文解析、catalog431、UI manifest27件・失敗0・skip0（8.843秒）が成功。runner13件も失敗0（34.907秒）。fresh69の対象コード差分レビューにblockingなし。実OS比較結果は後から区別して記録する。


## 2026-10-19 N49候補の27単独比較は許可未返答で失敗

bfefc8c798ace4bb764d3cff6f0299fe1fbae2bd、run39166116513・attempt1／job117789289759は21:18:03Zにfailure。fixtureはAppleでbuildでき、最初の設定tab・通知行・実SwitchからOS要求まで到達したが、45秒内のAllowとcallbackがなく127.467秒で失敗した。入力対象の限定を一般的解消とも、focus全体成功とも扱わない。対処前にN50へ記録し、新ログ・U08/U12/U31〜39・方針再評価の全文と現codeを照合した。

単独通知caseと正式Bの前提case群が違うが、順序が原因とは断定しない。許可API・タブ操作・45秒・実Allow・保存条件を維持し、SDK／再起動を根拠なく往復させない。N49の失敗OS26で同候補の別比較を行い、以後の正式全15にもこの未返答を含む実操作条件を残す。失敗した比較を別成功と合算しない。


## 2026-10-19 N49候補の26比較成功と正式全体への確認

[比較run39167760582](https://github.com/n624-dev/takupoke-ios/actions/runs/39167760582)・attempt1／aa1be44676497a75249bbeaf9359387f2eaf71fcはsuccess終端。SDK27.0／実Runtime26.5、既存testNotificationControlsAndAppearance一件222.888秒・skip0・失敗0、選択と完了の厳密照合も成功した。元と同じ設定iconの一点・一回0.1秒操作、45秒selected、通知行10秒、実Switch・Allow・callback・UI／保存値・再起動保持・外観設定が通過した。製品Takupokeと既存の合格条件はa0fed9bから変更していない。

27の単独比較N50は実許可未返答のfailureとして残す。今回の26成功で救済せず、原因や恒常的解消も断定しない。次の正式414では、通常の前提case群と全15公開条件を維持して実許可を両OSで再検証する。単独の小さい成功と正式全体の合格・公開を区別する。

## 2026-10-19 正式414.1の公開完了

source `6c054df5c590dd5d6d05f2cca06936d79855df99`、[run39169498233・attempt1](https://github.com/n624-dev/takupoke-ios/actions/runs/39169498233)の全15必須チェックが成功し、[0.1.414（414.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.414-build.414.1)を通常Release／Latestとして公開した。Native587件・予定skip1、Python262件・予定skip21はいずれも失敗0。両OSそれぞれの通常UIと訂正4ケース、実ピッカー、iPhone Release buildと公開直前の同一ソースゲートが成功した。

認証なしで4添付を取得し、全ハッシュ・IPA内部の版／ソース・固定AltStore Sourceの実bytesを照合。Source／Bundle ID、最低OSと権限は410.1と同一で、Sourceの版が414へ上昇した。保存用Actions artifactは0件。製品Takupoke全体はレビュー済みa0fed9bとbytes一致し、414の追加差分はテスト補助・記録だけである。

N47の除外操作・単項目訂正、N48の通知画面遷移、N49の初回設定tabとN50で未完了だった実許可を含め、この同一の正式実行の全必須条件を満たした。27単独比較N50はfailureの記録を保持し、別実行の成功へ読み替えない。単独成功をAXの恒常的解消や実資料の品質へ一般化しない。物理iPhoneのAltStore更新・学内standard／Microsoft callbackの新フロー・実資料改善は今回未確認。学校PDFは再取得していない。

公開4添付の匿名SHA-256照合：

| 添付 | SHA-256 |
| --- | --- |
| altstore-source.json | `7d18ef41a22ac208b19e2b328fb21d187ffc84d4e3fb1ce844a305916d0a8faf` |
| icon.png | `7ed41c1462f9bd46427b11e1045caddd95c10bea459a5984298c60776ab6177f` |
| release.json | `0d8e157cf532ea26199472e058c063ee54e9dbac22e35e5013b3073088add911` |
| takupoke.ipa | `c742b96e3dd39b644ecaa36782adab0945b63a1f99bb4c09fc04eaf69bbad8ab` |


## 2026-10-27 未解決issue105/106の修正候補

source34c40d2から専用worktree/branchで修正。同期元の未コミット調査記録は変更・commitしない。学校行事metadataは期限切れcheckingを過去の観測として表示し、最寄りの実際のTTL/成功観測期限だけでPublished通知する。通信・保存済み行事・投影世代を変えず、cancelと世代照合で古い待機を拒否する。時計configureは旧plan上の時刻の通過を先に比較し、境界を消費せず一回だけ通知、非表示中はstartまで保留する。入力が変わっただけでは通知しない。

対応一覧でSchoolEventsSourceStatus/TimetableBoundaryClockを検索し、失敗索引の両クラス名・授業中・境界・source-statusを照合した。N105/N106は別事象。新しいUIケースは製品のHome・設定のAppStorage・detailRevisionのonChange・driver・授業中のアクセシビリティlabelを通す。架空2032年度の実保存資料と時計providerを用い、設定変更からconfigureへ進む直前に時刻入力だけを開始/終了の境界後へ進める。epochや表示の期待値は注入しない。学校への通信はURLProtocolで拒否する。元の30ケースを維持し、31番目へ追加、両OSの正式gateを維持した。

ローカルのSwift Package/全Python検査は進行中。PythonでのエラーをN156へ先に記録しており、完了診断の照合前に成功扱いにしない。test_catalog450/check --base34c40d2、Strict枝番号一覧、git diff --checkは成功。Apple型検査・実UI・配布・物理iPhoneは未確認。

次のPR開始一回専用の新規GPT-6.1 Sol/High reviewerは、不変code-only diff511行/SHA256 35d3baa32183da0af3cc77259c70cb3bc625e4d97d771b2d4c2d3eb919ef2f14を全行確認し、具体的指摘なし。主担当が現差分hash一致を確認した。既存の成功やこの静的reviewを次のActionsの合格へ数えず、別の開始へ転用しない。

issue66/67の索引・有限cache・更新共有・安定した行入力は既に449.1へ含まれる。今回の時計修正はその更新削減を保持する。物理iPhoneのInstruments/Release相当の比較が残るため、接続可能なMacを利用者へ照会し、回答を待つ間も実装/CIを進める。新しい性能改善率や実機確認済みとは記載しない。

追加結果：ローカルSwift601件/失敗0（163.541秒、取得/準備込み1568.6秒）。初回Python288件/3 timeout/予定skip22はN156へ保持し、SPM終了後の限定3件ではshell2件が成功、通知probeのコンパイルだけが再度60秒で停止した。非実行OS境界のuserInfoを実OSと同じ[AnyHashable:Any]へ合わせた1件は元の全assert/期限で10.763秒/失敗0。製品の通知コードは変更していない。

PR107/run40453620829/sourcec0605c4：Distributionは288件/予定skip22/失敗0（78.830秒）、Nativeは691件/予定skip1/失敗0（130.499秒、準備込み301.8秒）で成功。testExpiryPublishesToObserversWithoutARequestOrSavedEventsChange、testExpiredCheckingDescribesThePastWithoutDiscardingSuccessfulEvidence、testConfigureCannotConsumeAnUnpublishedStartOrEndBoundaryの実完了を新しいログで確認した。両UI/手動検証/iPhone buildは継続中。利用者から物理iPhone接続済みMacは「ない」と回答済みで、66/67の実機計測は未確認のまま保持する。

通知境界の修正後は全Python288件/失敗0/予定skip22（149.469秒）を確認した。元のケース・全期限を維持し、先行の個別成功だけではなく全体を実行した結果である。元のSPM601件から製品Swiftへの追加差分はなく、今回の追加code差分はテスト境界型の1行だけ。

次の同期開始一回専用に、別の新規GPT-6.1 Sol/High reviewerがc0605c4以降のcode-only差分13行/SHA256 21d73ed26d9d7c6b77cf84a91c1ff20f9f9c6fb229ae61f16fe17fefa378a90eを確認し、具体的指摘なし。主担当が実差分の同一性、全assert/期限の維持とローカル全288件の結果を照合した。この開始だけに使用する。先行run40453620829は取り消さず残りも確認し、異なるsourceの成功を新runの公開条件へ合算しない。

## 2026-10-27 issue105/106のmain取り込みと実画面比較

PR107/source86b1f3fのiOS27 A/B、手動訂正27四件、Native691件/予定skip1、iPhone Release、Distribution288件/予定skip22は全成功。N157の元行除外caseも149.499秒で保存と再起動保持まで通過。新規Home境界は24.128秒で開始/終了を通過した。旧clockだけを公開main34c40d2へ戻した別source9cb40b1の実Homeでは、開始境界で授業中labelが表示されず元10秒の期待が失敗した（35.696秒）。N158へ実AXと到達段階/限界を保持し、旧処理を製品へ統合しない。

main取り込み一回専用の新規GPT-6.1 Sol/High ios_main_pre_actions_reviewは、code-only差分524行/SHA256 4843735d0e6bc265fd1f043854e6f2aacf5eab9e7e7ec2267c758927cfa1b1d0を確認し具体的指摘なし。主担当がmain34c40d2/head86b1f3fとdiffの同一hash、全未送信commitの空白、元の両OS/全15gateを確認し、この一回にだけ使用した。PR107はmain22cb3f8d5ed60800611c4f99af667d1d0b3bd15dへsquash mergeし、main run40461806832が開始した。PR側のiOS26とmain側の全検証は継続中であり、まだ全体成功/公開/issue105/106のcloseとは扱わない。残実行は取消ししない。

同期元のmainも22cb3f8へfast-forward。autostashのverification末尾競合は上流追記と元の追記を両方保持し、両文書の上流と同期前snapshot全行が順序を保って残ることを検査した。元の未コミット変更（失敗索引16行、verification85行）は未コミット/unstagedのまま保持し、今回所有のautostashだけを回収した。

## 2026-10-27 N160のnative Button観測整理

main22cb3f8/run40461806832は通常両OS/Native/訂正7条件が成功し、単項目26の保存直前Buttonだけ接触前のnative hittability照会で失敗、公開skip。N160へ実stage/枠/到達・未到達、N126/N152と当時/current本文の比較、候補の違いを先に記録・pushした。候補200c4c9はindexed対象で位置を探し、実際に接触する唯一のnative Buttonで全幾何/enabled/hittableを一回観測してそのまま返す。従来のnative guardは全て必須、実接触は元の一回。別表現での二重hit照会だけを除き、cached native枠とviewportを受動logへ出す。一般入力/ACK/代替候補/fixture menu・元の全期待/期限・全15の公開条件は維持した。

候補と記録の非起動branchへのpush後に、既存manual系Python39件/失敗0/skip0（23.143秒）とその中の実Swift純幾何29件/失敗0（0.206秒）、Swift構文/catalog450/check/空白を確認。実機・Simulatorの成功とは扱わない。新規GPT-6.1 Sol/High ios_native_button_pre_actions_reviewはcode-only差分43行/SHA256 6c81148d35e7f64e9fb4605bfc7a4336eb997e6c807ca269dc66397dfee90668だけを確認し、具体的指摘なし。主担当がhash/差分/元guard維持を照合し、次のmain pushによる元の正式全15の一回にだけ使用する。旧runの成功を新sourceへ混ぜず、全新source/実行/試行を確認する。

## 2026-10-27 N161のnativeブラウザ入力の固定

旧source8e01/run40474382684のLinkPreferencesは二回の実メニュー/保存/再起動/primary tap後、Safari内部BrowserView?のAX照会で停止した。N161へ実stageとU42/U54/N44・dfb185c/bf1749a/e4f2fbfの当時/current比較を先に記録・pushした。候補はUIKit controllerを置換せず、実SFSafariViewControllerに渡す通信URLだけを専用flag時の127.0.0.1入力にする。元のリンクHTTPS・製品のinApp経路選択・delegate・native Closeを保持し、誤った元リンクURL/不正なloopback設定は拒否する。実ページ内容を元30秒で要求し、元のClose10秒/消失10秒/一覧復帰と長押し/保存/再起動・全31 UIケース・全15 gateは維持した。loopback listenerはUITest processが所有し初回起動前から再起動後まで保持、tearDown/deinitでcancelし未完了clientも2秒で打ち切る。公開アプリのSafariLinkView/LinkOpeningModeの本文は変更しない。

候補と記録を非起動branchへpush後、元Swiftのserverを実行するGET/route拒否/bytes/停止対照と、実生成factoryの元HTTPS保持/不正URL拒否を個別確認した。さらにmanifest30件/失敗0/skip0（46.399秒）、shell runner14件/失敗0（37.908秒）、Swift/Python構文/catalog450/check/空白が成功。LinuxのfactoryではSafariだけ非実行OS境界stubであり、実UI検証とは区別する。次の限定一回専用に新規code-only reviewを行い、両Runtimeの元LinkPreferences全操作を確認する。

N161の次の限定一回専用に、新規GPT-6.1 Sol/High ios_loopback_browser_focus_pre_actions_reviewがcode-only428行/SHA256 b53404d80907fdfccc01e8d80bb4d6f3e23e0a401ad5cbc6eb53fc5b7c980221を全体確認し具体的指摘なし。主担当が現diffのhash一致、loopback/元HTTPS境界/実SFSafari/native Close/元30秒・10秒と全case/gateの維持、global deadline/所有FD cleanupと実local結果を確認した。元LinkPreferences一件×両OSの限定workflow開始一回にだけ使用し、後のmain push/公開へ転用しない。

## 2026-10-27 loopback入力確認後の正式検証開始

新規main専用Sol/Highの差分hash一致と未統合全commitの空白を確認し、通常fast-forwardでmainを7d4eca01e4bae3941ccad85f363190149a9becaeへ更新した。正式run40491344629/attempt1は10:48:38Z開始。最初のDistribution/job122145770805は10:51:09Zにsuccess、Python全291件/予定skip22/失敗0（140.154秒）、catalog450が成功した。完了logを一度取得済みで、残りの通常両OS・訂正四件×両OS・Native・iPhone build/公開を同一source/run/attemptで確認する。元31 UIケース・全15gate/各期限は維持し、限定比較の成功を合算しない。

元作業領域のmainも同sourceへ同期した。事前backupを取り、autostash570f1ceのverification末尾競合は上流と元追記を両方保持した。セクション間の元空行も戻し、両文書について同期前の全文と新HEAD全文の全行が順序を保って残ることを検査した。元の未commit/unstaged16行と85行はそのまま保持し、今回所有stashだけ回収した。

Issue66はCoreの同一入力再利用/世代・設定変更の無効化/架空入力、67は実revision coordinatorの合流/TTLに対応する受け入れ項目だけ確認済みに更新した。Time Profiler/SwiftUI/フレーム比較と未完了のUI条件は未チェックのまま。API48も一般CI/本番配備の成功だけ確認済みとし、PR50の撤去差分と実機受け入れ未了を区別した。物理iPhoneを接続したMacは利用者回答で無し、追加の同じ質問はしない。

同じmainのNative/job122146853327は10:56:18Zにsuccess。全691件/予定skip1/失敗0（124.820秒、SPM準備込み280.1秒）。ExpiredCheckingDescribesThePastWithoutDiscardingSuccessfulEvidenceとConfigureCannotConsumeAnUnpublishedStartOrEndBoundaryも完了logで個別成功を確認し、全ログは一度だけ取得した。11時前の再確認でAPI/iOSともopenのDependabot PRは0。通常UIと訂正の残jobは継続し、queueを成功へ数えない。

正式7d4eca0の手動訂正27四件も全てsuccess終端。元単項目696.403秒、三項目475.090秒、明示選択994.620秒、原本変更372.301秒で、元の実入力/各ACK/背景/採用/保存/再起動と完了照合を維持した。同じ失敗OS26のN160確認はこの時点で未実行なので、27成功で代用しない。

通常27 B/job122146853220は11:28:58Zにsuccess。元基本6件/失敗0（693.043秒）、設定320.036秒、文字サイズの既存段階、実VoiceOver68.929秒、通知181.268秒とOS文字サイズ3段階が通り、B内15 XCTest完了を照合した。N161の元LinkPreferencesも166.771秒で実HTTP200/205bytesのページ表示とnative Close/一覧復帰、listener回収まで成功した。これは正式公開の15必須jobとは別のB内完了数であり、通常27 Aと26側は未完了。新しい完了logだけ各一度取得し、通常26 B/job122163057616は11:29:00Zに開始した。

## 2026-10-27 年度入力の限定観測と正式検証の区別

source7d4eca0の正式run40491344629は全15表示job終端、8成功/通常27 A失敗1/依存・構成skip6、artifact0、全9実job logを一度取得済み。N163の初回年度field tap後のKeyboard10秒待機だけ失敗し、後続の通常26 Aと訂正26は未実行、新規公開無し。通常26 BはLink90.330秒/通知228.916秒/OS文字サイズ3段階/正確な15 XCTest完了で成功し、VoiceOver26の元予定skipを成功へ数えなかった。

N163の新しい観測source d4c1bce/run40501639254は、SDK27.1/Runtime27.0の元直前case197.511秒・元CacheCorruption160.451秒、計2件/失敗0で成功。実UIKitTextFieldの同じ一回tapにbegan/ended（196.67,231.33）、編集開始、Keyboard will/did show、実変更が続き、修復/他年度保持/保存/一回再起動も通過した。host preferenceは双方unavailableであり接続なしとは判断しない。旧失敗時は同じ通知を採取していなかったため、今回非再発を恒常解消やroot cause確定としない。

fixtureを共有するmanual generatorへの影響も追加照合し、設置Swift6.1.2を明示した既存manual project17件/失敗0（0.451秒）、manual input lifecycle3件/失敗0（8.416秒）が成功した。元年度入力case本文/10秒/4桁/全31caseと全15gate、製品/Vendor/Package/projectは今回変更していない。次の通常検証でも同caseだけの固定通知/既存touch観測を維持し、元入力方法や期限を推測で変更しない。元失敗OS26のN160別比較run40502795972の結果を確認してから、新規main専用review/正式全15へ進む。限定結果を正式合格へ代用しない。

## 試験PDFの表単位の適用範囲（作業中）

Linux Swift6.1.2の初回作業検証は、certified側periodHeaderのInt?を
String(repeating:count:)へ渡したコンパイルエラーで停止した。
共有のexamStructureへ検出を集約し、certifiedの固定呼出しは元のInt引数へ戻した。
機密資料はリポジトリ外で読み、本文・画像・派生データを公開検証へ使用しない。

2回目は608テストを実行し、16失敗（うち1件は新しい可変範囲復旧入力の
Builder停止）。Validator9／特殊Parser35への更新に対して旧固定版数の期待が残っていた。
未知クラスの拒否自体は維持し、specialScopeの分類とcertifiedの既知集合subset検査を修正する。
可変範囲復旧の停止は原因確認中。旧テストの版数以外の期待を緩和しない。

最終のLinux Swift6.1.2検証は609件・失敗0。途中の142件限定成功とは分けて記録する。
同一の一時SwiftPM checkout／buildを再利用し、全公開テストを実行した。
追加ケースは5ページと順序変更6ページ、可変列・日付、同クラスの別日分割、
scopeのJSON／SQLite再読込、欠けたscope保存の拒否と旧正常結果保持、
クラス・日付の欠落、重複、総ページ数の矛盾、復旧Evidenceからの全枠証明。
旧ケースの授業・原文・時刻・拒否期待は維持し、Parser／Validatorの版数と
「現行版では再試行しない」期待だけを更新した。通常・返却の回帰も同じ全体実行に含む。

公開用Python検査は初回314件（予定skip23）で2失敗。
編集途中の枝一覧の未再生成は再生成後の2件で成功。
未変更のRuntime準備mockのpartial-pendingは、Swift検証終了後の単独実行で
同じcaseの全入力が63.116秒・失敗0。期限や期待値は変更していない。
記録L20261113-runtime-mockの単独成功を、負荷に関係しない恒常解消とは扱わない。
枝番号一覧とテスト一覧のwrite／check --base ba27dc0、git diff --checkも成功。

機密PDFはリポジトリ外でのみ読み、Windowsの本番読取・解析の成功を確認した。
同じローカル取得の文字・罫線を名前付きpipeでメモリ転送し、iOSの共通Strict Parserの
成功を確認した。派生JSONをディスクへ保存せず、本文・原本・画像・抽出結果・
原本hash・授業件数を公開テストや文書へ転記していない。
この照合はApple PDFKitによる読取成功の証明ではない。
Apple SDKビルド、PDFKitでの原本読取、iPhone実機・画面照合・配布・Actionsは未実施。

最後にクラス境界の縦罫線・日付境界の横罫線を取り去る陰性入力も追加し、
対応するSwift1ケースとWindows1ケースを限定実行して両方成功。
全体実行後は製品コードを変更していない。
非公開照合用の一時プロジェクト・pipe・テストソース・ログは作業終了時に削除した。
元の添付資料は変更・削除していない。

## 試験PDF修正の配布準備

利用者が両アプリの配布を指示。iOSは既存mainのAltStore配布経路で全15必須検証を維持する。
直前のba27dc0／42447955585は同じSDK27.2・Runtime27.0/26.5の全15成功。
検索語ApplicationFixture／fixture／special／保存で失敗索引を確認し、
今回のscopeを省略した旧fixtureに直接対応する失敗記録はなし。
N239のSwitch実配送問題は直前の成功で確認された範囲を維持し、UI操作や期限は変更しない。
画面用fixtureの17クラスは従来の非正規placeholderから既知の正式IDへ置き換え、
クラス数と3_ITの授業・通常木曜日の期待を維持したまま、表のscopeを明示する。
年度境界を跨ぐ空欄padding日だけは資料の年度内に制限し、授業当日から年度を決める。
公開CIへ機密原本と派生データは送らない。公開物は架空fixtureとアプリだけに限定する。

配布前の指定レビューで、空の先頭／末尾の実罫線行を対象外にできる点と、
可変scopeの保存検査が返却へも広がっていた点の指摘を受けた。
本文表の罫線の上下端まで日付行が揃うことをStrictと復旧で検査し、
返却の保存には従来の17クラス・5日を追加で要求する。
従来の幾何fixtureは5日分の授業の下に日付も本文もない6行目の罫線があったため、
陽性fixtureの外枠を5行で閉じた。全科目・教員・教室・時刻・件数の期待は維持し、
別の陰性ケースで先頭・末尾の日付と本文が消えた実罫線行を拒否する。
独立PDF generatorと239.1対照の入力・期待は変更しない。
返却の1クラス・1日scopeの保存拒否と再起動後の旧結果保持も追加した。

指定の新規GPT-6.1 Sol／Highレビューで上記2点の修正を再確認し、追加の具体的指摘なし。
セル別に分割された上罫線を同じ高さの区間として走査する陽性／陰性も追加した。
最終のLinux Swift6.1.2は613件・失敗0。公開Python314件は予定skip23・失敗0、
枝一覧2件・test_catalog check --base ba27dc0・差分の空白検査も成功した。
この変更を同一ソースの全15必須検証と既存AltStore公開経路へ進める。

## 利用者指示による今回の全差分の再確認

今回のiOS40ファイルとWindows17ファイルを、実装・呼び出し元・対応テスト・文書の単位で読み直した。
試験の可変scope、返却の固定件数、旧正常結果の保持、旧採用結果の再証明、Parser版による同一hashの
再解析、原文／独立fixtureの分離を照合。Strict枝とテスト一覧の整合性も確認した。
元UIケース本文、操作helper、必須公開gate、公開scriptと独立した旧Strict参照には今回の追加変更がない。

再確認で、focused手動workflowの旧独立prepare stepへの文字列契約が同じテストメソッド内に
残っていたことを確認した。メソッド全体と全callerを照合し、元26/SDK26.6の準備省略、
26/SDK27.2、27の分岐も実workflow shellの動作検査へ含める。UIの期待・元の期限は変更しない。

Windowsでは、特殊PDFのtight矩形をpaintにも使ったため輪郭への上塗りを見落とす回帰を
架空実フォント入力で確認した。変更前の同じ入力はP01、公開19bd60bは受理だった。
CTM/線幅/join/miterを含む輪郭の上限をpaintへ適用し、完全な同色mode2の塗り本体の例外を保持する。
共通paintの部分背景拡張は特殊だけへ限定し、通常の既存受理規則と版を維持する。
Windowsの修正前回帰は2失敗/陽性1成功、修正後の可視性87入力は成功。全体検証と再配布はこれから行う。

提供された機密PDFやその本文・画像・hash・実授業件数は、公開回帰・CI・配布物へ含めていない。
UI失敗N240〜N243と局所検査の結果は失敗索引に保持し、限定や別実行の成功を公開条件へ合算しない。

全差分の再確認後はSwift613件（78.489秒）とPython315件（187.851秒、予定環境skip2）が成功。
WindowsもCore228／Integration382／Platform5、Python23、notice13、公開tree・noreply・catalog164が成功。
幅のある塗り罫線の中心への上塗り拒否も新しい陰性2件と辺接触の陽性で確認した。
提供PDFは修正後のWindows本番Parser10で非公開のまま成功を再確認した。
両方の新しい配布用CIはこれから行い、公開済み旧版と今回候補の検証を混同しない。

配布前の限定Apple検証は、両SDKのnative711件、ThreeFields26、LinkPreferences26、
SelectedHighConfidence26がそれぞれ成功した。各限定の実行・sourceと限界は失敗索引N240〜N243へ記録した。
最新89066f3のSelected限定は1111.610秒で元ケースを完了し、所有cleanupも成功した。
正式486の指定レビューは最終code-only差分に具体的指摘なし。全14公開前検証と公開jobは
これから同じ正式run/attempt/sourceで実施し、限定成功を合算しない。
Windowsは3e1b0fcのCI43387324818と配布43387984205が成功し、通常Latest10461を公開した。
6添付の匿名取得、全hash、ZIPのsource/architecture/全payloadとtagのcommit一致を確認済み。
機密原本と派生データは公開物へ含めていない。iPhoneのAltStore実導入・更新は未確認。

## #113 時間割変更の確認と個人修正

旧版0.1.495から「内容を確認・修正」へ統合。失敗索引を `rows|ChangeRows|Switch|relaunch|26.5|27.0` で検索し、N146・N153・N212と、0.1.495までの103行除外・第4行の学年入力・再起動の履歴を参照した。今回は同じボタンを経て、グループ内の選択と部分入力、修正済みからの再編集まで進む。スイッチは実際のつまみを一回ドラッグし、値の遷移を確認する。正常結果への反映・取消・再起動は従来と同じ実ストレージを使う。

Linux Swift 6.1.2では架空XLSXによる学年列挙、曜日だけの行の分類、数式の保護、個人修正の対象と行移動を検証。旧版の除外と訂正の移行、空結果・古い資料の拒否は既存のParsingTestsと保存・再起動のテストを継続使用する。Swiftのプレビュー受付4ケース、カタログ整合、SwiftUIの構文をローカルで確認した。シミュレーターの結果と配布結果は公開確認後に記録する。

11月17日の追加検証では、前回の限定実行43904353745を確認した。iOS 26.5は完走し、27.0は最初のグループ行選択のUISwitchにbeganが届いた後に実値が変わらなかった。検索語・N146/N212/N239・旧実装との比較を失敗索引に記録した。グループ内の一時選択をチェックマーク付きButtonにし、UIテストは一意で操作可能な行を一度押して選択traitを確認する。個別編集の曜日・除外設定には従来の実Switchを使用する。

Linux Swift 6.1.2の固定ソース（tree 135d567f）で639件成功。このうちXLSXのParsingTestsは55件。架空資料で、元の授業行を空欄にした場合の誤集約防止、数式の有無と各行の日付による補完可否、同じ欄のエラー重複の抑止、補完解除後の行単位の状態を確認。Linux Python全316件は失敗0件（環境依存skip 2）、UI操作の契約31件も成功。カタログ459ファイルの整合、SwiftUIとXCTestの構文を確認した。

限定43966956235では両OSで最初の再起動まで成功し、再編集のスクロールが入力欄に届いて失敗した。実Formの原本ラベルから操作する修正を、限定[43972098766](https://github.com/n624-dev/takupoke-ios/actions/runs/43972098766) attempt 1（c3750ec9、配布SDK 27.2）で再検証した。iOS 26.5.0は354.438秒、27.0.0は644.198秒で元ケースの全操作が完了した。103行の除外、取消と確定、選択した学年の入力、最初の再起動、除外行の復元と曜日補完、2回目の再起動後の値を確認。前回の行選択と再編集の失敗箇所を含む。修正後のPython全316件は失敗0件（環境依存skip 2）、カタログ459ファイルの整合も確認。個別検証の成功とは別に、配布には同じ正式実行・試行・コミットの全15項目が必要である。

11月17日11時44分（日本時間）、[0.1.496（496.3）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.496-build.496.3)を正式Latestとして公開した。[正式496の試行3](https://github.com/n624-dev/takupoke-ios/actions/runs/43976182508/attempts/3)の必須15ジョブは同じコミット4899da2b・実行ID・試行で成功。初回のPDF教員確認27・通知26Bは試行2で完走。試行2のXcode実行先不明で起動できなかった選択訂正26は試行3で完走した。通常画面の両OS・原本変更・文字サイズの検証も含む。

公開後に、固定AltStore SourceがタグのSourceとバイト単位で一致すること、正式タグ・IPAに埋め込まれたコミット、版・ビルド番号を照合した。4添付を匿名で全件取得し、配布検査でSHA-256、構成とサイズを確認。IPAは17,595,620 bytes、SHA-256は b087fbb98715afe59e3e77291fa40b52fd74fc71ddbac1de9853887e0f634525。物理iPhoneでのAltStoreからの更新と学校配布の原本での表示は未確認。

### #114–116　時間割変更の原本・週移動・授業差分

c062e23を起点に、ChangeNormalizer、TimetableView、TimetablePresentationでテスト一覧を検索した。UI失敗索引はChangeWorkbook、ChangePreview、曜日、week、gesture、HomeTimetableAndWeekCalendar、MergedCardsで検索し、N151・N165・N171の詳細閉鎖後の週ボタン、#113の行選択・再編集での画面外要素を照合した。月日を実際の入力欄で確認し、指を離す操作は既存カレンダーで表示週の変化を照合する。変更一覧・週・ホームの実操作は架空の同一教室変更で検査する。iPhoneへのAltStoreインストールは実機未確認。

Linux Swift 6.1.2で固定した作業コピーの全643検査が成功（失敗0件）。Python検査は316件（2件skip）が終了した。期間ごとの候補と実際の出典、重複セルと別の物理行、1900／1904起点、履歴再読込、個人修正、更新日と授業日を別々にテストした。限定CIの結果と正式な配布の状態はGitHub Actionsに記録する。

限定[44019728566](https://github.com/n624-dev/takupoke-ios/actions/runs/44019728566)の試行1、SDK 27.2。架空XLSXの103行除外・個人修正・再起動・再編集は26.5で581.391秒、27.0で555.046秒で成功し、原本と編集欄の日本語日付も確認した。ホーム・週・変更一覧から同一教室の前後／理由／更新日時を確認するケース、短いドラッグと確定ドラッグで表示週を照合するケースも両OSで成功。4種の結合カードの詳細は26.5で成功し、27.0では3番目の試験返却カードで10秒以内に操作可能性を確認できなかった。観測時刻・実枠・対処の差は失敗索引に記録した。

以前の修正の年月日は、元の年度を履歴に保持し、年を含まない原本・修正値も保存した年度で表示する。旧保存形式から引き継ぐときは保存済みの年度を採用する。別年度の原本に履歴を移した後に保存・再読込するケースと、本物の名称パッケージを保存・読み込んで変更行の明示値と通常時間割の補完値を同じ一覧表示経路で比較するケースを追加した。

週端移動は指を離した時点の距離で判定する。テストでは画面幅内の週・隠れた列がある週、両方向、引き戻し、縦方向、移動不可の端、長く引いても1週だけのケースを同じ判定関数で検査する。ライト・ダークで全メインカラーをSwiftUIの実色に解決し、文字とリングに使う色の明るさを通常・高コントラストで検査する。UI失敗索引は週移動・ring・コントラスト・メインカラーで検索し、通知設定のメインカラー選択と保存は既存テストを引き続き使う。

[44023930341・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44023930341)は5ジョブが成功。修正後の結合カード4種はiOS 26.5で100.797秒・27.0で102.878秒、行修正と再起動は26.5で550.566秒・27.0で453.984秒で完走した。通常の授業・試験・試験返却・補講を一度ずつタップし、実際に開いた詳細と科目を確認した。

配布候補のLinux Swiftは644件で失敗0。Apple側の[44025045066](https://github.com/n624-dev/takupoke-ios/actions/runs/44025045066)のネイティブ検査は744件、環境条件によるskip 1・失敗0。日時と履歴、実際の名称パッケージからの比較、横に隠れた列と引き戻しを含む週移動、全テーマのライト／ダーク・通常／高コントラストの色の照合を含む。

最終の限定[44028700493・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44028700493)では、配布SDK 27.2、iOS 26.5・27.0とも対象3ケースの全操作が成功した。タブから最初の授業を開き、カレンダー、短いドラッグでの据え置きと確定ドラッグによる前週移動を、26.5で75.115秒・27.0で90.434秒で完走。3経路の教室詳細と全4種類の結合カードも両OSで完走した。最終のPython全316件は失敗0・環境依存skip 2。正式版は別途、同一実行・試行・コミットの必須15ジョブと配布物を照合する。

2026年11月17日19時30分（日本時間）、[0.1.497（497.2）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.497-build.497.2)をAltStore Classic向けの正式Latestとして公開した。[正式497・試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/44031490084/attempts/2)の必須15ジョブは同じ実行・試行・コミットf47d58eeで成功。初回に時間切れになった3経路の変更詳細は、試行2の通常27Aで147.424秒で完走した。iOS 26.5と27.0の通常画面、両OSの手動修正、Appleネイティブ744件（skip 1・失敗0）、配布と公開を含む。

正式タグとIPAに記録されたコミットが一致することを確認。公開された4添付を匿名で取得し、配布メタデータに記録されたIPA・アイコン・Sourceの各SHA-256と、IPAの版・ビルド・構成を検査した。固定URLのAltStore SourceはタグのSourceとバイト単位で一致。IPAは17,696,730 bytes、SHA-256は `40479de17e14f30b4cd4dc63ce5bf4bc9c979f6339ebcb490d889a63b6c4a22d`。GitHubの#114・#115・#116はいずれもclosed。物理iPhoneでのAltStoreからの新規導入・更新は未確認。

## Issue 117・週選択と端からの週送り

0.1.496と0.1.497の週選択、端を引く処理、表示週を変えた際の横スクロールの寿命を比較した。失敗索引では `HomeTimetableAndWeekCalendar`、`calendar`、`week-change-details`、`TimetableUsesSystemTextSize`、`grid` を検索。N151・N165・N171・N174、497の限定で初めの授業の取得に時間を要した記録を参照した。今回も元のグリッド内で一意な授業を取得し、一回のタップ、カレンダーの実表示、短いドラッグと確定ドラッグ、元の待機期限を維持する。逆方向も実ドラッグで移動させて両週の読み上げ日付を照合する。システム文字サイズのケースは同じ画面スナップショットで日付と移動ボタンの実枠を読む。ネイティブの時間割検査に、日付の月／年またぎ、可視授業部分の中央、実際の両端のずれに基づく進入位置を追加した。実機での導入と操作感は未確認。

LinuxにSwift 6.1.2と同版のSQLite共有ライブラリ・開発ヘッダを一時展開し、固定依存のコミットを照合した。時間割Swift 38件、Linux全646件が失敗0。Swiftコンパイラ有効でPython全316件は失敗0・専用環境の2件skip。端末幅と最大文字サイズを組み合わせた際には、独立段の日付ボタンまで選んだ後にだけ数字を横幅に合わせられるようにし、カレンダーアイコンと両端の日付を残す。左右のメインカラーは従来と同じくラベルへ直接適用する。

配布候補のLinux Swift 646件は失敗0、Swift有効のPython全316件は失敗0・専用環境の2件skip。限定44121543599（SDK27.2、iOS26.5/27.0）の実際の週選択・授業・短い/確定ドラッグ3件は各OS成功。4段階の文字サイズは各OSで4枚ずつの描画PNGを長さ・SHA-256照合して確認し、通常・最小は11/16〜11/22、XXXL・アクセシビリティ最大は11/16〜22の両端が読めた。同月・月またぎ・年またぎ、見えている授業領域の中央、横に広い週、引き戻し・学期境界はSwiftの各ケースで照合した。

両OSの終日行事週と通常週との実往復、日付、到着後の高さを確認した。通常は26.5の両方向で実レイヤー間隔と途中位置を測定。視差軽減はiOS27.0で録画44126837688の両方向とも横位置が一定のまま色が段階的に変化した。OS別の補助観測の失敗や到達点は失敗索引に記録。正式の全検査はこの限定と別に実行する。実機での操作・AltStore端末への導入は未確認。

補足の独立収録44131600646でiOS26.5の視差軽減も終日週との往復、横位置を保ったフェードの中間色を両方向で確認した。27.0通常表示は実操作が完走し、録画の前週方向で新旧の表示が右へ進んだ。翌週の補足動画は読み取りエラー、一方の表示が端から出る前の位置記録も不足し、27.0通常の両方向の動画検査は未完了。26.5通常の両方向のレイヤー計測や、両OSでの週移動成功とは区別する。

正式498試行1のiOS27通常UIはA/Bとも成功。手動訂正の別の2ケースでは、画像と強調枠を個別に照会している間に10秒の観測期限に到達した。修正は実画面のスナップショット内で、スクロール領域、唯一の画像、そこに属する唯一の強調枠、包含と拡大後の幅増加をそのまま検査する。アプリ本体の差分はない。LinuxのPython 316件は失敗0、環境依存の2件skip。

限定44139473518・試行1（60718a12、正式SDK27.2/iOS27.0）で、単項目の入力・同意・バックグラウンド復帰が653.252秒、高信頼の複数欄、4件目の拒否、再起動保持が1158.078秒で各1件、失敗0。どちらも元の物理操作・原画像・実際の強調枠・拡大・戻しを通過した。正式版は別の全体実行で確認する。

#117 の正式499ではiOS27.0通常A/B、訂正4件、Native、Distributionが成功した。26.5は訂正3件が成功し、高信頼欄のコンテキストメニューは失敗。通常A/Bはジョブ全体の時間上限で終了し、全15条件を満たさず公開しなかった。準備・runner起動・個別ケース・終了処理を含めた実時間と正式497.2/498/N217を比較し、26の通常2ジョブの合計上限を80分とした。OS27は60分、個々のUI条件と期限・通知・文字サイズ・ケース数・同じ実行の全件検証を保持した。コード差分を新規GPT-6.1 Sol/Highが確認し、指摘なし。LinuxでSwiftを有効にしたPython316件は200.062秒、失敗0・専用環境の2件skip。test_catalog check --base 6464d71も通過した。長押しの確認は、ランタイムカタログ取得前の失敗を記録したうえで同じ指定build/入力条件の独立実行44165907025で継続する。

独立44165907025・試行1、337cd80c、SDK27.2/iOS26.5 build23F77で、元の高信頼欄の訂正テストが1056.299秒、1件・失敗0で成功。20:40:54Zにケース終了、20:40:59Zに実行identityと全件終了照合、20:41:44ZまでにSimulatorと所有ファイルを回収。準備・runnerは2052.8秒、所有runtime export回収も成功した。正式499と同じアプリ、同じ科目Textへの2秒長押し、メニュー条件、期限で、期限後だけの診断追加は発火しなかった。今回の成功範囲を元のケースに限定し、正式mainの全15検査は独立に実行する。

## Issue 118・テーマの即時描画と準備済み週ページ（2026-11-18）

調査基準は公開0.1.500 / 6dd809f354ad468367009d44e6be770bcc4a77d2。編集前に test_catalog.py で MainColor / TimetableView を検索し、失敗索引を MainColor / WeekPull / WeekGrid / N122 / N123 / #117 / testTimetableCommonClocks で検索した。N122は保存確認前の終了、N123は生成targetの登録漏れであり、今回の開いた画面への描画更新とは区別する。#117の取り付け前計測・短いフェードのサンプル不足・動画時刻とPTSの不一致も参照した。

共通の MainColorModel と適用Modifierを製品Appと架空fixture Appで共用する。既定は保存キー削除とnil tintを維持する。仮定したガラス輝度への黒混合を取り除き、OSの選択色を保持する。旧コントラスト数式を合格条件にした1ケースは、今回の利用者指定に対応した全色の実色一致へ置き換え、共有モデルの即時通知・保存・既定解除、起動済み時間割の実PNGの色比較を追加した。読み取り専用のfixture保存probeは描画の証拠に数えない。

週は同じSwiftUIツリー内に日付IDで最大3ページを保持する。各ページの見出しは自然高を同一Layout内で測り、全列を配置してから本文を置く。共有高さのState更新、離した後の移動先生成・画像撮影・画像から実表示への交換はなくす。横移動中は元の週ブロックの高さを保ち、到着後の高さ調整を一度だけ行ってから表示週を確定する。行事一覧も同じブロックに含める。別の週選択・表示条件変更・画面を離れる操作は古い移動を中断する。

新しいUIケースは実際のpan終了を準備処理より前に記録し、UIViewのpresentation layerの本文原点をdisplay linkで観測する。releaseから初動まで、途中の異なるx、横移動中のyと採取間隔を検査する。記録は架空fixtureへだけ注入し、生成前後の差分を復元して製品の判断・タイミング・移動値を変更していないことを検査する。短い週と通常週の両方向を実ドラッグし、保持中のバッジの実PNG・表示範囲・余白を採取する。従来の授業詳細、カレンダー、短い引き戻し、文字サイズ、行事週の高さの検査も残す。

この節の実装は候補であり、実行結果は以下に追記する。iPhone実機への導入・AltStore上での更新操作は未確認。

ローカル初回のSwift検査はテスト開始前にGRDBSQLiteの `sqlite3.h file not found` で停止した（Linux Swift6.1.2、87.4秒）。製品の型検査やテスト失敗とは扱わず、同じ版のSQLite開発ヘッダと共有ライブラリを一時領域へ用意してから再実行する。配布前レビューは新規GPT-6.1 Sol/Highへコード差分だけを渡し、指摘なしだった。
Python全317件のうち固定総数比較1件を修正し、影響するmanifest32件を再実行して失敗0を確認した。他の314成功と環境依存skip2は初回の結果。新規2件のB所属も要求し、元32ケースと正式ゲートを残した。Swift構文parse・test_catalog check・作業差分の空白検査は成功。追加の総数修正差分も同じ未開始CI向けの新規レビュー担当が確認し、指摘なしだった。

継続作業では未pushの4af66eb3と全648件のLinuxログを引き継いだ。配置の6失敗を失敗索引へ記録し、同じ12入力の四辺を直接照合した。原点を移した矩形の包含APIによる6失敗に限定され、余白10ptの条件と製品式は維持する。新規GPT-6.1 Sol/Highへ公開版からの不変コード差分だけを渡し、意図外の実装・期待値注入・検証弱体化の指摘はなかった。追加差分も確認してから限定Actionsを開始する。

四辺の直接検査へ変更後、Linux Swift6.1.2の全648件は82.088秒、失敗0（準備・ビルドを含む272.3秒）。Swift有効のPython全317件は218.735秒、失敗0・専用環境の2件skip。test_catalog check --base 6dd809f3と未送信commitの空白検査も通過した。同じ未使用の新規reviewerが追加の四辺検査も確認し、10pt条件を維持しているため弱体化なしとした。コメントは未確定の演算原因を断定しない表現に主担当が訂正した。次はこの差分の限定検査を両OSで実行し、これらのLinux結果をApple描画や公開成功の代用にしない。

限定44219539602・試行1は初回pushの比較元が全桁ゼロのため、Ubuntu上のテスト一覧で終了。依存のApple検査は未実行。`WeekAppearance / week-appearance-probe.yml` でテスト一覧、`assigned_once / カタログ / 新規ブランチ / rev-parse` で失敗索引を確認した。固定件数の過去の不一致とは別に、今回は比較元のGit参照が無効だった。限定だけmainとの共通祖先を検査に渡し、同じ初回push条件で462登録・一覧の整合とカタログの14件をLinuxで確認した。

再試行前の新規GPT-6.1 Sol/Highはコード差分 `7fb282d95444cf319ff62f57b110b75aff1f614bbe767f3223d67d532d57705d` を確認。実測前の期待座標や色の注入はなかった。色の既存暗色化用比率と高コントラスト条件の削除、横移動の検査が到着・高さ調整を含まない点、ガラスの実画像は目視を要する点を確認した。公開の可否は両OSの実測と残る受け入れ条件を照合したうえで判断する。

Linux Swift 6.1.2で計測器のrelease座標の型曖昧とJSON化を再現したため、座標をOptionalで保持し、実測した値をDoubleで記録する。有効な点と取得できない点のJSONをローカルで照合した。案内は確定時の文言の実寸を引き始めから確保し、準備前後で位置を保つ。観測側は枠と準備状態の両方を見て、同一枠で確定した場合も画像を記録する。元の操作、座標の必須条件、余白、時間の上限は維持する。

カタログの対応を確認し、Swift構文と生成・選択のmanifest 32件（33.219秒）が成功。別の新規GPT-6.1 Sol/Highがコード差分 `5f12c25a12ebb3b2288e8604c208651fda96e147fd098a9696633abf72d67e14` を確認し、位置の期待値注入・検査緩和・操作やアニメーションを書き換える観測は指摘されなかった。ガラスの実描画と時間は両OSで確認する。

Debian 13に用意したSwift 6.1.2とSQLite 3.53.4で `test-parsing.sh` の全648件が成功（試験129.750秒、準備込み492.7秒）。対象は24a7a01のSPM入力で、947a3bbのUI専用差分はSPMの入力に含まれない。継続中に同じ作業ツリーで実行したPython全317件も失敗0・環境skip 2で終了（446.752秒）。947a3bbの生成に直接関わる32件は固定した差分でも確認した。

947a3bbのiOS 27.0はXCTestコンパイルまで進み、別ファイルの `gridMetrics` を呼べなかった。確認対象が同じテストターゲット内にあるため、既存関数のファイル内限定を解除した。取得する実グリッド、行事だけの週を往復する操作、期待値は同一。変更後のSwift構文、カタログ462登録、manifest 32件（23.963秒）は成功した。
開始前の新規GPT-6.1 Sol/Highがコード差分 `d806aeb6232e0f2fed5847f4e5e6680f95432a4211e1ff85d29d4bac8a7db2ae` の公開範囲、同一テストターゲット、元の計測と判定の保持を確認した。

[限定44234763926・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44234763926/attempts/1)、b633489c、SDK 27.2。両OSでメインカラーの再起動なし切替・保存・選択週の保持・選択タブとカレンダーの実画素比較が成功。26.5のオレンジと27.0の緑の画像を長さとSHA-256で復元し、左右の週ボタンと日付、タブの発色も確認した。source contractsとApple Nativeは成功。ほか3ケースは両OSとも準備済み週がアクセシビリティ階層で重複し、実ドラッグより前に停止した。週単位の読み上げコンテナを設け、表示中の1週の子要素を公開する。各子の値に伝播した全体の週値を除去し、各子のラベル・計測JSONを保持する。修正後のSwift構文、カタログ462登録、manifest 32件（18.664秒）は成功した。
開始前の新規GPT-6.1 Sol/Highはコード差分 `d9fd3f7ef5e55a1422589ac91a57746c5f704ad2773938e42fbfa80de5a33aa7` の週単位の読み上げ範囲、現在のScrollViewと授業の識別、実測値と既存条件の保持を確認した。

[限定44238306393・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44238306393/attempts/1)、678686aa、SDK 27.2。27.0では現週だけに授業カードがあり、計測JSONも出た。非表示の週の空ScrollViewと計測要素が残るため一意条件には届かなかった。週送りは実ドラッグに到達し、releaseから1ptの動きまで100.955875ms。上限100msのため失敗。色変更、source contracts、Apple Nativeは成功した。

現週だけが格子の名前・IDを持ち、UIKitのScrollViewでも非表示週のアクセシビリティを閉じる。生成fixtureの計測は同じ表示条件で現週だけから読み出す。週送りは準備座標を設定した次のdisplay linkで開始し、2回目のコールバック待ちを除く。測定の開始点と100msの上限を保持し、XCTestログに実測JSONを出力して逆方向の動きも検出する。Swift構文、カタログ462登録、manifest 32件（19.039秒）は成功。

同じ限定の26.5は配色成功、授業と計測は重複、週送りは118.459833msで失敗。全ジョブの終端を確認した。新規GPT-6.1 Sol/Highの指摘から、逆行の判定は実際のrelease位置を含む移動元と移動先の両方に適用した。主担当の構文・空白検査と最終コード差分 `0bf7839933c63e67aa1d1f8c50a6f1fc08fe2971e83cd70f4fe3a27b7b2643a9` の再確認が完了した。遷移中は入力を止め、到着時に現週の読み上げを公開する。

[限定44241344073・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44241344073/attempts/1)、5868aae7、SDK 27.2。配色は両OSで成功し、27.0は既存の授業詳細、週ピッカー、短い/確定ドラッグを完走した。26.5は授業詳細を閉じた後の週ピッカーの実操作可能性の照会で停止。両OSの休業週は大きな文字で実枠x31対期待95、週送りは27.0で初動108.263ms、26.5で準備済みの移動先が待機位置から逆方向に変化し失敗した。全ジョブの終端を確認。原因照合と後続候補の根拠は失敗索引に記録した。

候補ではrelease時に表示層のスクロール量を利用し、移動元のスクロールだけを止める。隣週は対応する画面外の位置で待機し、確定まで読み上げは選択週を維持する。案内をウインドウとoverlayの実座標で照合し、実画像のPNG化は週移動を計測した後へ移した。限定CIは同じ所有SimulatorのPNGをXCTestの実測記録の長さ・SHA-256と照合して出力する。枠の幅の更新と実描画枠の通知を独立して受け、元の収まり・100ms・逆行・行事・列揃えの判定を保つ。LinuxでSwift構文、シェル構文、カタログ462登録、manifest 32件（18.637秒）、runner 18件（63.630秒）が成功。PNGの確認処理は2枚の正常入力・改変・欠落・元のUI失敗の保持を架空入力で確認した。

新規GPT-6.1 Sol/Highは開始前のコード差分と追加修正を確認。最終差分 `84dc4b38b035f3d8044703a0609ae9416e0cebc6c6111716db1872ebeb97af64` で、待機位置、表示層のrelease座標、両OSの判定と実画像の照合に検査弱体化や期待値注入の指摘はなかった。

利用者の指定により、後続の限定ワークフローはApple SDKが必要なNativeとiOS 26.5・27.0の実UI検査を実行する。テスト一覧、Python、Linux Swift、生成・配布の契約検査は主担当が同じソースを固定したLinux作業コピーで先に実行する。正式公開は既存 `ios-release.yml` の同一run・attempt・commitの全15項目を使う。以後の開始前レビューはGPT-6.2 Sol/Highを指定する。

[限定44245631871・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44245631871/attempts/1)、06027138、SDK 27.2。iOS 26.5・27.0で既存の授業詳細・週選択、配色、休業週の列揃えまで成功。最初の実ドラッグは67.414ms／68.016msで動き始め、逆行・縦位置・フレーム間隔の判定を通過。案内は両OSの最初の方向で、上端の余白が5.167ptとなり8ptの条件を満たさなかった。休業週の別の検査も、実ドラッグの直後に読み出したラベルで停止した。全ジョブの結果を索引に記録した。

案内のローカル可視枠をLayoutの原点に合わせ、測定した中心を指定する。通常・コンパクトのどちらも余白内に収まらないときは空の候補を選ぶ。8ptの判定は維持する。休業週は実ドラッグを各方向1回行い、既存の週操作と同じ8秒以内で到着の実ラベルを待つ。Linux側で生成した両UI構成のSwift構文、カタログ462登録、素材・Web PDF、Swift全648件、共有契約7件を確認。並行時のPythonサブプロセスのタイムアウト2件は索引に記載し、同じ条件でPythonだけを実行中。Mac検査を並行して開始する。

開始前の新規GPT-6.2 Sol/Highは、縮小時に子を明示的に配置しないとSwiftUIが全体の提案寸法で中央に置くと指摘した。空の候補にゼロ寸法を渡す修正を行い、最終コード差分 `36d0c68791ae67910a34871787ac832a86489b4348fa7839591b1665e36a6a89` を確認した。実PNG・余白・操作の既存条件は維持する。

Linuxで固定したe0a126f0でPython全317件を単独再実行し、336.747秒、失敗0・環境skip 2。並行実行でタイムアウトした2条件も元の期限で通過した。後続の差分はSwiftUIの案内サイズ選択と検証記録に限る。17a7e76aのLinux Swift648件、素材・Web PDFと契約の成功は同じローカル検査範囲に対応する。

[限定44249872385・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44249872385/attempts/1)、f3d5136f、SDK 27.2。iOS 26.5・27.0の各4件とApple Native 749件（予定skip 1）が成功。週送りは26.5で83.157ms／66.167ms、27.0で66.423ms／70.097ms。案内余白・列の揃え・休業週の往復を確認した。27.0で左右PNGを長さとSHA-256照合のうえ目視した。配色は従来のテスト範囲を照合した。高コントラストの比率、視差効果軽減・透明度軽減の実設定、物理iPhoneへの更新は今回の限定合格に含まない。

正式開始前に到着後の全サンプルも照合し、2 OS×2方向とも約189.3〜189.7ptの一時的な縦移動を確認した。限定の成功を高さ調整の合格とはしない。候補は明示的に予約した週の高さを描画更新で調整し、暗黙のList再配置を取り除く。既存4検査のうち今回の差分に直接関わる移動と行事の2件を両OSで実行する。正式UIのケースは変更しない。移動先実位置の複数サンプル、横移動開始Y、到着後のX/Y、表示された行の途中高と単調性・描画間隔を追加した。Linuxで既存ログを再判定し4操作すべてが到着後の新しい条件で失敗すること、生成した両UI構成のSwift構文、Bash構文、カタログ462登録、manifest 32件（24.246秒）を確認した。

開始前の新規GPT-6.2 Sol/Highは、到着後のX/Yだけでは高さが一度に切り替わった場合も通ると指摘した。実際の描画行に非操作の観測ビューを付け、到着から高さ確定まで2つ以上の中間高、増減方向と描画間隔を判定する。最終コード差分 `8754d52a85faa70a7a32311ebf2e9c1c1b087ad6467e32415ea72a1d9b8c4775` の再確認で、コードの対象範囲、計測、判定条件に開始を妨げる指摘はなかった。

[限定44255284734・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44255284734/attempts/1)、4e2852f1、SDK 27.2。27.0の移動と休業週の2件が成功（66.054秒／179.779秒）。行の実寸251.667↔630.667ptは複数の途中高を通って増減し、移動先の授業開始Yは到着後から同一。初動81.7ms／70.9ms、左右のガラス枠とPNGの一致も成功。Apple Nativeは749件、環境skip 1、失敗0。Linuxは0bbb0249の全317件で既存の模擬ランタイム1条件が時間切れとなり、同じソースを単独で照合して成功した。正式ゲートの開始は別途記録する。

同じ限定の26.5も移動と休業週の2件が成功（57.733秒／150.914秒）。行は251.667↔630.667pt、途中高は各方向8点／10点、到着後の授業開始Yの変位は丸め誤差内。初動84.5ms／67.5ms、両方向PNGと余白も成功。正式開始前の新規GPT-6.2 Sol/Highは限定に使った4e2852f1のコード差分 `8754d52a85faa70a7a32311ebf2e9c1c1b087ad6467e32415ea72a1d9b8c4775` を確認し、正式ゲートの弱体化や期待値注入を指摘しなかった。主担当は既存 `moveWeek` の処理が週境界を確認した日付代入だけであること、準備済み候補が同じ境界内にあることを照合した。

2026-11-18 16:31 JSTに、同じソース4e2852f1をmainに反映し、[正式501](https://github.com/n624-dev/takupoke-ios/actions/runs/44259503653)を開始した。#119は501の公開と配布物の照合後に着手する。

同じ4e2852f1を固定したLinuxのPython全317件では、環境skip 2と模擬ランナーの時間切れ2件を観測した。単独照合ではハング観測の両条件が通過し、旧ランタイム準備の `partial-verifying-stuck` は元の15秒で再度時間切れとなった。スクリプトと期待値の差分はなく、下位原因は未確定。正式ゲートはこのローカル結果と別に判定する。

同じ固定ソースのLinux／Swift 6.1.2で `test-parsing.sh` は648件、失敗0（検査160.802秒）、`test-materials.sh` の保存・ロールバック・再読込とWeb PDFの全契約も通過した。

正式501の27 Bは、試験返却時間割の状態見出しを同じ物理画素からの演算誤差で可視範囲外と判定して失敗した。配色・週の移動を含む先行7件、27 A、27手動4件、Distribution、Native 749件（予定skip 1）は成功。残る26 Aを継続する。失敗索引に339との比較と165ptの再現を記録した。

Linuxで同じ幾何8件とUI manifest 32件が成功。限定前の新規GPT-6.2 Sol/Highの指摘により、2の累乗直下でも丸める幅を元の浮動小数点の上下2ステップに限定し、4ステップ先は拒否する回帰を加えた。最終コード差分 `2cc069c3cac7c7d0e50b62a565e3fa1751d6040423fd99493143eed9f32f45f7` の再確認でその指摘は解消した。実画面の検証条件と待機期限は維持し、配布SDK 27.2のまま両OSで同じ設定テストを確認する。

次の正式開始前の新規GPT-6.2 Sol/Highは公開500.1から候補67a758abまでのコード差分 `45b810d57c38398a7ab00e254fb273c147778be81cbcc02b9ad99812612ed34e` を照合した。色のケースは開発用 `week-motion` の範囲外だが、同じ正式ゲートの両OS通常Bに登録されている。全条件、幾何の厳密な包含、期待値注入の有無を再確認し、開始を妨げる指摘はなかった。

横移動の補足確認では、製品コードが同じ限定4e2852f1の両OS・両方向で、動き出しを含む隣接サンプルの最大移動は30.667pt、到着境界は最大2.334pt。移動先の最初の到着枠は全方向でx=16.0pt、案内が観測した表の左端と一致し、以後も同じだった。保存された4枚のPNGを目視し、左右どちらもガラス外周、文字と矢印が見えた。旧色テストは仮定した背景輝度に対する黒混合を検査していた。今回の実際の背景でのコントラスト比、高コントラスト・透明度軽減・視差効果軽減の各OS設定と物理iPhoneは未確認。

[設定画面の限定44269476338・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44269476338/attempts/1)は、同一67a758ab、SDK 27.2、26.5で359.145秒、27.0で442.699秒、各1件・失敗0。既存の設定、再起動、状態見出しを含む資料詳細の通し検査が両方で完了した。旧501の26 Aは動作を継続中。修正済み候補で新しい正式ゲートを実行する。

2026-11-18 18:10 JSTに、67a758abをmainへ反映して[正式502](https://github.com/n624-dev/takupoke-ios/actions/runs/44273508763)を開始した。#119の編集は#118の正式公開と配布物照合の後に行う。

502の全ジョブが終端し、26 Bの左週送りは初動103.381msで100ms条件を超過した。26 Aの通知は83.330秒で成功し、27 Bは色・週送り・設定を含む通常検査を完了した。26の原本変更では既存の資料入口でタッチが取消され、明示選択ではbootとRunner準備が長く、4件目拒否後に全体2400秒の制限に達した。502は未公開。条件と過去記録との比較を失敗索引に記録した。

候補では横の位置と短いフェードを最初のdisplay linkから同じ進捗で直接更新する。実測の左端への到着と、release点から到着までの各フレーム差が表の幅の1/5以下であることも検査する。手動の資料入口は同じ一意・可視・有効な実Buttonへ一度だけ50ms接触する。両UI構成のSwift構文とカタログ462登録はLinuxで確認済み。両OSの週送りと手動訂正の限定実行で実際の初動・画面遷移・保存・再起動を照合する。

Linuxの手動project契約17件、スクロールのSwift幾何29件とランナー2件、UI manifest 32件が成功。週送り開始前の新規GPT-6.2 Sol/Highの指摘により、30Hz相当の最初の進捗を抑え、移動先にも観測したrelease位置と表幅からの独立した始点を含めた。遷移が無効になった場合は表示コールバックも停止する。両回の正式CIのActions保存artifactは0。

限定の週送り・手動の開始前に、それぞれ新規GPT-6.2 Sol/Highがコード差分 `d90eecc87b55a046983699cf969e66a83c4ea1f83c9bcde1f698c026d87242d3` を確認した。26で最初の時間割タブに未到達だった666a8a7に、実入力traceだけを追加した。再度の新規レビューは `7f7669e1640ebdeec6a196564e12457d4cb71fbbc9eb6e2e1a8910428e91dc4c` を照合し、操作・判定の変更を認めなかった。Linuxの当該Swift構文とカタログ462登録も通過した。

[週送りの限定44297474407・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44297474407/attempts/1)は67c6e17d、SDK 27.2。26.5の週送り47.436秒・休業週163.846秒、27.0の週送り47.745秒・休業週144.828秒が成功。初動は26.5で64.002／33.021ms、27.0で32.493／65.786ms。全方向で到着時x=16pt、フレーム差・授業の縦位置・高さの途中点・案内余白の検査が成功。Apple Nativeは749件、予定skip 1、失敗0。[手動の限定44292318981](https://github.com/n624-dev/takupoke-ios/actions/runs/44292318981)では、同じ製品コード666a8a7・SDK 27.2の7件が21:18 JSTまでに成功し、26.5の明示選択1件は継続中。

同限定の26.5明示選択もケース本体1144.584秒・厳密な照合まで成功したが、その後の診断収集とSimulator回収中に全体2400秒に達しjobはfailure。成功時は入力記録だけ取得し、失敗時は原本通りの詳細診断を行う。実検査・時間上限・失敗伝播・回収を維持する。Linuxで診断13件、手動ランナー7件、Bash構文、カタログ462登録を確認。開始前の新規GPT-6.2 Sol/Highは限定用コード差分 `6f5b52622334ee4bfc9b6ec85197be2e695bf017f0bf8a63cf79f9a49052b32f` に指摘なし。

[明示選択の限定44304589147・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44304589147/attempts/1)、f5ddf28c、SDK 27.2／26.5。ケース878.627秒で保存・再起動まで通過し、厳密な完了照合、実入力113行、回収の完了を確認した。準備と回収を含む2306.2秒で全体2400秒内、jobも成功。正式開始前に新規GPT-6.2 Sol/Highが最終コード差分 `f854491f07ca3b114fa67d303932fdf20a5c0b102e33ae51947265ac42060574` を確認した。既存のイベント寸法fixtureでは同名の対象行事が検査週だけにあることを主担当が照合した。タイムアウト・失敗・回収・検査条件に開始を妨げる指摘はなかった。

2026-11-18 22:10 JSTに、同じf5ddf28cをmainへ反映し、[正式503](https://github.com/n624-dev/takupoke-ios/actions/runs/44311087289)を開始した。配布前の全15項目を同じ実行と試行で確認する。

503の27 Aは、行事ケースで再起動後のホームの見出しをAX再照会したときのtimeoutと、休業週ケースで初回の横ドラッグ前に可視枠が不足したために停止した。27 Bは配色・週送りを含め成功し、Native 749件（予定skip 1）、手動27の全4件、Distribution 318件も成功。26 Bは継続中。対象の実List内で見出しを観測し、休業週の実ScrollViewを既存の有界操作で表示してから同じ座標でドラッグする。製品差分、期限、期待値の変更はない。Linuxで対象Swiftの構文、manifest 32件、登録462を確認。行事限定の開始前に新規GPT-6.2 Sol/Highがコード差分 `4ba19f6ce6d46dc959f2276b32b3b8c5475abff2f3ffd42f7775261dfdfa7e7d` を照合し、検査の弱体化の指摘なし。

同一151e00e4／SDK 27.2で[行事の限定44322362295](https://github.com/n624-dev/takupoke-ios/actions/runs/44322362295)と[休業週の限定44322524466](https://github.com/n624-dev/takupoke-ios/actions/runs/44322524466)は両方成功。行事の元ケースは26.5で174.946秒、27.0で233.762秒。行事キャッシュの修復も両OSで成功。休業週は26.5で259.594秒、27.0で156.905秒。元の物理ドラッグと往復を確認した。休業週限定と次の正式の前にも新規レビューを行い、正式前のコード差分 `e6307c0c79c9e0f8ee1d0a6a4f48dcefb7f54e12ab3c687e7fc10cb85368a7ed` はゲート、実UI、期待値に開始を止める指摘なし。旧503の残ジョブは継続する。

2026-11-18 23:45 JSTに151e00e4をmainへ反映し、[正式504](https://github.com/n624-dev/takupoke-ios/actions/runs/44327865622)を開始。503の最後の26 Bは既存通知ケースの初回Xcode起動待ちで停止し、全ジョブ終端、公開skip、保存artifact 0を確認した。504は11月19日00:45 JST時点で27の手動全4件、Native749件（予定skip 1）、Distribution318件が成功。通常27 A/Bは継続中。

正式504の27 A/Bは両方成功し、以前に止まった行事（154.785秒）と休業週（126.433秒）が通過。26 Bも配色151.570秒、週送り34.988秒、通知192.231秒を含む全ケース成功。26の手動原本変更はRunner接続前、明示選択は採用直前の全体期限で失敗、26 Aは継続中。失敗詳細と過去N55/N127との比較は索引に記録。手動2件を既存ゲートで同じソースの新しいランナーに一度再実行する。正式ゲートの同一run・attempt・sourceはその試行の実APIで照合する。

再実行に向け、新規GPT-6.2 Sol/Highが同一151e00e4への固定コード差分0バイト（`e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`）を確認した。初回の結果と再実行の根拠は本番mainを動かさず作業枝に保存する。

504の試行2は14検査のうち12が成功し、iOS 26.5の手動2件はポップアップ項目の操作前で停止した。全18ジョブ終端・公開skip。N237、U14、N165/N171、#117の正式497.2・499と当時のコードを照合した。明示選択は現在の実Textの中心で同じ2秒を一度だけ接触し、既存traceでUIKitの接触時間を読む。原本変更と単項目の架空検証では、元の3項目と操作対象の可視枠・有効性を現在の実AXから同時に取得する。実Buttonの一意性・hittable・一回tap、元の結果と45秒の期限は維持した。変更は手動XCTestに限る。

Linux Swift 6.1.2では手動検証関連Python 45件、うち起動したSwiftレビュー／幾何18件とスクロール幾何29件、各失敗0。UI manifestは32件中予定skip 3・失敗0、カタログ462登録、手動project生成・生成アプリ3ファイルと対象XCTest4ファイルのSwift構文を確認した。実メニュー、入力、原本照合、保存と再起動は既存の両OSの限定で照合する。

限定開始前の新規GPT-6.2 Sol/Highはコード差分 `3e97849f9628d04ffd31656a639290a8cf18156649aa668fad28e8c73ae19ffc` を照合した。実接触と全条件に指摘なし。追加した起動引数について、主担当が全参照を確認した。既存の架空UIのtouch/event時刻・認識器読取りをログへ追加する箇所だけで参照し、元のUIKitのevent配送を同じ一回呼び出す。

同じ4f8d9163のLinux Python 3.12.14で、正式Distributionと同じSwift非追加環境の全318件は失敗0（215.030秒、環境依存skip 23）。共有プロンプト契約7件とiOSアダプターのデータ／実行境界も確認した。Swiftを追加した対象手動の検査結果とは別の実行。

[手動限定44365635983・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44365635983/attempts/1)、4f8d9163、SDK 27.2。原本変更は26.5／27.0の両方で成功（285.516／347.396秒）、単項目は27.0で成功（773.820秒）。明示選択26.5は最初の原画像を開く実接触後、10秒内にScrollViewのAX解決が完了せず、後段の訂正メニューには未到達。#117の498とd8cf7f1の比較を失敗索引へ記録した。

画像の実ScrollView・画像・その子の強調枠を同じAX取得の実ノードから確認する。元の一度の操作、10秒、画像と枠の一意性・実枠包含・拡大後の幅増加・等倍と終了を維持する。明示選択の元ケースには最初の科目と後段の教員・教室に同じヘルパの経路があり、限定を両OSで照合する。Linuxの関係Python 45件（内部Swift検査18件／29件を含む）、カタログ462、project生成と対象Swift構文は成功。

限定開始前の新規GPT-6.2 Sol/Highの指摘を反映し、観測を開始するたび古い枠を捨て、重複で停止した時点の件数を保持した。再確認済みのコード差分は `e2f808b6e2b14224e83bd882b555fdf9e131d51aea5dc617bc5b954ff320ab30`。Swift構文を再確認し、期待結果の変更なし。

11月19日04:05 JSTに44365635983の8ジョブが終端し、7成功・明示選択26.5のみ失敗、保存artifact 0。明示選択27.0は1219.755秒で、実Text中心の2秒を3回それぞれの授業操作で使い、教員／教室を開いて旧入力保持、4項目拒否、保存と再起動まで完了。単項目26.5は583.689秒、三項目は26.5／27.0で431.984／461.217秒。全成功jobの実ケース完了と回収を確認した。画像観測の新しい [限定44371818382・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44371818382/attempts/1) は49015098で03:38 JSTに両OSとも開始し、04:05 JST時点では継続中。

49015098の [明示選択限定44371818382・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44371818382/attempts/1) はSDK 27.2、26.5（936.821秒）・27.0（1156.517秒）とも元の1ケースが成功。原画像とハイライトの包含・拡大、教員／教室の実メニュー、旧入力保持、4項目目の拒否、採用・保存・再起動を完走。実RunnerのOS、元ケースの完了、所有Simulator回収、保存artifact 0を照合した。限定の成功は正式ゲートへ合算しない。

次の正式開始前、新規GPT-6.2 Sol/Highが配布500.1から候補56a141eのコード差分 `b6b971086d5a6427a033c9bd5c554bc218a8ccff31255bd35be2dc95daf4b111` を確認。週選択に関する指摘を受け、正式をまだ開始せず、表示を中断したときも同じ移動元と有効な行き先なら確定する。新しい明示選択を優先し、前週／翌週・週Pickerは既に受け付けた移動を確定した位置から実行する。非表示になったページだけ横の先頭へ戻す。最大文字時の実横ドラッグ後、前週／翌週の往復で実見出しが先頭に戻る条件を既存ケースに追加。スワイプの実表示・元の時間条件、行事単独Listの余白と文字設定も照合する。

レビューの確認事項は主担当が実コードで照合した。週の2限定は両OSとも `remaining` の一段階に限られる。manual診断のexitはXCTest結果に加え、元ケース・実Device・Runtimeの完全照合を含む。製品のplistは単一Scene指定。候補のLinux manifest32（予定skip 3）、catalog462、VoiceOver有無のfixture生成とSwift構文が成功。

週の限定開始前、新規GPT-6.2 Sol/Highがコード差分 `c6c993893dfc420445e25dcc9a041fa91eb873a0144bc3ad03e0ee15fa963f32` の確定条件・明示操作優先・非表示位置・行事フッターと文字サイズ・既存実フレーム検査を確認した。開始を止める指摘なし。Linuxでの元契約を踏まえ、実描画／横スクロールは両Apple Runtimeで照合する。

週の候補d1b81494で、Linux Swift 6.1.2の `bash tools/test-parsing.sh` は648件、失敗0、検査138.9秒、ビルド込み441.6秒。Appleの実UIは[週限定44381575880](https://github.com/n624-dev/takupoke-ios/actions/runs/44381575880)で別に比較する。

週限定44381575880の全job終端、保存artifact 0。Apple Native749件（予定skip 1、失敗0）。iOS 27の週送りは36.215秒で成功。26の失敗は画面外の待機1点を画面上の移動として数えたためで、実表示を取り直すと初動25.481ms、最大の隣接移動51.333pt、到着16pt。旧記録から再計算した27の両方向では最大27.667pt。両OSの最大文字往復は直接カレンダーを取得する段階で停止した。候補では有界可視化で操作し、見出し日付と実位置で横ドラッグ・先頭への復帰を確認する。表示後の両ビューの相対間隔、既存の幅1/5・100ms・同方向・4実位置は維持。製品差分はd1b81494と同じ。Linuxでカタログ462、manifest32（予定skip 3）、VoiceOver有無の生成・Swift構文を再確認した。

再限定前の新規GPT-6.2 Sol/Highの指摘で、4点の要件を両ページが同時に表示された点に限定し、移動元の全経路は逆走と一フレーム差に残した。最大文字往復は可視化後の測定を基準とし、ドラッグ後の日付・カレンダーラベルに加え、移動ボタンの可視化で横位置が先に戻っていないことも確認する。再確認済みのコード差分 `aedf44defa4c70a55713ee162395f7b0b5bdcbd92ac5053956c7d243b137385e`。修正したSwift構文も再確認。開始を止める指摘なし。

[週限定44387511020](https://github.com/n624-dev/takupoke-ios/actions/runs/44387511020)・試行1、03683ca7、SDK 27.2、全job終端・保存artifact 0。連続描画は26.5／27.0の両方で完走。初動は26.5で16.920／33.807ms、27.0で33.556／33.111ms。全て到着x=16pt、実表示の相対位置・縦位置・途中の高さを確認。26.5の時計・休業週・最大文字往復205.484秒も成功、Apple Native749件（予定skip 1、失敗0）。27.0の最大文字往復はカレンダー可視化の後、グリッドとの縦交差がなく横操作前に停止。既存の有界可視化で現在の実曜日見出しを表示してから、同じ230×30ptと物理横操作を要求し、失敗時は実枠を出力する。LinuxのSwift構文、catalog462、manifest32（予定skip 3）が成功。

時計・休業週・最大文字の限定前の新規GPT-6.2 Sol/Highは差分 `1d34520de1bcf87bf1835599d910baf83452b8cc5798931bc21d478cc8ca4cc5` を確認し、一回の実ドラッグ・元期限と全条件の維持を確認した。旧27失敗とは別に同じApple SDKの両OSで確認する。

9a3637f0の[時計・休業週・広幅の限定44392752046](https://github.com/n624-dev/takupoke-ios/actions/runs/44392752046)・試行1、SDK 27.2。26.5は330.287秒、27.0は200.012秒で元case完走。最大文字で実際に横へ移動したまま別週へ移り、戻ると先頭から開くこと、日付、時計、休業週の縦寸法と実往復を両OSで確認。実Runnerの識別子、完了照合、全終端、保存artifact 0。d1b81494からの製品差分はなく、別の連続描画検査の観測条件も03683ca7から同じ。正式の同一run・sourceへ限定を合算しない。

同じ9a3637f0でLinux Python 3.12.14のDistribution全318件が成功（228.022秒、環境skip 23、失敗0）。準備と製品の版は固定した。

正式開始前の新規GPT-6.2 Sol/Highは候補44d9fedと現main151e00e4のコード差分 `7308ed878fd2e33040444d270591d53e5d9eea00db010002cb531acaf48599b4` を確認。実ポップアップ個体の確認に指摘があり、正式はまだ開始していない。公開500.1の単独行事フッターには区切り・追加余白がなく、前週／翌週の連続操作は既に受け付けた週から進む仕様だったことを、現mainを公開済みと混同せず確認した。中断やToday／Picker競合の実タイミングは直接のUI検査に含まれず、条件・優先順位を静的に確認した。通常の週送り・往復の実検査とは区別する。

候補は同じ実snapshotで得た枠・型・現在labelとidentity束縛側の枠・型・IDを照合し、その実要素の有効・hittableが元45秒内に成立した場合だけ同じボタンを一度操作する。製品・旧ケースの結果は同じ。LinuxのPython手動関連45件（Swift18／29を含む）、project生成とSwift構文、登録462は成功。限定開始前の新規GPT-6.2 Sol/Highはコード差分 `f6e96d557dbebb2512d7cb763da24ae8f52164f31f774df333a65f5bf6885a5b` を確認し開始を止める指摘なし。

fecebf6aの[手動限定44397677730・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44397677730/attempts/1) はSDK 27.2、全8件成功・保存artifact 0。両OSの原本変更、単項目、三項目、明示選択をそれぞれ元ケースの完全照合と所有Simulator回収まで確認。26.5は319.903／538.894／456.897／952.451秒、27.0は420.227／606.423／592.280／1129.831秒。元操作・旧データ保護・実要素の判定を通過した。正式公開には別の同一run・source・attemptの全15件を要求する。

2026-11-19 07:00 JST、d9918b45をmainへ反映し、[正式505](https://github.com/n624-dev/takupoke-ios/actions/runs/44407326157)を開始した。開始前の新規GPT-6.2 Sol/Highが現mainとの差分 `7b44f0254a19a0067687fd0ca71ee7e0fd826e5814c48078f2a1bbd6d2897b79` を照合し、週選択・実要素・画像・時間／枠・正式ゲートの変更に開始を止める指摘なし。#119の編集は#118の正式公開と配布物照合の後に行う。

正式505の27 Bは、配色・時間割／週カレンダー等の元ケースを通過した後、週送りの高さ調整時の観測間隔100.052msが上限90msを超えた。右方向の横移動、実間隔、yおよび到着x=16ptは通過。07:38 JSTに27 A・明示選択は続行中。今回の原因は失敗索引の観測と比較に記録し、残jobは取り消さない。

候補は既知幅と予約済み高さで外枠を直ちに返し、各週の再測定を行わず、同じ幅と自然高で同じ原点へ配置する。配置の回数と引数以外の条件は保持する。fixtureには幾何が得られなかったcallbackの時間だけを別記し、実位置サンプルの判定には含めない。Linuxの構文・両構成の生成、manifest32（予定skip 3）、カタログ462が成功。限定前の新規GPT-6.2 Sol/Highがコード差分 `1ecde5b0855b370d75f78b312db194bf38665d14be4f909607cf5b016fc8af0d` の同じ位置・自然高・期限を確認し指摘なし。

408c1673の[週限定44413934225・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44413934225/attempts/1) は全成功・保存artifact 0。週送り／最大文字・休業週は26.5で85.484／233.075秒、27.0で43.492／338.358秒。実初動は26.5で32.747／63.279ms、27.0で33.140／33.113ms、到着xは全16pt。高さ間隔の最大は26.5で29.809／46.688ms、27.0で48.397／83.394ms。実枠欠落を記録したcallbackは0。Apple Native749件は予定skip 1、失敗0。正式505はfailure終端・保存artifact 0、明示選択27.0は1106.109秒で成功。限定と正式を別に扱う。

次の正式開始前の新規GPT-6.2 Sol/Highが現mainとの差分 `1ecde5b0855b370d75f78b312db194bf38665d14be4f909607cf5b016fc8af0d` を照合し、元の位置、操作、時間、正式ゲートに開始を止める指摘なし。

2026-11-19 08:10 JST、5359b477をmainへ反映し、[正式506](https://github.com/n624-dev/takupoke-ios/actions/runs/44418361693)を開始した。505の27 Aは旧ケースの教室変更一覧のAX照会失敗、505の27 Bは高さ観測で失敗。両方の停止段階と全終端を確認。#118の配布物を照合した後に#119を編集する。

正式506の09:17 JST時点でDistribution318件、Native749件（予定skip 1）、27の通常A/B・手動4件が全成功。505の教室変更は同じ元case150.264秒で通過。27 Bの色392.051秒、週送り42.086秒。両方向の初動34.083／63.413ms、高さ調整最大間隔31.666／50.268ms、着地x=16pt、採れなかった幾何0。26の通常2組・手動4件は開始または待機。

### #118 0.1.506（506.1）の公開と配布物照合

正式506のiOS 26.5も通常A/Bと手動4件がすべて成功。配色159.335秒、週送り32.115秒。左右の実初動22.747／33.742ms、高さ調整最大間隔37.297／24.650ms、着地x=16pt、採れなかった幾何0。広幅の時計・休業週242.814秒、変更教室128.358秒、明示選択1163.735秒、手動の三項目469.339秒を含む元条件を確認した。27.0の広幅の時計・休業週は268.463秒。正式実行の同一コミット・試行1で公開前の14件がすべて成功し、公開ジョブも成功した。

2026-11-19 10:34:25 JST、0.1.506（506.1）がLatestとして公開された。2026-11-19 10:38 JSTに公開URLから添付4点をダウンロードし、GitHubのサイズ／SHA-256、タグのコミット `5359b4771829a0d056d7f2e12db968a4ecc0b61e`、IPA内の版・ビルド・コミット、共通の更新内容、固定AltStore Sourceの添付との実バイト一致を確認した。Actionsの保存artifact数は0。

| 添付 | bytes | SHA-256 |
| --- | ---: | --- |
| `takupoke.ipa` | 17714616 | `faa4c4035b6d6a2d0cfa181009a09592d58f5241eae61ce13f333ed3f8ea3967` |
| `altstore-source.json` | 2878 | `a4a0083d4e3b79c8425d9beaebe2f5257057967abe9ad0ed7ea6216f395d114a` |
| `icon.png` | 130461 | `7ed41c1462f9bd46427b11e1045caddd95c10bea459a5984298c60776ab6177f` |
| `release.json` | 1089 | `af9f6e7cceed62dc9f015a932e81432cf8eabc94173cadde1d6f2794487717fb` |

物理iPhoneでのAltStore導入・更新、実機の色の可読性とシステムのアクセシビリティ設定、週移動中に割り込んだ場合の操作感は未確認。利用者の承認により、公開ジョブの進行中から次版の作業枝で#119の編集を開始した。正式公開終了まで次版の変更はmainへ反映していない。

[正式CI](https://github.com/n624-dev/takupoke-ios/actions/runs/44418361693/attempts/1) · [0.1.506（506.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.506-build.506.1) · [固定AltStore Source](https://github.com/n624-dev/takupoke-ios/releases/latest/download/altstore-source.json)

## 2026-11-19 #119 原本更新後の曜日行と未確定件数

失敗索引を `ChangeWorkbookEditor|carryover|曜日.*除外|Changes.swift|行数` で確認した。N146・N212・N239と#112の同ケースでは通常の除外Switch操作が止まった。今回の追加検査はグループ選択、取り消し、保存、同一ファイル更新、再起動を実画面で確認する。従来のSwitch配送検査は維持する。Linux x86_64、Swift 6.1.2の初回 `tools/test-parsing.sh` は650件すべて成功。保存・取消しのケースは初回の後に追加した。

#119の最初の限定実行 [44439254857・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44439254857/attempts/1) は両OSで生成とbuildが成功し、初回fixture初期化で停止した。ライブラリの排他所有者を重複して開いた原因と対処を索引へ記録。次の [限定44441443116・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44441443116/attempts/1) は製品と元の検証内容を維持し、取得と保存で一つのライブラリを使用する候補。d6bc639のLinux Swift 6.1.2一式試験651件が成功（123.004秒、ビルド込み447.3秒）。

## 2026-11-19 #120・#121 行事ID／カウントダウンと学校行事の自動確認

事前にカタログから日本時間・学校行事・時間割投影・通知・保存期間を検索した。UI索引の検索語は `countdown|カウントダウン|学校行事|source-status`。関連のN96、N105、N163と当時の行事取得UIを照合した。新しい実画面検査は、設定で現在年度を取得し、分割試験を選択、個人の別名と別登録を保存し、再起動と同じIDの日程・名称更新、ホームと週の同じ元PDF差異表示を通る。既存の年度入力・破損修復・通知許可検査は維持する。

Linuxの最初の統合試行は659件中658件が成功し、元PDFの試行期限fixtureで秒未満の境界期待1件が失敗した（126.584秒）。試行時刻と24時間観測期限の両方が早い場合を個別に検証するよう修正理由を索引へ記録した。v2のID・空スナップショット・期間・拒否条件、カウントダウンの暦日・進捗・通知期限・永続化は初回のLinux検査で成功した。

API [PR 68](https://github.com/n624-dev/takupoke-api/pull/68) のLinux検査は型検査・生成照合、Vitest110件、Node41件、Python7件、Wrangler dry-runが成功。旧v1生成本文とメタデータは差分0で、公開前の本番v1本文SHA-256は `c2a6d96ccd3afeea5296709595e4b3e9e6e5a29196fbd6686f939a99f23f4734`。Cloudflareのプレビュービルドが成功し、API側を `e474a4f561b872191f04b138839bfcb122537311` で反映した。本番の配信照合は別途記録する。

API本番では0.1.506で使用するv1本文の実SHA-256が更新前と同じで、v2はレビュー済み本文と一致し、各ETagが実本文のSHA-256と一致した。v1のバリデータでv2は200、各形式自身の条件付きGETは本文なし304。認証付きの別経路の未認証拒否も照合した。調査から学校URLへ直接通信していない。

#119は [限定44441443116・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44441443116/attempts/1) の28d3380でiOS 26.5／27.0とも完走（237.906／213.113秒、SDK 27.2）。実原本の差し替え、45件の引き継ぎ・別の45件の確認、部分選択、閉じる、確認取消し、保存、再起動、再取得を通過。実Runnerと元ケース、所有Simulator回収、保存artifact 0を照合した。

#120・#121の開始前レビューでは、v1/v2要求形式の型、半期切替前の通知所有者、本文失敗の待機、状態追跡の期限を修正した。新規GPT-6.2 Sol/Highが、初回の固定コード差分 `45c25c259838546ca36539040b5040d596b9c8bef868db9552da164a3160bb85` と修正分 `bd0c1ef6031b263a5fe1e69ed16a39496114c73937181404b2ffe5a2198019cf`、`5f37de1804fa5bc962e46eee7d51da030e3f7ce5502af7045c26a3a2cb07bfd9` を再照合した。[限定44443673963・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44443673963/attempts/1) はf5ca2a7を両OSで実行する。[APIの本番確認](https://github.com/n624-dev/takupoke-api/actions/runs/44442707434) はe474a4fで成功した。

Linuxの行事モデルを含む補助検査675件が成功（130.465秒、うち行事モデル15件0失敗）。一時コピーでSwift 6.1.2／FoundationNetworking・OpenCombine・Swift Cryptoを使用した。本文のv1保持とv2移行、元PDFの24時間期限と自動再開、バックグラウンドの取消し、時刻と版、元PDF差異の保持を架空APIで照合した。AppleのCombine、実通知、シミュレータでの描画の検査とは区別する。

固定e16da27のLinux Distributionは318件（予定skip 23、失敗0、236.082秒）。一時コピーの行事・カウントダウン46件と接続の補助型検査も成功した。通知ケースは同じ登録IDの前日・7日前の実ローカル予約、OS許可状態、アプリ再起動後の照合、通知OFFでの消去、他のOS予約の保持を検査する。既存通知ケースの後に実行する。限定projectは本番Appエントリをfixtureへ置き換えるため、製品の新しい初期化経路と冷間起動時の通知タップは限定では実証しない。

通知限定開始前の新規GPT-6.2 Sol/Highはコード差分 `8dc5cdeb259234c8aebfcaec64baac4e9933e3bc80c63c1995d72839c972f65d`、修正 `c7b517da57ec338dc6be9403bf8e685318956f5010bd87ae9d9778da87e0df9b`、本番初期化 `9a54f6108992d2260abf7e868eb17819707e9581372238a90f4c02a6b32de0b0` を確認。既存の通知許可順序と許可待ちの指摘を修正し、実予約の照合と同じoptional投影を確認した。

Linux Swift 6.1.2のstock一式は660件（128.112秒、失敗0）。固定a04ca1bのLinux Distributionは318件（予定skip23・失敗0、215.031秒）。iOS限定44444947806の両OSはbuildと行事の自動移行が通過し、fixtureの初回取得ボタンの期待が不成立。原因とN96/U73/N163の比較を失敗索引へ記録した。次回は現実の取得操作から行事を始め、通知は別途実OSで検証する。

初回取得の限定には専用の新規GPT-6.2 Sol/Highが固定コード差分 `e6c11479f1268c700798606e23659c8920cde9cde42e7e749d6ff2afd10e9207` を確認。通常の半期保持が初回fixtureにも作用する指摘を受けて修正した差分 `9436e9eebe413337819913f016c8805d4c30201d201e99001c61d914083bfd7b` を再確認した。実通知の独立限定には別の新規指定レビューが `65144d0b108f68cd61c32ea08cbf935160a4fc19cd5ceabb72e3fff16a896002` と同修正を確認し、別登録の2件と専用外通知を削除しないこと、実OSの予約を取得することを確認した。

固定cbafff2のLinux Distributionは318件（予定skip23、失敗0、222.096秒）。カウントダウンの一覧・自動候補も、内容が変わった時点で表示へ通知するようにした。保存済み本文と別のオブジェクトを監視する選択画面が、先に本文変更を受け取っても最新候補を受け取れるようにする。変更後のLinux補助検査46件は失敗0。

固定53e4c5fのLinux Distributionは318件（予定skip 23、失敗0、201.951秒）。実通知橋渡しを含むローカル検査4件も成功。Appleの限定開始前には、新規GPT-6.2 Sol/Highが初回取得・追加メニュー用と通知予約用のそれぞれで、固定コード差分 `df1d4152dcd0f72f8ef3e9e2f8a1ac968934ed5e882a9250f7eb8f931e9e5c2f` を確認した。追加メニューは表示中の項目を直接操作し、通知はOS予約と権限の読み取りをそれぞれ検査する。以前の限定で観察した失敗段階と対処を失敗索引に記録した。

公開済み0.1.506は、利用者がAltStoreから実機へ更新した。指を離した後の週送りが滑らかで縦の段差が出ないこと、メインカラーが変わり再起動後も保持されること、ダークモードで黄色が読みやすいことを確認した。ライトモードの黄色は見づらいとの所感も記録した。案内の四辺、アクセシビリティ設定、途中割り込みは個別報告なし。利用者の指示により [#118](https://github.com/n624-dev/takupoke-ios/issues/118) を完了でクローズした。

正式候補の開始前レビューで、前景の取消し直後にその要求へバックグラウンドが合流する競合と、通信不可時に元PDFの12時間の表示期限が再評価されない問題を検出。取消し済み要求を合流対象から除いて要求IDによる終了処理の所有を維持し、通信状態に依存せず表示期限で再評価する。Linux補助検査は架空URLを使う行事モデル16件（失敗0）。旧要求を待たずにバックグラウンドを開始し、新しい本文と観測を保持すること、通信なしで表示だけが変わり警告が出ないことを確認した。

[通知限定44450370059・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44450370059/attempts/1) の53e4c5fは、iOS 26.5で実Allow、2件ずつの予約、再起動、対象の予約だけを取消す検査が成功（171.158秒）。27.0は初回のOS保留予約読み取りで未返答。行事限定44450320512は両OSで初回取得と登録を通過し、詳細の結合ラベル照合で停止した。過去事例の照合と次の相違を失敗索引に記録した。

固定032631eのLinux Distributionは318件（予定skip 23、失敗0、219.988秒）、UI manifestは32件（予定skip 3、失敗0）。同じ修正後の行事モデルと架空APIを含むLinux補助一式は676件（失敗0、126.223秒）。修正前b47ec0eの行事モデルで新しい検査を実行すると、切替直後に旧結果が残る競合と、オフラインの表示期限が24時間へずれる問題の両方を検出した。限定CIと正式公開の事前確認では、実行ごとの新規GPT-6.2 Sol/Highが固定変更 `17366d1302f4dda64230f7326260f4b03fe3fc16f5cb94a20516c347154f9f2f` を確認した。正式公開の元の固定差分は `cf841c807e294dc5e5915f64ddeea29709bc0b79235148fe6e6ed7fd7c2963c7`。

[行事限定44453272343・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44453272343/attempts/1) のiOS 27.0は、初回取得、2種類の登録、別名と区間、再起動、訂正された公表名、ホームと時間割の同じ元PDF注意まで完走した（247.823秒）。26.5は第二の追加メニューの配送で停止した。[通知文脈限定44453291004・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44453291004/attempts/1) は既存VoiceOverがCode 3で停止し、通知には未到達。両結果を失敗索引に記録した。

[行事限定44456337752・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44456337752/attempts/1) のe0d355d、iOS 26.5、SDK 27.2で同じ行事ケースが完走（229.403秒）。2つの実メニュー枠、初回取得、2種の保存、再起動後の公式名と別名、区間、設定・ホーム・時間割の同じ元PDF注意、実Runner識別と所有Simulatorの回収、保存artifact 0を確認。032631eから製品差分はない。Swift 6.1.2で実UI project生成・対象Swift構文、UI manifest32件、カタログ466件を確認した。2つの限定の事前レビューはそれぞれ別の新規GPT-6.2 Sol/Highが、固定変更 `8a83b8247b675941d48e03ada5a2453f6e4ed1f9d9e84019566755be6b22a44e` を確認。正式公開用の元のレビュアーも同じ変更を確認した。

[通知文脈限定44456348152・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44456348152/attempts/1) はiOS 27で設定caseの完走、既存通知caseの実Allow、OS callbackと設定保存を観測。既存caseの終盤で限定の外側上限に達したため、カウントダウンの実予約は正式Bで判定する。この限定結果を正式ゲートに加えない。正式Bの全ケース・60分の全体枠・既存の各操作期限を使用し、同一コミット・実行・試行の全15件で公開可否を決める。

正式44459819127／44462333213はLinux DistributionのSwift抜粋検査2件のエラーで終了し、公開は依存skip。失敗索引へ該当2件とN21の比較を記録した。修正前f10ce53の実コード抜粋で同じ2件をLinux Swift 6.1.2で再現し、修正後db8bfedの対象4件を確認した（失敗0、6.696秒）。同固定候補でSwift 6.1.2をPATHに含め、正式Distributionの共有プロンプト・iOS接続・カタログ・全318件・shell構文をLinuxで検証した（261.631秒、エラー0、環境skip 2）。以前にskipされたSwift抜粋2件は、同じ一式でも実コンパイル・実行して成功した。Appleの正式検査と次版公開は未実施。

[正式44465270899・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44465270899/attempts/1) の1e173b3では正式Distributionが成功した。macOS Nativeは765件中、学校行事の投影検査1ケースに7 assertion失敗（環境skip 1）。旧fixtureの同じ7失敗をLinuxで再現。修正後は採用hashを持つ実URLProtocolで1時間の境界と304／200／503を確認し、同時に他年度の内容・日時と再起動後の正常結果を確認する。Swift 6.1.2の一時互換環境に本ケースを含めた677件が成功し、応答確認追加後に行事・状態モデル33件を再実行して成功した。行事モデルの全テスト呼出元とカウントダウン・時間割変更の関連回帰を確認し、同じ旧前提に依存する別ケースは確認されなかった。Apple実UIと正式公開の判定は別途行う。

次の正式開始前に、別の新規GPT-6.2 Sol/Highが投影回帰の変更を確認した。指摘を受け、1時間直前の本文要求なし、到達時の実応答、最初の304と最後の503、確認済みの日付と採用版の一致を明示した。最終の固定差分 `35d012e71ae4742e7119258ef04604c3d7601ceeadc356645d8e1ff6b74c6a97` に開始を止める指摘なし。製品コードとREADMEの差分なし。

[正式44471299753・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44471299753/attempts/1) のd295d29はDistributionとmacOS Nativeを通過。Nativeは765件（失敗0、予定skip 1、121.906秒）で、修正した学校行事投影も成功（0.052秒）。前の正式44465270899では同じ製品コードのiOS27 Bが完走し、行事341.847秒、曜日除外159.704秒、実カウントダウン通知の予約・再起動・取消し125.065秒を確認した。新しい正式の27 Bは追加メニューのAX操作点で失敗し、前の正式の26 Bにも2方向目の案内PNG取得が欠けた。失敗索引にそれぞれの段階を記録し、対象限定・正式の順に検査する。

accf18fの[行事限定44478840516](https://github.com/n624-dev/takupoke-ios/actions/runs/44478840516/attempts/1)でiOS26.5は187.062秒、実メニュー接触後の遷移、登録、再起動と警告が通過。[週送り限定44478844687](https://github.com/n624-dev/takupoke-ios/actions/runs/44478844687/attempts/1)のiOS27は実モーション48.453秒、共通時刻・休業週・最大文字サイズ173.544秒で成功。両方向の案内は実PNGのSHA-256と大きさを照合し、画像内で文字・青い矢印・外周のガラスを目視した。初動33.880／33.903ms、欠落geometry 0、各方向の描画試行1回。各限定に別の新規GPT-6.2 Sol/Highが固定差分 `864b29dbf2b259f0da2f96464762da6f1c5a971741e98207df9cf0d733982d5e` を確認。生成project・Swift構文・manifest32件・runner18件・カタログ466件はLinuxで成功。

前の正式の26 Aで追加発見した学年入力の停止は、実値1と行選択を確認できた一方、標準tapの送出時間が7.15msで詳細に留まった。対象入力値とボタンを確認し、表示枠中心に100msの実接触1回を使う。次の限定専用の新規GPT-6.2 Sol/Highは固定差分 `5d58be2e11558c864ea882c3396d9488cb2a5691a266d3edccf51a3e7ab982d9` を確認した。製品コードと既存の確認・保存条件は維持した。

accf18fの行事限定iOS27も354.117秒で完走し、両メニューの実枠、登録と再起動、訂正と注意の一致を確認。iOS26.5の週送り限定はモーション47.541秒・共通時刻と最大文字サイズ172.508秒で完走し、初動16.029／15.822ms、欠落geometry 0、各方向の描画試行1回。左右とも実PNGのサイズ・SHA-256と画面上の文字・矢印・外周を照合した。週送りのNativeジョブも成功。これらの限定成功は同じ実行・試行の正式全件条件には加算しない。

176cb98の[学年入力と行除外の限定44482595458・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44482595458/attempts/1) のiOS26.5で421.207秒。実値1／2を入力し、各「選んだ行に入力」を実枠中央で0.1秒一度ずつ操作、確認・保存・再起動後の値を含め既存ケースが完走した。行事・週送り・学年入力の限定3実行と先行正式2実行の保存artifactは各0、旧正式の残ジョブはすべて終端。正式用の新規GPT-6.2 Sol/Highへ固定のコード差分 `a37db77d5807bd744010294499acb51803c39460f6f6031505ab84bfb0b9f460` を渡し、操作・実PNG・保存条件を確認した。

[正式44486188488・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44486188488/attempts/1) のe60ea07では配布・Native・iOS 27 A・手動27の3件が成功。手動の原本変更は二度目のプレビュー操作前の実List内の照会で停止した。失敗索引にN203・N238との比較を記録し、プレビュー操作の6呼び出しと訂正の表示・入力・ACK・完了条件を確認した。各探索で一意の実要素を取得し、専用ID・完全一致ラベル・ButtonまたはPopUpButton・実枠・操作可否と一回の接触を要求する。元の原本変更ケースには初回と再起動後の変更、二段階での拒否、正常結果保持が含まれ、今回の停止箇所も通るため変更後も同ケースで検証する。

Linux Swift 6.1.2で手動訂正関連Python45件と内包Swift検査、生成用project、対象Swift構文、手動runnerのshell構文、カタログ466登録を確認。新規GPT-6.2 Sol/Highが固定差分 `9b6e34348a185329c4c0945456f84067dcd9c2de61bd526cf274b6271052d41e` を確認した。同じ実体の再利用で一意性の取得が各探索につき一度になり、ログは実種別と枠を同じ行に出す。旧ログ識別子への自動検査の依存はリポジトリ内にない。iOS 27.0・SDK27.2の元ケースを限定実行で照合し、iOS 26.5は全ゲートの同ケースで判定する。

c96fee3の[原本変更限定44495746019・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44495746019/attempts/1)、iOS 27.0・SDK27.2は元ケース495.106秒で成功。原本変更後の送信拒否、再起動後の二度目の原本変更、第一探索で一意の実Button（種別9・枠361×64.3pt）への一回操作、プレビュー拒否、正常結果保持を確認した。実RunnerとSimulator回収を確認し、保存artifact 0。旧正式の27 Bも成功し、行事300.358秒、週送り35.687秒、曜日除外174.667秒、実カウントダウン予約131.995秒。旧正式26 A/Bは継続中で取消さない。手動訂正の他の通常ボタンは既にList内で実AX identityを取得し、ACKと入力は可視化と実操作の寿命が異なるため別の経路を保持する。この時点で同じプレビューのindex再照会が残る箇所は見つからなかった。

3fc31e1の[正式44499001313・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44499001313/attempts/1) でも原本変更27は308.221秒で成功。Nativeは765件、失敗0、予定skip 1。手動単項目は採用保存と新プロセスのfixture-readyを観測したが、Xcodeの二度目のlaunchがタイムアウトした。前の正式の26 Aは成功、26 Bは実OSの追加文字サイズの初回だけ時間割tab接触後の選択に至らず、全終端した。失敗索引にU63・U77・N125等との比較を記録した。

候補はタブ画像の現在のnative枠とアプリ原点から同じ中心を求め、操作中の画像再照会だけを避ける。両callerの選択・画面確認、元の単回起動、採用・保存・再起動を保つ。Linux Swift 6.1.2でUI manifest32件、App runner18件、手動関係45件と内包Swift、生成project2種、Swift構文、catalog466を確認。文字サイズ限定では通常分と実OS追加3設定を、単項目限定ではSDK27.2の同一経路と第二起動を比較する。各限定に別の新規GPT-6.2 Sol/Highが固定の差分 `47205b1a5954426007a55c78af838a7d49a26687aa0ca8829648274ccd6f23cb` を確認した。

6fd7243の[文字サイズ限定44507148952・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44507148952/attempts/1) はiOS26.5・SDK27.2、標準／extra-small／extra-extra-extra-large／accessibility-extra-extra-extra-largeの実検査4回が31.454／37.457／35.628／27.907秒で完走。全4回の実UIKitタブ配送を観測し、実選択、画面、OSサイズ、枠の検査を通過した。[手動単項目限定44507154351・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44507154351/attempts/1) のiOS27.0／SDK27.2も565.815秒で完走。単回の元Xcode起動・採用の保存・次の起動での再読込を確認した。前の正式の27 A/Bも完走し、27 Bの行事366.898秒、曜日除外184.625秒、実カウントダウン通知127.814秒を確認。前の正式実行の26 A/Bは取消さず継続する。

[正式44513210500・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44513210500/attempts/1) の6bc3c18では、配布・Native・原本変更・3項目訂正が成功。明示選択は設定tabの再照会で接触する前に停止した。N174等を比較して、既存の実app snapshotでTabBar・Button・Imageを特定し、現在の実体への絞り込みと接触直前の枠・型・有効性・hittabilityを確認する。両callerの実選択と画面、各45秒、一回の操作、既存の訂正と保存の判定を維持する。LinuxでApp／Manualの生成project、Swift構文、UI manifest32件と手動関連45件、カタログ466を確認した。各限定の別々の新規GPT-6.2 Sol/Highが最終固定差分 `1dc614c106a1e98a5c361f1a190c71109e2f69143913d2aeea50a51c337e0198` を確認した。

### 公開前の一覧操作と実ブラウザ再検証

- `testLinkPreferencesSurviveRelaunch`・`BROWSER_FIXTURE`・`IsPageLoaded` を検索し、N161・N236・N242・43742821232の詳細と409d0f9／3fc31e1の実サーバ・生成器を比較した。先行正式44499001313の26 Bは実HTTP送信まで到達し、実ページ30秒で停止。公開はskip。候補は架空loopbackだけの実接続準備を各fixture起動時に一度要求する。設定経路、実タッチ、実本文、元の期限、実Close、一覧復帰を維持する。
- Linux Swift 6.1.2で実生成project、Swift構文、shell構文、実HTTPと生成した境界を含むmanifest／runner計50件（79.616秒、失敗0）、catalog466を確認。Safari境界のLinux対照では公開フレームワーク呼出し先だけをstubにし、実検証済みloopback URLの一回受け渡し、flagなしと不正入力の既存検査を確認した。実Safariの接続準備と画面は限定CIで比較する。
- 直前のe70d786は固定ソースでLinux配布318件（273.104秒、失敗0、環境skip2）。共有タブ修正の実iOS検査は別の限定CIを継続中。
- 起動経路の局所検査は実fixtureのroot taskの冒頭と準備開始の順序および呼出し箇所の一意性も確認する。設定ミスはfixture起動時に早く検出される。起動時の通信先は厳密に所有loopbackへ限定し、実行のタップ時には保存リンクの元HTTPS架空値の一致を引き続き要求する。

#### 実機能の限定再確認（iOS 26.5／27.0、SDK 27.2）

- [文字サイズの実OS検査](https://github.com/n624-dev/takupoke-ios/actions/runs/44520468981/attempts/1) はe70d786。標準・最小・最大標準・最大アクセシビリティサイズすべてで実タブの同一アイコンの枠から一回操作し、時間割を表示した（56.394／48.037／49.307／44.913秒、失敗0）。
- [手動明示選択の実操作](https://github.com/n624-dev/takupoke-ios/actions/runs/44520463396/attempts/1) はe70d786。iOS 27.0で実設定アイコンと実操作、選択した高確度欄の入力保持、4項目目の拒否、採用後の再起動と再読込まで元のケースが成功（1133.678秒）。保存済み結果や受け入れ条件の変更なし。
- [一覧と実Safari](https://github.com/n624-dev/takupoke-ios/actions/runs/44523832023/attempts/1) はe145957。iOS 26.5／27.0で解除、再起動、追加、実Safariを開く一回の操作、元の30秒内に架空本文を表示、実Closeで一覧復帰まで成功（107.990／111.748秒）。両OSで準備要求を各起動時に一度観測し、実HTTP 200／205バイト送信はタップ後3.489／3.884秒、Safari delegateの読込成功は約7.737／8.800秒。実Closeのdelegateも受領。
- Linux Swift 6.1.2の固定721133aで配布318件（289.235秒、失敗0、環境skip2）。e145957の差は起動順と陰性境界の局所対照強化のみで、該当対照は3.061秒で成功。各限定CIの保存artifactは0。正式公開では同一コミット・同一試行の全15を確認する。

### 公開前の週送りのフレーム差

- 正式410a588のiOS26 Bは、戻る方向の実枠0.06445→0.081235秒で109.667pt進み、旧上限72.2ptを超えた。両方向の実PNGと枠は得られ、前の方向と、戻る方向の初動／相対位置／縦位置／高さ／到着を確認した。配布、Native、iOS27全件、同じ26Bの実Safariと連携カレンダーは成功。公開はこの失敗により不可。
- `advanceSlide`、`A displayed frame must not skip a fifth`、`初動`で#118の旧記録と678686aa／5868aae7／408c1673／5359b47／410a588を比較した。移動を駆動する実表示コールバックの時間差を30Hzの一枠分に制限し、長い間隔を一枠で追いつかないようにする。現在の画面の最大表示周波数を優先し、元の尺、相対位置、上下、実PNG、テストの全上限を保つ。実タイミングは両OSの元の週送りケースで確認する。

### 授業詳細から時間割へ戻る実操作

- 正式410a588のiOS26 Aでは、最初の通常授業カードを開き表示内容を確認した。その後の一回の下方ドラッグで詳細が閉じず、元の10秒で失敗した。N117・全体398・43748518096・44019728566と実helperのc815640／91f6b41／410a588を比較し、今回までの各停止段階が異なることを確認した。
- 一度の実appスナップショットから表示中の対象NavigationBarの枠を一意に読み取り、旧操作と同じ中央から同じ画面内終点へ一回だけドラッグする。既存の画面・4種類の内容・元の10秒の実閉鎖は維持。入力観測で候補の受信を確認する。既存の3ケースの限定群を起動選択肢に追加し、正式の必須ケースは維持する。

### 同種の検証漏れの監査

- サブエージェント1人の読み取り監査で、生成器が時間割の日付取得を一括置換し、型検査が新しい選択週初期値の一部しか扱っていなかったことを確認した。#122の作業側では置換を5か所の明示位置に限定し、同じ生成結果と全5か所のLinux型検査を確認した。別の位置への追加や移動は生成時に検出する。
- SwiftがPATHにないためskipされた局所検査が配布CIのコンパイル失敗につながった記録を再確認した。開発手順にコンパイラ確認と対象ケースの実実行、保守方針に生成後の確認、UI実例に実入力と実描画の判定を反映した。[UIテスト実装の注意点](ui-test-best-practices.md) · [テスト保守と検証実行の方針](test-maintenance-policy.md)
- カウントダウンの一部に全画面の部分ラベルから最初の要素を取る箇所が残る。静的監査で見つけた再発の候補。今回の両OS限定および正式27の関連機能確認と区別し、同じ失敗の再現とはしていない。対象を編集する際は、所有リスト内の固有IDと一意な実要素で絞り、操作後の実画面を観測する。
- 90eceb1はLinux Swift 6.1.2で生成AppとSwift構文、manifest／runner／workflowの53件（80.034秒、失敗0）、固定ソースの配布318件（291.496秒、失敗0、環境skip2）、catalog466を確認した。

### 週送り・授業詳細・通知の限定再確認

- [週送りと文字サイズ](https://github.com/n624-dev/takupoke-ios/actions/runs/44549625762/attempts/1) はa6d26f8、SDK27.2。iOS26.5／27.0の元2ケースとApple Nativeが成功。週送りは67.826／49.126秒で、両方向で実PNGを各1回採取し、幾何欠落0、元の初動・横間隔・縦位置・高さ条件を通過した。前回問題の26復路で観測した大きな横差は53.0ptで、元の上限72.2pt以内。
- [授業詳細と週画面](https://github.com/n624-dev/takupoke-ios/actions/runs/44552911211/attempts/1) は90eceb1、SDK27.2／iOS26.5。利用者の待ち時間を減らすため、直前に失敗したOSを先に限定確認した。変更教室169.399秒、カレンダー109.408秒、結合カード99.297秒で3ケース成功。通常授業・試験・返却・補講の実表示と元の10秒以内の閉鎖、時間割への復帰、実identityを検証した。
- [通知と色の保持](https://github.com/n624-dev/takupoke-ios/actions/runs/44549765427/attempts/1) はa6d26f8、SDK27.2／iOS26.5。元ケース348.705秒で成功。実通知画面・Allow・callback・設定と色の再起動後保持を確認し、Xcode終了および実identity・実完了判定まで成功。限定の外側1440秒が後処理中に満了し、jobはfailure。所有回収は完了。正式26 Bの80分jobと同じ個別操作の条件を改めて実行する。
- Linux Swift 6.1.2ではa6d26f8の実Swiftパッケージ661件（136.568秒、失敗0）、実配布318件（307.420秒、失敗0、環境skip2）。90eceb1のLinux配布318件と関連53件も成功。上記3実行の保存artifactは0。これらを正式ゲートへ合算せず、同一コミット・実行・試行の全15条件を使う。

## #122 連続週送りとライトモードの共通色

失敗索引を `WeekEdgePull`、`週送り`、`高さ調整`、`連続`、`ガラス`、`mainColor` で検索。#118の正式505で高さ再配置中の実フレーム間隔が100.052ms、正式506では両OSで左右の移動と高さ調整が成功した記録を読み、5359b477のGrid・案内と現行候補を比較した。元の実フレーム・案内PNG・115pt閾値・最大文字の条件を維持する。今回は横移動の完了時に週を反映し、高さはその後も現在値から調整する。下流スクロールが受け取れない切替中に始まる接触をウインドウ上で追い、指離しで決まった同週の移動を登録済みの実枠・測定版が揃った時に一度だけ確定する。準備するページは通常3週、方向が決まれば最大4週。頁窓を変えても横移動と高さ調整を完了扱いにしない。

ライトの共通黄色は標準 `#7A5500`、コントラスト増加時 `#684600` を候補とした。標準色は白と代表的なsRGB 85%グレーで小文字の4.5:1を超える。ダークは既存のシステム黄色を使う。共通定義をtint、週操作、今日列、ホームで使い、今日列には既存14%の透明度を適用する。保存値 `yellow` とデフォルトの解除を維持する。実ガラス・タブなどの背景色と実機の見やすさはこの数値の検査とは別に見る。

Linux Swift 6.1.2のテスト662件は失敗0。連続送出の順番、同一送出の重複、準備の遅れ、反転、範囲外と取消、方向別4週の条件を既存のロジック検査に追加した。生成UI project、既存ケースと新ケースの登録検査、Swift構文、shell構文、カタログを確認した。新規実UIケースでは架空の時間割を実操作し、個々の受付週・演出段階・到着週・時刻を観測する。実タッチのタイミングと両OSの描画結果は限定CIで判定する。

限定開始前の新規GPT-6.2 Sol/Highレビューで、待機中に論理週と画面上の到着週が異なる場合の受付、失敗時の件数診断、最終カレンダーの表示確認を指摘された。候補は実表示中の2ページで開始位置を確認し、基準週や横スクロール範囲の測定がまだなら元の接触位置と移動量を、順序を保って後で解決する。既存の範囲外・指戻し・取消と1操作1週を維持。追加ロジック試験で先頭入力の測定待ち、後続の正しい基準週、隠れた列の消費、解除後の破棄を確認する。実UIは学期内に3週進める方向を実範囲から選び、正確な最終表示と後続の重複到着も確認する。測定待ちを通った実接触はログで識別する。

固定候補0a6c313のLinux Distributionは318件（失敗0、環境依存skip 2、270.945秒）、フルSwiftは663件（失敗0、検査131.584秒）。固定差分 `48382bbe0357f5c45ad9042132dc93a587e18f1a6a0acf6e370721a6f4c5fe2b` を同じ限定開始用レビューの再確認へ渡し、元の拒否条件と新規の実表示・重複検査を確認した。[週送りと黄色の限定44501853677・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44501853677/attempts/1) ではiOS 26.5と27.0の実操作・描画を確認する。

初回限定のiOS 27は黄色の画面検査が234.106秒で成功した。連続入力の実間隔は1.751〜1.800秒で、短間隔条件の測定に至らなかった。次候補は1つのXCTestネイティブイベント列で4つの物理接触を送り、横移動中の開始・終了と高さ調整中の開始をそれぞれ観測する。接触間隔は0.36／0.10／0.10秒、3回目の接触は0.105秒。テストバンドルでのみXCTestの非公開イベント型を使い、型とselectorを確認できなければ失敗にする。[ネイティブイベントの参照実装](https://github.com/appium/WebDriverAgent/blob/3d6a4e03cdd673e540289c610f7e189f8ffea434/WebDriverAgentLib/Utilities/FBXCTestDaemonsProxy.m)

単独週送りでは最初の高さ描画まで114.799ms。元の90msの条件を保持し、横移動を終えた時点で対象週を反映しながら、同じdisplay linkと準備済みページ窓を高さ調整までつなぐ。いずれの候補も同一端末のネイティブ操作と既存の実画像・枠・時刻の検査を再実行する。

Linuxで実UIのproject生成・Swift構文・manifest32件・runner18件とカタログ466を確認。限定開始用の新規GPT-6.2 Sol/Highが固定差分 `36f365aba5d72656a97def5a057e516b5ef2104dc4fe6c724ebd306b70f1adf9` を確認した。短い接触により横移動中の指離しも実際に要求する。予約高が欠ける例外では横移動を再開させず取消す。

766a13fの[限定44510193805・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44510193805/attempts/1) は、Nativeと両OSの黄色で成功。両OSのタイミング付き入力はXCTestのイベント送出前に型照合で停止し、単独週送りでは26.5の着地後と27.0の初動で既存の時間条件を超えた。次候補では、ページ窓の更新を表示時の位置・高さから分け、製品とframe観測が実画面の最大表示周波数を優先する。役目を終えた高さの途中から次の移動を始める箇所では、同じ同期の開始処理内で窓を更新する。イベント送出は実型を照合して互換な入口を一つ選び、実接触・指離し・到着・実表示を同じ条件で確認する。非公開の入口の完了時点は実UI条件と区別する。新規開始レビューは最終固定差分 `6682e04a72681a494f9cc1392a4f53f10ccb2057dfbe07e6d159c3ce13a18f21` を確認した。

### #122 連続ドラッグと到着直後の実フレーム

- 44516935250（981161b、SDK27.2、両OS）で4回の実接触・解放・到着、前進3週と逆方向1週、画面の最終日付、slide中の開始と解放を観測した。両OSとも実height中開始には未到達。黄色の表示は26.5で214.491秒、27.0で191.438秒、27.0の単独週送りは成功。26.5単独の横到着直後の枠間隔0.116369秒は0.09秒を超過。Nativeは成功。
- `WeekContactSequence`、`pauseAfterLift`、`settle`、`reachableWeekBounds` で既存失敗と408c1673・766a13f・981161bを照合した。両OSの実入力記録に基づき、2回目の接触だけ予定を0.70秒へ移動する。残りの短間隔、4回の実操作、各演出での開始・解放、実到着と重複なしの要件は維持する。
- 学期範囲を表示する既存の範囲検索に、描画と同じデータ版の時限索引を渡し、表示週昇格時に繰り返す資料全体の検索を減らす。範囲判定の既存テストで、変更込みの連続週と通常表示の終点を、索引なしと索引ありの両方で照合する。実フレームの上限・位置・PNG要件および尺は維持する。次のMac限定で両OSの実時刻と表示を比較する。

### #122 選択週の更新と2つの実入力レコード

- 1824b8bのLinux Swift 6.1.2は663件／失敗0（124.603秒）。索引あり・なしの週範囲比較も0.002秒で成功。限定44526384025の両OSは黄色と実4移動が再度成功し、実height中の開始および単独の到着付近の枠検査が失敗。実際の指間隔は最初の要求延長に追従しなかった。
- `synthesizeWithError`、`pauseAfterLift`、`detailRevision`、`adjustHeight` と両OSの実原記録、408c1673／981161b／1824b8bを比較した。最初の実記録送出と次の開始の間隔をテストの実時計で指定し、それぞれの演出段階・実4接触と到着の要件を維持する。表示週と高さ調整の責任を分け、実到着時は日付と必要な行を更新する。高さの0.2秒は最初の高さコールバックから数える。旧UIの見た目・実枠・中間段階の閾値をそのまま使用する。
- Linuxでは生成実テストproject、変更Swiftの構文、manifest・Runner計50件（81.971秒、失敗0）、catalog466を確認。実Observationクラスと本番SchoolDateは型検査まで成功し、公式Linux 6.1.2の動的・静的リンクの差により実通知assertは未実行。SwiftUIの節表示、実画面の週と一覧、実入力時刻・画面枠はMacで確認する。

#### 生成した週の初期値のMainActor境界

- 4d6fa6cのiOS27.0／SDK27.2は、生成したテストアプリの初期値に差し込まれた`SimulatorSelectionFixture.day`とObservationの非隔離default値の組合せでビルドが停止した。N143と当時のコード、1824b8bのView側にあった日付取得と比較した。
- 本番の選択週モデルは日付を受け取る。既存の全fixture日付選択を同じView初期化で行う。実生成変換・実Observationモデル・実SchoolDate・MainActorのfixture境界を取り込んだLinux Swift対照は、旧状態で同じエラー（2.425秒）を出し、修正後に成功（2.104秒）した。全生成ソース、実接触とフレームの検証はiOS限定で確認する。

### 横到着時の描画間隔と入力配送の測定

- 15b6d70のiOS27限定44536795734では生成アプリが実行され、実4接触・解放・移動、黄色を確認した。1番目の実releaseからnative返却・次回送出・実始動までにそれぞれ0.209／0.282／0.117秒かかり、heightが完了していた。26.5は実画面stepでcancelledとなり、job log APIは取得不可、CLIは0バイトだった。
- 27の実測から外側の待ちを0.05秒へ設定し、残りの実タッチおよび実height／slideの検査を維持する。単独実測は高さの中間値が10点まで増えた一方、横到着から初めて実整列した枠まで0.181秒。元の上限0.09秒と画面条件で再確認しつつ、fixtureだけで横到着・日付反映・実スクロール復帰・構成変更および表示コールバックの壁時計とmain threadのCPU時間を計測する。
- Linuxで生成App project・生成Swift構文、実観測挿入とMainActor生成対照の2件（2.466秒、失敗0）、catalog466を確認した。実時刻・CPU・画面の結果はMac限定で確認する。
- 送出側の時刻は診断用に採取する。合否には既存の受信側`phase == "height"`と`phase == "slide"`を引き続き使用する。横到着のcallback計測は呼出し箇所から戻った時刻であり、日付の確定は別の実受信記録と画面で確認する。

### 生成器の日付置換の再発防止

- #122の生成型検査エラーを読み取り監査した結果、修正後の生成器も2ファイルの日付参照を一括置換し、新しい型検査は選択週の1か所を対象としていた。Viewの3初期値とナビゲーションの2操作を明示し、位置の変更・追加を生成器で検出する。
- 修正前後の生成済みSwiftは対象2ファイルとも同一。Swift 6.1.2の実生成式・本番SchoolDate・MainActor境界の型検査と、追加位置・移動の拒否対照（2.739秒、失敗0）、実App生成とSwift構文、catalog466を確認した。先行iOS検証のソースはその試行のSHAで記録する。

### 連続週送りの実受信と復路の枠差

- 656cdaaのiOS26.5は、CoreSimulatorの再準備後に連続実操作41.834秒・黄色188.224秒を通過した。iOS27.0も同じ実連続操作・黄色・単独週送りに成功。iOS26.5単独は、復路の隣接する実枠の横幅差75.0ptが72.2ptを超えた。両方向の横到着と高さの間隔は上限内で、幾何欠落もなかった。
- #119〜121の修正で先に確認した `WeekSlideClock` を連続週送りの候補にも適用する。両OSの既存週送りの成功は[限定44549625762](https://github.com/n624-dev/takupoke-ios/actions/runs/44549625762)に記録。#122は新しい候補での連続入力と単独の両検証が残っている。

### 公開候補を連続週送りの作業へ取り込んだ後のLinux検証

- ae44670で#119〜121の候補bf35cfcを取り込み、#122の時間割実装・配布文と利用者のREADMEを維持した。双方の失敗・検証記録を保持し、テスト一覧を実ソースから再生成した。
- Linux Swift 6.1.2で生成Appと手動訂正project、生成Swift構文、実配布319件（321.516秒、失敗0、環境skip2）、実Swiftパッケージ664件（151.189秒、失敗0）、catalog466を確認した。iOSの実描画、操作と連続受付は統合後の限定CIで確認する。

### #119〜122の公開候補を統合した理由と確認対象

- bf35cfcの正式実行では、以前の横移動の差と別の段階で、復路の高さ調整中に実0.135秒の間隔が空いた。#122の候補には、準備ページと描画の更新、表示週の選択と高さ開始を分けた対応が入っている。統合候補で週移動・金色・既存の時間割修正などを合わせて一つの正式公開で確認する。元の実フレーム条件を変えず、両OSで限定確認する。
- 同実行の手動明示選択は教室の全文入力まで成立した。実Switchのvalidな枠から同じ一回のドラッグを組み、現native状態を確認する。旧N94/N167・正式492と当時の実装を確認済み。診断収集は同じ所有確認と上限を維持し、長いケースでは失敗直前の末尾を残す。本文や状態の注入は行わない。
- f097156のLinuxソース検査で、手動確認の座標を旧式のSwift文字列に固定した1件を再現した。実Switch枠からアプリ枠への変換と、25%・75%の同じ実位置を確認する条件に更新した。手動生成の17件とUI生成・診断など68件はSwift 6.1.2を有効にしたLinuxで全件成功。App・手動の実生成とSwift構文、catalog466も確認した。実ドラッグと採用・再起動はiOS27の限定で確認する。
- 正式開始前のレビューで、横に広い保留先の短い操作で横位置が戻り得る経路を確認した。到着を待つ週は横位置を保持し、到着先が逆方向の操作でもう一度予約される場合も最後に到着するまで保護する。待ち行列の開始・保留・逆方向・取消を機能検査に含める。従来の週確認が初期選択の`week-motion`で実行されるよう、手動の限定ワークフローの初期選択も復元した。

### 横位置を保持する候補の限定検証

- 1af3e5cを固定したLinux Swift 6.1.2でSwiftパッケージ664件（136.972秒、失敗0）、配布319件（313.656秒、失敗0、専用環境skip2）、生成AppとSwift構文、catalog466を確認した。週の待ち行列は、復路でも到着予定の週を保護し、取り消した到着先を解除する。
- 先行4d30920の[手動明示選択iOS27.0](https://github.com/n624-dev/takupoke-ios/actions/runs/44570734947/attempts/1)は1189.440秒で成功。教室の実Switchはenabled/hittableかつ操作前0で、単一ドラッグ後に確認状態が切り替わった。四項目目の拒否、採用と再起動後の保存も確認した。1af3e5cでも手動訂正の操作と検査は同じ。
- [1af3e5cの限定・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44575116201/attempts/1)はApple NativeとiOS27.0で成功。iOS27の実連続38.723秒、黄色187.074秒、元の単独38.505秒。両向きで実PNGが記録され、幾何欠落0、高さ調整の最大実間隔81.478／64.770ms。元の90msの条件で検査した。
- 同じ試行のiOS26.5も成功。実連続68.965秒、黄色193.650秒、元の単独44.617秒。両方向の実PNG、幾何欠落0、横の隣接差の最大51.333pt、高さ調整の最大実間隔82.956／50.227msを確認した。iOS26・27は同一ソース・SDK27.2で、限定の保存artifactは0。正式公開は同一runの全条件を改めて確認する。

### 手動訂正の短いドラッグの配送確認

- 正式d66d60fの明示選択iOS27.0では、科目の実Switchへの開始と終了が記録された。操作後に実値は0のまま、対応する確認の保存も観測されなかった。実枠と元の一回の物理操作を保ち、XCUITestが31.5ptを送る速度を250pt/sから125pt/sへ変更する。実値、45秒、採用・再起動の合否条件を同じにする。
- Linux Swift 6.1.2で手動project生成とSwift構文、手動project・診断30件（1.000秒、失敗0）、catalog466を確認した。生成コードの確認では`XCUIGestureVelocity(rawValue:)`の公開宣言が`CGFloat`であることをAppleの資料で確認した。操作の配送と採用・再起動はiOS26・27の限定で検査する。
- [cef515aの限定・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44591739760/attempts/1)はiOS26.5（1012.362秒）とiOS27.0（1154.075秒）の両方に成功。配布SDK27.2で、各OSの一連の操作中に125の実ドラッグ6回、実確認の成立6回と重複なしを照合した。四項目目の拒否、採用と再起動を含む元ケースを完走し、保存artifactは0。正式実行では他の手動ケースも同じ条件で確認する。

### 正式のiOS27 UI Bの合計予算

- d66d60fのiOS27 UI Bでは週送り、黄色、変更行、実VoiceOver、既存の通知が成功した。最後のカウントダウン通知の途中でGitHub側の60分枠を超え、残りのOS文字サイズと事後照合は実行されなかった。Bの合計枠を75分として、同じケース、実ランナー、個別の期限、全15の公開条件で確認する。
- Linux Swift 6.1.2で正式実行の4組の時間枠・対象ソースなど36件（24.056秒、失敗0）を確認した。2956e97を固定した実配布検査319件は270.775秒、失敗0・専用環境skip2。既存の週送りと手動操作を変更する製品差分はない。

### 手動訂正のバックグラウンド状態の検証

- c4546bfの正式iOS27.0では実確認2回と、編集画面の実バックグラウンド・同一プロセスを確認した。レビュー画面の待機は対象アプリの画面階層取得を繰り返し、実バックグラウンド状態を記録できなかった。待機をアプリのプロセス状態だけに絞る。Home一回、45秒、実バックグラウンド、同一プロセスの復帰と保存を使用する。
- Linux Swift 6.1.2で生成手動project、変更したSwift構文、手動project・診断30件（1.057秒、失敗0）、catalog466を確認した。両OSのレビューと編集画面でOS状態と復帰後の内容を確認する。
- 8eea8b9の[限定・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44602988498/attempts/1)のiOS26.5は548.147秒で成功し、実background=3を編集・レビューの両方で確認した。iOS27.0は、背景の確認より先に架空メニューの再表示に失敗した。正式c4546bfでは教員欄のドラッグも実接触後に値が変わらなかった。

### 実接触の時間指定と週到着時の描画

- 連続週送りで既に使う時間指定の実Simulator接触を、同じテスト用helperから手動確認と架空メニューにも使う。現画面の有効なSwitchまたはButtonの枠を確認し、Switchの両端を0.33秒の一回のドラッグ、メニューの中心を0.1秒の一回の接触で操作する。元の実値、三項目、対象の一意性、採用・保存を必須とする。
- 正式c4546bfのiOS27.0では、週の横到着から実整列枠まで99.427msだった。日付を読む行を週セクション内で分離して更新範囲を絞る。表示する種類、文言、位置、入力、元の90ms判定は同じ。待機の成否はiOS26・27の実検査で確認する。
- Linux Swift 6.1.2でApp・手動テストの両projectを生成し、生成Swift構文、手動・UIワークフロー検査66件（24.128秒、失敗0）、catalog467を確認した。共有ファイルはテスト用2ターゲットに登録し、一覧上のソース所有は1か所とした。

### 原本照合済みの項目を選ぶ操作

- 169eb22の[単項目限定](https://github.com/n624-dev/takupoke-ios/actions/runs/44609337447/attempts/1)はiOS26.5（678.884秒）とiOS27.0（669.115秒）の両方で成功。架空メニュー、編集とレビューの実バックグラウンド、同一プロセス、採用と再起動まで確認した。明示選択のiOS27.0では元Switchの確認が三項目の科目欄で成立しなかった。
- 各項目の原本照合はチェックマーク付きの行ボタンで選択する。選択と解除、入力変更時の解除、古いdraftとレビュー中の操作拒否を実コールバックで検査した。Linux Swift 6.1.2で生成App・手動project、生成Swift構文、既存38件（16.121秒、失敗0）、catalog467を確認した。iOSの実操作は両OSで確認する。
- ebe3694を固定したLinux Swift 6.1.2の配布検査は319件（299.167秒、失敗0、専用環境skip2）。先行169eb22の時間指定によるiOS26.5の明示選択限定は1119.350秒で成功した。チェックマーク付きボタンは新しい製品コードで確認する。
- 正式前レビューを受けて確認ボタンの接触領域は高さ44pt以上とした。Linuxで生成元のSwift構文と、生成後も接触形状より先に44ptを適用する既存の手動project・診断30件（1.122秒、失敗0）を確認した。
- ebe3694のiOS27.0限定で、明示選択は1266.792秒、単項目は506.663秒で成功した。明示選択の6実確認はすべて表示枠の高さ52pt以上から選択済みへ遷移した。同候補のiOS26.5単項目は最初の確認操作の前に準備込み1800秒で停止。限定でiOS26ランタイムの追加準備が必要な場合の枠を、正式と同じ2400秒・45分にそろえる。

### 週の各行を分けた候補の最初の実画面検査

- [169eb22の週限定・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44609466898/attempts/1)のiOS26.5・27.0で単独週送りと黄色が成功。高さ調整の最大間隔は26.5が50.363／45.341ms、27.0が50.236／48.228ms。両方向の実PNGと幾何欠落0を確認した。iOS27.0の連続操作は接触4回と連続到着に成功し、iOS26.5では同じ時間指定の接触が連続して届かず停止した。
- [同じ候補のiOS26.5・試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/44609466898/attempts/2)では連続49.039秒と単独36.017秒が成功した。連続では4回の実接触・離脱と到着、演出中の開始、逆方向、最終週を確認した。黄色は設定タブへの後半の1回で45秒内の実選択が成立せず、試行2全体は失敗した。
- `NativeTabActivation`、`Native tab tap did not select` でU63、正式44486188488、44513210500を検索し、旧0a7cab6／b1cfd1aの実タブ操作を照合した。一意で操作可能な実アイコンの中心に0.1秒の実接触を1回送る。元の実選択・移動先・45秒は維持し、接触の送出時と選択の待機時に重複する画面階層照会を外す。週画面と手動訂正で同じテスト用ソースを使う。
- Linux Swift 6.1.2でApp・手動の生成Swift構文と、生成・実行構成の71件（84.516秒、失敗0）を確認した。実アイコンの一意性と包含を確認した中心に一回だけ送ることを既存の生成検査で確かめ、catalog467の登録を確認した。対応する限定実行で週移動と設定への往復を確認する。
- [df2a880の週限定・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44626211937/attempts/1)はApple Native・iOS26.5・27.0のすべてが成功。両OSで実接触4回・実離脱4回、到着4回、設定と時間割の実選択、黄色、単独週送りを確認した。26.5の連続／色／単独は43.356／243.429／30.062秒、27.0は30.994／137.170／35.680秒。到着後の高さ調整間隔は26.5で66.806／66.248ms、27.0で49.762／64.681ms。両方向で実PNGが揃い、幾何欠落と保存artifactは0。

### 手動訂正の検査専用操作を開く経路

- [aabf90eの単項目iOS26](https://github.com/n624-dev/takupoke-ios/actions/runs/44622550899/job/135907766432)は高さ74ptの実ボタンで未選択から選択済みへ進み、確定不可から確定可能への遷移まで確認した。後の架空メニューの全画面AX取得が応答せず、495.130秒で失敗。背景・採用は未到達。`架空検証`、`表示サイズを変更`、`snapshot unavailable`でN187・44602988498と旧f709367／4f8d916／169eb22の生成・テストを参照した。
- 3つの架空操作は、生成Swiftの標準ボタンと確認ダイアログから開く。起動時のツールバー包含・実操作可能なButton・0.1秒の一回の接触を保持する。候補の3題名で絞った照会から一意な実ボタン・実枠・操作可能性を45秒内に確認する。表示サイズ指定の変更と同じ原本の再確認処理の完了を、入力と原本照合の保持に加えて確かめる。実PDFのコンテキストメニューの検査と配布コードは変更しない。
- Linux Swift 6.1.2で手動projectを生成し、生成Swiftの構文と、手動生成・診断・登録の63件（23.883秒、失敗0）、catalog467を確認した。ダイアログの実表示以後はiOS26・27で検証する。
- c81811aを固定したLinux Swift 6.1.2で配布検査319件（273.518秒、失敗0、専用環境skip2）を確認。週限定df2a880以降では手動projectと手動XCTestだけを編集し、週の製品ソース・週のテストターゲットは同一。
- [c81811aの単項目限定・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44629449288/attempts/1)はiOS26.5（550.225秒）とiOS27.0（582.836秒）の両方で成功。表示サイズと原本再確認の2操作、確認行の実タップ・確定可否、編集とレビューの背景化・同一プロセスでの復帰・採用と再起動まで通過した。両OSで実確認行は高さ74pt、保存artifactは0。

### 正式公開を始める前の確認

- 前回の正式c4546bfと比較し、実背景化、週到着後の描画、実原本照合の3箇所を照合した。今回の範囲は別実行で確認した週表示・手動訂正を含め、同じ公開候補で既存の全検査を通してIPA・Sourceを公開できること。両限定の対象は同じ配布SDK27.2と各正式Runtime。公開候補に対して配布検査・共通プロンプト7件・catalog467・Bash構文・各コミットの空白をLinuxで確認した。READMEは合意した版と同一。限定結果を正式ゲートには流用せず、正式の同一コミット・実行・試行と公開添付を照合する。

### 三項目で続けて確認する実ボタンの照会

- [正式bf2c9c0のiOS27三項目](https://github.com/n624-dev/takupoke-ios/actions/runs/44633231836/job/135947056871)は最初の2項目と第三の全文入力・未選択まで成立。第三を触る前に同じ実ボタンのラベル等を再取得する照会で停止した。`ThreeFields`、`manual-ack`、`Navigation.swift:117`でN52・N165・N174、旧133bfd6／169eb22と現在のコードを照合した。c818の単項目は両OSで実確認に成功しており、今回は三項目の確認を続けるときの照会を観測する。
- 実ボタンの一意性、実枠とviewport、識別子、ラベル、enabled、現在のhittable、接触前の未選択を一連の照会で確認し、同じ中心への0.1秒の実接触一回と選択済みの再確認を行う。キーボード・スクロール・枠の照会を繰り返さず、元の各項目の確定可否・比較・四項目拒否を検査する。Swift 6.1.2で手動projectを生成し、生成Swift構文と関連36件（9.779秒、失敗0、内部の幾何動作29件も失敗0）、catalog467を確認。Appleの`XCUIElementSnapshot`が`XCUIElementAttributes.isSelected`を持つことを公式宣言から確認した。同じ配布SDKの両OSで三項目を検証する。
- [5b1a25bの三項目限定・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44637881937/attempts/1)はiOS26.5（408.622秒）とiOS27.0（374.149秒）で成功。両OSで教室・科目・教員の高さ74ptのボタンへの各一回の操作と実選択、確定の不可・不可・可能、比較画面、四項目版の再起動と拒否・前回正常保持を確認した。保存artifactは0。同コミットを固定したLinuxの配布検査319件（252.948秒、失敗0、専用環境skip2）も完了。
- bf2c9c0の正式ではiOS27の通常A・B、原本変更・単項目・明示選択、配布とNativeが成功。三項目の失敗を記録し、両OSで三項目が通ることを先に確認した。次の正式では直前の限定と同じテストコードで、単項目・明示選択への影響も含めて全必須ジョブを確認する。先行正式のiOS26通常A・Bは継続し、限定・先行正式の成功は次の正式に合算しない。
- レビューでapp枠の取得時点を確認した。検査は縦向き専用の同一iPhone上でリスト内を移動し、両OS・6回の各接触でapp枠は実測393×852ptだった。app枠を探索前に取得し、リスト・ナビゲーション・キーボードから作るviewportは従来と同じ式で試行ごとに読み直す。

### 時間割変更を反映するツールバーボタンの実照会

- 正式8b15dd8ではiOS27の手動訂正4件、通常A、配布とNativeが成功。iOS27 Bはホストの通信断で停止した。iOS26 Aでは時間割変更の学年入力・画面復帰後、反映ボタンの実接触前にAX照会が止まった。N160・N165・N174、44465270899の旧1e173b3と今回の照会を比べた。先行bf2cの同じ26 Aは完走している。次の限定では最後の「反映する」の一意な実枠と操作可能性、反映の確認・取消・保存を調べる。
- 実ツールバー下にあるButtonの実枠・型・名前・enabledを同じsnapshotから読む。バーの実枠を一度取得し、現hittableと包含が確かめられた実Buttonへ一回タップする。元の各10秒内を採用条件とする。XCTestの同期照会が止まった場合はその時間を超えて返ることがある。変更前の無効、途中の無効、反映時に有効なボタンの照合と、以後の実確認・取消・保存・再起動を維持した。
- Linux Swift 6.1.2でApp project生成、生成Swift構文、UI構成・配布呼出し55件（83.021秒、失敗0）、catalog467を確認した。再照会に戻る変更を既存のUI検査ファイルで検出する。SDK27.2の両OSでは元の行編集ケースを実行する。
- [194672cの限定・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44657060154/attempts/1)でiOS26.5（511.102秒）とiOS27.0（553.942秒）が成功。各OSで同一のナビゲーションバー内から実ボタンが一意で有効、枠 (285.333,79,87.667,36) と操作可能性を3回確認した。確認の取消・実反映、除外行数と範囲・通常時間割の再読込、再起動後の保持を含む元ケースが完走。保存artifactは0。固定ソースのLinux検査320件（271.456秒、失敗0、専用環境skip2）も成功した。
- 前回8b15dd8では通常27 Bのホスト通信断と、26 Aの反映ボタン照会を別々に記録した。次の正式は同じ配布SDK、対象ケース、公開条件で、修正済みの26 Aと、同じ条件で以前完走していた27 Bを含むすべての結果を確認する。READMEは合意済みのバイト列を保持する。
- 正式前のレビューで、一覧の照会が10秒を使い切った後に次のsnapshotを始める経路を見つけた。期限を一覧の直後にも確認する。既に期限内に全条件へ到達した限定の経路は同じ。生成Swiftの構文と、期限後に次の照会を始めないソース検査をLinuxで確認した。

### 全UIジョブの操作ログを実行中に保存

- 失敗索引を `clear`、`cancelled`、`fixture-ready`、`launch`、`cleanup` で検索し、N71・N90・N92・N73・N127・N162と正式44660400847の両試行を比較した。単項目で実接触が取り消された場合、通常Bでアプリ準備後もXcode起動が返らない場合、ホストとの通信が切れ後処理が実行されない場合を個別に追う。従来の終了時収集に加え、通常・手動訂正・ファイル選択の全UIランナーが実行中に所有Simulatorから届ける。アプリ本体の出荷コード、元の操作、成功条件は同一。
- 共有のPython検査は、生きている子プロセスから259件を受け取り、移動を含む出力に従来の128件上限がないこと、欠番と監視登録を確認できないプロセスの明示、構造外の行の破棄、所有プロセス終了を確認する。Apple限定ではSDK27.2で既存の週移動・黄色、単項目訂正、標準ファイル選択を使い、元のXCTestの操作、実配送、状態変化が時刻で対応することを確かめる。
- 最初のLinux全検査で、手動ランナーのcleanupだけを切り出す既存テストが、新しく必要になった共通シェルを読まず終了127になることを検出した。実ランナーと同じ共通シェルをテストにも読み込ませ、既存の診断順序と終了0・7・143の照合を保持した。SDK27.2の通常B限定では旧試行2と同じiOS26.5のカウントダウン初回起動を一度通し、`fixture-ready`とXCTestの起動返却を別々に確認する。
- ed76633の固定コピーのLinux Swift 6.1.2では323件（295.614秒、失敗0、専用環境skip2、テストプロセス終了0）。[iOS27.0／SDK27.2のファイル選択](https://github.com/n624-dev/takupoke-ios/actions/runs/44685775729/job/136119637082)ではコンパイル、3件の実XCTest、独立した幾何・遷移の確認に成功。ジョブログで実配信342件と欠番0を確認した。5プロセスのうち再起動後4件の監視が未登録だったため、登録を毎回の起動処理に移し、登録を確認できないPIDもランナーの終端で明示する。件数と元のテスト合否に加え、起動ごとの登録と実タッチ配送の有無を確認する。
- d5079ecの固定コピーのLinux Swift 6.1.2は323件（311.836秒、失敗0、専用環境skip2、テストプロセス終了0）。別途KaiseiOptiとZenKakuGothicAntiqueを固定ハッシュで取得し、通常はスキップされる架空PDFの検査2群を含め、専用OCRファイルの3件＋25件をLinuxで実行し成功した。全15ワークフローはactionlintで確認し、カタログ471件、変更したシェル構文、新規ログ検査3件を照合した。
- 同じ候補の実ログで、週送りは両OSで2回目の実接触が高さ調整へ入る前だった。週の昇格が完了して実 `heightAdjustment` がある時だけ、生成アプリが監視用のDarwin通知を送る。テストは最初の実接触前に監視を開始し、その通知を受けてから次の実接触を送る。実heightとslideの両方、全4回の実接触・解放・到着と最後の逆方向、描画の0.10秒／0.09秒の規準を維持した。Apple公開ヘッダーで通知関数のシグネチャとiOS対応を確認し、配置とテスト順序をLinuxの生成検査で照合した。ログは観測時刻を保持し、出力を別の直列キューで行う。手動訂正の生成アプリでは元のボタン、処理受付、レビュー準備、画面非表示を固定識別子で追記した。Linuxの関連54件と3生成アプリのSwift構文は成功。製品ファイルは同一。
- [d5079ecの再起動対応Picker](https://github.com/n624-dev/takupoke-ios/actions/runs/44688153844/job/136127342961)はiOS27.0／SDK27.2の元の3件（135.604・314.007・80.797秒）と幾何・遷移を完了。769件のログに欠番と処理未返却はなかった。5プロセスすべてが通し番号1で観測を登録し、起動・scene接続を記録した。実操作のある4プロセスで開始35・移動79・終了35、幾何検査だけの1プロセスは幾何PASSを記録した。
- 02fc8d1の固定コピーはLinux Swift 6.1.2で全323件（284.721秒、失敗0、専用環境skip2、テストプロセス終了0）。
- 直接のC通知がiOS Swiftで見えなかったため、d5bec5fではAppleの公開Swift宣言にあるCore FoundationのDarwin通知を使用する。共通のSwift実装とXCTestが実際に渡すコールバックをLinuxで型検査し、固定コピーの配布検査は324件（294.127秒、失敗0、専用環境skip2、テストプロセス終了0）。[同候補のiOS27.0／SDK27.2の週送り](https://github.com/n624-dev/takupoke-ios/actions/runs/44695313190/job/136150575800)では、連続週送り28.866秒、配色165.512秒、実描画30.073秒で成功。到着と次のXCTest送出の差は約2ms、実height接触は到着約135ms後。実描画の両方向でreleaseから初動16.0／31.5ms、高さ枠の最大観測間隔81.8／26.0ms、幾何欠落0。実配信455件・3プロセス・欠番0・処理戻りの欠落0。
- [d5bec5fのiOS26.5／SDK27.2の週送り](https://github.com/n624-dev/takupoke-ios/actions/runs/44695313190/job/136150575845)も連続37.362秒、配色184.847秒、実描画38.440秒で成功。実height接触は最初の横移動到着約130ms後。実描画は両方向の初動33.5／80.6ms、高さ枠観測の最大間隔66.8／66.6ms、幾何欠落0。実配信349件・3プロセス・欠番0・処理戻りの欠落0。同じ限定のNativeロジックも成功。
- [同じd5bec5fのiOS27.0／SDK27.2の手動単項目](https://github.com/n624-dev/takupoke-ios/actions/runs/44697199129/job/136156700712)は587.049秒で成功。実ボタン接触、受理、レビュー準備を2回確認し、同一プロセスでの背景復帰時のレビュー保持、プレビュー、本採用、再起動後の確認まで通った。2プロセス・実配信2394件・開始47／移動993／終了47・欠番0・処理戻り欠落0。前候補のiOS27レビュー待ち停止はこのランで再現しなかった。週送り・手動の両限定は保存artifact0。次は同じアプリとテストコードを対象に、同一ソース・実行・試行の正式全15条件、配布ファイル、AltStore Sourceを確認する。

### 授業カードの実接触と週送りの計測順序

- [正式5cc39a5試行4のiOS27 B](https://github.com/n624-dev/takupoke-ios/actions/runs/44700448423/job/136259727545)の `Activation point invalid`、`readyWeekCard`、`testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable` を失敗索引と照合した。N126・N160および91f6b41の旧カード照会と比べ、今回は実カードの完全な可視枠と有効性を観測した後の再照会で止まった。実ナビゲーションとGridの内側に収まる一意な実Buttonの枠を一度に読み、中央へ一回接触する。元の期限で授業詳細の内容と閉鎖まで検査する。
- 週送りは試行4で初動243.9ms、表示リンク登録後の待ち先は未確定。先行d5bec5fの両OS限定と正式試行2で通った同じ計測を、Bでは復旧・OCRより前の専用フェーズに置く。初動100ms、描画間隔90ms、実フレームの判定を維持する。Linux Swift 6.1.2でApp test project生成と生成Swiftの構文、関係するテスト56件、catalog472、シェル構文とactionlintを確認した。両OSの限定には設定ケースを含め、正式Bと同じフェーズ分割で週送りと授業カード2ケースを検査する。
- 4aa3a29の固定コピーをLinux Swift 6.1.2で検査し、325件（291.178秒、失敗0、専用環境skip2、テストプロセス終了0）。専用環境でフォントとライセンスを固定ハッシュで取得し、架空PDFの28件も確認した（17.325秒、失敗0）。共通指示のバイト列・境界検査7件も成功した。製品ソース、配布用の更新内容、合意済みREADMEは5cc39a5と同一。
- [4aa3a29限定のiOS27.0](https://github.com/n624-dev/takupoke-ios/actions/runs/44734888974/job/136283690100)と[iOS26.5](https://github.com/n624-dev/takupoke-ios/actions/runs/44734888974/job/136283690540)は、SDK27.2で先頭の週送りとホーム・時間割に成功した。往復の初動は27で54.91／66.17ms、26で46.22／47.98ms。高さ調整中の最大間隔は両OS・両方向で83.41ms以下、幾何欠落0。ホームでは実枠64×146ptの中心への一回の接触で教員と詳細閉鎖を確認。27では四種類の各カードも実枠64×146pt、各一回の接触から正しい詳細・その閉鎖まで確認した。26の四種類はXCTestの起動進捗、27の追加設定は限定全体の時間切れで止まった。次の限定は26の四種類を最初のRunnerで一件だけ実行する。
- 17bcadcでは `merged-lesson-cards` が `remaining` の1フェーズ・元の1ケースだけに解決されることをPythonの入口とactionlintで確認した。固定コピーをLinux Swift 6.1.2で検査し、326件（268.732秒、失敗0、専用環境skip2、テストプロセス終了0）。4aa3a29との間でApp／XCTestのSwift、配布用の更新内容、READMEは同一。
- [17bcadcの単独iOS26.5／SDK27.2](https://github.com/n624-dev/takupoke-ios/actions/runs/44739367607/job/136298806904)では `testMergedCardsFromAllSources` が115.525秒で成功。SDK、実Runtimeと所有端末、元ケースのXCTest完了を照合した。通常・試験・返却・補講の各64×146ptの実枠へ一回ずつ接触し、正しい詳細と閉鎖を確認した。1プロセスの実配信813件、欠番0、処理戻りの欠落0。今回の最初のRunnerでは先行限定の起動停止は再現しなかった。正式では同じテストコードで全ケースと配布条件を確認する。
- 正式e59d1ffでLinux Swift 6.1.2の公開解析パッケージ664件が成功（失敗0、実検査123.679秒、ビルド込み408.6秒）。架空資料の保存・再読込・失敗回復とWeb PDFの変更・保持・上限も成功した。Apple固有の判定は同じ正式ソースのmacOSジョブを照合する。
- [正式e59d1ffの試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44741890239/attempts/1)では通常Bが両OSで成功し、27 Aと27手動単項目の二件が失敗した。試行2をGitHubの失敗分だけの再実行で開始した。[その手動単項目](https://github.com/n624-dev/takupoke-ios/actions/runs/44741890239/job/136373732851)は元ケースを537.927秒で完了。設定タブからの実入力、原本照合と確定、実背景と復帰、二回のレビュー準備、実採用後の再起動を確認。実配信2360件（2プロセス、開始・終了各47回、欠番0、処理戻りの欠落0）。試行1の同じ画像照会停止はこの実行では再現しなかった。

### 配布CIで互いに独立したAppleジョブを並行化

- [e59d1ff試行2のiOS27 A](https://github.com/n624-dev/takupoke-ios/actions/runs/44741890239/job/136373731984)ではSimulator起動が421.2秒、行編集の実検証が945.231秒で、18件成功後に同ジョブの60分上限で停止。過去の同ソースの試行1は50分06秒で全ケースの結果を返した。AにもBと同じ75分のジョブ全体枠を適用する。個々のXCTest操作の期限、正式ケース、SDK／Runtime、14件の事前成功と公開ジョブの照合を維持する。
- 通常・手動訂正のiOS26ジョブはそれぞれ自分のRunnerでソースを取得し、対象Runtimeを準備してビルドする。この準備は各ジョブ内で完結するため、配布テスト通過後に両OSのジョブを独立に実行可能とする。各ジョブで実環境とテスト完了を照合し、公開には同じソース・実行・試行の全結果を要求する。実際の並行度はRunnerの空きに従う。

### 再起動後に使うタブと保持科目を一回の画面取得で確認

- [e59d1ff試行3のiOS27 A](https://github.com/n624-dev/takupoke-ios/actions/runs/44741890239/job/136410611583)は二回目の起動とデータ準備を通り、同じ設定タブの画像を再照会する間に一回の実接触へ届かなかった。試行1の手動単項目も同ヘルパーの画像列挙で停止した。現在の実TabBar・有効な実Button・一意なImageと包含から実中心へ一回送る。元の期限、前面状態、両callerでの選択と次の実画面を確認する。配布アプリには差分なし。
- 試行1とN153で止まった保持科目は、元の「時間割変更」画面の実StaticTextと表示領域を一回のsnapshotで照合し、完全可視までの実スクロールを最大6回に保つ。反映直後と再起動後の両方で実表示を確認する。試行2の実時間と先行の限定43767607953を比較し、`rows` だけは準備と回収を含めた独立限定に40分、job全体に45分を割り当てる。両OSで元の全ケースと、同じヘルパーを使う27の手動単項目を検査する。
- Linux Swift 6.1.2でApp／手動の生成テストprojectのSwift構文、関連54件、actionlintとcatalog 472件を確認した。`rows` の選択は元の `testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch` 一件。公開ワークフローのテスト一覧と公開ゲートを照合し、実運転は各限定で確認する。
- 0741379の固定コピーはLinux Swift 6.1.2で327件（262.946秒、失敗0、専用環境skip2、テストプロセス終了0）。
- [0741379のiOS27手動単項目](https://github.com/n624-dev/takupoke-ios/actions/runs/44781058037/job/136443541524)は成功。実設定アイコン内(320.25,793)の開始と終了をアプリが記録し、元の照合、背景復帰、保存と再起動まで完了。2プロセス、実配信2324件、欠番・未返却0。[同ソースのiOS27 rows](https://github.com/n624-dev/takupoke-ios/actions/runs/44780949309/job/136443165860)も設定の実配送と反映を通過したが、追加した保持科目の全体snapshotで表示領域を得られなかった。保持科目と除外行は元の実表示検査へ戻し、反映・再起動の後にそれぞれ成功マーカーを出す。手動ケースと共通のタブ操作ソースは同一。
- 76042ccの固定コピーはLinux Swift 6.1.2で327件（256.340秒、失敗0、専用環境skip2、テストプロセス終了0）。表示の記録はステージごとに実検査と同じ値を出す。配布の直接依存8定義が全14事前ジョブを含み、公開前に同一実行・試行・コミットの照合が先行することを既存の公開ゲートと照らした。
- [76042ccのiOS27 rows](https://github.com/n624-dev/takupoke-ios/actions/runs/44785460957/job/136459034395)では、旧プロセスと再起動後の両方で設定タブ実タッチ・選択と保持科目／除外の実表示を確認。3行目の除外解除では接触開始・移動・終了の全配送を確認し、値1が15秒後も残った。元の個別行の三つのSwitch操作を、同じ実つまみから反対側まで時刻指定0.33秒の一回の実ドラッグへ切り替える。通知・設定・カウントダウンの方式は維持。生成App Swift構文、関連37件、catalog472、actionlintが成功した。両OSで元ケースの値と保存を確認する。
- b880e5fの固定コピーはLinux Swift 6.1.2で327件（259.325秒、失敗0、専用環境skip2、テストプロセス終了0）。行の操作が送出した実始点・終点・時間と、元の状態・保存・表示検査の結果をAppleログで確認する。
- [b880e5fのiOS27 rows](https://github.com/n624-dev/takupoke-ios/actions/runs/44789807104/job/136474167690)は学年入力後の一意な反映Buttonの再照会で停止。[76042ccのiOS26 rows](https://github.com/n624-dev/takupoke-ios/actions/runs/44785460957/job/136459034714)は表示した行Buttonの件数再照会で停止した。旧44641545708、194672c、8b2f030と現在のコードを比較し、実接触前の障害として扱う。限定の同じ一ケース内で、反映には指定NavBarの実snapshot、行選択には元の画面表示と一意な要素の実snapshotを使用する。どちらも一回だけ実中心へ接触し、元の15秒の選択・10秒の反映準備・確定と取消・保存・再起動・個別Switchの結果を維持する。Linux関連38件、生成App Swift構文、catalog472、actionlintが成功した。
- 79ba5c4の固定コピーはLinux Swift 6.1.2で328件（256.759秒、失敗0、専用環境skip2、テストプロセス終了0）。
- [79ba5c4のiOS27.0／SDK27.2限定](https://github.com/n624-dev/takupoke-ios/actions/runs/44794324369/job/136489790366)で元の行ケースが531.901秒で成功。5回の行選択・3回の反映・3プロセスの設定タブの実開始と終了、反映取消、保存・再起動後の保持科目C／除外B、個別Switch3回の値と保存・復元を確認した。時間指定ドラッグは各21〜23件の実移動を記録し、画面上の実始点・終点と要求の方向が一致した。実配信976件、欠番と処理戻り欠落0。
- [同じ79ba5c4のiOS26.5／SDK27.2限定](https://github.com/n624-dev/takupoke-ios/actions/runs/44794324369/job/136489789756)も元の全ケースが499.687秒で成功。全5回の行選択と3回の反映、保存前後の実科目表示、個別Switch3回の実開始・22〜27件の移動・終了、実値と保存の復元、3プロセスの設定タブで実開始・終了を確認した。最後のタップはアプリ側の観測がXCTestの標準出力より先に届き、実時刻と座標、直後の選択と画面で照合した。実配信1018件、欠番・処理戻り欠落0。共通のタブ操作は先行の同一ソースで手動単項目全体も通過。正式は独立ジョブを並行し、元の全条件を同じ正式コミットで実行する。
- [正式82860ce試行1のiOS27 A](https://github.com/n624-dev/takupoke-ios/actions/runs/44800663590/job/136513472141)と[iOS26 A](https://github.com/n624-dev/takupoke-ios/actions/runs/44800663590/job/136513472091)は各21実検査を完了。元の行検査は686.703秒／720.087秒で、反映直後・再起動後の保持／除外マーカーは両OSとも真。四種のカード検査は82.836秒／95.290秒。実配信5544件／5712件、各35プロセス、欠番・処理戻り欠落0。試行1は公開前14件中12件が通り、26 Bの描画間隔と27手動1件の起動時中断を記録。元のソース・試験条件でこの2件を再実行した。

- [正式82860ceのiOS26.5／SDK27.2通常B](https://github.com/n624-dev/takupoke-ios/actions/runs/44800663590/job/136563362821)は同じソースの試行2で22:00:07 UTCに成功。前回失敗した独立の週送り描画ケースを含む元のBと、描画間隔の元の90ms上限を通過した。ジョブ完了と正確なソース・試行を照合した。個々の描画間隔の数値は取得していない。必須14件中13件成功となり、試行3は残るiOS27手動単項目だけを同じソースで再実行した。

### 0.1.523（523.3）の正式公開と配布物照合

[正式CIの試行3](https://github.com/n624-dev/takupoke-ios/actions/runs/44800663590/attempts/3)は、コミット `82860ce036b3bc272f0772c0481dc13f48b99703` で公開前の必須14件と配布ジョブがすべて成功した。[iOS27手動単項目](https://github.com/n624-dev/takupoke-ios/actions/runs/44800663590/job/136597541935)は同じSDK・実Runtime・元ケースを632.578秒で完走した。失敗時と同じ最初の消去ボタンからキーボードを開き、実入力と完了、編集・レビューそれぞれの背景移行と同一プロセスへの復帰、採用後の再起動を確認した。実配信2414件／2プロセス、欠番・処理戻りの欠落0。前回のフォーカス消失の発生経路は未確定。

2026年11月21日7時46分21秒（日本時間）、[0.1.523（523.3）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.523-build.523.3)をAltStore Classic向けの最新リリースとして正式公開した。公開URLから添付4点を匿名で取得した。GitHub記録のサイズ・SHA-256、タグとIPA内のコミット、版・ビルド、共通の更新内容を照合し、[固定AltStore Source](https://github.com/n624-dev/takupoke-ios/releases/latest/download/altstore-source.json)がタグのSourceとバイト単位で一致することを確認した。Actionsの保存用artifactは0件。今回の版のiPhone実機での導入・更新は未確認。

| 添付 | バイト | SHA-256 |
| --- | ---: | --- |
| altstore-source.json | 3,480 | `40ae8c6d0edb09747e7f9b88de95b8f3877d1767ad91fe00f3e3b61c10aa3607` |
| icon.png | 130,461 | `7ed41c1462f9bd46427b11e1045caddd95c10bea459a5984298c60776ab6177f` |
| release.json | 1,691 | `116a2a9fa7892c6373ff2b3dfbcb0136dfe0852615c1d13c895406a0fee5fe50` |
| takupoke.ipa | 18,033,650 | `144a7f563309bf5b55bd43b38e6b1235989520f1ab1cf0bf96afbff1c09d068f` |

### #120・#122 通知日の1行表示とライトの黄色

公開523.3で、実機の通知欄は数字と「日前」が別の行に出ており、ライトのメインカラーは茶色に見えていた。公開時の `CountdownView.swift` ではフォームの値に数値入力と単位を別々に渡し、`MainColor.swift` ではライトの共通色を `#7A5500` としていた。右寄せの同じ入力グループに単位を置き、アクセシビリティ文字サイズでは入力グループ全体をラベルの下へ移す。日本時間の予約と日の整数値の保存条件を保つ。ライトの色相をsRGBで約42度から約57度に移し、同じ外観・コントラスト内の共通色を保つ。白、実際の選択タブ、コントラストを上げる設定を分けて確認する。

失敗索引を `黄色|week-appearance|countdown-notification|日前|UI query` で検索し、限定44516935250、N174、正式44700448423試行2、正式44800663590試行2と当時の候補を比較した。従来の黄色は実カレンダーと実タブの色差・明るさを観測したが、赤みの強い色も通った。従来の通知予約テストは実OS予約と再起動を照合するが、通知日入力の実枠や編集保存は見ていなかった。元の色の一致、文字コントラスト、ダークの黄色と、既存の通知予約テストを保持する。今回の限定はSDK27.2、iOS26.5／27.0で、実描画の色相と両エディタの入力・表示・最大桁・保存を検証する。再起動時の通知予約は既存ケースで正式確認する。

Linux Swift 6.1.2で本番と生成後のアプリSwiftの構文、テスト一覧、actionlint、UI manifest全38件が成功した。正式の通常画面は旧38ケースに通知日1件を加えた39ケースで、既存の必須ジョブ数と個別の待機上限は維持する。

限定前レビューで、最大桁と単位を両方固定幅にすると最大文字サイズの狭い端末で幅を超える点を確認した。単位は折り返さず、数値欄に残った幅を使う。元の標準幅とアクセシビリティ文字サイズに加えて、最大文字サイズで保存した365,000の実入力枠と単位の表示を記録する。

限定対象2655abcのLinux配布検査は328件、失敗0・専用環境の予定スキップ2（278.136秒）。同じソースでリポジトリの `tools/test-parsing.sh` を使い、Swift 6.1.2の解析・通知日・設定保存を含む664件が成功（失敗0、108.719秒、ビルド込み363.9秒）。SwiftUIの描画・実入力・数字の確定はiOS Simulatorで別に確認する。

[限定2655abc・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44890464202/attempts/1)は両OSで黄色の実描画が成功。iOS27では試験の自動表示と個人予定で入力・保存とも成功し、最大文字サイズの実画像で365,000日前の全桁と単位が同じ行に収まったことを確認した。iOS26は最初の表示と実入力・保存に到達したが、最大桁の保存結果が異なった。入力と保存の観測を両方残す候補で再検証する。

[入力を安定させたb95d7c2の限定](https://github.com/n624-dev/takupoke-ios/actions/runs/44892006667/attempts/1)では両OSとも通知日と黄色の2件が成功。SDK27.2で通知日ケースはiOS26.5が213.079秒、iOS27.0が113.241秒。実入力の全桁と保存後の365,000、個人予定の0、標準と最大文字サイズでの配置を確認した。実配信は26が475件、27が441件（各2PID、欠番・戻り欠落0）。同ソースのLinux配布検査328件、失敗0・予定スキップ2（248.330秒）。

入力文字列を編集中だけ保持する変更に合わせ、条件を削除した直後に同じ行番号へ移った別の予定が編集文字列を受け取らないようにした。削除前に入力のフォーカスを閉じ、元の次の条件の値を実画面で確認する回帰を同じ限定に追加する。以前の実入力・最大文字サイズ・保存・色の条件を維持する。

最終限定の54f6d4fについて、Linuxの配布検査は328件・失敗0・予定スキップ2（250.007秒）。生成後のSwiftは構文上有効、対応表472ファイル、既存ケース38件と新ケース1件の正式登録を照合した。

削除前にフォーカスを閉じる限定54f6d4fでは、iOS27で実編集終了後も削除した値が同じ行番号の次の入力欄に表示された。新候補は、条件の増減時に数値欄を作り直して、古い欄から遅れて届く値も書き込めないようにする。両エディタの元の保存契約と、削除後の残存値を保存して再表示する手順を確認する。

旧入力欄を世代交代させる8ebd8d4のLinux配布検査は328件・失敗0・予定スキップ2（248.372秒）。生成後Swiftの構文検査も成功した。

[8ebd8d4の限定・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44896433997/attempts/1)はiOS26.5と27.0（SDK27.2）とも全2件成功。通知日は26.5で145.399秒、27.0で163.620秒。両エディタの実入力・保存、365,000の最大文字サイズ、先頭の2を実入力後に削除して残った1を表示し、保存・再入場後も1を確認した。黄色の実描画も26.5で114.932秒、27.0で156.100秒で元の統一と新しい色相を確認した。実配信は各572／576件、各2PID、欠番と処理戻りの欠落0。正式公開では同じコードの必須14事前検査と配布の成功を照合する。

iOS26.5の同じ限定ログから標準・最大文字サイズの実画像を開き、標準の「7日前」、最大の「365,000日前」の数字と「日前」がともに欠けず、同じ行に描画されていることを確認した。VoiceOverの実発声と物理iPhoneへの更新は未確認。

### 0.1.524（524.1）の正式公開と通知日VoiceOver確認

[正式CIの試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44898304806/attempts/1)はコミット `08d2b4a3e0a7fb0955ab4820881a0ac86233b8b8` で公開前の必須14件と配布ジョブがすべて成功した。通常UIの既存38ケースに通知日の1ケースを加え、正式のiOS26.5・27.0両方の検査で確認した。

[別のVoiceOver限定](https://github.com/n624-dev/takupoke-ios/actions/runs/44905389568/job/136849746950)では、正式と同じ製品コードをiOS27.0／SDK27.2のSimulatorで実行した。試験の自動表示と個人予定のそれぞれで実数値欄に接触し、Appleの `currentSpeech()` が「予定の何日前」と単独値7を返すことを確認。先行する確認でのラベル発声不一致と最初の移動命令Code3は失敗索引へ記録した。成功した元ケースは290.560秒、実配信454件／1PID、欠番・処理戻りの欠落0。今回の版の物理iPhoneへの更新は未確認。

2026年11月21日22時35分31秒（日本時間）、[0.1.524（524.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.524-build.524.1)をAltStore Classic向けの最新リリースとして正式公開した。公開URLから添付4点を匿名で取得し、GitHub記録のサイズ・SHA-256、タグとIPA内のコミット、版・ビルド、共通の更新内容を照合した。[固定AltStore Source](https://github.com/n624-dev/takupoke-ios/releases/latest/download/altstore-source.json)はタグのSourceとバイト単位で一致。Actionsの保存用artifactは0件。

| 添付 | バイト | SHA-256 |
| --- | ---: | --- |
| altstore-source.json | 2,571 | `4e46b6127fdb2be59ba0b5746aa74f368936b8b027ee8437f5128cb398cdf723` |
| icon.png | 130,461 | `7ed41c1462f9bd46427b11e1045caddd95c10bea459a5984298c60776ab6177f` |
| release.json | 782 | `1e1ab488fad47a3ce3338d089b6285fca895c244535127fcea1c22c2ce1a3653` |
| takupoke.ipa | 18,045,333 | `ccf7f6ead5ac7444ea835098bbabddaa386299b5059afb8d9bad9b32b5e7f010` |

### #124のライトモードの黄色を線画に限定

0.1.524の実機報告で`#666100`が茶色・オリーブに見えた。限定44917689867のiOS26.5の設定画像を利用者と確認し、黄色は既存のアイコンの線だけに使うと確定した。公開候補は0.1.524の製品コードから作り直した。ライトで設定の同じSF Symbolsの線色をsRGB`#FFCC00`にし、そのほかの標準部品と操作文字はデフォルトのtintを使う。黄色と白は約1.51:1なので、必要な情報は元のラベル・標準部品で示す。ダークでは従来のシステム黄色を使う。README・既存の部品形状・時間割・通知日の実装は公開済みコードと同じ。

`yellow|黄色|WeekAppearance|Native tab tap did not select|型検査|輪郭`で失敗索引と旧コードを確認した。標準アイコンの実際の行画像で明るい線と白い内側を確認する。既存の週保持・橙・緑・黄色・既定・青の実tint比較と、黄色の保存・UIKitコントラストtraitを使った実iOS描画を維持する。限定`yellow-contrast`は既存の外観1ケースだけで診断し、正式の必須検査を維持する。

### 0.1.525（525.3）の正式公開

2026年11月22日04時48分51秒（日本時間）、#124の修正版を[AltStore Classic向け最新版](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.525-build.525.3)として公開した。source `de64d20b31af3d606d51316e7df05f6f2efeab89`。[正式CIの試行3](https://github.com/n624-dev/takupoke-ios/actions/runs/44921744173/attempts/3)の同一source・試行で必須14検査と配布ジョブの成功を照合し、保存用Actions artifactは0件。試行1・2の不成功と実配信の記録は[失敗索引](ui-test-failures.md#124の正式525試行1で週送りの描画間隔と復路の記録照会が停止)に保持した。試行3ではiOS26 Aと27 Bが実行され、GitHub Actionsが同じsourceの成功済みジョブを引き継いだ。各試行で選んだ再実行は失敗ジョブとその依存だけで、正式の条件は同じ。

同一sourceの[外観限定](https://github.com/n624-dev/takupoke-ios/actions/runs/44919879164/attempts/1)でiOS26.5／27.0（SDK27.2）を確認。通常と高コントラストの設定行で、黄色の線／白い内側は26が1,105／2,683画素、27が1,104／2,682画素、どちらも対象4,176画素。iOS27の高コントラストの実画像を開き、設定の3つの既存アイコンの表示も目視した。両OSで元の色切替・週保持、黄色の再起動後の保持、標準の選択タブと日付のtintを確認した。外観ケースは26が242.680秒、27が200.503秒。各144配信／2プロセス、欠番・処理戻り欠落0。Linux Swift 664件・失敗0、配布Python 328件・失敗0・予定skip2、構文・生成後Swift・対応表472件も確認した。修正後の物理iPhoneでの更新と表示は未確認。

| 添付 | バイト | SHA-256 |
| --- | ---: | --- |
| altstore-source.json | 2,436 | `7c096af71caf1dab3e9e60bdd2abeae28c9ae0b23e01eaf173acb5859a319e3e` |
| icon.png | 130,461 | `7ed41c1462f9bd46427b11e1045caddd95c10bea459a5984298c60776ab6177f` |
| release.json | 647 | `6056a62cea0f040f0ef7010d06a1a96b74193a005b93af48128aaa889eff39ff` |
| takupoke.ipa | 18,047,504 | `6781cb7e0e1132a4030167538ab0bf1fcac9b2e72acc04e233a38d6f0c93ce8d` |

4添付の公開URLから匿名取得し、サイズ、SHA-256、タグとIPA内のコミット、版・ビルド、共通の更新内容を照合した。[固定AltStore Source](https://github.com/n624-dev/takupoke-ios/releases/latest/download/altstore-source.json)とタグのSourceはバイト単位で一致した。

### #125のタブアイコン色の調査用実行

実機報告の公開0.1.525と同sourceの外観限定44919879164の架空画面から既存の選択タブ背景を測定した。iOS26/27の設定画面の通常時の背景に対して `#FFCC00` は約1.25〜1.26:1、高コントラスト時は約1.20〜1.28:1。コントラスト計算値と実際に描画された色の測定を区別する。文書の調査時点で公開用の配色は未決定。

調査限定44987629022のiOS27.0／SDK27.2では `UIImage.withTintColor(..., renderingMode: .alwaysOriginal)` を渡した標準タブアイコンの実描画が試験色になり、タイトルは標準青。通常の試験色のアイコンは3.28:1、高コントラストの試験色は4.55:1。SwiftUIの `Image.foregroundStyle` を使った比較は青のまま。青ラベルの実画素は約3.3:1で、小さい文字の4.5:1に達しない。公開ソースの色やタブの形を編集せず、生成テストアプリでだけ実験し、次は標準タブの文字を濃くしたときのページ内、選択状態、色変更を測る。

調査44989185115のiOS27では標準タブの試験アイコンと文字色を別に指定できた。標準の設定／時間割に遷移し直し、オレンジから黄色への切替も実画像で観測した。iOS26の試行は既知の起動返却の失敗で今回の比較へ未到達。利用者は黄土色・茶色になる色を拒否し、ほぼ黒のアイコンにも異議を示した。次の生成アプリは明るい試験色 `#FFCC00` を通常・高コントラストの両方で同じアイコンに描き、文字のコントラストだけを上げた組み合わせを測定する。アイコンと文字の測定値は別に報告し、明るい色のアイコン自体のコントラストが向上したとは扱わない。正式配布の色は未決定。

[明るい黄色の調査44991031553・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/44991031553/attempts/1)はsource `92818ca28661a3eb5ecbfb4450d6748d5eec4381`、SDK27.2／iOS26.5と27.0とも成功。設定・時間割の選択アイコンの中心色は両モードとも `#FFCC00`。実背景からの比は26.5の設定1.26→1.20、時間割1.26→1.20、27.0の設定1.25→1.27、時間割1.27→1.29。主要な文字画素と近傍背景をsRGBで測ると、26.5は設定9.38→14.23、時間割9.11→14.23、27.0は設定9.46→16.80、時間割9.06→16.91。オレンジと黄色の往復および実タブ選択状態も確認した。実画像を回収してログのSHA-256を照合した。高コントラストの比較はウインドウのUIKit traitを用いたSimulatorの実描画で、物理iPhoneのシステム設定からの操作は別検証とする。

標準の選択背景と周囲は先行の実画像で約1.17〜1.19:1。試験配色は小さい文字自体の目安4.5:1を上回るが、アイコンと背景の差は改善していない。選択状態の視認性も別の確認事項とし、プログラム上の選択状態と目で状態を判別しやすいかを区別する。実際のアプリに適用する仕様は利用者の判断を待つ。

### #125 正式候補の配色と事前検証

利用者が明るい黄色のアイコンと高コントラスト時に強まる文字を承認。既存の標準タブの選択中に限り、元のSF Symbolを公開APIの`alwaysOriginal`でsRGB`#FFCC00`にする。文字色はライトの「黄色」だけで通常`#47474C`、高コントラストはシステムの`.primary`。各画面に元のメインカラーのtintを付け、アプリ内スイッチや日付ボタンにタブ名の色が伝播しないようにする。ダークと他色は同じtintを引き継ぐ。タブ背景・選択面の描画はOS標準のまま。黄色のアイコン自体の比が上がる仕様ではない。

`yellow|黄色|fixture-ready|タブ|NativeTabActivation|描画間隔`で失敗索引を照会し、試験色・タイトル分離を検証した前の3回を照合した。44989185115のiOS26は起動待機で止まったが、同一の元起動手順を使った44991031553では両OSで実際の設定・時間割が通った。色の限定`yellow-contrast`を使い、配布候補から生成したアプリをSDK27.2／Runtime26.5と27.0、およびApple Nativeで確認する。元の橙・緑・既定・青、保存、設定アイコン、日付と週の検査を残す。青が合格だった黄色タブの判定は、実選択と実アイコン境界内の黄色、4.5:1以上の文字、高コントラスト時の数値上昇を個別に要求する。表示と選択状態の検査で実画像を先に採取する。READMEと正式配布ゲートの差分はなし。

最初の配布候補は両OSで日付ボタンの誤ったtintを検出したため、SwiftUIの `TabView.tint` の使用を取りやめた。ユーザーが承認したタブのアイコン・タブ名の配色を維持し、ネイティブ `UITabBar.tintColor` の公開APIを使ってタブ自身へ適用する。対象は現在のアプリWindow内の一意な標準タブバー。標準ページは以前の共通tintを直接継承する。次の限定では特に日付ボタンとネイティブタブの色を別々に採取する。

確定候補 `d37a2ae47a812aa5364345821be7182c4a8c4c97` の[事前確認](https://github.com/n624-dev/takupoke-ios/actions/runs/44996077866/attempts/1)でApple NativeとiOS26.5／27.0（SDK27.2）が成功。外観ケースは26.5が327.174秒、27.0が250.546秒。設定と時間割で同じ黄色領域が両モードに存在し、選択タブ名は高コントラストで下表の通り強まった。時間割の日付ボタンの既存色、週の保持、別のメインカラーへの切替、設定行の既存アイコンも確認した。設定・時間割の実画像8枚をCIログから復元し、それぞれログのSHA-256と照合した。架空データとテスト用表示を含むシミュレータ画像で、物理iPhoneは未確認。

| OS | 選択タブ | 通常の文字 | 高コントラストの文字 |
| --- | --- | ---: | ---: |
| iOS26.5 | 設定 | 9.089:1 | 13.980:1 |
| iOS26.5 | 時間割 | 9.035:1 | 14.232:1 |
| iOS27.0 | 設定 | 9.067:1 | 16.471:1 |
| iOS27.0 | 時間割 | 9.059:1 | 16.911:1 |

Linuxで同一のSwift Packageの664件（失敗0）と候補の配布Python 328件（失敗0・予定skip2）を確認した。元・生成後のSwift構文とテスト対応表472件、Pythonの生成マニフェスト38件も確認した。

### #125 再発した週送り描画計測の切り分け

正式526の試行2・4で週送りの先頭ケースがそれぞれ166.470msと216.183msで停止した。試行3では同じ候補で83.225／66.222ms。公開525と今回の製品週送りに差分なし。失敗時のメインスレッドCPU増加と位置は一致するが、その内部処理は未特定。両失敗の実操作ログで解放から横到着の間にXCTest座標操作のアイドル待ちが入る。明示的な観測ラベル取得は高さ調整後だった。

別候補では `NativeTestContacts` の一度の実入力に置き換え、既存の実枠から開始点と195ptの移動先を計算する。0.08秒の前置、約0.8秒の移動、0.30秒の解放前ホールドを送る。後者は引いた状態の実Liquid Glass画像の採取に必要。ネイティブ配送が返った後、表示枠を実測してレポートを公開した通知を受け取るまで、XCTestからアクセシビリティ階層へアクセスしない。通知はデータを伝えず、通知後も実画面から記録数・時刻・実枠を取得する。同じ記録の元8秒、90ms、実画像、往復と最終表示を要求する。その他の既存ネイティブ操作は追加ホールドの既定0で以前と同じ。製品、通知テスト、配布ゲートに差分なし。

`fixture-week-motion|0.09|configuration-begin|WeekHeightHandoff|NativeTestContacts` で先行の正式525・試行ごとの526と週送り実タイムラインを読み、実経路で変更するのをXCTestの送出と観測の間の同期に限定した。限定の `week-motion` を元と同じSDK27.2／iOS26.5と27.0で実施し、両方向の実接触、解放前画像、横到着から実枠までの時間、描画判定、レポート通知とその後の取得を照合する。限定の十分性はこの仮説の検証までで、配布には別途正式ゲートの全成功を要求する。

[限定45016115439・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45016115439/attempts/1)、source `8b335c9524b45f758b13319f7fbd22e13caecf4a`。iOS26.5／27.0、Mac Nativeとも成功。週送りケースは26.5が49.211秒、27.0が41.880秒。実タッチの開始、解放、到着、高さ終了の後にXCTestが実ラベルを取得し、解放から調整完了までアイドル待ちのログはない。全4方向で実ガラス画像と座標を照合できた。最初の週へ戻る検査も成功。両OSで既存の時刻表示と行事だけの週の検査も成功。同じ製品でも別のRunner／経路で失敗しないことを保証する結果ではなく、検査の干渉を除いた一回の比較。

| OS | 方向 | フレーム | 高さ調整中の最大間隔 | 幾何欠落 | PNG（バイト） |
| --- | --- | ---: | ---: | ---: | ---: |
| iOS26.5 | 往路 | 34 | 49.734ms | 0 | 747,765 |
| iOS26.5 | 復路 | 34 | 49.130ms | 0 | 738,587 |
| iOS27.0 | 往路 | 36 | 33.280ms | 0 | 558,889 |
| iOS27.0 | 復路 | 36 | 25.430ms | 0 | 511,567 |

このSHAのLinux Pythonは328件（失敗0・予定skip2、255.425秒）、Core Foundation通知とトレース4件、マニフェスト38件、対応表472件、生成前後のSwift構文が成功。製品ソース・配布文面は `d37a2ae` と一致し、READMEのblobは `5fb62b8bb905d4ae6698de9b2e418ffa825c7383` と一致する。

[正式527・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45017628980/attempts/1)では、[iOS26.5 B](https://github.com/n624-dev/takupoke-ios/actions/runs/45017628980/job/137194297026)の往復描画が最大66.312／65.484msで成功（41.125秒）、[iOS27.0 B](https://github.com/n624-dev/takupoke-ios/actions/runs/45017628980/job/137194296945)が83.064／64.867msで成功（43.367秒）。4方向とも幾何欠落0。黄色は26.5が178.502秒、27.0が147.008秒で、設定と時間割・再起動を通過した。設定の文字は26.5が9.089→14.115:1、27.0が9.067→16.471:1。時間割は26.5が9.035→14.232:1、27.0が9.059→16.911:1。実描画8枚のSHA-256、テストが指定したアイコン領域の黄色を照合した。両OSの通知操作も成功。試行1で残った失敗はiOS26原本変更の設定リスト照会1件で、対応は[失敗索引](ui-test-failures.md#125-正式527試行1でios26手動原本変更の設定list照会が停止)に記録した。

### #125 公開確認

11月22日23時07分47秒（日本時間）、[0.1.527（527.2）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.527-build.527.2)をAltStore Classic向け最新版として公開した。source `8b335c9524b45f758b13319f7fbd22e13caecf4a`。[正式527・試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/45017628980/attempts/2)では、設定Listで止まった[iOS26手動原本変更](https://github.com/n624-dev/takupoke-ios/actions/runs/45017628980/job/137220093018)のみを同じsource・SDK・期限で再実行して成功。同じsourceの残る13件をGitHub Actionsが継承し、全14検査と[公開ジョブ](https://github.com/n624-dev/takupoke-ios/actions/runs/45017628980/job/137225499439)が成功した。保存用Actions artifactは0件。

| 添付 | バイト | SHA-256 |
| --- | ---: | --- |
| altstore-source.json | 2,582 | `5f7daf46c0196a7051fd0b74ca57bce75547bd88b260a3d90107b26f50f67651` |
| icon.png | 130,461 | `7ed41c1462f9bd46427b11e1045caddd95c10bea459a5984298c60776ab6177f` |
| release.json | 793 | `144d15eaca33fcc23855fac0a11078af536c2e32705d57014773d79f575fc966` |
| takupoke.ipa | 18,060,544 | `cb1bb4f7e0ce9f6c95c11e9f4c9364347e53d362bae18e5205fb86a88719ab70` |

公開URLの4添付を匿名で取得し、サイズとSHA-256、タグおよびIPA内のコミット・バージョン・ビルド・更新文を照合した。[固定AltStore Source](https://github.com/n624-dev/takupoke-ios/releases/latest/download/altstore-source.json)とタグのSourceがバイト単位で一致することも確認した。変更後の物理iPhoneでの更新と配色は未確認。

## 2026-11-23 バグ調査 #126〜128

基点は `203e407`。架空入力を使った修正前の再現は[失敗索引](ui-test-failures.md#126128-修正前のlinux回帰対照2026-11-23)に記録した。

- [#126](https://github.com/n624-dev/takupoke-ios/issues/126) リンク一覧と学校行事で、既存のAPI上限内の応答を保存し、再読込したときも同じ内容になることを確認した。不正な置換で前回結果を保持する既存ケースも通過した。
- [#127](https://github.com/n624-dev/takupoke-ios/issues/127) 試験と返却の両方が適用される1限を変更した場合、片方の空欄に対応する時計が一致するときだけ、時限欄・カード・詳細で時刻を使う。時刻の衝突・欠落は未確認とし、資料と順序を入れ替えた計12条件を検査した。
- [#128](https://github.com/n624-dev/takupoke-ios/issues/128) 一覧・名称・授業時刻で、送信した版と一致するETagだけを304で受け入れる。Linux上で実確認メソッドと架空URLProtocolを用いた5ケースが成功した。ZIP取得はこの限定検査の対象外。

Linux Swift 6.1.2の `tools/test-parsing.sh` は667件・失敗0。Python 328件は失敗0・環境依存skip2。テスト一覧472ファイルと差分の空白検査も通過した。製品の公開・実機の確認はこの作業の対象外。

### #130 カウントダウンの日数欄

空欄などを編集中の文字列として保持し、両エディタで保存条件に含めた。Linux Swift 6.1.2で実入力状態の単体2件が成功した。0・7・365,000、桁区切りと全角数字、空欄・部分一致・範囲外・Intの上限超過、削除に伴う別行の状態保持を確認した。

`CountdownReminderDay|countdown|3,650|field-edit` で #124周辺の数値入力・行再利用の記録と照合した。既存UIケースの行位置、文字サイズ、実入力、保存・再表示、削除後の残り行の検査は維持し、個人予定と試験自動表示の両方に空欄時の保存不可を追加した。これらの実UI結果はLinuxの単体結果と別に記録する。

### #129、#135、#138、#144 カウントダウン通知

- #129は連日3日と通知条件3種類で予約識別子9件の一意性、当日の表示継続、後続日の前日予約を検証した。学校全体のモードも同様に予約することを利用者から確認し、途中の試験期間、固定登録の優先、原本確認待ちを照合した。
- #135はバックグラウンド入口と通知ワーカーの実メソッドを、通知センター境界のみ制御してLinuxで実行した。親が予約作業を待ち、取消は所有する計画だけへ伝わることを確認した。古いワーカーの後で再起動したワーカーにも待機が引き継がれる。
- #138は変更の保存領域が未ロード、読込失敗、正常な資料なし、変更結果未確認、現行結果ありの各条件を検査した。#144は起動時の暫定状態で、選択クラスと通知条件が現在と一致する予約だけを保留できることを確認した。

Linux Swift 6.1.2の一式は#144追加前の672件が失敗0。#144の保留判定は同じ製品ソースを個別実行し、バックグラウンドと通知の境界検査は5件すべて成功。配布SDKでの限定検証は `countdown` の既存3ケースを選び、カレンダー、OS予約と再起動、日数欄の表示と保存を確認する。実機での配送と自然なバックグラウンド実行は未確認。

## 2026-11-23 バグ調査 #133・#136・#137・#140・#141・#149

- #133。架空XLSXで配列数式とデータテーブルの従属セルを、数式のない定数として扱う誤りを再現した。修正前のLinux検査は2ケースの計3箇所で失敗し、修正後は成功した。表外に収まる数式と既存の単独曜日式も検査した。既存保存を再確認するため変更解析器を13から14に更新し、版13の保存済み結果が再解析対象になる検査を追加した。
- #136。教員列と教室列の位置が変わる3世代の架空変更資料で、保留中の個人修正が元の項目名を使うことを確認した。同名・匿名の列、項目欠落、年度またはExcel日付方式の異なる場合の拒否も検査した。`個人修正|旧形式|ChangeWorkbookEditorView` で失敗索引を検索し、#112の行移動・要素探索と当時の差分を確認した。今回は過去修正の適用内容の検査で、スクロールやタッチの変更は行っていない。
- #137・#140。通常時間割では正式採用の保存成功時にだけ以前のエラーを解除することを、実メソッドと保存境界で検査した。試験と返却は改名前の確認済み入力を使い、同一ハッシュ・同一保存ファイルの場合に最新名でSQLiteへ保存することを検査した。内容差し替え・同じバイトの再選択・半期違いは拒否した。実File Providerの改名操作と採用ボタンの再試行は実機未確認。
- #141。文字取得が済んでも罫線がなければ復旧キャプチャを部分取得とする。Strict本体の拒否条件・枝番号は維持した。ベクター文字のみの架空PDFで両入口と取得済み文字を照合するPDFKitの回帰を追加した。
- #149。旧版の採用済みAと解析に失敗した選択中Bが同居するSQLiteを再度開き、Aの証拠を再検証した現行版だけ公開用に渡すことを確認した。採用情報の改変は拒否し、Bの正常保存後には現行結果を使用した。

XLSX解析器の版更新を加える直前のLinux Swiftは673件、失敗0。修正前の架空XLSXの再現は669件、期待した3箇所の失敗を記録した。Linuxの保存・プレビュー検査5件、手動訂正の構成検査17件、Swift構文、Strict枝一覧も成功した。PDFKit・アプリ実画面の結果は別途記録する。

## 2026-11-23 バグ調査 #131・#139・#143

- #131。取得元の版は調整済みの読込内で捕捉し、元データの端末内保存が成功した時点でのみ同じ監視へ通知する。Linux上で製品の共通取得メソッドを実行し、保存失敗・旧個人修正の移行中止のときに以前の原本を保持し、捕捉した版を確認済みにしないことを確認した。同一ハッシュの保存と正常更新の対照も通過した。試験・返却には同じ実装を使用し、macOSのローカルファイルで書込版と後の変更を区別する検査を追加した。
- #139。取得と解析の成否を分けて、取得・保存できた資料の監視だけを再登録する。正常に登録済みの監視、別資料、停止・背景移行を維持する。既存の登録試験へ対象の一致条件を追加し、Linux上では製品のモデル完了処理で、解析失敗後にも成功済み取得の種類が渡ることを確認した。
- #143。旧修正の読込、曜日候補と行の照合、保存直前に同じ取消状態を確認する。架空XLSXで行を照合中に中止し、前回の原本と旧設定が保持されることを確認した。中止しない場合は曜日補完・除外の両方を引き継いだ。

Linux Swift 6.1.2のパッケージ674件、取得・プレビューの検査5件、変更ファイルのSwift構文が成功した。`FileRefreshTests|File Provider|個人修正|再取得` で失敗索引を確認し、先行記録のエラー種別変換と取消後の次資料への進行を照合した。今回の取消確認は旧形式の修正照合と保存の境界を対象とする。実iPhoneとOneDriveの連携は未確認。

## 2026-11-23 バグ調査 #146・#148

- #146。時計と架空URLProtocolで、期限内の手動取得と、期限切れの自動取得に合流した手動取得を中止した。中止した年度は現在の前景で再発行せず、前の行事結果を表示する。明示的な手動再試行または次の前景復帰では確認を再開する。元PDFを追跡中の場合も中止し、直前までに保存した確認の証拠は保持する。
- #148。15分、30分、1時間の旧待機中に手動更新で対象に一致する新鮮な確認中応答を取得し、60秒後に追跡することを検査した。前回確認日時と失敗の起点は保持する。既存の追加最大3回、失敗後の再待機、背景・更新の検査も通過した。

Linux Swift 6.1.2で製品のモデルと保存・通信の処理を実行した。Apple固有のimportと同等のOpenCombine、FoundationNetworking、Swift Cryptoを一時コピーで使用した。架空の通信・注入した時計で18件成功。修正前の同一2テストは中止直後の再取得と60秒後の追跡不発を再現し、14箇所で失敗した。`学校行事|60秒|追跡|取消` で失敗索引を確認し、元の背景・前景での所有者の記録を比較した。iPhoneでのタップと実通信は未確認。

### 2026-11-23 追加の回帰とApple検査

- `cc8f70c` の [カウントダウン限定](https://github.com/n624-dev/takupoke-ios/actions/runs/45046215782) はXcode 27.2、iOS 26.5・27.0で各3件成功。行事の取得と試験設定、数値入力の未完了・範囲外・保存の検査、端末の通知センターへの予約と再起動後の照合を実行した。
- `a7fb5f4` の [PDFKit・開発検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45048112391) はXcode 26.6・27.2で各788件、失敗0、予定skip1。必須の既存契約検査と携帯可能コードの検査も成功した。Linuxは同候補で680件、失敗0。
- 取得・行事の追加差分では旧設定をメモリで準備し、新原本と同じ保存処理だけで反映する。失敗後に旧XLSXのバイトを読み直し、正常時に旧修正を新原本へ引き継ぐことを確認した。行事は元PDFの確認に合流し、本文取得へ進んだ状態での中止と、別年度の自動確認を継続することも検査した。Linux限定38件・失敗0のうち行事モデル19件、旧設定の取消と保存失敗1件、リンク解析18件。共通取得・プレビューの実メソッド検査は6件成功。

## 2026-11-23 バグ調査 #134

カウントダウンの保存を読み込めない場合は再試行できる。破損ファイルは利用者が確認操作をした場合にだけ、元のバイトを端末内に保全して空の一覧を保存する。読み取り不可・別構造・将来の版は初期化の対象にしない。初期化せずに予約済みカウントダウン通知を取り消す操作も使える。

Linux Swift 6.1.2で13件の保存・通知計画検査が成功した。架空の破損、元データの一致、空の保存後の新規登録、状態が戻った場合の初期化拒否、シンボリックリンクと将来版の拒否を確認した。Pythonが実メソッドを呼ぶ通知ライフサイクル検査6件も成功。OS相当の境界で確認したのは、初期化失敗では通知を変更せず、通知取消しと初期化成功では自機能の予約だけを取り消すこと。iPhone上のダイアログと実通知取消しは未確認。

`CountdownStore|設定|初期化|破損` で失敗索引を確認し、従来の起動・カウントダウン設定への実遷移と通知許可の記録を比較した。今回は破損時に限った設定操作で、既存の正常データの表示・入力は従来の経路を使う。

## 2026-11-23 バグ調査 #150

検索語のUnicode正規化とローマ字展開は、検索を開始したデータ版ごとに一度行う。検索と正規化の準備は画面描画から外し、表示時は同じ結果を空判定と行表示に使う。入力、読み込み版、非表示の設定が変わったときに旧結果を表示しない。完全一致、前方一致と部分一致、長い別名の扱い、同点時のAPI順は維持した。

Linux Swift 6.1.2でリンク検査18件が成功し、実モデル・保存処理を使ったPython検査で非表示、選択データの差し替え、旧版への要求と取消を検査した。製品のデコードを通った架空の上限800リンク、各351語、2,628,774バイトを `swiftc -O` で計測した。毎回再展開する経路は3検索で12.518秒、初回の一括準備は4.383秒、準備済みの3検索は0.467秒。検索された800件のIDと順序は同一。iPhoneの描画・実キー入力の時間は未計測。

`LinkSearch|リンク検索|#99|#67` でN100の後方別名と元順の記録を照合した。追加テストのLinux型検査停止を[失敗索引](ui-test-failures.md#150-リンク索引回帰のlinuxコンパイル2026-11-23)に記録し、期待順を固定した合成入力で再確認した。

`d7f11ef` の[リンク設定とブラウザを開く検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45051446433)はXcode 27.2、iOS 26.5・27.0で成功。検索文字の連続入力やiPhone実機の応答時間は未測定。

## 2026-11-23 バグ調査 #145

架空の試験PDFの表で、範囲・中黒で区切った複数日・取消や変更注記・不明な注記を先頭の一日だけで採用することを、修正前のStrictで再現した。欄全体を検証し、別の文字行にある取消も拒否する。単一の日付、全角と空白、括弧付き・離れた曜日、翌年1月の日付は受理する。返却の日付書式は従来と同じ。旧36の解析を再確認するため、試験／返却解析器を37へ更新した。日付セルの不整合に枝R438を新設し、既存の枝番号を維持した。

元の候補は1ケース9箇所で不具合を検出した。追加した離れた曜日の架空fixtureは当初sourceLine／sourceOrder不足で拒否されたため、[失敗索引](ui-test-failures.md#145-試験の日付セル全体を読む架空ケースの文字順2026-11-23)の条件を確認し、同一の位置と期待値で文字順情報を補った。Linux Swift 6.1.2でStrictの日付回帰と既存の試験・返却・OCR検査を確認した。実際の学校PDFを使った判定は未確認。

## 2026-11-23 バグ調査 #142・#147

- #142。架空返却表に左外枠1本を足すと復旧が `classLabel` で停止することを再現した。学年が一度印刷されることを罫線と行から確認し、同じ元文字を複数のクラス行で参照する。外枠の有無と学年欠落・重複を比較した。本文ラベルを折り返してStrictが停止する架空資料でも、復旧の確認待ちまで進み、確認した科目・教員・教室を照合した。
- #147。1480×960の架空ラスターを実装で罫線抽出した。修正前はOCRが認識しない閉図形を空欄と確定した。修正後は表の中で確認済みの行の高さを支える時限境界を使い、それに接続しない閉じた字形のインクを残す。セル・役割欄・ページ全体で同じ境界を使う。空欄と時限境界につながった正当な短い区切り線は従来どおり受理し、開いた字形も未確認として拒否した。空欄の成功はBuilderからEngine・Validatorまで通した。

Linux Swift 6.1.2で修正前の架空入力は2ケースとも狙った条件で失敗した。修正後に既存の試験・返却とラスター回帰を比較した。Visionによる学校資料の自動認識と実機の復旧画面は未確認。

日付セル検証を含む最終のLinux限定比較は79件、失敗0。

全体のSwift検査で旧版を直接比較していた5箇所を、意図した試験・返却解析器の版37に同期した。旧版の入力や再解析を要求する条件は維持した。[失敗索引](ui-test-failures.md#145-解析器の版更新と旧回帰の固定値2026-11-23)とテストの保守手順に記録した。Linux Swift 6.1.2で688件、失敗0（111.921秒）。対応するPython全体は332件、失敗0、予定skip2。Appleの解析検査は別に記録する。

罫線候補の端が抽出後に行の境界まで伸びても、上下端の実画素に接続しなければ時限境界として扱わない。本文を横切る候補も表の行端と同じ高さの時限境界との対応を確認する。ほぼ行高の閉図形、すぐ隣の実罫線、隣の行にしか境界がない場合を比較し、空欄を拒否した場合は `rasterInput` を記録する。Linuxの限定検査212件と、表端へ接する区切り・1画素のはみ出しを追加した最終の直接検査2件で失敗0。既存の空欄と正当な区切り線は引き続き通過した。

`41155ad` の[AppleのPDF検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45055831267)はXcode 26.6・27.2で各801件、失敗0、予定skip1。固定した生成PDFの復元基準、試験の日付セル、返却復旧、OCRの罫線の対照を実行した。携帯可能なSwiftとテスト契約の2ジョブも成功した。

### 保存復旧の再検査

`ce31556` の [初回の保存復旧検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45050646373) はiOS 27.0で通知取消しの完了待ち、iOS 26.5で初期化の確認表示までに停止した。[失敗索引](ui-test-failures.md)に操作ごとの到達点を記録した。通知一覧の実コールバックを待つ時間を6秒に制限し、一覧を取得できた場合に限ってカウントダウンの予約を取り消す。元データの保全と保存の復旧が成功しても通知一覧が返らない場合は、通知を確認できなかったことを表示する。初期化には独立した標準アラートを使い、キャンセルの検査も維持した。

Linux Swift 6.1.2で通知ライフサイクル6件、失敗0。実メソッドで応答あり・遅延・無応答・期限後の応答を区別し、無応答では取消しを行わず、別機能の予約も残ることを確認した。iOSの新しい実行結果は別に記録する。

`3d7ca74` の[保存復旧の再検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45053281398)はXcode 27.2、iOS 26.5（144.894秒）・27.0（131.465秒）で各1件成功。破損状態の再試行、通知取消し、初期化のキャンセルと確定、新規登録、再起動後の表示を確認した。破損状態に始めから実予約がある場合の取消し個数は、このUIケースの検査範囲外。予約識別子の選別はLinuxの実メソッド検査で確認した。

## 2026-11-23 バグ調査 #153

学校資料の更新通知に使う比較基準が壊れている場合は、読み取れた元のバイトを端末内に保全し、確認できた資料から比較を始め直す。時間割変更・試験・返却の最初の基準は通知せず、次に確認した変更を通知する。読み取れないファイル、別構造の有効なJSON、シンボリックリンクは置き換えない。

Linux Swift 6.1.2で、製品の比較基準と通知モデルの `apply` を使い、破損の再起動後も更新を検出できなかった状態を再現した。修正後は旧バイトを一つ保持し、第1版では通知0件、第2版で1件、再起動後の第3版でも1件。通知センターだけを架空の応答に置き換えた比較で、端末でのバナー配信は別途確認する。既存の旧形式と保存版に、破損からの読み直し、次の3種への通知、未知の形式の保持を含むLinuxのモデル・Store検査14件、Pythonの通知ライフサイクル6件が成功した。

## 2026-11-23 バグ調査 #154

架空の試験表で、2026年度4月1日の「火」を付けても通常解析と認証付き解析が4月1日の授業として採用した。曜日なしの対照は復旧まで成功し、一致する「水」を付けても旧復旧は `gridCell` で止まった。修正後は日本の暦の曜日を比較する。同じセル内の離れた曜日も確認し、復旧で日付証拠を保存するときは印字全体を保持する。曜日なし、表記一致、全角括弧、翌年1月の年度境界、矛盾と別行の3経路を検査した。

Linux Swift 6.1.2で、元の試験・返却・旧監査の再認証と合わせて86件、失敗0。特別解析器の版は、この修正群で既に旧公開値36から37へ更新済み。実際の学校PDFとiPhoneでの表示は未確認。

`414ec91` のLinux全体でSwift 692件、Python 332件（予定skip 2）、失敗0。Macでの再検査前のレビューに基づき、正常な比較基準を指すシンボリックリンクを拒否する検査、離れた正しい曜日の受理、正常行の間に誤った曜日がある日付表の拒否を追加した。Linux Swift 6.1.2の追加比較は両ケースとも成功した。

## 2026-11-23 バグ調査 #152

通常のカウントダウンと同じモデルを、通知から開くシートの `NavigationStack` に渡す。起動済みのホームから、保存済みの通知先で詳細と開始日が開くこと、存在しない通知先で案内と今の一覧が開くこと、それぞれ閉じてホームへ戻ることを検査した。

旧候補はiOS 27.0で概要の通知先から詳細を開けなかった。モデルを明示した `5be4a2c` の[比較検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45055078862)はXcode 27.2、iOS 26.5（58.081秒）・27.0（53.554秒）で各1件成功。両方のテスト操作が実シートのBind先に届いた記録も確認した。通知センターからの配信、バナーの実操作とコールド起動はこの比較では未確認。

## 2026-11-23 バグ調査 #156

時間割変更ファイルの初回取得に失敗し、SQLiteに取得失敗だけがあると、欠落した変更を未選択として扱い、選択クラスの試験通知を保留しなかった。未選択、旧形式の中止、新形式の中止と実失敗を保存して再openし、未解決の失敗だけを保留する。再試行を中止しても初回の失敗は保持し、次の正常取得で失敗を解消する。新しいファイルの解析が確認されるまでは従来の解析待ちが続く。

Linux Swift 6.1.2で元の判定を再現し、修正後の保存・再試行・既存の比較基準と試験日付を含む限定47件が成功。取得処理では、既存の原本更新コールバック・取消し・エラー保存もPython 6件で実コードを検査した。iPhoneへの実通知の配信はこの回帰テストの対象外。

`953f454` の[開発用Mac検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45058497329)はXcode 26.6・27.2で各805件、予定skip 1・失敗0。#153の保存比較と正常対象を指すシンボリックリンク、#154の日付・曜日の3経路、#156のSQLite再起動と正常取得を両SDKで確認した。同実行のPortable Swift 693件、カタログ・Python 332件（予定skip 2）も成功した。Pickerとツール一覧の任意ジョブは選択していない。

## 2026-11-23 バグ調査 #155

カウントダウンの編集で通知を新たに有効にする操作から、OSの許可要求を直接呼ぶ。事前の受動照会が返らず、最初の許可要求へ進まなかったiOS 27の旧経路を修正した。元のOS側の許可・拒否の結果に従い、予約の照合は実際の許可状態で行う。

[比較実行](https://github.com/n624-dev/takupoke-ios/actions/runs/45057062757)のiOS 26.5と、[再検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45058953653/job/137320333439)のiOS 27.0で実際のAllowと許可応答を観測した。iOS 26.5は後続2期間4件の通知を日時まで確認した。iOS 27.0の同じ再検査は許可応答後の通知予約照合で失敗したため、学校全体のiOS 27の予約は確認中。Linuxでこのブランチの許可・通知ライフサイクル7件が成功した。

## 2026-11-23 バグ調査 #159

以前のリンク設定に未対応の色が保存されている場合、該当リンクは配信された元の色で表示する。有効な色と未対応の保存済み値は保持し、新しく指定した未対応値は拒否する。別リンクのお気に入り・非表示・色の操作は、その保存済み値を理由に失敗しない。

Linux Swift 6.1.2の実モデルで、架空の既存リンクと配信一覧から消えたリンクの両方に未知の色を入れ、従来は別リンクのお気に入り／非表示を保存できないことを確認した。修正後のリンクライフサイクルで、既存設定の保持、別リンクの3種類の保存・再読み込み、元の表示色、意図した色の選び直し、未知値の新規保存拒否を確認した。旧#71のJSON読込不能と復旧動作も同じテストで維持した。

## 2026-11-23 バグ調査 #160

時間割変更の通知比較では、その日に選んだクラスに関係する変更枠と保留中の通知枠を求め、同じ新しい資料の指紋を一度に拾う。まだ予約していない古い変更・取消しの空枠・変更前の通知の無効化を同じ条件で照合する。新しい枠や保留対象がなければ指紋の追加走査を行わない。

Linux Swift 6.1.2の最適化ビルドで、架空の20,000行を全件変更し、17クラス中1つを選んだ比較が3.5919秒から0.0336秒になった。対象1176枠のID・順序・指紋が一致した。5,000行は0.1947秒から0.0076秒。実際の端末性能とは区別する。現行テストと複数指紋・取消し・過去日・別クラス・保留の対照を含むSwift限定14件が成功。

## 2026-11-23 バグ調査 #157

Linux Swift 6.1.2で製品の通知読取と期限処理を実行し、無応答の許可・保留・配信済み一覧が後続を止めることを再現した。既存の実OS一覧と許可状態を返すコールバック経路に有限の待機を加え、無応答やキャンセルでは確認不能として処理する。新しい半期の確定や明示復旧は、所有する通知を一覧で確認できてから進める。通常の通知照合でも、未取得を「許可していない」「0件」や正常な配信として扱わず、保存してある比較基準を維持する。

Linuxで通知ライフサイクル7件、起動と半期のライフサイクル5件、生成projectとUI manifest 38件が成功。応答なし・遅延・キャンセル・再試行、別機能の通知保持、半期マーカーが進まないことを実メソッドで確認した。生成コードの観測点は期限切れを `notification-settings-unavailable` として記録し、実許可とは区別する。

Apple検査は `retention` の既存1ケースをiOS 26.5・27.0のXcode 27.2で実行する。`testRetentionMarkerRecoveryRequiresConfirmationAndPreservesPublicData|retention|#63` でN81・N82と前後の実操作・確認ダイアログの記録を読み、現 `ApplicationChecks+Settings` の実取消リージョンと確認操作を照合した。取消前後の保持、明示確認後の削除と公開・個人設定・元ファイルの保持、再起動を同じ条件で確認する。Appleでの通知サービス無応答はこの実行に注入しない。

開始前レビュー後、片方の通知一覧が返らない場合にも、取得できた方の期限切れ通知だけを取り除く。どちらかが未確認なら期間変更は保留。管理情報が破損している場合は、通知照会の失敗後も明示確認による復旧ボタンを表示する。Linuxで通知ライフサイクル7件、起動と半期5件の全てを再確認した。実装の読み取り補助をSwift 6の型検査でも確認し、iOSプロジェクトのSwift 5.0設定は維持した。

## 2026-11-23 バグ調査 #158

Linux Swift 6.1.2で、後から開始した許可の応答を先に受けて案内が消えた後、遅れて返った古い拒否が案内を復活させることを再現した。画面と更新通知の照合が、実際に確認した許可状態の順序を共有するようにした。新しい結果が確認された後は、古い応答で案内や通知判定を上書きしない。通知設定からの明示的な決定と全種類OFFは、それ以前の応答を無効にする。

Linuxで実メソッドの通知ライフサイクル7件、生成アプリの観測とmanifest 38件が成功。画面と通知照合のどちらが先に読み取った場合でも、拒否→許可と許可→拒否の両応答を逆順で返した。未確認やキャンセル、保存エラーの分離、観測を除いた生成コードの元ソース一致も保持した。実機での発生頻度と予約・バナーを直接確認した結果ではない。

## 2026-11-23 バグ調査 #162

通知の追加完了を保留した対照では、旧コードはキャンセル後7秒を過ぎてもカウントダウンと時間割更新通知の停止から戻らなかった。修正後は6秒でいったん再試行できる状態へ戻る。通知の完了を待つワーカーの所有権を維持し、処理中に次の保存期間へ進まない。実際の追加完了が遅れて返った後の再試行では、期限切れの予約対象だけを削除することを確認した。

Linux Swift 6.1.2で通知ライフサイクル9件、期限処理を含むアプリのライフサイクル5件、失敗0。両種類の通知の一方だけが未確認の場合も、通常の切替、破損マーカー復旧の両方で旧データを再開せず、期間マーカーを進めないことを確認した。実iOSでの追加完了停止は未観測。

### #157の実通知サービスと期限処理

iOS 26.5の[初回比較](https://github.com/n624-dev/takupoke-ios/actions/runs/45059993597/job/137323552925) は、取消しと確認、学校データ削除、公開データ・設定・原本の保持、再起動まで成功（54.194秒）。同じ実行のiOS 27.0は通知照会が未確認で、削除完了の既存検査は失敗したが、再試行画面で元マーカーと旧資料を保持した。識別子を付けた[比較](https://github.com/n624-dev/takupoke-ios/actions/runs/45061660859/job/137328714807)では、明示確認後の実pending・deliveredが57.15／51.14秒後に応答し、製品の6秒を越えていた。

`ead8fd2` の[iOS 27.0成功対照](https://github.com/n624-dev/takupoke-ios/actions/runs/45063421699/job/137334186137)はXcode27.2、1件成功（37.817秒）。取消し後、同じアプリの保留・配信済み一覧の実応答を確認してから確定し、既存の確定後30秒、学校データ削除と公開・設定・原本の保持、再起動を検査した。準備で実応答が来ない場合は失敗とし、応答値や許可を注入しない。両OSの記録は別の実行・ソースで、試験通知の新規予約は確認対象外。

## 2026-11-23 バグ調査 #129・#161 学校全体の通知

学校全体も後続の確認済み試験期間を予約する。ホームと一覧に出る自動カードは当日または直近の1件。以前から固定登録している学校行事はその登録の設定を使う。現在の架空試験Aを表示しながら、後続B/Cの各2件をOSへ予約する検査を追加した。

[初回のiOS 26.5](https://github.com/n624-dev/takupoke-ios/actions/runs/45057062757/job/137314524243)では、実Allowと後続2期間4件の識別子、日本時間の予約日時を確認した。[iOS 27.0の追加結果](https://github.com/n624-dev/takupoke-ios/actions/runs/45060928537/job/137326458047)では、実許可後に4件のトリガーがすべて正しい日時を返したが、4件ともOSから2003で拒否され、実一覧は0件だった。公開資料で確認した範囲では2003の下位原因は確定できない。[再試行候補のiOS 27.0](https://github.com/n624-dev/takupoke-ios/actions/runs/45063287797/job/137333770101)は、実スイッチの値が変わらず予約の前段で停止し、追加の再試行は未観測。

同じ予約計画が有効な間だけ、失敗して実一覧にも存在しない通知を1秒・3秒後に最大2回再試行する。確認できた識別子は再送せず、一覧が未確認の場合は保留にする。Linuxの統合モデル検査10件、UIマニフェスト40件で失敗0。接触を一回の時間指定ドラッグに変更し、元の許可・保存・日時・予約数の期待値を維持する。生成Swiftの構文検査、42 UIケースの重複・欠落の照合も完了。iOS 27.0の実予約はこの統合ソースで再度確認する。

期限処理の最終レビューで、取消しが処理中の個人予定や公開行事の予約に及ぶ組合せを検出した。カウントダウンは古い予約計画を無効にし、処理中の追加を取り消さずに有限時間待つ。遅れて確定した学校由来の通知は通常の期限処理で取り消し、同じ状態の個人・公開行事は残す。Linuxで実予約ループの世代変更と通常キャンセルを別々に通し、遅れて確定した予約の所有範囲と通知ライフサイクル10件、UIマニフェスト40件を再確認した。

## 2026-11-23 バグ調査 #163

復帰前後で半期が異なる場合は、前のバックグラウンド作業を待つ前に学校データの表示を停止する。画面、カウントダウン更新、更新通知の入口でも同じ期間を確認する。旧作業の終了後に期間マーカーを確認する順序と、同じ半期内の表示は維持する。

Linux Swift 6.1.2で旧 `86d95eb` の復帰処理を実行し、半期変更後もバックグラウンドの完了を保留している間は旧データを表示できることを再現した。修正後は両半期の境界と同一期間で、旧処理を待っている間の画面・モデル状態、完了後の再開を確認した。既存の復帰、背景化、期限処理を含む5件で失敗0。Apple実機で時計を進めての確認は行っていない。

### #159のiOS比較

`70fb091` の[iOS 27](https://github.com/n624-dev/takupoke-ios/actions/runs/45063781514/job/137335319867)はリンクのお気に入り解除・再起動後の再追加、実Safari本文とClose、一覧への復帰を確認した（183.495秒）。[iOS 26](https://github.com/n624-dev/takupoke-ios/actions/runs/45063781514/job/137335320142)はお気に入りの再操作と実HTTP200送信まで通過したが、本文が30秒以内に見えず失敗した。生成アプリの表示境界だけを観測する候補で比較する。リンク保存の実モデルで、旧色による他のリンク設定の失敗と、有効色への変更の保存もLinuxで確認済み。

`d63ecf4` の[iOS 26の再検証](https://github.com/n624-dev/takupoke-ios/actions/runs/45067183723/job/137345856544)では、保存済みのお気に入りの解除・再起動・再追加を確認した。実表示の出現、Safariコントローラのウィンドウ接続、実読込成功、実Close、表示消失と一覧への復帰も記録した（100.188秒）。今回の成功から、先の失敗の下位原因までは判断できない。

## 2026-11-23 バグ調査 #164

背景更新の通知書込が応答を待つ間、キャンセル済みの親タスクまで待ち続けて復帰を止める経路を再現した。通常の更新は両ワーカーの完了を待ち、キャンセルされた呼出しだけ待機を終了する。元のワーカーが書込を所有し続け、遅れて返る結果や新しい予約計画は既存の世代判定と期限処理を通る。

候補 `86d95eb` はiOS 26.5／27.0のビルドで、MainActorの外から呼ぶキャンセル処理の型が一致せず止まった。SendableなSwift Taskの取消しを独立させた。LinuxのSwift 5・6モードで、実 `activate`、`refreshInBackground`、両通知モデルの実待機をまとめて型検査・実行し、通知書込を待つ通常経路、両方の書込が止まっている間のアプリ復帰、元ワーカーの継続、次の予定の維持を確認した。OSの応答のみテスト用で、Apple実行の結果は後で記録する。

## 2026-11-23 バグ調査 #165

通知をオフにした時点で、その種類の保留済み・配信済み識別子の取消しを通知センターへ要求する。古い追加が進行中なら完了後に対象を再度取り消し、その種類をオンへ戻している場合は後からの取消しを行わない。停止待ちが長い時は確認中と表示し、書込が済むまで比較用の保存データを変更しない。

Linux Swift 6.1.2で製品の設定操作と更新ワーカーを実行した。前回予約と配信履歴の即時取消し、追加応答の保留と遅延後の取消し、別種類・別機能の通知の保持、途中でオンへ戻す場合、処理中の書込がない通常経路を検査した。制御したサービスを使う検査で、iPhoneの通知サービスで追加応答が止まることは未観測。

## 2026-11-23 バグ調査 #166

SQLite内のJSON行を復旧する既存経路と、ファイルをSQLiteとして開けない経路を比較した。旧版は実GRDBがヘッダ破損でエラー26を返すと、利用者が再取得を選んでも公開revisionの通信前に止まった。破損を確認した通常ファイルでは既存の再取得へ進み、権限・競合・関連ファイルなどが未確認の経路は保持する。

認証とZIP検証が成功してから、一時DBへ保存して読み直しを確認する。その後も元ファイルが検査時と同じ場合だけ、元のバイトを保護領域へ保全して置き換える。一時DBの処理途中の失敗、再起動時の残存一時領域、半期終了時の保全ファイルの扱いも対象にした。

Linux Swift 6.1.2では実アプリモデル・固定GRDB・架空のlocalhost HTTPサーバーで、revisionの確認、401の認証拒否・通信エラー・不正ZIPでの元バイト保持、成功後の設定と再起動を確認した。SQLiteの関連ファイル、シンボリックリンク、別の保存先エラー、通信中に変わった元ファイルも対照とした。Linuxの `URLProtocol` を経由するダウンロード検査はFoundationNetworkingでSIGILLとなるため、同じモデル・通信処理を実loopbackで通した。名称データのLinux限定11件も成功した。macOS向けの既存 `URLProtocol` 検査と新しい同形式の検査はApple側で実行する。

`edeb3ae` のmacOSでは、Xcode 26.6と27.2で各808件、独立資料がない場合の既定skip各1、失敗0。今回の認証再取得と元バイト保持・関連ファイルへの書込拒否のケースは両方で成功した。UbuntuのSwift検査は694件、失敗0。同じ実行の別のUbuntuツール検査はPython全体の途中で5分のジョブ枠に達した。[Xcode 26.6](https://github.com/n624-dev/takupoke-ios/actions/runs/45069283561/job/137352393782) · [Xcode 27.2](https://github.com/n624-dev/takupoke-ios/actions/runs/45069283561/job/137352393755) · [Ubuntuツール検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45069283561/job/137352393571)

## 2026-11-23 バグ調査 #167

保存期間の復旧を取り消してから改めて確定するテストで、製品が削除完了アラートを出す前に、生成アプリの準備監視が終了していた。復旧の起動引数がある場合に限り、製品の準備状態が真になってから既存の読み込み監視を始める。実通知センターの照会、取消し前後のバイト、削除完了後の保存と再起動を確認する既存ケースが、この問題を検出する。[iOS 26の失敗ログ](https://github.com/n624-dev/takupoke-ios/actions/runs/45067307478/job/137346226105)

Linux Swift 6.1.2のSwift 5・6モードで同じ待機コードを `@Published` の互換実装につなぎ、偽の更新では待機を続けること、真の更新で進むこと、通常の起動とタスク取消しを確認した。実アプリの保存期間の回復と再起動はiOS 26の限定実行で検証する。

`b927d41` のiOS26.5／Xcode27.2で既存ケースが59.523秒で成功。実通知センターの保留一覧・配信済み一覧、最初の取消しでの元バイト、二度目の確定後のマーカー・旧学校データの削除・個人設定・公開行事と元ファイルの保持を確認した。一度アプリを終了し、新しいプロセスでホームを開き、復旧案内が出ないことも確認した。保持データのバイト比較は再起動前に行った。[実行結果](https://github.com/n624-dev/takupoke-ios/actions/runs/45069752083/job/137353848995)

## 2026-11-23 バグ調査 #168・#169

二つの種類の資料が同時に更新されたとき、先の通知が拒否されても残りへ進む。拒否した種類は端末内の送信待ちへ残し、次の更新確認で再試行する。利用者が一方をオフにした時はその種類の予約と履歴を直ちに削除し、OSが処理中だった同じ通知が後から戻った時に再度照合する。オンの種類の照合は続ける。[#168](https://github.com/n624-dev/takupoke-ios/issues/168) · [#169](https://github.com/n624-dev/takupoke-ios/issues/169)

Linux Swift 6.1.2の対照では製品モデル、架空の解析結果と実比較状態を使った。通知境界の応答だけを制御し、試験追加の拒否後に返却を送ること、再確認で試験だけを再試行すること、試験の書込中に時間割変更だけをオフにしても試験・返却の両方を送ることを確認した。2件の統合対照と14件の比較状態検査に失敗がなかった。実iOSの許可と通常の更新配信は既存の限定シナリオで確認する。

Linuxの通知処理契約11件も成功した。拒否が返る前に新しい計画を受け付けた場合も、古い処理が画面の送信状況を書き換えないことを検査した。

`0e3fb2c` のiOS26.5／Xcode27.2では更新通知の既存ケースが51.970秒で成功した。実Allowで許可し、時間割変更の新しい通知が通知センターに1件届くことと、同じ更新で重複しないことを確認した。種類別の拒否を制御した再現はLinuxの結果。[iOS 26の更新通知](https://github.com/n624-dev/takupoke-ios/actions/runs/45071099806/job/137357998852)

## 2026-11-23 バグ調査 #170

Linuxの全Python検査を行う開発・配布ジョブの上限を10分にした。開発ジョブの中断直前には、実時間を使うケースを含むランタイム準備の検査が成功していた。同じ検査を最後まで実行するための変更で、公開前の必須ジョブとケースの条件は維持する。[中断した開発ジョブ](https://github.com/n624-dev/takupoke-ios/actions/runs/45069283561/job/137352393571) · [#170](https://github.com/n624-dev/takupoke-ios/issues/170)

LinuxのPython 3.12.14とSwift 6.1.2で全340件を326.267秒で実行し、既定skip2、失敗0だった。公開ゲートの13件、ワークフロー対象の3件、カタログ検査、既存の `xcode-27` ラベルを指定した両ファイルのactionlintも成功した。

`0fb460b` のUbuntu開発CIはPython340件、専用のOCR研究環境が必要なskip22、失敗0。後続の文法・空白検査も成功し、同じ実行のSwift694件に失敗がなかった。配布ワークフローはLinuxの契約検査で確認した。[開発CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45071580978)

## 2026-11-23 バグ調査 #171

公開版の確認ではリンク一覧・名称・授業時刻の保存ファイルを変更しない。読み込みに失敗した場合、公開版を確認した後も設定に読み込みの警告と再取得の案内を表示する。正しいデータを検証して保存した時点で警告を解除する。[#171](https://github.com/n624-dev/takupoke-ios/issues/171)

Linux Swift 6.1.2で製品モデル・実保存形式・GRDBを使い、架空リンクJSON、授業時刻JSON、壊れたSQLiteヘッダ、SQLiteが開く場合の不正な名称データの4条件を確認した。旧版では原本が同じまま警告が消えた。修正後は版確認で警告が残り、実loopbackの認証拒否で元バイトを保持し、正常な3種類の取得・保存・再読み込みで警告が解除された。Linux上の実通信は架空のlocalhostに限定した。

`71b6118` のmacOSではXcode26.6・27.2とも809件、既定skip1、失敗0。名称キャッシュの両方の破損、授業時刻の警告・認証失敗時の保持・正常取得後の再起動読み込みが通過した。Ubuntuのリンクの警告と復旧も成功した。[開発CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45072321209)

### #129の統合後比較

`8b5ee44` のiOS26.5で実Allowと後続2期間の実予約4件が確認済み。統合後に通知の照合、キャンセル、設定切替の処理を修正したため、同じiOS26.5／Xcode27.2で、現在の期間のカード1件と後続2期間の予約4件を再照合する。iOS27の実許可の応答停止・許可後の拒否とは分けて記録する。U36のiOS27.0／Xcode27.1でも許可の応答停止が記録されている。[先行iOS 26](https://github.com/n624-dev/takupoke-ios/actions/runs/45057062757/job/137314524243)

統合 `23089e3` のiOS26.5／Xcode27.2で72.445秒、成功。実許可の要求と応答、現在の期間のカード1件、後続2期間のOS保留一覧4件を確認した。4件すべてが既定の識別子と日本時間の予定に一致した。iOS27の学校全体の実予約は未確認。[統合後のiOS 26](https://github.com/n624-dev/takupoke-ios/actions/runs/45072699661/job/137363010271)

## 2026-11-23 バグ調査 #172

学校アカウントのトークン交換で、URLクエリをフォームへ転用したときに認可コード中の `+` が空白へ変わることを再現した。OAuthのフォーム形式に合わせ、リテラルの `+` と空白を区別する。Linux Swift 6.1.2で製品の要求組み立てを実行し、標準的なフォームのデコーダーで、架空のASCIIコードと `+`・空白・`&`・`=`・`%20`・日本語を含むコードを照合した。旧版は `+` を含む場合だけ元の値と一致せず、修正後は両入力と他のフォーム値が一致した。学校の認証サーバーが `+` を含むコードを発行するかは未観測。[#172](https://github.com/n624-dev/takupoke-ios/issues/172) · [OAuthのフォーム形式](https://www.rfc-editor.org/rfc/rfc6749#appendix-B)

`testChangedAccountDataNoticeOpensSharedAcquisition|snapshot timeout` で索引を確認した。過去のiOS27では同じ限定ケースが35.615秒で成功し、別実行のAX待機では取得画面へ届く前に停止した。統合した認証ソースをiOS27.0／Xcode27.2でビルドし、ホームの更新案内から三つの取得状態が表示されることを確認する。認証の実通信はこの限定ケースの対象外。

`1cb5612` のLinuxでは、新しいフォーム検査を含むPython全341件、専用資料に関する既定skip2、失敗0（312.356秒）。

同じ `1cb5612` のiOS27.0／Xcode27.2で生成アプリのビルドと既存ケースが成功した（30.932秒）。更新案内から取得画面を開き、リンク一覧・名称・授業時刻の状態を確認した。[iOS 27の取得画面](https://github.com/n624-dev/takupoke-ios/actions/runs/45073287792/job/137364850850)

## 2026-11-23 バグ調査 #173

秒と小数を付けた時刻を、Strict・復旧用の両経路で途中から正常な時・分として採用していた。単独と明示連続の架空6ページで実パーサーを通し、旧実装の採用を確認した。復旧資料を直接組み立てる入口でも、秒が別の注記に分けられ、途中の時刻が採用可能だった。三つの入口で、時計の外端のコロン／小数点と後続の数字を含む時刻全体を確認する。特殊時間割の解析版を38にし、同じ原本も既存の更新手順で再確認する。[#173](https://github.com/n624-dev/takupoke-ios/issues/173)

Linux Swift 6.1.2の対象6件では、単独・連続時限、秒との間に空白がある入力、全角の小数を確認した。不正時刻で元の保存結果を置き換えず、正常な試験・返却の復旧と旧版の再確認も成功した。

事前レビューで、復旧側の正規化前後がSwiftでは等しくてもUTF-16の長さが異なるケースを指摘された。結合文字を二つ付けた行では、当初の候補が秒を含む時刻を拒否しないことを確認した。UTF-16の各コード単位が一致するときだけ正規表現の位置を再利用するよう修正し、同じ架空資料を含むLinuxの対象149件で成功した。

最終 `e446688` のLinux Swiftは694件・失敗0。MacのXcode26.6と27.2はそれぞれ809件・既定skip1・失敗0。両方で239.1のStrict比較、結合文字付きの秒の拒否、正常な隣接見出しと全角表記の受理を確認した。[開発CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45075606146)

## 2026-11-23 バグ調査 #174

カウントダウンを削除する際、保存失敗で登録とファイルを保持していても、詳細を閉じていた。ホームに戻ると失敗の案内を読めない。モデルの保存結果が成功なら詳細を閉じ、失敗時はその場に留まり削除ボタンの前に案内を表示する。Linux Swift 6.1.2で、一時保存先の書き込みを失敗させ、実際の削除処理と画面の確定動作を検査した。失敗時は保存バイト・登録・変更通知件数0を保持し、詳細を閉じなかった。書き込みを復旧してから同じ処理を行うと、保存から対象が消え、変更通知1回と画面を閉じる処理が実行された。既存のカウントダウン14件と合わせて15件・失敗0。[#174](https://github.com/n624-dev/takupoke-ios/issues/174)

`countdown|削除|storage|confirmationDialog` で失敗索引を検索した。#120の通知日欄は入力終了後に別の行へ値が移った問題で、今回の予定全体の削除とは操作も保管箇所も異なる。`ce31556` の破損時復旧ケースは通知一覧の読込み後に停止していた。今回は同じ実画面の確定操作と実ファイルの書き込み失敗を観測する。生成アプリがファイルを元のまま戻すのは実際の保存失敗から得た通知を受けた後。詳細を維持し、通常のボタンから再試行して別の登録だけが再起動後に残ることを要求する。

`2a40e51` のLinux Python341件・既定skip2・失敗0。iOS27.0／Xcode27.2では実際の保存失敗と元ファイルの復元、警告を表示したまま詳細に留まること、再試行、再起動後に別の予定だけが残ることを108.436秒で確認した。[iOS 27の削除検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45076901218/job/137376054458)

同じ `2a40e51` のiOS26.5／Xcode27.2でも同じ条件で111.615秒、成功。両OSで一回目の実書き込み失敗と元ファイルの復元をログから照合した。[iOS 26の削除検査](https://github.com/n624-dev/takupoke-ios/actions/runs/45076901218/job/137376054666)

## 2026-11-23 バグ調査 #175

前の通知追加が応答待ちの間に、個人予定の通知をオフにする、予定を削除する、試験の自動表示をオフにする操作を行った。旧版では設定が保存されても保留済み・配信済みの通知が残り、遅れた追加が受理された直後に予約一覧を取得できない場合も残った。別の予定の追加を待っているときも同じ。Linux Swift 6.1.2で実際の保存と通知計画・照合を動かし、OS応答だけを制御して確認した。[#175](https://github.com/n624-dev/takupoke-ios/issues/175)

設定を正常に保存した直後に停止対象の既知の識別子と実行中の計画から取り消す。書き込みが遅れて戻った対象は最新設定で判定し、再度オンになっている場合は保持する。再計画がすぐに要求されない場合でも、待機中の計画から停止対象の通知だけを取り除き、ほかの予定の計画と進行中の追加を保持する。保存に失敗したときは取消しを要求しない。

Linuxの実Store・通知計画では、個人の停止・削除、学校全体の停止、再度オン、別の予約追加中、条件変更直後の停止、画面再計画なし、保存失敗を確認した。既存のカウントダウンを含め15件・失敗0。通知ライフサイクル12件も成功し、以前の半期切替で無効化した計画を再開しないことを確認した。

`testScheduledCountdownReservationsUseNativeCenterAndCancelOnlyTheirOwnAfterRelaunch|実保留|通知の許可|countdown-notice` で過去の実行を確認した。先行iOS26の個人予定は実Allow、再起動、対象以外の予約保持を完走した。iOS27の過去実行では通知センターの応答待ちで検査が止まっている。現行コードのiOS26では同じ検査で通常の許可、識別子と日本時間の予約、再起動からの停止と対照の保持を確認する。追加応答を意図的に遅らせる検査はLinuxで実施した。[先行iOS 26](https://github.com/n624-dev/takupoke-ios/actions/runs/44450370059)

`c5f3f6f` のiOS26.5／Xcode27.2は255.489秒で成功。実許可後に対象2件・別登録2件・対照1件を確認し、再起動して対象をオフにすると対象0件、別登録2件、対照1件になった。[iOS 26の通知CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45078335415/job/137380515986)

## 2026-11-23 バグ調査 #176

通知で開く予定を確認するためのデータが未読込・破損・一時的に読めない場合に、対象を変更または削除済みと案内していた。Linux Swift 6.1.2で架空の登録を実際に保存し、元バイトを保全したまま各状態で画面の分岐を実行した。未読込と、選択クラスの試験資料を確認している間は読み込み中を表示する。保存領域を読めないときは既存の再試行画面を表示する。正常な登録の詳細と、照合済みの一覧で対象が見つからないときの従来の案内は維持した。既存カウントダウン14件と合わせて15件・失敗0。[#176](https://github.com/n624-dev/takupoke-ios/issues/176)

`testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList|通知の対象` で#152を照合。以前は通知先シートにモデルを渡せず、既存の通知先の詳細へ到達しなかった。今回も既存の予定と存在しない対象の両方を操作し、その後に生成アプリを再起動する。元の架空登録を別ファイルに保全して障害を作り、同じIDの操作で、読込エラーと再試行だけが表示されることを確認する。OSの通知をタップする経路はこの検査の対象外。[前の検査の停止](https://github.com/n624-dev/takupoke-ios/actions/runs/45052922079/job/137301792542)

`f46af8a` のLinux Python全342件・既定skip2・失敗0（333.562秒）。

同じ `f46af8a` のiOS26.5と27.0／Xcode27.2はそれぞれ99.856秒と81.335秒で成功。正常な宛先と消えた宛先を確認後、再起動して読めない保存データを開き、警告・再試行・誤った削除案内が表示されないことを確認した。[通知先のCI](https://github.com/n624-dev/takupoke-ios/actions/runs/45079022694)

## 2026-11-23 バグ調査 #177

通常のカウントダウンの照合で、配信済み一覧を受け取れない場合に予約まで中止していた。Linux Swift 6.1.2で実Storeと予約処理を使い、通知センターだけを制御した。旧版は両一覧が返ると2件、配信済みだけ返らないと0件だった。修正後は両条件で実際に渡した予約の識別子と時刻を比較し、2件を確認した。保留一覧が返らない場合は従来どおり0件で未確認を表示する。配信済みの一覧を取得できないときはその削除を保留する。既存カウントダウンを含め15件・失敗0。[#177](https://github.com/n624-dev/takupoke-ios/issues/177)

`配信済み一覧|notify-delivered|testSchoolCountdownReservesBothLaterPeriodsWhileCurrentPeriodIsDisplayed` で過去の記録と照合した。#157の半期切替では保留・配信済みの両方が必要で、この条件を維持した。iOS26の学校全体の限定は既存の4件をOSの保留一覧で照合する。配信済み一覧のみ未応答にした比較はLinuxのため、OSサービスの通常応答で確認した結果と区別する。[先行iOS 26](https://github.com/n624-dev/takupoke-ios/actions/runs/45072699661/job/137363010271)

`2615761` のiOS26.5／Xcode27.2は64.635秒で成功。現在の試験期間を表示しながら、後続2期間分の実予約4件を照合し、日時と対象がすべて一致した。[学校全体の通知CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45079675348/job/137384770468)

## 2026-11-23 バグ調査 #178

リンク一覧・授業時刻・名称対応で、保存データを読めないと分かった後、版を確認する通信に失敗すると元の警告が消えていた。既知の読込警告と今回の通信・認証・取得エラーを併記し、有効なデータが保存されたときに警告を解除する。正常な保存データを使い続ける場合の案内は維持する。[#178](https://github.com/n624-dev/takupoke-ios/issues/178)

Linux Swift 6.1.2で架空データとループバックHTTP 503を使用した。旧版 `2615761` ではリンクJSON、授業時刻JSON、不正な行を含むSQLite、ヘッダー破損のSQLiteのすべてで警告が消えた。修正後は同じ4条件で読込警告と通信エラーが表示され、元のファイルまたは論理ペイロードを保持した。追加したリンクのXCTestも同環境で成功した。名称対応・授業時刻のURLProtocolを使うダウンロード試験は、互換環境のFoundationNetworkingの `URLSession.download` 内部で停止するため、正式なAppleホストで確認する。

失敗索引を `MappingPackageTests|TimetableModelTests|保存済み.*警告` で確認した。N68の非同期SQLite書込みのコンパイル停止と今回の通信失敗後の表示は別の段階で、既存の非同期書込みと保存検証を維持した。#171では版の確認に成功した場合を検証しているため、今回は版確認そのものが503になる場合と、その後の取得失敗で読込警告が残ることを確認する。

`f77273c` のLinux全Python342件・既定skip2・失敗0（341.666秒）。AppleホストはXcode26.6・27.2とも810件・既定skip1・失敗0。両方でリンクの版確認、授業時刻の取得、名称DBの不正な行とファイルの保持・再取得が通過した。[開発CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45080371534)

## 2026-11-23 バグ調査 #179

一覧の個人設定を格納するキーに文字列または辞書があった場合、未設定と区別できず、次の編集で元の値を上書きしていた。未設定の場合だけ初期値を返し、異なる型の既存値には以前からある読み込み警告と再読み込み操作を使う。[#179](https://github.com/n624-dev/takupoke-ios/issues/179)

Linux Swift 6.1.2で、実際の `UserDefaults` と製品モデルに架空の文字列・辞書を個別に保存した。旧版 `f77273c` では両方で表示と元の値の保持に失敗した。修正後は両方で読み込み警告を返し、モデルのお気に入り・非表示・色の編集を呼んでも元の値を保持した。未設定時の初期値、不正JSONを検知する既存経路、正常な値を読み込み直した後の編集も確認した。既存のリンク設定ライフサイクルテスト1件・失敗0。`LinkPreferences` で参照したN161・N236・N242はSafari画面の操作検査であり、この保存値の型判定を検査できないため、既存のストア単体テストにも読込前後の比較を追加した。

`04f0983` のLinux Swift全694件・失敗0（118.646秒、ビルドを含め398.3秒）。

## 2026-11-23 バグ調査 #180

リンク取得のHTTP 503に版ヘッダーがない場合と、HTTP 200の版ヘッダーが欠落・不正な場合に、取得中に一覧が更新されたと誤って案内していた。401・403は認証エラー、その他の非200は取得失敗、200の不正ヘッダーは形式エラーとして扱う。200で形式が正しい別の版を受け取った場合に、実際の版変更を案内する。[#180](https://github.com/n624-dev/takupoke-ios/issues/180)

架空応答を返すURLProtocolと実際の保存・取得モデルをLinux Swift 6.1.2で実行した。旧版 `f77273c` は503の版なし、200の版なしと不正な版の3条件で案内が異なった。修正後は7種類の失敗で案内・前回のメモリ上の一覧とファイルの完全一致を確認し、正しい版の応答から新しい一覧を保存して再読込できた。リンクの版確認を含む3 XCTestと、既存のリンク設定ライフサイクル1件が成功した。

`d09faa0` のXcode26.6・27.2ではどちらも811件・既定skip1・失敗0。一覧の個人設定と本文取得の両方の回帰テストが各ホストで成功した。[開発CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45081672520)

## 2026-11-23 バグ調査 #151

元PDFと手動訂正を含む従来の採用記録を端末内に残し、現在の画像判定で確認するまで、旧OCR結果の時間割・ホーム・通知への反映を保留する。元画像を検査した取得処理だけが `ocrCoverageProof` 版2を発行する。版1のハッシュ・採用記録から版2を再発行する処理は設けない。旧結果の同一ファイル省略も解除し、非OCRの確認済み結果は既存の方法で利用する。[#151](https://github.com/n624-dev/takupoke-ios/issues/151)

Linux Swift 6.1.2で架空の元データを保存し、手動訂正と照合用のハッシュを備えた版1の採用結果を実SQLiteから開き直した。旧版 `d09faa0` は4か所で、再利用の拒否、表示対象からの除外、取得証明の警告に失敗した。修正後は元ファイル・SQLite・訂正記録を保持しながら旧結果を表示と再利用から外し、現行版で取得して訂正した対照は表示・再利用できることを確認した。既知の不合格の試験資料は、変更資料の読込中より先に通知判定へ反映する。未知の資料が起動時に未読込の間は従来どおり、現在の選択クラスに一致する保留予約を照合まで保持する。

`OCR|罫線|旧採用|回帰` を失敗索引・検証記録で照合した。#147の架空ラスターテストは元画像を読み直したときの判定を検証する。今回の追加テストは旧版の正しい採用ハッシュと訂正付きの記録を開き直す。画像判定の回帰テストと手動訂正、既存の非OCR回帰を含むLinux Swift全695件・失敗0（ビルドを含め396.9秒）。

`795715e` はXcode26.6・27.2とも812件・既定skip1・失敗0。前回の採用記録と原本保持のテストを両ホストで確認した。同じソースのiOS27.0／Xcode27.2アプリはビルド・起動し、通知先の正常・不明・読込不能の検査を105.102秒で完走した。旧試験のOS予約の取消しは、この画面検査の対象外。[開発CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45083055298) · [iOS 27の起動・画面CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45083181565/job/137395722465)

## 2026-11-23 バグ調査 #181

同じ通常時間割・試験・返却PDFの再解析を中止した場合に、復旧対象だった前回の失敗と保留中の復旧ジョブを保持する。対象は、元ファイルの識別情報・種類・解析版がすべて一致し、以前の失敗が現在も復旧対象の場合。初回・別ファイルの中止と実際の失敗は従来の処理を使う。[#181](https://github.com/n624-dev/takupoke-ios/issues/181)

旧版 `d09faa0` で実際の通常時間割・試験・返却SQLiteを開き、同じ元ファイルの中止を記録すると6か所で前回の失敗または復旧の保持に失敗した。修正後のLinux Swift 6.1.2では、3種類とも事前に保存した復旧の内容と元ファイルが再読込後も一致した。初回・別ファイルの再試行と、実際の保存失敗の記録も確認した。#151の保全を含む3件・失敗0。UIからの中止の保存先になる製品メソッドを検証した。

`7c9d7b2` のXcode26.6・27.2はそれぞれ814件・既定skip1・失敗0。同じPDF・別ファイル・初回の中止に加え、実際の保存失敗では失敗を記録して古いジョブを取り除くことを両ホストで確認した。Linuxの全697件も失敗0。[開発CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45083555984)

## 2026-11-23 バグ調査 #91 の追加修正

再オープン後の報告に従い、架空の返却時間割の `4・5・6時限連続9:30~11:50` と半角中点・4時限列挙の対照を、Strict・Certified・復旧の3経路で再現した。旧版は全9条件で末尾の2時限を採用していた。時限の直前に未採用の数字と中点が残る場合は、列挙全体が対応する形式でないため時限見出しエラーとする。独立した完全な見出し同士の区切り、単独・正常な2時限、空白正規化は従来どおり判定する。[#91の再現報告](https://github.com/n624-dev/takupoke-ios/issues/91#issuecomment-7082261875)

`periodHeading|b424|b425|数値境界` でN128・N129、#173と照合した。追加の境界違反には同じR424・R425を使い、固定239.1比較の入力と期待値は維持する。復旧は既存の正規化後の全文境界チェックを共有する。特殊時間割の解析版を38から39に更新し、同じファイルの旧判定を再確認できるようにした。正しい2時限の対照では5・6限に10:30〜11:50を保存用の結果として割り当てることも検査した。

Linux Swift 6.1.2の全698件・失敗0。最終差分の限定4件でも、3経路で列挙を拒否し、中点で区切った独立した見出し、正しい2時限、版38の再解析を確認した。[開発CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45084116180)

`73f8c84` のXcode26.6・27.2はどちらも815件・既定skip1・失敗0。固定239.1と現行の両方で、通常・試験・返却の既存の正常資料を使った比較3件を通過した。時限列挙の拒否と、正常な見出し・2時限の時刻は両ホストで成功した。[Xcode 26.6](https://github.com/n624-dev/takupoke-ios/actions/runs/45084116180/job/137398671933) · [Xcode 27.2](https://github.com/n624-dev/takupoke-ios/actions/runs/45084116180/job/137398671872)

保存済みの非OCR復旧結果も別に検査した。旧版の製品の復旧処理で、同じ3時限列挙から誤った5・6限の `09:30〜11:50` を作り、実SQLiteに保存した。新版でSQLiteを開くと、元PDFの再解析を通らず保存済み結果が版38から39へ更新され、誤った時刻のまま表示に使える状態だった。元入力からの3経路の検査と、以前採用した結果の移行を区別する。

版39より前の非OCR復旧で、実際の授業がPDFに明記された連続時限の時刻を使う場合は、現行解析で確認できるまで表示と通知への反映を保留する。保留中は保存期限まで元PDFと旧採用記録を保持する。単独時限の時刻の組み合わせや、授業が参照しない時刻欄を含む旧結果は、従来の検証を通過すれば利用する。

追加のSQLite回帰 `testRetainedSpecialRecoveryHoldsLegacyExplicitClockUntilReanalysis` は、旧版扱いの正常な2時限の結果も合意どおり保留し、現行解析が失敗しても保存した採用記録を保持すること、成功した結果を表示と通知候補に使えることを検査する。修正前の `049c397` では、旧結果が版39へ昇格し、表示と更新通知候補に残った。Apple側では `test-tools.yml` のNative PDFをXcode 26.6・27.2で実行し、同じSQLite回帰、単独時限の時刻から求めた連続時刻の対照、既存の固定239.1とのStrict比較を確認する。参考実行 `45084116180` では両ホストで815件、既定skip1、失敗0。

修正後のLinux Swift 6.1.2限定検査4件は失敗0。SQLiteの保留と再解析後の復帰、影響しない旧復旧結果の移行、単独時限の時刻から求めた連続時刻、PDFの不完全な列挙の拒否を確認した。

旧版の実装で誤った `09:30〜11:50` を再度SQLiteに保存し、修正コミット `cbd4ac4` で同じSQLiteを開いた。元PDFと版38の値は保存されたまま、同一PDFの解析結果の再利用は不可となり、画面へ渡す結果からも除外された。

同じコミットのLinuxローカル検査はSwift 699件・失敗0、Python 343件・既定skip2・失敗0。通知の検査は、保存済み試験・返却PDFの採用結果が通知対象のスナップショットに渡る範囲まで。物理端末の通知配信は未確認。

`cbd4ac4` の[開発CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45111253312) は成功。Xcode 26.6と27.2のログで、追加のSQLite回帰と各816件・既定skip1・失敗0、固定239.1の対照3件・失敗0を確認した。[Xcode 26.6](https://github.com/n624-dev/takupoke-ios/actions/runs/45111253312/job/137483877727) · [Xcode 27.2](https://github.com/n624-dev/takupoke-ios/actions/runs/45111253312/job/137483877703)

## 2026-11-23 バグ調査 #182

試験・返却の自動更新中に利用者またはシステムが読取を中止したとき、既存の保存状態を保持して確認を終了する。読取中止と本当の読取失敗は異なるログを出す。本当の失敗は従来どおり記録し、もう一方も確認する。[#182](https://github.com/n624-dev/takupoke-ios/issues/182)

Linuxで製品の自動更新処理・取消制御・SQLiteを動かし、Apple側のブックマーク・読取の境界だけを制御した。旧版 `73f8c84` では中止後に再読込すると試験資料の状態に失敗が追加された。修正後は中止の1件で保存状態・元PDF・採用結果が一致し、後続資料を読まず、仮ファイルを回収した。実際の読取失敗を返す対照では、試験だけに失敗を記録し返却の確認を続けた。対応する製品更新処理の可搬テストを追加し、関連Python7件・失敗0を確認した。

`testChangedAccountDataNoticeOpensSharedAcquisition|snapshot timeout` を索引で照合した。過去にはiOS27で取得画面へ移動して完走し、別の試行では移動前のUI取得で停止した。変更を含むiOS27の生成アプリをビルド・起動し、既存のデータ取得画面を限定検査する。OneDrive実通信や物理端末での中止操作はこの検査の対象外。[同じ限定の先行CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45073287792/job/137364850850)

`f437bb6` のiOS27.0／Xcode27.2でアプリのビルドと起動、ホームから取得画面への遷移を21.019秒で確認した。同じコミットのLinux Swift全698件・失敗0、Python全343件・既定skip2・失敗0。iOS27の学校全体の実予約（#129・#161）は現在未確認。[最終アプリCI](https://github.com/n624-dev/takupoke-ios/actions/runs/45084624701/job/137400317406)

## 2026-11-23 バグ修正の正式配布候補

監査ブランチ `7606490` のアプリ・テスト・配布ワークフローを正式配布へ進める。配布文面を試験・返却PDF、カウントダウンと通知、時間割変更とファイル更新、リンク・学校行事の利用者向け修正に更新した。READMEはmainの利用者文面と一致する。Linuxは同じ製品コードでSwift 699件とPython 343件（既定skip2）が失敗0。公開前にmainとの差分でテスト台帳、Strict枝一覧、配布29件、公開ゲート13件、復旧指示の一致と契約を確認した。

`testChangedOriginalCannotSubmitOrReplaceLastGood|manual-settings-list|Timed out while evaluating UI query|N213` を検索した。正式527のiOS26.5／SDK27.2試行1では設定タブ接触とgearshape取得後にListの照会が返らず、同じsource・SDK・ケースの試行2ではListを取得して原本変更の拒否と前回結果の保持まで完走した。通常Bは `testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable|0.09|horizontal-arrival` を照合した。正式526の試行4は到着後216.183ms、正式527は両OSの往復とも90ms以内。今回も元の実操作、条件、期限で確認する。[527の原本変更停止](https://github.com/n624-dev/takupoke-ios/actions/runs/45017628980/job/137194296982) · [同ケースの成功](https://github.com/n624-dev/takupoke-ios/actions/runs/45017628980/job/137220093018) · [526の描画停止](https://github.com/n624-dev/takupoke-ios/actions/runs/44997934998/job/137181895048)

`testSchoolCountdownReservesBothLaterPeriodsWhileCurrentPeriodIsDisplayed|2003|fixture-ready` も照合した。先行iOS26.5で実予約4件、iOS27.0で許可後の4件がOS応答2003、次候補ではスイッチ操作時に停止した。正式CIの通常Aで両OSの実予約、通常Bで週移動と表示、各OSの手動訂正4検査で採用の条件を確認する。公開は同じ対象コミットの既存の正式配布ゲートに従う。[iOS26.5の成功](https://github.com/n624-dev/takupoke-ios/actions/runs/45057062757/job/137314524243) · [iOS27.0の拒否](https://github.com/n624-dev/takupoke-ios/actions/runs/45060928537/job/137326458047)

正式528の試行1、source `d1c3bf7`。通常AはiOS26.5・27.0とも25件成功。現在の試験期間を表示したまま、後続2期間4件の識別子と日本時間の予約日時が実通知センターで一致した。学校全体の予約検査は26.5で53.146秒、27.0で53.684秒。Native PDFは816件・既定skip1・失敗0。[iOS 26.5の通常A](https://github.com/n624-dev/takupoke-ios/actions/runs/45112946241/job/137490689541) · [iOS 27.0の通常A](https://github.com/n624-dev/takupoke-ios/actions/runs/45112946241/job/137490689486) · [Native PDF](https://github.com/n624-dev/takupoke-ios/actions/runs/45112946241/job/137490689527)

試行1のiOS26.5通常Bは横到着後199.689ms、iOS26.5手動原本変更はXCTestの前にXcodeが所有Simulatorを解決できず停止した。通常Bは同じ週送りコード・元の実入力条件で正式527と限定45016115439に成功実績があり、原本変更の失敗時にはケースが始まっていない。試行1を終端まで待ち、残ジョブとの並行開始がなくなった状態で、失敗したジョブと公開に必要な依存ジョブを同じSHA・SDK・元の判定のまま一度再実行する。週送りのCPU増加の内訳、実行先の消失原因は引き続き未確定。[試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45112946241/attempts/1)

試行2でiOS26.5の原本変更は成功。通常Bは到着後266.508msで再発した。 `FixtureActiveGridMetrics|fixtureGridMetrics|isDisplayedTimetableWeek|configuration-begin` で照合し、計測に使わない診断JSONを実枠の採取が終わってから作るようにした。元の診断による行事週・復路の確認も残し、採取中の診断呼び出しが0件かを両方向で追加検査する。LinuxでApple向けプロジェクト生成・該当Swiftの構文とUIマニフェスト40件、テスト台帳473ファイルを確認した。Xcode 27.2のiOS 26.5・27.0の限定で採取時の診断回数と90msの基準を実測する。[正式528・試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/45112946241/attempts/2)

`99bd3b9` の限定では両OSで採取中の診断読取0件。iOS27.0の往復は最大50.184／39.624ms、iOS26.5は到着後339.005msで停止した。環境値で週全体へ選択変更を伝える処理を、表示対象のアクセシビリティに限った更新へ変更する。iOS27.0の後続ケースでは最大文字時の実ドラッグ開始点が「変更込み」ボタン内だったため、見えている実Listのラベルから縦ドラッグする。元と生成後のSwift構文、UIマニフェスト40件、台帳473ファイルがLinuxで成功。同じXcode 27.2の限定で、両OSの週送りと最大文字時の時刻・見出しの実検査を再確認する。[限定45127238474](https://github.com/n624-dev/takupoke-ios/actions/runs/45127238474)

`a60c912` では最大文字の検査が両OSで成功。週送りはiOS26.5で149.169ms、27.0で148.194msだった。診断用分岐 `5a81c57` は実プロセスを照合できたがスタックを期限内に取得できなかった。`WeekPages|WeekPagesCanvas|configuration-begin|WeekHeightHandoff` で正式526・527と最新の週配置・選択の実装を比較した。到着は従来どおり選択日を更新し、配置は移動用に準備した範囲と移動側の選択を使う。これまでと同じ位置や時刻への遷移、連続入力、日付ボタン、読み上げの対象を維持する。選択通知のたびに準備済みページを構築する経路を外した効果を、SDK27.2のiOS26.5・27.0の元の週送り検査で確認する。[限定45131022827](https://github.com/n624-dev/takupoke-ios/actions/runs/45131022827) · [スタック採取](https://github.com/n624-dev/takupoke-ios/actions/runs/45133851878)

`e2b1804` ではiOS27.0の週送り133.518ms、iOS26.5はRuntime再登録前に止まった。ビルドログで通常UIのアプリ本体が `-Onone` であることを確認し、公開IPAに合わせて通常UIの生成アプリ本体に `Release` の `-O` と `wholemodule` を適用した。週選択の試験的な変更は `d1c3bf7` の製品ソースへ戻した。Linuxで通常・手動訂正の生成Xcode設定を読み取り、通常のアプリ本体だけが `-O`、架空データ用のDEBUGとXCTest設定は従来の値、手動訂正のアプリは `-Onone` と確認した。元の実操作と90msの判定は両OSで再測定する。[限定45136782217](https://github.com/n624-dev/takupoke-ios/actions/runs/45136782217)

`bd586dc` は両OSのビルドログで `-O -whole-module-optimization` を確認。iOS26.5で134.629ms、27.0で217.638msが発生し、最適化設定だけでは90msを満たさなかった。iOS27.0の最大文字では縦ドラッグ前に見出しを表示できず、観測されたラベルの可視範囲から両端が画面内に入る始点を求める。Linux Swiftの幾何9件で、部分表示ラベルと開始点・終了点の範囲を検査した。Xcode 27.2／iOS27.0の `timetable-clocks` 限定で、実画面の最大文字、同一方向の縦移動、完全に表示された見出しと後続の週移動を確認する。[限定45140095070](https://github.com/n624-dev/takupoke-ios/actions/runs/45140095070)

`1c3ca75` の最大文字の限定はiOS27.0・319.609秒で成功。再度のスタック採取はiOS26.5の往復50.270／54.550msを観測したが、所有プロセスの確認とコマンド起動が動作に間に合わず、停止の内訳は取得できなかった。`WeekColumnsLayout|rowHeights|sizeThatFits|placeSubviews` で、同じ子Viewをサイズ測定と配置で重ねて測る処理を確認した。直後の配置だけ、測定済みの見出しと本文の高さを再利用する。Linuxで実レイアウトの測定回数・配置座標・幅変更後の再測定、UIマニフェスト41件、生成済みのSwift構文を確認した。検査用アプリのSwift最適化設定を従来の状態に戻し、SDK27.2の両OSの週送りと最大文字で比較する。[最大文字](https://github.com/n624-dev/takupoke-ios/actions/runs/45144000876) · [スタック採取](https://github.com/n624-dev/takupoke-ios/actions/runs/45143832553)

`84a4e91` の週送り限定は両OSで成功。Xcode 27.2でiOS26.5が49.854／49.997ms、iOS27.0が33.125／31.640msで、元の90ms以内。両方で最大文字・休業週の検査を完走。Linux Swift 700件・失敗0。幾何検査の追加に伴いPythonの実XCTest実行補助の件数を同期し、Python 344件・既定skip2・失敗0。高さの測定と配置の処理だけを正式候補へ含め、先行の実計測と同じ日付切り替え・画面表示を使う。正式CIでは同じコミットの14事前検査とIPA配布を確認する。[iOS 26.5の限定](https://github.com/n624-dev/takupoke-ios/actions/runs/45149532016/job/137607121030) · [iOS 27.0の限定](https://github.com/n624-dev/takupoke-ios/actions/runs/45149532016/job/137607121188)

正式529の試行1、source `86866fd8df355c8483704d3df78903b896023b2f`。通常Bの週送りはiOS26.5で67.099／66.483ms、iOS27.0で44.224／51.061ms。両OSで90ms以内、全方向で幾何欠落・採取中の診断読取は0。iOS27 Aは修正済み行、iOS27 Bは保存したカウントダウンのAX照会、iOS26 Bは通知設定行への接触が停止した。過去の試行別ZIPで同じ元ケースの成功も確認し、正式528のiOS27 Bは251.888秒、正式528のiOS27 Aは434.220秒、正式527のiOS26 Bは233.213秒。個別の理由と再実行条件を[失敗索引](ui-test-failures.md#正式529試行1の通常bでカウントダウンのax照会と通知画面への接触が停止)へ記録した。[正式529・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45154215506/attempts/1)

再実行前、正式投入時と同じコード・テスト差分19,923バイト（SHA-256 `8aed4e540c60a097663913a15f09809b164fa78d41bee289bc68ac79b2d623a9`）を新規のGPT-6.2 Sol／Highで差分のみ確認した。検査の削除・注入・緩和の指摘はなかった。幅と子View数が同じまま測定・直後の配置の間に固有寸法が変化した場合のSwiftUI内部のキャッシュ無効化はLinuxの代替型では検査できない。主担当は測定ごとの更新・配置後の消費を製品コードで再確認し、実UIの文字サイズ変更・復帰、両方向の実配置は正式試行で検証する。

試行1は手動訂正8件を含む11件成功・通常UI 3件失敗で11:54:42 UTCに終端。公開は依存スキップ。通常Aの `RETAINED_CHANGE` を再照合した結果、最初の再起動後は保持行と除外・3／4行目の再編集まで成立し、止まったのは二度目の再起動後の修正済み一覧への照会だった。2026-11-23 12:14 UTCに、同じ `86866fd` の通常iOS27 A・B、iOS26 Bのみと公開依存を再実行した。[正式529・試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/45154215506/attempts/2)

試行2の通常Bの両OSは失敗。iOS26.5は週送りの高さ調整232.996ms、iOS27.0は通知日数編集後のキーボードの幾何再照会。生成アプリには週送りに不要な詳細な座標・寸法取得を通常の表示に取り付けていた。モーションケースの表示中は追加測定を取らず、実画面の枠取得・90ms・両方向・PNG・行事週検査を引き続き実行する。通常の最大文字・日見出しやカードの座標検査は従来の計測を使用する。不明なキーボードの幾何は可視範囲を未確定とし、元の探索枠内で再観測する。Linuxで生成済みSwift構文、マニフェスト42件、元の正しいキーボードと遮蔽物が未確定の場合を含む幾何9件を確認した。差分はテストと生成器のみ。限定iOS26.5・27.0で実測を取り、新しい候補の正式公開に必要な全件は別に記録する。[試行2のiOS26 B](https://github.com/n624-dev/takupoke-ios/actions/runs/45154215506/job/137685187485) · [試行2のiOS27 B](https://github.com/n624-dev/takupoke-ios/actions/runs/45154215506/job/137685187118)

試行2のiOS27 Aは25件すべて成功。変更行の再保存と二度の再起動の検査は627.686秒、最大文字は182.973秒、学校全体のカウントダウン通知は54.334秒。既存11件を引き継いで事前検査12件成功、Bの2件失敗で13:08:22 UTCに終端。公開は依存スキップ。取消はしていない。[試行2のiOS27 A](https://github.com/n624-dev/takupoke-ios/actions/runs/45154215506/job/137685186450)

候補 `c0f6136` のLinux Swift 700件は失敗0。Python 345件は失敗0・予定skip2。生成器と検査のみの差分14,908バイト（SHA-256 `914d8d7b566d4532e4f7177eee2539d7f935d2c6406ac0c26d6f847027c4b476`）を、各限定開始前に別の新規GPT-6.2 Sol／Highで確認した。主担当は週送りの後読みJSONが `eventsOnly` だけを使うこと、通知日数は削除前に実Keyboard、削除後に消失、保存後に元と別の値を確認することを現コードで照合した。AXが表示中のKeyboard自体を一時的に列挙しない場合は既存の別条件として残る。今回は列挙できた要素の位置が未確定の場合だけ動作を変える。[週送り限定](https://github.com/n624-dev/takupoke-ios/actions/runs/45180196646) · [通知日数限定](https://github.com/n624-dev/takupoke-ios/actions/runs/45180380204)

週送り限定のiOS26.5は実ケースの往復49.967／51.534msと最大文字217.236秒を確認した。30分のジョブ外枠は未達で、iOS27.0の週送りは114.370msで失敗。元の `WeekColumnsLayout`／週操作の見え方を保ったまま、別枝 `60a55ab` の診断用生成アプリで到着後のCPUと壁時計の計時を開始した。13箇所のコード差分は新規のGPT-6.2 Sol／Highで確認し、主担当は指摘対象の4つの元の `some View` に明示的なreturnがあること、生成済み構文と計時関数のLinux型検査を確認済み。ネストした計時は合算しない。これは同じ停止の内訳を得る診断実行。[iOS26の実ケース](https://github.com/n624-dev/takupoke-ios/actions/runs/45180196646/job/137711719818) · [CPU計測](https://github.com/n624-dev/takupoke-ios/actions/runs/45184977667)

`60a55ab` の診断iOS26.5で、166.500msの最初の到着後枠の間に、準備済み週の `page-content` が4回・計約22.5msのmain CPUを消費した。列配置の同区間の最長スコープは2.369ms。未観測のSwiftUI内部処理は残る。iOS27.0の診断は49.974／45.555msで成功。週と `detailRevision` 等の既存表示リビジョンが同じ間は作成済みの週ビューを再利用し、準備範囲外とリビジョン変更時には破棄する。日付・実AX・接触の更新時刻を変更しない。Linuxの実型検査と動作比較で遅延構築、隣週への移動での再利用、範囲外への追い出し、資料リビジョンの変更での再構築を確認した。生成済みSwift構文も成功。次の通常の週送り限定では元の基準で実枠を取り、到着後の表示値の再作成数を追加で確認する。[CPU診断iOS26](https://github.com/n624-dev/takupoke-ios/actions/runs/45184977667/job/137728124723) · [CPU診断iOS27](https://github.com/n624-dev/takupoke-ios/actions/runs/45184977667/job/137728124807)

`a327f2b` の[週送り限定](https://github.com/n624-dev/takupoke-ios/actions/runs/45190291935)は全ジョブ成功。iOS26.5は往復50.046／65.900ms、31／30枠、最大文字185.333秒。iOS27.0は50.033／49.182ms、33／31枠、最大文字181.317秒。SDK27.2、全4方向の幾何欠落、到着後の週再構築、採取中の診断JSONと詳細座標更新はいずれも0。追加前の90ms・往復実操作・行事週・ガラス画像の元の検査を通過。Linuxは実キャッシュ比較とマニフェスト43件、Python全346件（既定skip2）、失敗0。`c0f6136` で確認した通知日数の修正は検査側の同じコードを統合している。[iOS26の実測](https://github.com/n624-dev/takupoke-ios/actions/runs/45190291935/job/137746548147) · [iOS27の実測](https://github.com/n624-dev/takupoke-ios/actions/runs/45190291935/job/137746547729)

正式開始前の差分レビューで、通常UIの幾何未確定を再観測する変更は、元の即時失敗と異なり、その後のAXでキーボードが見えない状態から可視行を選べる可能性が指摘された。通知条件を編集中の実行は、削除操作で使う可視領域に一意のキーボードの有効な実枠を必須とする。元の10秒の存在と削除後の消失、保存後の1日前は維持する。`c0f6136` の成功ログは正常なキーボード枠の観測直後にスクロールせず削除の実接触を送っており、この手順で再検査する。[当時の通知日数の実行](https://github.com/n624-dev/takupoke-ios/actions/runs/45180380204/job/137712356522)

正式開始前のコード・テスト差分22,176バイト（SHA-256 `95a5b62c9c673d4d107b4a5b8f7d8bf7df1c450ed544dc87764571074fa74e6e`）と、指摘を反映した修正差分8,191バイト（SHA-256 `41e9ce99c0043b751881c45610d85bb34eaf16c01058ee505412677e4e281a9d`）を確認した。主担当は探索が元の最後の包含判定で失敗することと `continueAfterFailure = false` を照合した。週のキャッシュは既存の資料・選択クラス・行事・授業時刻・文字サイズ・幅・配色に対応する版を使用し、実 `preparedWeeks` が返す最大4週に限定する。週送りの実枠・閾値は維持し、追加の詳細座標の合格は最大文字のケースでも確認する。修正差分の限定を始める前にも新規GPT-6.2 Sol／Highを用いた。`06de837` のLinuxは実幾何9件、関連Swift構文、Python346件・既定skip2・失敗0。[有効なキーボードを必須とした限定](https://github.com/n624-dev/takupoke-ios/actions/runs/45196180262)

`06de837` のiOS27限定では変更対象の日数156.269秒とカレンダー190.175秒が成功。個人予定のOS予約は許可と対象2件／別登録2件／対照1件まで確認後、再起動後のカード照会で停止した。旧 `c0f6136` で同じケースの最後まで完走したことと、今回のキーボード追加は別ケースだけが使うことを回帰範囲と照合した。`a327f2b` の両OSの週送りと、`06de837` の日数の修正確認を経て正式の14事前検査を全件進める。同じ実行の必須検査がすべて成立してからIPAを公開する。[限定の原ログ](https://github.com/n624-dev/takupoke-ios/actions/runs/45196180262/job/137767118854)

正式530の試行1、source `50f4047d28ca862c7622488b843f2f0737d38761`。通常iOS26.5 Bでは週送りの往路66.731ms、復路98.333ms。到着後の週ビュー再作成0は成立した。復路の観測区間でmain CPUが約92.9ms増え、残る計算の内訳は未確定。配布検査とNative、手動訂正4件が15:49 UTC時点で成功。残りを取消せず終端を確認する。[正式530](https://github.com/n624-dev/takupoke-ios/actions/runs/45201354410) · [iOS26 B](https://github.com/n624-dev/takupoke-ios/actions/runs/45201354410/job/137788644887)

正式530は試行1で必須13件が成功。試行2は所有iOS26.5 Simulatorが実XCTest開始前にShutdownへ変わり、試行3は同じ製品で週移動が往復83.039／49.588ms、欠落なしで成功。iOS26.5通常Bの16件成功後、個人カウントダウンの最初の通知スイッチで実値1が成立しなかった。時系列ログでは接触の開始と解放があり、その間のUI配送の返却に5.636秒の区間があった。失敗箇所・過去の同系統の操作・原因が未確定の範囲は失敗索引に記載した。[試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/45201354410/attempts/2) · [試行3のiOS26 B](https://github.com/n624-dev/takupoke-ios/actions/runs/45201354410/job/137864866063)

学校全体のカウントダウンと保存済みの変更行に使う0.33秒の実つまみ操作を、個人予定の通知検査でも再利用する。製品、二方向の値と15秒、許可・保存・再起動、実予約と他対象の保持、公開ゲートは同じ。個人予定の変更を生成アプリの固定ログで照合する。Linuxでは書き換え後の `CountdownView.swift` と既存 `ApplicationChecks+Notifications.swift` の構文、登録473件と対象1ケースを確認した。限定前にコード・検査差分2,262バイト（SHA-256 `b164530d51124b7e96b2bc191730c6068bbeb718c6839b2a4ae736677b270fa5`）を新規GPT-6.2 Sol／Highで確認した。主担当が現行の署名、同じ全包含・一意・有効性、OSの許可後と再起動後の予約照合を確認した。iOS26.5／27.0・SDK27.2の `countdown-notifications` を両方実行する。

`05aa9e9` のLinux Python全346件は失敗0・既定skip2。[個人通知限定](https://github.com/n624-dev/takupoke-ios/actions/runs/45239584216)の起動モードは通常配布と同じiOS26 GUI／27 headless、両SDK27.2。通常配布のiOS26.5 Bでは、試行3の通知スイッチ停止時点で外枠80分の残りは130秒。成功した試行1のiOS27 Bでは、通知が終わった後のOS文字サイズ3種と照合・回収が約3分24秒かかった。正式498／499でも個別成功後に外枠だけが終了したため調整していた。今回は通知前の新しいSimulator起動と全ケース、通知後の別起動3回、照合、回収に備えて、iOS26.5 Bだけジョブ全体の上限を90分にする。UI操作の各期限、全検査の成功・証跡、対象ケース、ほかのジョブの合計上限は従来の条件を保つ。Linuxの配布マニフェスト43件で4組それぞれの上限を確認し、YAML構造の比較でも変更は該当jobの上限だけ、製品とREADMEは元の版と同一だった。

`05aa9e9` の[iOS26.5個人通知](https://github.com/n624-dev/takupoke-ios/actions/runs/45239584216/job/137920292521)は18:56:27 UTCに成功。175.121秒、実スイッチの0／1を操作一回ずつで反転し、`countdown-notice-draft-on/off` を別PIDで確認。実通知許可、再起動前後の対象2件・別登録2件・対照1件、オフ後の対象0件と他3件の保持、元の完了照合を確認した。同実行のiOS27は最初の0件照会が応答せず、変更したSwitchに未到達。過去の同じ単独失敗と正式の成功を照合し、`b23e010` を[正式と同順のiOS27通知限定](https://github.com/n624-dev/takupoke-ios/actions/runs/45243562141)で比較する。この比較前の新規GPT-6.2 Sol／Highレビューはコード・テスト差分3,941バイト（SHA-256 `42b4e69724a153037124c94d46ef47004caabb6c31c998ce2d47fffc177d9edc`）。主担当は既存 `thumbDragDuration` の署名とAppleでの実コンパイル結果を確認した。

iOS27通知限定は設定詳細が成功し、通常通知の認可要求と個人予定の初回保留一覧がいずれもOSから応答を得ずに失敗。開始・反応・待機を[失敗索引](ui-test-failures.md#通知の先行ケースを含むios27限定もos応答を観測できず停止)に記録した。対象の新しい操作はiOS26で合格済み。iOS27は同一製品の正式530で全通常Bが成功し、今回再利用する接触方式は同じOSの学校通知で実行済み。iOS27個人の新しい操作は正式の先行ケース・全14条件で再検証する。正式開始用の別の新規GPT-6.2 Sol／Highで `50f4047` からのコード・テスト・ワークフロー3,941バイト、同じSHA-256を確認。主担当は実ヘルパーとiOS26の実動作を照合した。製品とREADMEは `50f4047` と同じで、配布URLと版の照合は公開後に行う。

[正式531試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45248143697/attempts/1)、source `18a7f5c`。両OSの通常Bは各21件完了。個人予定の実通知はiOS26.5が130.940秒、iOS27.0が117.446秒で、いずれも新しい実操作、生成ログのON/OFF、OS予約の再起動後保持と取消、別予定の保持が成立した。週移動の往復はiOS26.5が66.293／65.893ms、iOS27.0が83.110／51.795ms。全方向の実枠欠落と到着後の週再構築は0。公開必須11件成功、停止したiOS26通常Aと手動2件のみ、21:14 UTCに[同一sourceの試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/45248143697/attempts/2)へ再投入した。[iOS26 B](https://github.com/n624-dev/takupoke-ios/actions/runs/45248143697/job/137953426590) · [iOS27 B](https://github.com/n624-dev/takupoke-ios/actions/runs/45248143697/job/137953426615) · [失敗索引](ui-test-failures.md#正式531試行1のios26通常aは通知switchの操作前hittabilityで停止)

正式531試行2はiOS26.5の手動3項目と単項目が21:39 UTC、通常Aが22:17:33 UTCに成功。通常Aでは時間割変更の実通知と重複防止が94.110秒、学校全体の実通知が44.532秒、同OSの25件に完了と実プロセス・ランタイムの照合を確認した。試行2のAPIで同じsourceの必須14件がすべて成功。初回の3停止はこの実行で再現しなかった。[手動3項目](https://github.com/n624-dev/takupoke-ios/actions/runs/45248143697/job/138018742951) · [手動単項目](https://github.com/n624-dev/takupoke-ios/actions/runs/45248143697/job/138018742791) · [iOS26 A](https://github.com/n624-dev/takupoke-ios/actions/runs/45248143697/job/138018743522)

### 2026-11-24 公開ビルドとNativeで同じ資料検査を使う

[正式531試行2の公開ジョブ](https://github.com/n624-dev/takupoke-ios/actions/runs/45248143697/job/138055598636)は、必須14件と実Picker検査の後、資料専用の `swiftc` 呼び出しで `PDF239SpecialScheduleParser` が含まれずに停止した。`c6f3cd2` で参照が増えた時、Swift Packageには既に入っていたが、配布専用のソース一覧に反映していなかった。以前の `ea22ab6`、`220a6c4` でも同じ一覧の依存を追加していた。資料・Web PDFの元の全シナリオを、実製品モジュールを使うSwift Packageの `MaterialLibraryChecks` に組み込む。NativeとIPA作成直前の全検査が共通になり、資料だけを確認する元のコマンドも同じテストを選択する。シナリオ、架空入力、エラーと保存の判定は維持する。

配布経路を横断し、Swift PackageのLinux／macOS分岐を展開して、それぞれ169／183の登録、一意性、うち旧資料ビルドの33入力すべての存在を確認。実機Xcodeターゲットの183 Swiftファイルは全件・一意で、既存配布検査も成功した。独立のPickerは失敗した正式531試行2でもAppleの実検査が成功済み。通常UIと手動訂正の生成側は同じ製品コード。macOSの実コンパイルと実iPhone Releaseビルドは正式CIで照合する。製品、README、配布文面、配布ゲートは `18a7f5c` と同じ。追加の配布チェックで共通Packageのソース登録と、NativeとiPhoneビルド前に同じ全検査が使われることを確認する。

Linux Swift 6.1.2で `bash tools/test-parsing.sh` 701件成功。新しいXCTestの資料保存・書込み失敗・復旧、Web PDFの架空HTTP、条件付き取得、304、サイズ制限と取消が0.268秒で実行された。Python配布30／一覧14／実行ラッパー4／公開ゲート13件、登録473件、シェル構文は成功。正式開始前に新規GPT-6.2 Sol／Highでコード・検査10,721バイト（SHA-256 `a0c05f96885df882947c0ac8ec08bd53ed8d7ada08cb40195f856ab50eca46e9`）を照合し、主担当はSwiftPMでの実発見・完了と既存の全シナリオを確認した。

### 2026-11-24 正式532の週到着直後を別枝で比較

[正式532・iOS26 B](https://github.com/n624-dev/takupoke-ios/actions/runs/45282315702/job/138072627994)では、週移動の最初の実整列枠まで116.169ms、到着後の週再構築と詳細座標計測は0。同期返却は約0.49msで、最初の整列枠までのmain CPU差は約109.4ms。正式530と531、以前の同一製品の限定、失敗索引の旧コードを照合した。準備対象と表示選択の読み取りを分ける候補を `9bc80c2` に載せる。選択週とVoiceOverは到着時に反映し、元の実接触・90ms・実枠・最大文字を維持する。Linuxで生成済みSwiftの構文、マニフェスト43件、登録473件を確認した。正式532は取り消さず、両OSの週限定との結果を分ける。

限定前に新規GPT-6.2 Sol／Highでコード・テスト差分9,458バイト（SHA-256 `ee907f81bc80e08fe8c8c0638ea2245e0de20a9fde6133818551aca92f4c26db`）を確認。主担当は到着時の同期更新、背景の選択観測、表示ページの既存VoiceOver修飾、作成済みページの保持、同じ実描画計測を照合した。ソフトウェア版・README・資料テストの共通化は正式532のsourceを保持する。

[限定の両OSとNative](https://github.com/n624-dev/takupoke-ios/actions/runs/45286730101)は全て成功。90msの元基準に対し、iOS26は67.573／29.108ms、iOS27は49.617／48.521ms。4方向の欠落と到着後再構築はいずれも0。現行配布と手順書を照合すると、通常UIのSDKとジョブ依存に旧設定の記載が残っていた。実ワークフローに合わせ、配布SDK27.2、各OSの独立開始、正式14事前検査と公開内ビルド、開発配布15事前検査を明記した。

正式532は全終端し、iOS26 Bの描画とiOS27 Bの再起動で失敗した。後者は二回目の `app.launch()` が実際の準備完了の後にPID取得エラーで返った。失敗索引でU16と正式44700448423試行2の実装も比較した。週の製品・生成差分を限定時と同一に保ち、起動と通知の実ケース、操作回数、閾値、正式配布のゲートを維持して次の正式実行へ進む。LinuxでUIマニフェスト43、配布ゲート13、ワークフローのソース参照3、登録473が成功。正式開始前の新規GPT-6.2 Sol／Highはコード・テスト9,458バイト（SHA-256 `ee907f81bc80e08fe8c8c0638ea2245e0de20a9fde6133818551aca92f4c26db`）を静的に確認し、検証の弱体化・期待値の注入・具体的な回帰懸念の指摘はなかった。

### 2026-11-24 正式0.1.533（533.1）を公開

11月24日11時36分54秒（日本時間）、[0.1.533（533.1）](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.533-build.533.1) をAltStore Classic向け最新版として公開した。source `1a87351744bee2829dd277114b87342d6510989f`。[正式533試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45297601510/attempts/1)のDistribution、Native、両OSの通常UI A・B、手動訂正8件の計14ジョブが成功し、同一コミット・実行・試行で[公開ジョブ](https://github.com/n624-dev/takupoke-ios/actions/runs/45297601510/job/138163686092)も成功した。両OS通常Bは各21件を照合し、週移動の整列は90ms以内、カウントダウンは実再起動後の保持・警告・通知予約と対象限定の取消まで完了。公開ジョブで実Picker3件、資料・Web PDFを含むホスト検査とiPhone Releaseのビルドに成功した。

GitHubの公開ReleaseからIPA・Source・アイコン・配布情報の4添付を認証なしで取得し、IPA内部のバージョン・ビルド・ソースと18,182,382バイトのSHA-256 `602ab841754a90c805802370b118039f8dde5623d9db56e00e932e82d9847e85` を照合した。[固定AltStore Source](https://github.com/n624-dev/takupoke-ios/releases/latest/download/altstore-source.json) はこの版のSourceと同一。実機でのAltStore導入・更新は未確認。

公開後、#91と#126〜182（既に終了していた#132を除く）の57件に、この版・該当検証・正式CIへのリンクを追記して完了として閉じた。GitHubの公開Issue一覧を再取得し、対象57件が一覧に残っていないことを確認した。保存用Actions artifactは0件。

### 2026-11-24 開発版の配布終了と独立PDF検証の手動起動

開発版の公開ジョブと非公開draftへの作成ジョブを終了した。過去の公開物と、当時の配布ヘルパーの動作回帰は保持した。正式配布の14事前検査・依存関係・配布ジョブのビルド、照合、アップロード手順を旧 `main` と比較し、開発版の入力・分岐だけを撤去した。製品ソース・README・配布文面に差分がないため、移行コミットでは自動配布を起動せず、Appleの必要な検証を同じコミットから手動起動する。

`ordered.row|独立架空PDF|37669800332` で検証記録を検索し、[過去の実行](https://github.com/n624-dev/takupoke-ios/actions/runs/37669800332) の正例2件・拒否4件と元の実装を照合した。独立PDFの生成・Swiftテスト・条件を維持し、`main` から手動起動できるようにした。iOS Simulator向けビルドでは現行のXcode 27.2と実SDKを使用する。旧ブランチに依存していたOCR検証は手動起動と、任意の一時研究ブランチでの従来のパス条件を用意した。

Linuxで6架空PDFの生成とSHA-256、12ワークフローのYAML、既存OCRジョブの処理とパス条件、正式ジョブの本体・依存関係、テスト登録473件を照合した。手動起動前の新規GPT-6.2 Sol／Highには変更のコード・テスト差分26,116バイト（SHA-256 `41caec2edc19b1d490954b521d03fd2011c349764ff1e8f9485668b41392d37e`）を渡し、変更範囲と検査条件を確認した。

LinuxのPython全349件は既定skip2、失敗0。[mainからの手動実行45336506043](https://github.com/n624-dev/takupoke-ios/actions/runs/45336506043/attempts/1)、source `f384fa3da882a10f97d24d5808061da89f705599` で、Xcode26.6のNative 818件・失敗0、独立PDFは正例2件の正式変換と負例4件の拒否を確認した。Xcode27.2のiOS Simulator向けビルドも成功。従来の研究ブランチ2本の復元用バンドルを空リポジトリで検証し、先端SHAを照合した。正式最新版は `0.1.533`。

### 2026-11-24 #183 共通読み取り境界の初期改修

先行UIブランチ `codex/ios-settings-status-ui` の `4fdaaa5` を基に `codex/issue-183-pipeline` を作成。main `9bffdbf` は先行ブランチの祖先であり、既存UIを含む状態から進めた。確定仕様は既存Issue #183の「利用者確認済みの追補方針」に記録。応答30秒／無進捗60秒／解析120秒／全体240秒、旧I/O終了まで同じファイルを待機、3秒後に最大2回再試行が利用者確認済み。

`MaterialFileReader` に通常／変更／試験／返却のバイト取得・SHA-256・形式／容量検証を集約。読み取りの前後、書き込み前、同期の前後で中止を確認する。読み取り・書き込み・同期が中止後にエラーを返す場合も中止を優先し、実際のI/O障害は保持する。DB・原本のコミット境界は変更しない。`FileRefreshDiagnostics` の単調時計を同期可能な `@Sendable` クロージャへ差し替え可能にした。診断の公開スキーマ・512件上限は維持。

新規ケースは分割ヘッダー／SHA-256／容量上限／空・不正形式、実ファイルのコピーと元ファイル保持、読み取り中止後のbytes／空／EOF、同期中止、遅延I/Oエラー、semaphoreで停止させた読み取りの遅延復帰、注入時計。停止テストは共通reader単体であり、NSFileCoordinator・security scope・モデル／SQLiteの所有権や期限切れの終結を検証するものではない。旧処理が無応答のままならreaderは戻らず、独立した監視と取得／保存の隔離が引き続き必要。今回だけで起動停止を修正したとは扱わない。

事前検索: `tools/test_catalog.py search FileRefresh`／`search Provider` によりmaterial、special、既存Python実行ハーネスを確認。初期差分のLinux Swift限定検査は19件成功（新設境界6件を含む）。レビュー後の最終差分にはさらに遅延I/Oエラーのケースを追加し、全ホスト検査で検証する。既存Python `test_change_preview_actions.py` は8件成功。文書記載のローカルtoolchainは新規環境に存在しなかったため、公式 `swift:6.1.2` コンテナにPython3・SQLite／zlibヘッダー・ホストの信頼済みCAを追加。準備時の未到達はN183-L1に記録し、TLS検証は維持。

Actions開始前に、新規GPT-6.2 Sol／Highでコード差分をレビュー。修正後のコード・テスト・登録差分SHA-256は `2a6815a739ed539b37521a043f80b08710243e2286312c959939d9657a52fbdf`。遅延エラー時の中止優先と注入時計の同期を補強して再レビューし、blocking指摘なし。実行対象は既存test-toolsのportable全体とApple Native host検査（Xcode26.6／27.2（SDK26.5／27.2））。SwiftUI／実Provider経路の統合、iOS26／27操作、全体配布CI、本番監視は今回のホスト検査と区別し、未実施のまま保持する。

最終コード `f0a13c4` のローカル検証: LinuxコンテナSwift6.1.2で全724件・失敗0（FileRefreshTests20件を含む）、ビルド＋実行276.4秒。Python3.12.3の全352件は失敗0・環境条件skip22、273.953秒。テスト一覧482登録、`check --base 4fdaaa5` 成功。SQLite3.45.1／zlib1.3はコンテナのheaderとlibraryを揃えて使用。Draft PR [#184](https://github.com/n624-dev/takupoke-ios/pull/184) は先行UIブランチをbaseにした共通readerの差分で、Issueを閉じない。

追加の利用者確認: 解析120秒・全体240秒は通常の自動確認／更新確認／再取得へ適用し、明示的なAI・OCR復旧は既存の専用上限を維持する。Issue本文にも追記済み。

[開発ホストCI 45394935097・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45394935097) はcode `f0a13c47108a408040e7a9044fc8e489cb146a8a` で全終端・成功。portable SwiftとCatalogue／runner契約が成功し、Apple NativeはXcode26.6／SDK26.5およびXcode27.2／SDK27.2の双方で841件・失敗0・skip1。skipは独立temporary PDF cohortを別のnative source workflowで実行する既存ケースで、今回の成功に代用しない。固定239.1のStrict互換baselineも両方で成功。最終コードのビルド＋検査はそれぞれ379.0秒／271.8秒。未選択のApple inventory／Pickerはworkflow上skipで、成功検査には含めない。iOS Simulator操作・実機Provider・全体配布CIは未実施。根本停止の解消／Issue全体の完了／正式配布を意味しない。

### 2026-11-25 #183 共通パイプラインと非配布の統合検証

- 前段の共通読み取りに、4種類のProvider取得・解析・保存の共通処理を接続。差し替え可能なProviderと単調時計、実行IDとファイルごとの段階により、無応答、無進捗、中止後の遅延、重複通知・再試行を再現。期限内の保存開始、開始後の完了またはロールバック、資料と期間の一致を検査する。旧I/Oは同じファイルの取得を待たせ、他ファイルの進行を保持する。
- 設定・ステータスから段階と確認・取得・解析の成功時刻を参照する。行事は元PDF、配信内容レビュー、端末保存版をそれぞれ確認し、元PDF差異は「更新待ち」。/statusの機能情報、公開監視の履歴も独立して取得する。API・たくにん・Windowsの状況は関連Issueに記録した。
- Linux Swift 6.1.2でアプリ本体 `033c479` の738件が成功。Pickerの依存分離後のPython全354件は失敗0、環境条件によるskip22。Picker単独型検査の新ケースは修正前の依存不足を再現し、修正後に成功した。取得制御の実コードを抽出する9件も成功。カタログ489ファイルはコミット済み入力で再照合した。
- [先行する限定UI 45429156784](https://github.com/n624-dev/takupoke-ios/actions/runs/45429156784) はiOS 27の3ジョブとiOS 26の2ジョブが成功。26の資料詳細は外側の期限に達し未完了。[全体CI 45433219714](https://github.com/n624-dev/takupoke-ios/actions/runs/45433219714) のApple Nativeは858件、失敗0、skip1。UI・Pickerの失敗と後続の対応は [失敗索引](ui-test-failures.md) のN183-CI1〜7に記録した。
- [資料と学校行事の限定再検証](https://github.com/n624-dev/takupoke-ios/actions/runs/45446409831)、[配色の限定再検証](https://github.com/n624-dev/takupoke-ios/actions/runs/45447828888)、[Picker依存修正後の全体CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45448844241) を作業ブランチで実行。物理端末でのOneDriveの停止原因と解消は継続確認事項。アプリ公開・サービスの本番反映・Better Stack設定変更を含めない。
- Picker修正版 `cd7bb15` は[ネイティブ858件](https://github.com/n624-dev/takupoke-ios/actions/runs/45448844241/job/138643805053) が失敗0・skip1、[非配布ビルド](https://github.com/n624-dev/takupoke-ios/actions/runs/45448844241/job/138643805162) はiOS 27.0／SDK 27.2の実Picker3件、ホスト858件（失敗0・skip1）、未署名iPhone Releaseビルドに成功。生成物削除を含むジョブ全体が成功。iOS 27の試験資料詳細と学校行事は限定で成功した。変更行の後続操作と配色は失敗索引のN183-CI10・CI11から追跡する。
- [再実行した全体CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45448844241) は11月25日04:24 JSTに終了。検証15ジョブは9成功、5失敗、1取消、公開はスキップ。通常UI AはiOS 26で24件中23件、iOS 27で24件中22件が成功。試験資料詳細は両OSで成功。26では通知取消も成功、27では未応答時の表示に到達した。両OSの変更行は操作を修正する前のテストで失敗し、両OSの通常UI Bは週移動の90ms検査で停止した。手動訂正の一部も失敗または取消。先行回で未完了だったiOS 26の選択訂正は今回成功し、元ファイル変更時の上書き拒否は両OSで成功した。
- [現行の変更行テスト](https://github.com/n624-dev/takupoke-ios/actions/runs/45456001287/job/138665483283) はiOS 27の実操作が415.945秒で完了。再起動後も保持した行を確認し、再編集・再保存と次の起動での保持を確認した。[配色の新しい候補](https://github.com/n624-dev/takupoke-ios/actions/runs/45469907539) とiOS 26の変更行は別途検証する。
- [変更行のiOS 26](https://github.com/n624-dev/takupoke-ios/actions/runs/45456001287/job/138665483854) も629.006秒で同じ一連の操作・保存・再起動に成功。[配色のiOS 27](https://github.com/n624-dev/takupoke-ios/actions/runs/45469907539/job/138714747891) は225.092秒、[配色のiOS 26](https://github.com/n624-dev/takupoke-ios/actions/runs/45475599466/job/138734890050) は既存の長い外側の枠で249.179秒、それぞれ合格。iOS 26の文字コントラストは設定／時間割で標準9.04／9.04、高コントラスト14.10／14.23。いずれも同じUIKit配色修正、SDK27.2と実Runtime。公開を含まない[統合版の全体CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45475328382) を `369c6c8` で実行した。
- [統合版の全体CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45475328382) は11月25日07:01 JSTに全終端。検証15ジョブのうち9成功・6失敗。Apple Native 858件（失敗0・skip1）、iPhoneの非配布ビルドとPicker 3件、元ファイルが変わった場合の上書き拒否と手動訂正3項目の制限は両OSで成功。iOS 26の通常24件が成功し、iOS 27は通常UI Bで学校行事、配色、4資料詳細、Dynamic Typeが通過した。残るジョブの失敗は、26の週移動の描画基準と通知行の照会、26の訂正2件のRunner停止・期限、27のRunner通信断と再取得行の照会。公開はスキップされた。
- 通知行を先に表示するテスト修正後、[iOS 26](https://github.com/n624-dev/takupoke-ios/actions/runs/45491201397/job/138789692431) は実許可と通知1件を確認。[iOS 27](https://github.com/n624-dev/takupoke-ios/actions/runs/45491201397/job/138789692815) は画面操作と要求まで成立後、OS許可の完了を確認できなかった。再取得行を開くテスト修正は [曜日除外の限定CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45498448728) に接続。統合CI以降の差分はテスト・検証記録。物理iPhoneのOneDriveは未確認。
- [曜日除外の限定CI](https://github.com/n624-dev/takupoke-ios/actions/runs/45498448728) は `58a8223`、SDK27.2、iOS 26.5で266.847秒、iOS 27.0で238.142秒。両OSで同一ファイル再取得、変更後に必要な行の確認、既存除外の引き継ぎ、取消と確定、再起動後の保持が成功。限定の成功とは別に、統合版の全体CIには上記失敗6件を記録する。GitHub上で当作業のアプリ公開・配布への反映なし。
- [全体CI 45503335049 試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45503335049/attempts/1) は `40a4c5a`、SDK27.2、2026-11-25 10:04 JSTに終端。前回の6件のうち、両OSの週移動、曜日除外の引き継ぎ、ファイル更新通知、通常UI A、手動訂正全8件を通過。Apple Native 858件（既定skip1）とiPhoneの非配布ビルドも成功。全15件中13成功・2失敗、公開はスキップ。2件は同一の再起動後の配色行照会（N183-CI19）。次の両OS限定では `testNotificationControlsAndAppearance` だけを同じOS・SDKで一回ずつ実行し、実許可、緑・外部ブラウザ、既定と青の再起動後の実表示と保存に到達するか確認する。
- 両OS限定の事前レビューは新規GPT-6.2 Sol／Highで実施。テストに限定した差分SHA-256 `53ab4c8572f75b5ed47825cf54e0ebcc9157682f8f4bb7ce3a64c142d8ea1a4f` を照合し、実ボタンの表示値・UserDefaults観測・再起動と許可の条件を維持していることを確認した。登録489件の対象検査と空白チェックが成功。
- [修正の限定CI 45523762015](https://github.com/n624-dev/takupoke-ios/actions/runs/45523762015) は `697777a`、SDK27.2。iOS 26.5は許可と配色・リンクの保存および再起動後の実表示が成功。iOS 27.0はOSの許可応答を観測できず、修正経路は未到達（N183-CI20）。LinuxのSwift構文検査、UI manifest 44件、通知関連12件、UIランナー18件が成功。次の全体CIは同じ製品と検証のまま、成功実績のある通常UIの先行経路を含め、資料パイプラインと残る設定回帰を同じ実行で確認する。
- [全体45527221520 試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45527221520/attempts/1) は `71ec2dd`、11月25日12:21 JSTに終端。検証15件中13成功・2失敗、公開はスキップ。iOS 27 UI Bで実通知許可と再起動後の設定項目確認が成功。両OS UI A、Apple Native 858件（既定skip1）、非配布のiPhoneビルド・Picker、iOS 27手動4件とiOS 26手動3件も成功。iOS 26の週移動が116.517msで後段未到達、iOS 26の手動明示選択で2欄目の実消去後にAX照会が期限終了（N183-CI21／22）。ソース・合格条件を保持し、この同一実行・コミットの失敗ジョブを新しいRunnerで一度確認する。実行前の新規GPT-6.2 Sol／Highは変更を再照合し、差分ハッシュ `53ab4c8572f75b5ed47825cf54e0ebcc9157682f8f4bb7ce3a64c142d8ea1a4f` についてテストの弱体化なしと確認した。
- [45527221520 試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/45527221520/attempts/2)、同一 `71ec2dd`。iOS 26の明示選択訂正が実入力、採用・再起動後まで成功し、手動訂正8件すべて成功。残るiOS 26 UI BはXcodeが起動済みの対象端末を列挙できず、XCTest開始前に停止（N183-CI23）。13:57 JSTに終端、14成功・1失敗・公開スキップ。同一ソースで端末の実ID指定を保ち、残る1ジョブだけを再実行。開始前の新規GPT-6.2 Sol／Highで実行ソースからのコード差分0バイト（SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`）を照合。
- [45527221520 試行3](https://github.com/n624-dev/takupoke-ios/actions/runs/45527221520/attempts/3) は `71ec2dd`。iOS 26 BでXcodeが対象端末を認識し、週送り、資料詳細、曜日除外が全て成功。通知設定では最初のSwitchに静止接触が配送されたが切り替わらず、許可要求と再起動後の確認に未到達。個人通知ケースの実許可と予約は成功。検証14成功・1失敗、公開はスキップ。iOS 26の当該Bケース限定で既存の実つまみ操作を使い、接触から許可・保存と再起動までを元の判定で確認する（N183-CI24）。
- iOS 26の通知操作候補はSwift構文・UI manifest 44件・UIランナー18件・カタログ489件を確認。新規GPT-6.2 Sol／Highの指摘を受け、静止と移動の両呼び方を合計して一度だけという静的検査を維持した。最終コード・テスト差分SHA-256 `7273dc2fce9a0e5c01c1ad6f83309ef74a448574ed407f5d3868e76e220ff2eb` を再照合した。iOS 27とUI Aは従来の接触経路を使用する。
- [iOS 26限定45553651442 試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45553651442/attempts/1) は `ea7531c`、SDK27.2。対象コードを含む生成アプリのAppleビルドを完了。所有端末の準備直後にGitHub上で取消となり、変更した操作の到達は未確認（N183-CI25）。同じコミットで限定の1件を再実行する。
- [同じiOS 26限定の試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/45553651442/attempts/2) は `ea7531c`、SDK27.2、ケース253.842秒で成功。2つの一意な実Switchで各一回の時刻付きつまみ移動、OS許可2件、配色・ブラウザの実設定、再起動3回後の表示・保存、同じ所有Simulatorでの完了照合と清掃を確認した。先の取消理由は未確定で、開始前の比較は新規GPT-6.2 Sol／Highのコード差分0バイト照合後に実行した。この変更を含む同じ製品・検査条件で、作業ブランチの全体15件を再検証する。
- [全体45557966509 試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45557966509/attempts/1) は `4a08a7a`、11月25日16:56 JSTに終端。検証15件中13成功・1失敗・1取消。iOS 26の週送り、曜日除外、修正した通知・外観（199.749秒）、追加の実OS文字サイズ3件を全体で確認。iOS 27 B、iOS 26 A、手動7件、非配布のiPhoneビルドとApple Native 858件（既定skip1）も成功。iOS 27 Aは表示された初期化ダイアログの操作可判定で停止（N183-CI26）、iOS 26手動3項目はジョブの上限で取消（N183-CI27）。当該ソースの失敗・取消だけを新しいRunnerで再検証する。新規GPT-6.2 Sol／Highは実行ソースとのコード差分0バイト（SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`）を確認した。
- [45557966509 試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/45557966509/attempts/2) は同一 `4a08a7a`、11月25日17:56 JSTに全終端。iOS 27 Aは初期化の確定と新規登録を含む元ケース・全ジョブが成功し、通常UIは両OSのA/B全4件成功。iOS 26手動3項目は準備済みの実アプリからXcodeの最初の起動呼出しが正常復帰せず、訂正操作の前で停止（N183-CI28）。14成功・1失敗・公開スキップ。先の上限停止と段階が異なり、残る1ジョブを同じソース・条件の新しいRunnerで確認する。直前の新規GPT-6.2 Sol／Highはコード差分0バイト（SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`）を確認した。
- [45557966509 試行3](https://github.com/n624-dev/takupoke-ios/actions/runs/45557966509/attempts/3) は11月25日18:29 JSTに終端し、同一ソース `4a08a7ad743018bd264a3c46f451f144bbd7f1e8` の検証15ジョブがすべて成功。GitHubの試行別APIで全16ジョブの同一SHA・試行番号3・検証15成功・公開1スキップを照合した。[最後のiOS 26手動3項目](https://github.com/n624-dev/takupoke-ios/actions/runs/45557966509/job/139093060268) は375.270秒で、各項目の確認、4項目目の拒否、採用と再起動後、回収まで成功。通常UIは両OSのA/B全4件、手動訂正8件、Native・非配布のiPhoneビルドも成功。試行1／2のXcode・画面照会・時間上限の停止履歴は失敗索引に保存。iPhone実機のOneDrive Providerでの再現は未確認。アプリ公開・サービス本番反映・監視設定の変更は実施していない。

## 2026年11月26日：Issue #185 試験カウントダウンの進捗

- #183の先行実装（PR #184、`8b32576`）から分岐した。テスト一覧のカウントダウン、日付、学校行事、半期削除を照合し、起点の日付境界、年度キャッシュの不足、試験の識別、旧形式、保存失敗、半期削除を架空データで追加した。
- 失敗索引を `CountdownRegistersFollowsCalendar`、`countdown-progress`、`ProgressView`、`N183-CI4`、`N183-CI8` で照合した。既存ケースでは学校行事の初回取得、AXによる操作判定、Xcodeの起動返却に失敗した履歴がある。新ケースは架空の保存済みv2本文を使い、実際のホームと設定を開いて、起点日前の非表示と表示名変更後の再起動を確認する。画面到達と対象要素は実AXで確認し、学校の本番APIへ接続しない。
- LinuxでSwift構文検査とテストカタログ489ファイルを確認した。PythonのUI manifest 44件（既定skip8）、UIランナー18件、テストカタログ14件、ワークフローの差分判定5件が成功した。
- Linux（Swift 6.1.2）でSwiftパッケージ747件、うちカウントダウン21件が成功した。SwiftPMはこの環境に保存されている固定コミットの依存とGRDBのサブモジュールを使用した。iOS専用のSwiftUIコードはLinuxで構文を確認した。
- Linuxで配布ゲートのPython一式354件を実行し、332件成功・環境によるskip22件だった。通知・保存の検証用スタブ不足による初回のエラー4件を修正した（N185-L1）。保存直前の再確認中に試験が切り替わるようにした追加検証も、`2fe1082` のケース単独で成功した。
- [Draft PR #186](https://github.com/n624-dev/takupoke-ios/pull/186) のベースはPR #184の作業ブランチ。iOS 26.5・27.0、SDK 27.2の限定検証を `3adf386` と `2fe1082` で要求した。GitHub CLIとREST APIはHTTP 500を返し、どちらのコミットにも実行は作成されなかった。実機・シミュレーターでの画面操作と全体CIは未確認。アプリ公開、本番反映、監視設定更新は未実施。
- 旧クラス別起点を専用領域に保存できない場合に、未紐付けで旧日付と既存設定を保持する修正を `0294c79` に追加。LinuxのSwift 748件と、保存前の対象照合・入力ライフサイクルの限定検査が成功した。
- 同じ `0294c79` の[限定CI 45710773715](https://github.com/n624-dev/takupoke-ios/actions/runs/45710773715) は SDK 27.2、iOS 26.5で221.670秒、iOS 27.0で137.875秒の実操作を完了し両OS成功。起点日前の非表示、自動起点の表示、ラベル変更と再起動の反映を確認した。
- [全体CI 45714093730・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/45714093730/attempts/1) は `0294c79` で15検証ジョブ中10成功、4失敗、1取消。公開はスキップ。限定の新機能ケースは全体の通常UI Bでも両OS成功。失敗は手動訂正3件、iOS 26の配色メニュー、iOS 27 UI Bのジョブ上限（N185-CI1〜5）。残件を同じコミット・合格条件で再検証した。
- [全体CI・試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/45714093730/attempts/2) は同じ `0294c79` で13件成功・2件失敗、公開はスキップ。iOS 27の通常UI Bと残っていた手動訂正2件が成功。iOS 26の通常UI BはAppleのランタイム取得、手動明示選択は前回より後の3件の状態照合で止まった（N185-CI6・7）。この2件を同じコミットで再検証する。
- [全体CI・試行3](https://github.com/n624-dev/takupoke-ios/actions/runs/45714093730/attempts/3) は13件成功。iOS 26手動明示選択はAppleカタログのネットワークエラー、iOS 26通常UI Bは週送りの描画間隔100.309msが既存90msの条件を超えた（N185-CI8・9）。
- [全体CI・試行4](https://github.com/n624-dev/takupoke-ios/actions/runs/45714093730/attempts/4) で同一ソース `0294c79d6e928c660f571c9ce523318e04df7f6d`・試行4の検証15件がすべて成功し、公開1件はスキップされた。最後のiOS 26通常UI Bと手動明示選択も元の条件で完了。結果は試行別の全16ジョブのSHA・試行番号・結論を照合した。

### 全シミュレーターCIの失敗時スクリーンショット

- [Draft PR #187](https://github.com/n624-dev/takupoke-ios/pull/187) で通常UI、手動訂正、ファイル選択、標準OCR、ASCII OCRへ共通の出力形式を接続。Linuxで通常UI18件、手動ランナー7件、ファイル選択ランナー、OCRランタイム22件、OCRの取消、撮影処理5件を確認した。
- [iOS 27の専用検証45731870539](https://github.com/n624-dev/takupoke-ios/actions/runs/45731870539/job/139615598664) は、元の画面テストのランナーが失敗を返すことと、XCTestから画像が一つだけ出力されることを検証した。ログから復元したPNGは472×1024、129448バイトで、SHA-256の一致と画像のデコード、架空のカウントダウンカードが実際に写ったことを確認した。専用の意図的な失敗を全体CIの合格に合算していない。
- [標準OCR](https://github.com/n624-dev/takupoke-ios/actions/runs/45730020333) と [ASCII OCR](https://github.com/n624-dev/takupoke-ios/actions/runs/45729990968) は、既存の固定製品スナップショットとの一致を維持した専用ブランチで、両OSとも成功した。SDKと推論の比較条件を維持した。
- [撮影変更を含む最初の全体CI 45734255299](https://github.com/n624-dev/takupoke-ios/actions/runs/45734255299/job/139623539027) は `b0dcdf5` でLinuxの配布検査に失敗した。手動UIの後処理を抽出する既存テストのコマンド代役が、追加の撮影呼び出しを未登録として終了コード99で止めた。元の終了コードと後処理の順序を検査し続け、撮影の失敗と取消時の挙動も代役に反映する。iOSのジョブは未実行。
- [撮影対応を含む全体CI 45736484307・試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/45736484307/attempts/2) は `99fa7e2d8d8f28f826c726bd08bfe18a132aae07`。GitHubの試行別APIで同じソース・試行2の検証15件すべて成功と、公開1件のスキップを確認した。試行1のiOS 26通常UI Aの週送りは元の合格条件のまま、試行2の新しいRunnerで完了した。試行1では同じケースの実際の失敗時にXCTestのPNG出力も確認した（N187-CI6）。製品コードはPR #186の `0294c79` と同じ。

## 2026年11月26日：iOS統合版の配布検証

- READMEの文言修正を含む `main` に、設定・ステータス、ファイル取得、試験カウントダウン、全シミュレーターCIの失敗時撮影を統合した。通常配布ワークフローで、同じソースの配布検査・Native・両OSの通常UIと手動訂正・iPhoneのビルドを検証する。
- `N187-CI6|N185-CI9|N183-CI23|N183-CI27` で失敗索引を照合した。週送りの接触・描画間隔、ランタイムの列挙、手動訂正のジョブ期限の履歴を確認した。統合元の前回全体CIから、アプリ・テスト・ワークフローの内容は同一で、公開は通常の `main` 経路を使用する。
- 公開前レビューで、旧版の起点日が時間割の読込中に未紐付けとして確定する条件と、アクセス許可のない旧資料で手動確認を成功扱いする経路を確認した。読込中は移行を保留し、手動確認には既存の選び直し案内を出す。試験・返却の手動確認も手動の処理理由を記録する。既存のカウントダウン移行テストと試験・返却の取得テストを拡張した。

## 2026-11-27 統合候補の行事配信版の有効期限

限定CI前の差分レビューで、最後に観測した配信版を現在の一致・レビュー確認済みの判定に使うと、有効期限後や最新応答で対象年度がない場合にも正常表示が残ることを確認した。現在の表示は専用の行事版確認結果から判定し、過去の記録は端末保存版に対応する最終レビュー日時として表示する。Better Stackの監視取得日時と行事版の有効期間は独立して扱う。期限切れ・最新応答で版が欠落した場合に、過去の観測は残るが現在の版が得られないことをSwiftの回帰で照合する。

## #124 ライトモードの操作に同じ黄色を適用

0.1.560の実機報告では、設定アイコンは黄色、操作リンクと選択値は青、オンのスイッチは緑だった。ライトモードで黄色だけ共通tintにnilを返し、選択タブの文字には別の暗色を適用していた。操作文字・オンのスイッチ・選択タブをアイコンと同じsRGB #FFCC00にそろえる。

失敗索引の「黄色」「yellow」「タブ」からN183-CI9と45469907539を照合した。過去のテストが要求した青い操作部品と暗いタブ文字を、今回の実機確認で決めた実画素の検査へ変更した。架空データの設定画面で選択値・初期設定・データ取得操作・スイッチを対象に加え、他色への切替、週の保持、再起動、高コントラストの検査も行う。

## #240 時間割変更表にある「全」の自動解析

版15は「全」を空のクラス配列に変え、その行を常に確認待ちにしていた。版16は変更日の学校年度で展開する。2026年度の2〜5年は単独行・明示クラス混在・複数学年・行除外・個人訂正解除を実際の架空XLSX経由で確認する。未確認年度、1年・専攻科、未確定学年を含む範囲の検証も維持する。Windows側の同じ期待結果は [#54](https://github.com/n624-dev/takupoke-win/issues/54) で追跡する。

Linux SwiftでSQLiteへ旧正常結果と版15の失敗を保存し、再起動・中止・版16での再解析・再起動後の原本行と展開先を検査した。通知は同じ行の複数所属、同じ内容の別行、行の並べ替え、実際の撤回、旧比較データの保留通知を対象とする。PDFクラス順序を照合する独立した生成テスト6件は成功。Python回帰382件は失敗0、環境条件によるスキップ2件。関連する失敗索引を「unknownAll」「時間割変更」「SQLite」「共有行」で検索し、SQLiteの現在原本への保存条件と新しい移行ケースの差を記録した。

Apple環境では ordered-row-proof-native の全SwiftパッケージテストとSDK 27.2のアプリビルドで、PDFクラス定義の互換性・SwiftUIの表示経路を確認する。架空データはリポジトリ内の共通ケースを使用する。

Linux Swift 6.1.2では810件すべて成功した。移行後の通知対象と可視性の指紋が一致する検査を追加し、このケースも再実行して成功した。

統合前の#240限定は [Apple NativeとSDK 27.2ビルド](https://github.com/n624-dev/takupoke-ios/actions/runs/46372525538) の2ジョブ成功。統合時に旧比較データと新版の変更表が同時に届く場合の誤通知を修正し、同内容の複数所属の行が1件増えた場合は1件を通知することも検証した。Linux Swift全811件が成功し、最後の件数アサーションを加えた変更通知23件も再実行して成功した。

#241 の追加検証では、同じ時限に全クラス共通の変更と留学生だけの変更がある架空の変更表を用いた。保存、表示対象変更、取り下げの後にも対象者が見られる原本行だけを通知件数に含め、旧版で予約・配信した通知IDを移行後も保持する。変更一覧は共通行から対象クラスごとの詳細を開けるようにし、ホームの共通行からもそのクラスの詳細に移動できる。原本行の区別と所属順を検査する。Linux Swift 6.1.2で通知24件成功、通知設定のPython検査16件成功。week-change-details は単一クラスでホーム・週・変更一覧の実操作を検査する。複数クラスのメニュー操作はこの既存ケースの対象外。

## #242 時間割変更表の自動展開・部分採用

基点は公開版 0.1.563 (563.2) の `3236cc333455a220719f09a07165ff2c7a867d34`。未変更の公開ソースを Linux Swift 6.1.2 でビルドし、架空XLSXで再発を確認した。回帰検査 `testIssue242FailureIn563_2` は、学 年「1」・学科・クラス「全」の7行、「1〜3」・「全」の1行、「2〜5」・「全」の1行、学 年「3」・学科・クラス「IT」の1行を独立に生成した。公開版の確認事項は8行で、通常解析と個人修正の採用は最初の `unknownAll` で停止した。既知の行だけの対照は13レコードを得た。1件成功。資料は架空入力のみ。

| 受入項目 | ローカルで照合する根拠 |
| --- | --- |
| 1〜5年・AI・複数学年、境界、表外の範囲、逆順、区切り、明示指定 | `testCatalogTargetsThroughWorkbookAndPersonalReview` は共通JSONの26ケースを実XLSXで通常読取・個人修正の両方に通す |
| 部分定義・独立性・未定義年度・不正資料の拒否 | `testInjectedPartialCatalogUsesSameResolverInBothWorkbookPaths`、`testConfirmedAllIgnoresOtherRowsAndRemovalOfPersonalOverrideRestoresCatalog`、`testUnconfirmedSchoolYearRequiresAnExplicitAnswerRegardlessOfOtherChangeRows`、既存の同義列・曜日・型・ヘッダー・制限検査 |
| 更新・起動時の移行、同じ保存原本、通常PDFとProviderなし | `testSQLiteReparsesRetainedWorkbookAfterVersion15And16UnknownAll` は版15/16の失敗を実SQLiteに用意し、再起動後に自動復旧の対象判定と端末コピーの再解析を検査する |
| SQLiteの部分採用、取消・保存失敗・競合、再起動後の前回結果と今回結果、初回確認待ち、プレビュー | `testSQLiteAdoptsPartialWorkbookAndKeepsOnlyAffectedPreviousResults` は原本、展開、確認待ち、元版、該当時限への適用、確定した変更の優先、通知用の採用を一緒に検査する。`testRetainedPeriodsFollowUnknownTimesAndCannotReturnAfterWithdrawal` は時限不明の前回結果の保持、版の重複、連続した部分採用での撤回済み時限の扱いを検査する。`testFirstPendingOnlyImportExposesOnlyExistingSelectableClasses` は通常PDFと前回結果を持たない初回の確認待ちを、設定済みのクラスIDだけで時間割とプレビューの対象にできることを検査する |
| 両所属の適用段階、同一時限の別授業、同内容の別原本行、休講・補講・変更・教室変更、連続時限 | `testSharedXLSXRowIsAppliedOnceToTheSameLogicalLessonPerPeriod`、`testDifferentLessonsAndDifferentOriginalRowsRetainSeparateApplications`、`testSharedLessonInParallelSlotsStillLeavesEachDistinctEffect` が共通の変更適用計画の件数と各所属の適用内容を確認する |
| 保留範囲の誤撤回、確定範囲の通知、再起動・再解決・個人修正 | `testPartialComparisonDefersUnconfirmedNoticeAndContinuesOtherUpdates` は通知比較基準・送信待ちを別の状態で保存し、解決時の従来の通知ID、実際の撤回、同じ原本の個人修正と次回比較基準を検査する。`testUndoOfPersonalTargetLeavesUnknownOriginalPending` は解除した個人指定が表示・通知比較に残らず、原本は確認待ちへ戻ることを確認する。`testUndoFollowsARestoredPersonalTargetAcrossWorkbookDigests` と `testExplicitExclusionDoesNotReturnFromTheSamePendingSlot` は移動行の修正解除と明示除外を検査する。`testMovedExplicitExclusionDoesNotRestorePreviousConfirmedRowAcrossDigests` は別の版で行が移動しても、選択元と変更前の原本行を一意に照合できる除外が旧結果や通知比較へ戻らないことを検査する。`testHeldNoticeResumesEvenWithAnotherConfirmedChangeInTheSameSlot` は同じ時限の別変更が送信前でも保留通知を再開し、通知センターで受け付け済みの比較IDを外して残る変更だけを送れることを検査する。`testSpanningWithdrawalIsIssuedOnlyForConfirmedPeriods` は1・3限の旧変更と1限だけの確認待ちで、3限の撤回、再起動後に重複なし、1限解決時の比較と同一通知IDを検査する。既存の版移行・移動・重複・対象変更検査も使う |
| 原本更新と個人修正が同時に採用される場合 | `testChangedWorkbookManualRescueNotifiesOnlyVerifiedSchoolUpdates` は架空XLSXの新版で学校が追加・変更・撤回した行、教室の個人訂正、欠落学年の個人補完、行の除外と解除を同時に保存する。内容が同じ別原本行の除外を解除しても通知を増やさず、再起動後も訂正した内容を次回比較の基準にする |
| Apple UI、実機、公開、Windows | 下記の未検証事項 |

UI失敗索引の検索語は `WorkbookEditor|change-editor-row|内容を確認・修正|時間割変更|再起動`。N183-CI10の再起動後の操作行の方向と、通常Aの `change-editor-row-4` の接触取消を照合した。今回の追加シミュレーターケースは行訂正に依存しない保存済みXLSXの自動復旧で、該当クラスのホーム・週・一覧・詳細の前回結果と確定変更、無関係なクラスのホーム・週、再起動後の状態、次の資料での対象確定を実画面から検査する。既存の訂正入力・除外・確認・取消の判定を維持する。

- Linuxで対象SwiftUI・XCTestの構文とテスト登録を検査する。Apple SDK 27.2でのビルド、iOS 26/27の実UI確認、通知センターでの実配信は未実行。追加ケースは Apple 限定 `change-target-upgrade` に登録した。
- 563.2 からの物理iPhoneでの更新・復旧、AltStore用IPA/Sourceのビルド・公開とコミット・版の照合は未実行。学校の記号の詳しい意味は未確認。確定済みのアプリ側の解釈を使用する。
- Windows #54 は #242 を参照している。Windows の `3e1b0fc6af06dd799b0575b881c5c719c971614b` では同学年の他行を対象推定に使用し、未解決で停止する。対応する grade-targets fixture は未登録。#242 を正本とする [共通ケース](../tests/fixtures/grade-targets.json) とのC#結果照合・完了判定は未実施。[Windows #54](https://github.com/n624-dev/takupoke-win/issues/54)

Linux Swift 6.1.2の直前スナップショットは全818件成功。最終の `4a1fd32d` と一致する製品・テストソースで、XLSX・時間割・通知比較・ステータスの対象165件がすべて成功した。最終版全体の実行は別途開始した。差分のSwift構文、空白検査、テストカタログ497ファイルの照合は成功した。

Pythonの全体382件では、通知状態のテストダブル不足2件、iOS 26ランタイム準備の架空子プロセスの15秒超過2条件、環境によるスキップ2件を観測した。通知のダブルを製品の保留状態に合わせた再実行は16件すべて成功した。ランタイム準備の別起動と、新しい日付fixtureを反映したUIマニフェストの再実行を開始した。

Linux Swift 6.1.2で、修正コミット `4a1fd32d` と一致する製品ソース・テストの全824件が成功した。テスト用の日時固定スタブを追加した後、UIマニフェスト52件も成功した。Runtime準備の先行タイムアウトを個別条件で再検証し、検査の完了を確認した。これらにApple環境での画面検証と実機アップデートは含めない。

追加レビュー後は、Linux Swift 6.1.2で全826件が成功した。同じ時限で未送信の2通知が重なり、一方のOS受付を確認済みの場合も残る通知を再開する。通知の実メソッドを抽出したLinuxテストも成功した。今回のSwiftUIは構文を確認した。

新版の個人修正を含む最終コードは Linux Swift 6.1.2・SQLite 3.53.4 で全827件、対象205件ともに成功した。通知ライフサイクル、変更プレビュー操作、UIマニフェストのPython検査77件も成功した。Swiftの構文、テストカタログ497ファイル、差分の空白を照合した。基点 `f96d67e2` に対する `Takupoke` と `tests` のバイナリ差分SHA-256は `a2c66460c43b1d86de5794ff981c481cdfae06420d3976b8cf0896c0b4c2add8`。

基点 `fe27129e` で2件の追加回帰を再現した。`testInvalidWeekdayRescueDoesNotWithdrawThePreviousPersonalSubject` は原本の科目が変わらない行を曜日訂正して採用し、個人訂正後の以前の科目を撤回通知せず、同時に届いた別の確定変更だけを通知することを検査する。`testConfirmedDepartmentChangeSupersedesOnlyTheIdenticalRetainedHomeroomLesson` は両所属にある同一授業について確定変更を一度適用し、別の並行授業への前回結果と、新しい変更の詳細に載る旧原本の参照を検査する。Linux Swift 6.1.2の対象222件、名称のPython検査2件、Swift構文、テストカタログ497ファイルと空白検査が成功した。`fe27129e` に対する `Takupoke` と `tests` の差分SHA-256は `39c0cd0dd77eca7cad7aee2b0cdb7ac8b8fda30be4d512ca0bd55bb8179dbe3c`。

`1d1a6ed6` のLinux全829件では失敗0。後続のレビューでは、ホームルーム側の前回休講を抑止した後に、同じ授業を変更前の通常授業としてホーム・週へ再表示する経路を確認した。両画面で使うブロック生成に、学科側の確定変更が適用される同一授業を渡し、並行する別授業の前回変更を維持する。同じ回帰で、両所属の表示ブロックが今の変更1件だけになる場合と、別授業への前回変更も残る場合を確認した。詳細の前回結果はホーム・週・変更一覧の各選択範囲に絞り、未選択の別ホームルームと学科単独の場合を検査した。Linux Swift 6.1.2の対象222件、Swift構文、テストカタログ497ファイルと空白検査が成功した。`1d1a6ed6` に対する `Takupoke` と `tests` の差分SHA-256は `2dc4ec6d484b8a9f70ef6ea702eaa727456658f1938fa62cbab3bc72700db4f4`。

## 2026-12-02 任意OCR訂正を外して別の項目を選ぶ操作（#206）

- 既存の `testSelectedHighConfidenceFieldsRetainInputsRejectFourthAndSurviveRelaunch` に、3項目を確認して4件目の拒否を確認した後、任意の教室訂正を画面の「訂正対象から外す」で解除する操作を追加した。科目・教員の入力と確認状態の保持、プレビューでの教室原文の復元、別の教室を同じ試行で選べることを照合する。採用時と再起動後に3件の訂正値と検証結果を読み戻し、解除した訂正が採用記録に含まれないことを確かめる。
- 失敗索引で `#206 |ManualAssistanceChecks|testSelectedHighConfidenceFieldsRetainInputsRejectFourthAndSurviveRelaunch|高信頼` を検索した。#206の3件成功はSwiftの証拠・件数制約の検証で、この実ボタンを操作していない。PR #238のジョブ140453704349・140453704352は選択候補の画面照会と送信後の確認待機で停止した。今回は既存の実ボタン探索、確認画面の状態照会、保存証拠を使用し、画面から消えかけている旧3項目を解除後の2項目として扱わない。
- Linux／Swift 6.1.2でUIソースの構文検査、手動訂正関連のPython 52件、テスト一覧の `check --base 3236cc33` が成功した。iOS 26.5・27.0の画面操作は、SDK 27.2の `manual-input-native-probe.yml` で同名ケースを実行して確認する。

限定CI [46827927631・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/46827927631/attempts/1) の `c890621c` は両OSの実操作を完走しなかった。iOS 27.0／SDK 27.2は3回目の訂正確認ボタンのヒット点をXCTestが再取得できず停止した。iOS 26.5／同SDKは4項目目の拒否と解除の準備まで進み、準備込みのRunner上限2400秒で停止した。両方とも解除ボタンは未操作。画面・時刻・先行実行との比較は[失敗索引](ui-test-failures.md)に記録した。

候補では従来ケースを両OSの必須に保持し、解除・交換を `testWithdrawnOptionalCorrectionFreesSlotAndStaysOutOfAdoption` へ分けた。架空OCRで必須2項目を実編集し、プレビューで任意項目の実メニューを開いて3項目にする。4項目目は一度拒否され、解除後に同じ項目を選び直せることを確かめる。必須の入力・確認状態、除外した教室の原文、採用時と再起動後の検証済み訂正の完全一致を要求する。既に観測した実ボタンの中央へ一度だけ接触し、プレビューや項目の変化を別に検査する。両OSのケースは公開前の16検査と開発版の17検査に含めた。

Linux／Swift 6.1.2で手動訂正関連52件、UI manifest 52件、リリース関連32件、配布31件、ワークフロー対象6件に失敗・スキップなし。XCTestのソースと実生成関数の出力を構文検査した。Bash構文、既存のRunnerラベルを指定した両ワークフローのactionlint、カタログ497件の `check --base c890621c`、差分の空白検査が成功した。Appleのプロジェクト全生成・ビルドと実接触は、SDK 27.2でiOS 26.5・27.0の新旧ケースを個別に実行して確認する。
分割版 `c9fccfb7` の解除ケースはSDK 27.2の両OSで成功した。実解除ボタンを押し、元の教室の文字、残した2項目の入力と確認、同じ第4候補の選択、採用結果と再起動後の訂正記録を検査した。[iOS 26.5・1428.058秒、準備と清掃込み2393.9秒](https://github.com/n624-dev/takupoke-ios/actions/runs/46837730320/job/143310241087) · [iOS 27.0・1449.442秒、準備と清掃込み2085.7秒](https://github.com/n624-dev/takupoke-ios/actions/runs/46837730320/job/143310240687)

同じコミットの従来ケースはiOS 27.0で1223.689秒で成功した。iOS 26.5は4項目目の拒否と実採用、保存直後の記録まで通過し、再起動後の照合前に準備込み2400秒の上限へ達した。両OSとも教室編集の直後に、下方の科目確認ボタンを上方へ探して一覧の先頭まで戻っていた。次の候補では従来ケースのその操作だけを、製品の項目順に従って下方から始める。iOS 26.5／SDK 27.2で、同じ手順・上限のまま再起動後の照合とXCTestの完了まで届くか確認する。[iOS 27.0](https://github.com/n624-dev/takupoke-ios/actions/runs/46837735534/job/143310258559) · [iOS 26.5](https://github.com/n624-dev/takupoke-ios/actions/runs/46837735534/job/143310259157)

方向だけを変更した候補は、Linux／Swift 6.1.2でXCTestソースの構文、手動訂正関連52件、カタログ497件の `check --base c9fccfb7` と差分の空白検査に成功した。候補の実機能の結果は上記の `c9fccfb7` と区別する。

## 2026-12-02 時間割と警告の統合検証（#242・#243・#206）

- 基点 `3236cc33`。初回の統合候補 `36488cdf` はLinux Swift 6.1.2・SQLite 3.53.4の全836件が成功した。Python全394件は失敗0、環境によるスキップ2件だった。
- 追補 `212ce033` のSwift対象9件は全件成功した。新版原本の確認済み変更と個人補正を分けた通知、両所属の共有授業で確定した変更を一度だけ適用して別授業と旧結果の参照を残す投影、重なる連続授業の一般枠と留学生枠の配置、保存済み資料とSHAが一致していても失敗を案内する表示状態を確認した。未確定の前回結果と確定0件も区別した。
- `255c5533` までのPython検査はUIマニフェスト52件、アプリのランナー19件、手動訂正生成21件とランナー7件、配布32件と公開ゲート13件、失敗時撮影7件、画像と承認の照合11件に成功した。リポジトリのカタログ507ファイル、Bash構文、全コミットの空白も確認した。
- Linux標準の `plutil` で未対応のOpenStep形式変換だけを一時的なFoundationの変換で補い、実際のアプリと手動訂正の生成器で両方のXcodeプロジェクトを生成した。生成されたSwiftソースを全件構文検査した。対象環境での型検査・操作・画像撮影はAppleの実行で確認する。
- 実行時の領域・状態・復旧を確認する209件を撮影台帳に登録した。検索語 `FirstFailedSpecial|change-pending-targets|persistAndRequireProof|capture_failed_simulator_screen|plutil` で既存のN96・N190、#242の日時fixture、#206の採用証明と失敗索引を照合した。Linuxの画像照合は架空のコマンド出力を使う。対象コミットのApple Simulator画像、両者の直接レビュー、実機更新、AltStore公開はこの記録に含めない。

### #243 週レイアウトの初期データ修正

- iOS 27.0／SDK 27.2の `567fbaff` は週レイアウトの架空データ作成中、SQLiteの解析版の一意制約で停止した。授業カードの測定と成功時撮影は未到達。[限定46842790358](https://github.com/n624-dev/takupoke-ios/actions/runs/46842790358)
- `SimulatorWeekLayoutFixture|savePDFAnalysis|analysis.*UNIQUE|week-warning-layout` で失敗索引と実保存を照合した。重複配置と警告の各ケースは、選んだ授業を初回の解析結果として一度だけ保存する。警告の復旧再起動では通常時間割と行事を読み戻し、試験・返却資料だけを採用する。同じ原本を再解析する別fixtureでは新しい解析日時を使い、旧Parser版を再現するfixtureでは版番号が変わる。授業を置き換えた状態で同じ解析版を再保存する経路は週レイアウトにあった。製品の解析版の制約を使う。
- Linux Swift 6.1.2・SQLite 3.53.4で `testRuntimeRejectsChangedLessonsUnderTheSameAnalysisEditionKey`、`testRuntimeBindsReparseToExactAcquisitionEvenWhenBytesMatch`、`testRuntimeAnalysisRollbackPreservesLastGoodRows` の3件が成功した。同じ解析版で授業を入れ替えると一意制約で拒否され、保存済みデータとメモリ内の前回結果が残ることを確認した。
- c51b8b70の訂正対象探索と6d97f629の前回解析日時の照会を統合した。後者は日時を含む一意の要素を採用し、その要素を撮影に使う。LinuxのUIマニフェスト53件、手動訂正生成21件、画像収集・照合13件が成功した。通常・重複・警告・復旧の各起動条件で実際のfixtureの授業生成を確認した。アプリと手動訂正の生成後のSwift構文も確認した。修正後の実画面と成功時撮影はApple側で確認が必要。

### #243 確定した試験科目・共通時刻と追加撮影

- `examSubjects|commonPeriodTime|N104` で、週・ホームの所属別の適用結果と、カウントダウン・週の共通時刻が使う情報を照合した。同じ試験への確定変更または休講があるとき、選択した別所属の重複した前回結果を、科目名と共通時刻の両方から除く。別の試験、別時限、単独選択で利用できる前回結果は表示する。周辺の資料に必要な時計根拠も照合する。
- `testMergedCardsFromAllSources|N112|SimulatorWeekLayoutFixture` で、週末の入力制約と既存の通常・試験・返却・補講の操作を照合した。通常・変更・試験・返却のカードが同時に表示された標準／拡大、横移動後の土曜補講と日曜行事、復旧後に水曜の同じ時限へ並んだ試験と返却の4件を成功時の必須撮影へ追加した。新しい台帳は213件。既存の授業詳細・復旧経路も通る。
- 公開手順に、Codexによる全PNGの画像別所見、同じPNGを開いた利用者のチャット内での明示承認、公開担当者による両方の元記録と同一SHA・実行ID・試行番号・画像集合の照合を記載した。最新候補のApple Simulatorでの実画面と撮影は未確認。
- Linux Swift 6.1.2で、カウントダウン・ホーム・時間割・共通時刻の111件が成功した。新規回帰では前回の解析版を持つ一部確認待ちの時間割変更を使い、共有試験の変更・取消、別試験と別時限の保持、各クラスの時計が異なる場合を確認した。PythonはUIマニフェスト53件、画像照合14件、公開判定13件、配布32件、アプリランナー19件、手動訂正の生成21件、ワークフロー参照6件が成功した。実際に生成した両XcodeプロジェクトのSwiftソース各218件を構文検査した。

### #246 配布検査の手動採用契約

- `test_assertions_completion_guard_and_result_bundle_remain|persistAndRequireProof|captureAdoption` で過去のN18と `136974cc` の [実行46857443828](https://github.com/n624-dev/takupoke-ios/actions/runs/46857443828) を照合した。旧撮影引数の確認を外し、単項目の再確認値、前回正常結果、正式採用直後と再起動後の完全一致を順に確かめる。2つの採用写真の識別子と、保存の照合後かつ再起動前に撮る順序は生成器の既存検査で確認する。値を変える、前回結果の照合を外す、直後の照合を外す、再起動を外す、再起動後の照合を外す5通りの一時変形はすべて拒否された。
- Debian 13／Python 3.12.14／Swift 6.1.2で配布CIと同じ `python3 -B -m unittest discover -s tests -v` は400件、失敗・エラー0、439.385秒。専用フォント入力を必要とする `CompleteSourceDesignTests` と `FullDocumentSourceTests` の2クラスはスキップした。他に環境起因の失敗はなかった。共有指示の固定バイト・境界、iOSアダプタ、配布CIが指定する9本のBash構文、テスト台帳507ファイル、差分の空白検査にも成功した。実Apple Simulatorの操作は今回のローカル配布検査の対象外。

### #243 iOS 27の直接撮影と後続XCTestの結果

- `c80fa438`、iOS 27.0／SDK 27.2、iPhone 16／ライト／標準文字。直接撮影は架空データの重複カードと週警告をPNG各1枚（1179×2556）記録した。その後のXCTestは高さ測定の浮動小数点差と、最大文字で縦スクロールの始点を得られなかった箇所でそれぞれ停止。標準文字の警告4添付を出力し、最大文字の撮影と復旧には未到達。[実行](https://github.com/n624-dev/takupoke-ios/actions/runs/46850975487) · [直接撮影](https://github.com/n624-dev/takupoke-ios/actions/runs/46850975487/artifacts/15592339915)
- `No visible list label|UI_VISIBLE|ObservedScreenGeometry|testSharedTimetableRectangles` で過去の最大文字の操作を照合。Linux Swift 6.1.2の画面幾何11件で、146pt直下の表現可能な1段だけを許容し、次の値、0.001pt不足、1画素不足を拒否することを確認した。実行ログの見出し枠と本文枠から、架空の可視警告本文と途中まで見えた日付見出しを始点にして移動した場合の端点と最終包含も確認した。修正後の実iOS操作、画像集合の直接レビュー、公開は未確認。
- LinuxでUIマニフェスト54件、画像照合14件、テスト台帳507ファイル、変更したSwiftの構文と差分の空白検査が成功した。

### #243 留学生向けの短い科目表記と長い科目名の撮影

- `testSharedTimetableRectangles|留学生向け|week-rectangles-overlap` で撮影台帳、実カード、過去の重複配置の記録を照合した。月曜3〜4限に短い架空の「留架空C」、4限に折り返しを確認する長い架空名を置く。両方の科目名と一般向けカードが同時に見える実枠で撮影し、留学生表示をオフにしたあと「留」で始まる科目が見えないことを確認する。
- Linux Swift 6.1.2で実際のfixtureの授業生成と既存の「留」判定を実行し、短い表記の値、長い表記、3〜4限の構造を確認した。UIマニフェスト54件、画像照合14件、変更したSwiftの構文、テスト台帳507ファイルが成功した。新しい架空入力での実画面はSimulatorで確認する。
### #246 手動訂正の実画面を撮影する対象

- `manual navigation target|ManualAssistanceChecks+Navigation|captureWarningEvidence|persistAndRequireProof` で失敗索引の #205 と #243、[実行46861139154・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/46861139154/attempts/1) を照合。今回の失敗は製品の警告表示・保存直後の採用証明を確認した後で、撮影用の探索に論理対象を渡さなかったことが原因だった。
- 7箇所の呼び出しから8つの撮影名を付ける。6箇所の本文照会には実ListのStaticTextと正確なラベルを使い、専用IDがある場合はそのIDも指定する。単項目と差し替えの採用は共通の呼び出しで別名を付ける。解除後の確認行には実Buttonのラベルと専用IDを指定する。現在の一意な対象が操作可能で、観測した表示領域に全体が収まる場合だけ前景のアプリを撮影する。原本変更、上限、実解除、原文復元、採用前後と再起動後の確認は同じ手順で実行する。
- Debian 13／Python 3.12.14／Swift 6.1.2で `test_manual*.py` の53件、テスト台帳507ファイル、生成器が出力した手動Xcodeプロジェクトの218 Swiftファイルの構文検査が成功した。追加した撮影契約は基点 `8fea9834` の未指定の探索を拒否した。実iOS 26.5／27.0・SDK 27.2での撮影と再起動後の確認、および画像の直接レビューは候補のCIで確認する。
- 手動訂正単独候補では同じ環境で配布CIと同じPython全体401件を468.527秒で実行し、失敗・エラーは0件だった。専用フォントが必要な2クラスはスキップした。実際の探索と撮影関数を抽出した一時Swift検査では、正確なラベルまたはIDを持つ3種類の可視対象を受理し、別の型・ラベル・ID、重複、表示領域外、操作できない状態、背景状態では画像を保存しなかった。

### #243 通知の許可を拒否した後の案内

- `notification-auth-denied|notification-settings-not-requested|checkPermission|permissionMessage` でN118と [iOS 26.5の許可検査](https://github.com/n624-dev/takupoke-ios/actions/runs/46861139154/job/143393475798) を照合した。OSの拒否後に前景へ復帰しても案内を保持し、両方OFFの配信判定はOSの照会や送信を行わない。許可が確認できた時点で案内が消え、スイッチは利用者の選択を待つ。実OSダイアログ、許可しない操作、拒否後のOFF・案内・設定ボタンを確認する既存XCTestを維持した。
- `Native editor must contain the complete input|field-edit-changed` で通知日欄の削除直後に古い値を返した先行例を照合した。カウントダウン通知日の実フィールドが存在し、文字列の値を取得できるまで待つ。空欄と未取得を区別し、入力1回、無効なときの保存拒否、保存後の照合を保つ。
- Linux Swift 6.1.2・Python 3.12.14で通知ライフサイクル16件、UIマニフェスト55件、配布32件、テスト台帳507ファイル、変更したSwiftの構文検査が成功した。実入力判定を抽出したSwift検査で、欠落・異種・古い値を拒否し、観測した空文字列と数値文字列を受理した。候補の通知許可ダイアログと案内の撮影はApple Simulatorで確認する。

### #243 週の警告の開閉と影響範囲

- 基点 `2f9f0788`。`testTimetableWeekWarnings|No visible list label|UI_VISIBLE|plutil` でN190およびiOS 27の限定46850975487を照合した。標準文字では、画面をスクロールする前に警告行と通常授業が同じビューポートに収まることを検査する。3件から開閉し、非連続日の試験・返却・曜日振替の範囲、実ボタンから入った試験資料の識別コード、保存済み資料復旧後に残る1件、次週の0件を検査する。最大文字では実表示の警告本文・対象の日付・見出しを縦移動の始点候補にする。標準・最大文字の全画面と警告部分を含む12件を追加し、必須撮影台帳は225件になった。
- Linux Swift 6.1.2でFoundationの一時OpenStep変換を使い、実際の架空アプリ生成器でXcodeプロジェクトを生成した。生成アプリのSwift 213ファイルとUIテストのSwift 14ファイルの構文、UIマニフェスト54件、アプリランナー19件、画像台帳と収集14件、配布32件、時間割の変更名2件、変更確認の既存9件、テスト台帳507ファイルの基点差分確認に成功した。iOS UIKit／SwiftUIの型検査、Simulatorの操作・撮影・直接レビューはApple側の確認が必要。
- Linux Swift 6.1.2／SQLite 3.53.4では `SpecialAvailabilityTests` 6件と `TimetableScheduleTests` 58件が成功した。読み込み中・中止の除外、未反映・解析失敗と前回結果を区別した要約、試験・返却の一部未反映、非連続日と対象クラスの集約を確認した。
- `f01048e5` の小型端末向け初期画面要件を静的に点検した。架空の火曜1限には連続カードとは別の科目を置き、初期スクロールを許可せず、実測したカード内部の文字枠をネイティブのカード位置へ対応させて本文・グリッド・カードの交差領域内に収まることを確認する。別の科目、後続の実スクロールでのカード全体、試験・返却の重複、225件の必須撮影は維持する。

### #247 端末内通知のローカライズ

- `testChangedDataProducesOneLocalNotification|testNotificationControlsAndAppearance|CountdownModel|expirePrivateNotices` で、N183-CI16〜17、N183-CI24と、学内資料の切替と同時に完了した公開通知の取り消し記録を照合した。今回は通知操作・許可・更新判定を維持し、既存の予約の文言だけを同じIDと日本時間の日時で置き換える。
- Linux Swift 6.1.2で通知のライフサイクル16件とUIマニフェスト54件が成功した。通知センターのテストダブルで、旧予約の通知文の置換、利用者の予定名・同じトリガーと付属情報の維持、置換失敗後の再試行、再照合時の重複なし、無効化と同時に受け付けた置換の取り消しを確認した。Swift構文、テスト台帳507ファイル、差分の空白も確認した。
- Appleの通知センターでの言語選択、日英の複数形、バックグラウンドと実配信はiOS Simulator・実機で確認する。

### #247 バックグラウンドの通知とアプリ言語変更後の予約通知

- `testChangedDataProducesOneLocalNotification|testNotificationControlsAndAppearance|SpringBoard|expirePrivateNotices` で、N183-CI16〜17と学内資料の切替後に完了した旧予約の回帰を照合した。以前の通知試験は前景での1件と保留予約の照合が中心だった。今回の予約置換は同じ所有者が有効でも時刻・クラス範囲が異なれば取り消す。Linux Swift 6.1.2の実メソッド検査で、遅延受付と通知設定オフ・時刻変更・クラス変更・処理取り消し・保管期限の変更を照合した。
- `localization-notification-background` は日本語・英語の起動ごとに、架空のXLSX結果をバックグラウンド更新の資料取得境界で渡す。Home操作後の実アプリ状態、製品の更新実行時刻、iOSの配信件数、実通知センターの1件と複数件の本文を確認する。iOSによる自動起動の時刻は試験から指定しない。この検査の開始はSimulatorの背景遷移を使う。
- `localization-notification-language-change` は端末の優先言語を英語に保ち、英語で架空学校行事の通知を予約してから、アプリを終了し、iOSのアプリ別言語を日本語に切り替える。通知センターで原文の行事名と日本語本文を確認する。その後の一度の起動で通知ID・タイムゾーンを含む予約日時の記録・実配信時刻・件数を照合する。両ケースは実OS画面を成功したXCTestからPNG添付として記録する。
- Linuxで変更Swiftの構文、通知の置換とキャンセル、XCTestの登録と生成器、ローカライズ・画像台帳を確認した。Xcodeビルド・実iOS通知画面の撮影・配信は候補のApple Simulatorで確認する。

### #247 置換の応答前に配信されるカウントダウン通知

- Linux Swift 6.1.2で実際の通知置換・履歴照合・キャンセルのメソッドを実行した。時刻を進め、通知センターのダブルが配信を記録してから置換の応答を返す。次の確認で未来の予約一覧から消えていても同じ日時・クラスの配信履歴を残し、時刻・クラス・対象が変わった通知や通知をオフにした対象は取り消す。既存の個人・公開用通知の保存期限処理も照合した。
- 実キャンセルで世代を更新して待機中の計画を消す経路と、置換が失敗して元の予定が残る経路を照合した。キャンセルを重ねても有効な予約を保持し、新しい計画で日時が変わった旧予約は消す。配信履歴の条件だけを旧動作に戻した対照は、同じ日時の配信履歴を削除した時点で失敗した。iOSでの実配信は別途確認する。

### #243 週の変更対象範囲の型検査

- `792cbcfd` の [iOS 27.0／SDK 27.2 限定46881348958](https://github.com/n624-dev/takupoke-ios/actions/runs/46881348958) は、変更対象の日付と所属を結合した `scope` の型が `SQL` と推論され、操作前のビルドで停止した。`SQL|joined(separator:)|TimetableView+WeekSection` でN150と照合した。
- Debian 13／Swift 6.1.2のSwift 5モードで、固定GRDB `b83108d1` を設置済みSQLiteヘッダでビルドし、旧版と変更後の製品式をそれぞれ抽出して型検査した。旧版では同じ `SQL` から `String` への型エラーを再現し、結果と補間を `String` と指定した候補は成功した。同ファイルの他の結合式は既存の文字列型の文脈を確認した。UIマニフェスト57件、変更したSwiftの構文、テスト台帳507ファイルの検査も成功した。Appleでの再ビルドと撮影は未確認。
- #247の統合では、日英の対象表示を作る `[String]` と結合後の `String`、基点の共有回帰テストを維持した。固定GRDB `b83108d1` を読み込んで基点 `cb79e3ee` と日英候補の実式を型検査し、型指定前の `792cbcfd` では `SQL` の診断を再現した。候補の実行結果は `11月16日（2_IT）、11月17日（3_IT）`。基点の225件を含む統合前の295撮影項目をすべて維持した。

### #247 カウントダウン通知のキャンセルと学内データ期限処理の重複

- `a00e4d21` で、先にキャンセルしてから学内データの期限処理に進んだ場合に、遅い置換の応答によって変更のない通知が消えることを再現した。11月27日の学内資料切替と、発火時刻を跨いだ置換の回帰も照合した。
- Linux Swift 6.1.2で実際の置換、キャンセル、期限判定のメソッドを組み合わせた。個人予定・架空の学校行事・学内予定、未配信・配信済み、キャンセルと期限処理の順序と反復、変更なし・同一内容の再計画・日時変更・通知オフの96通りを確認した。iOSの実配信検査は別途行う。

### #247 一時的な学内データ不可とカウントダウン通知の履歴

遅いOS応答が戻る時点の通知処理を、以前の予約・履歴の扱いと照合した。

| 途中の処理 | 未配信の旧予約 | すでに配信された旧予約 |
|---|---|---|
| 同じ内容の再計画、または処理のキャンセル | 有効なら保持 | 同じ対象・日時・クラスなら保持 |
| 対象、日時、クラスの変化、または通知の無効化 | 該当する旧予約を撤回 | 該当する旧履歴を撤回 |
| 別の所有者の通知を無効化 | その所有者だけ撤回 | その所有者だけ撤回 |
| 学内データを一時的に読めない | 学内の予約を撤回 | 正時に配信済みの有効な学内通知を保持 |
| 学内データの保存期限が終了 | 学内の予約を撤回 | 学内の履歴を撤回 |

- 学内データの一時停止・期限更新では個人予定と公開学校行事を保持する。期限更新で履歴の撤回を要求した場合は、同じ追加処理に後からキャンセルや一時停止が重なっても撤回する。旧予約の文言置換と新しい予約の遅延受付は別に扱い、新しい予約の遅延受付には従来の撤回条件を使う。
- 基点 `8af76461` では `ApplicationData.prepare` の例外処理から実際の停止処理を通すと、一時的な読込失敗にもかかわらず正時の配信済み学内通知が消えた。Linux Swift 6.1.2の修正版で、実際の準備・停止、未配信／配信済み、追加応答とOS照会の成功／失敗を照合した。繰り返しの期限処理、間に入る取消と新しい時刻、別所有者の無効化、新しい予約の遅延受付も検証対象。iOSの通知センターでの実配信は未確認。

### #243 認証失敗の撮影に写った起動マーカー

- `fixture-ready|準備完了|testAuthenticationFailureIsVisibleInSettingsAndSetup|large-light` でN159と同じ実行の小型端末の失敗を照合した。今回はXCTestを通過し、manifestも欠落0件だった。SHA-256が一致した実PNG6枚を開き、リンク一覧・授業時刻・名称データ・配信データの失敗時と復旧時の5枚を、左上のテスト用「準備完了」と戻る矢印の重なりのため要修正と判定した。初期設定の1枚ではマーカーの描画が見えなかった。[46861139154試行1のlarge-light artifact](https://github.com/n624-dev/takupoke-ios/actions/runs/46861139154/artifacts/15612268759)
- PR #248の `b7413937` と同じ方法で、通常と手動訂正が共有する生成元の起動マーカーの文字前景を透明にした。既存の `applicationReady` 条件、専用AX ID、操作を受け付けない設定、起動を待つ45秒の実XCTestを保った。同種の起動完了ラベルを通常・手動訂正・撮影用の生成元で調べ、該当したのはこの共通マーカー1か所だった。これで認証失敗の両画面・再起動・復旧の既存XCTestが、引き続き起動完了をAXから検査する。撮影に使う警告・操作、目的別の操作用診断、製品の配色は従来どおり。[PR #248](https://github.com/n624-dev/takupoke-ios/pull/248)
- Debian 13／Python 3.12.14／Swift 6.1.2で、透明なTextと既存AX IDを要求する新規契約は変更前で失敗し、変更後で成功した。UIマニフェスト58件、アプリランナー19件、手動UIプロジェクト22件、画像台帳と収集15件、公開ゲート13件、テスト台帳507ファイルの基点差分を確認。Foundationによる一時OpenStep変換で通常・手動訂正のプロジェクトを生成し、それぞれアプリのSwift 213ファイルの構文を検査した。修正後の実Simulatorでは iOS 27.0の `large-light` と iOS 26.5の `small-dark` でAXの起動確認と6枚の撮影を照合する。修正後の実画像は未確認。

### #243 認証取得の状態行の高さ

- `e673d4b6`、iPhone 16 Pro Max／iOS 27.0 (24A434)／SDK 27.2、ライト、最大の標準文字サイズで撮った設定・初期設定・復旧後のPNGを開き、詳細3枚を含む6枚のSHA-256をmanifestと照合した。画像の3画素を1ptとして区切り線の間隔を測ると、注意記号の行は設定と初期設定で約116pt、確認済みの行は約203pt、同じ画面の「更新を確認」行は約59pt。詳細の警告本文は通常の行間で表示されていた。 [実行46861139154・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/46861139154/attempts/1)
- `AcquisitionStatusRow|StatusLabel|testAuthenticationFailureIsVisibleInSettingsAndSetup|scrollDrag` で失敗索引の46861139154の小型端末記録、N47、N96を照合した。旧小型端末の失敗は設定トップの入口が大きなスワイプで完全に収まらず、取得画面の操作に届く前に発生した。今回の高さは取得画面に到達済みの画像で観測した。入口の実枠に基づく有界ドラッグと一意・完全包含・操作可の条件を使い、架空の認証失敗と復旧は元の取得操作を通す。
- 項目名と既存の色付きSF Symbolを同じ行に置き、項目名は表示幅に合わせて折り返せる。状態名は項目名と合わせて1つのアクセシビリティラベルにする。回帰では、設定・初期設定の注意と設定の復旧後で3行の実枠を測り、通常の更新ボタンの高さを基準に8pt以内の中心間隔と表示範囲への同時包含を要求する。状態行の高さと操作領域、右寄りの1回のタップから3つの詳細への遷移、詳細の状態ラベルと既存エラー本文、復旧後の3行の撮影も照合する。対象はiPhone SE（第3世代）／iOS 26.5／ダーク／アクセシビリティ大と、iPhone 16 Pro Max／iOS 27.0／ライト／最大の標準文字サイズを含む。
- Linux Swift 6.1.2で全Swiftパッケージテスト846件が成功した。実際の架空アプリ生成器を使い、製品アプリの複製213ファイルと設定UIテストの参照・構文を確認した。UIマニフェスト57件、アプリランナー19件、撮影台帳と収集15件、配布32件、テスト台帳507ファイルの基点差分検査も成功した。Apple SDKのビルド、行高の再測定、撮影、VoiceOverの実読み上げは未確認。

### #243 標準文字で小型端末の週警告行を測る（2026-12-02）

- `c49d9dae` を基点に、iOS 26.5／SDK 27.2の限定46895276881・試行1で観測した52.5ptの警告行を調べた。「#243 小型画面で週警告の折りたたみ行が高さ上限を超える」に、元画像、検索語、以前の最大文字での停止との違いを記録した。[UIテスト失敗索引](ui-test-failures.md#243-小型画面で週警告の折りたたみ行が高さ上限を超える2026-12-02)
- Debian 13／Swift 6.1.2で製品とUIケースのSwift構文、画面幾何XCTest 13件、UIマニフェスト58件、画像の台帳・収集15件、テスト台帳507ファイルの検査が成功した。既存ケースの44〜52pt、最大文字での拡大、初期の授業文字全体の包含、展開と保存復旧の検査を引き続き使う。修正後のApple SDKビルド、実枠と撮影は未確認。

#### 状態行がそろうまで観測する回帰テスト

- `verifyDataRows|ACQUISITION_ROWS|testAuthenticationFailureIsVisibleInSettingsAndSetup|scrollDrag|Identity Binding` で失敗索引の実行46861139154の小型端末記録、N47、N96、N97を照合した。旧実行は設定の入口を表示する段階で停止した。今回の候補は `c49d9dae` の認証取得画面内を静的に確認して見つけた別の条件を扱う。中央の行を表示した時点では、仮想化された隣接行がListのAX情報に含まれない場合がある。また名称の更新確認の後も、リンクや授業時刻の状態が順に更新される。今回の条件でのiOS実行結果は未取得。
- 既存の `testAuthenticationFailureIsVisibleInSettingsAndSetup` で設定・初期設定の認証失敗と設定の復旧を通す。現在のListの実枠を読み、必要な場合は6回までの有界ドラッグで3行を同時に表示する。各画面では15秒を上限として、3つの正確なラベルが一意で、同じ表示範囲に収まる有効で操作可能なボタンを要求する。最終観測の高さ44pt以上・基準行との差8pt以下、中心間隔の許容差8pt、警告・詳細操作・復旧撮影の既存条件を保つ。宣言・撮影台帳の対応は同じなので既存ケースで検証する。
- Debian 13／Swift 6.1.2で設定UIテストの構文、実ヘルパーと代替AX要素を使った一時検査10条件、既存Swiftの表示範囲検査13件、UIマニフェスト58件、アプリランナー19件、撮影台帳と収集15件、テスト台帳507ファイルの基点差分検査が成功。代替AXでは上下の隣接行の出現、ラベルの段階的な反映、重複・未確定・無効・操作不可の拒否、行高と間隔の失敗を照合した。Apple SDKでのビルドと `warning-boundaries` の iPhone SE（第3世代）／iOS 26.5 と iPhone 16 Pro Max／iOS 27.0 での実List確認は未実行。

### #248 日英の週警告と初期設定の取得状態（2026-12-02）

- `ce9be5c9` に #246 の `1077a4e2` の週警告の余白と状態行の観測を統合した。`testCompactWeekWarningPreview|52\.5|52\.3333|TimetableView\+WeekSection|defaultMinListRowHeight|listRowInsets` でiPhone SEの実行46895276881、iPhone 16の実行46895277148・46906232508・46942100269を照合した。最後の実測52.3333ptは44ptの最小高を指定する前の値と同じだった。警告行の上下余白を0pt、左右を20ptと個別に指定し、ラベルが横幅に合わせて折り返したときは44pt以上の必要な高さを確保する。既存の `testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery` が標準文字で44〜52pt、初期表示での授業文字の完全包含、最大文字での拡大、開閉と保存後の復旧を検査する。展開状態と操作ヒントの既存の日英VoiceOver文言を使用する。[UIテスト失敗索引](ui-test-failures.md#243-44ptの最小高さを指定した後もiphone-16の週警告が52ptを超える2026-12-02)
- `verifyDataRows|ACQUISITION_ROWS|testAuthenticationFailureIsVisibleInSettingsAndSetup|scrollDrag|Identity Binding` でN47・N96・N97、実行46861139154、46933139446と `bd620582` の観測を照合した。46933139446の小型端末では、3回目のドラッグ後のAX照会前に15秒の期限を過ぎた。初期設定では更新を1回操作し、3行を計測してから警告の撮影に進む。アプリの同じAXスナップショットでバー、キーボード、日英の「次へ」／「Next」、List、状態行を観測し、完全に見える行を実ボタンと照合する。既存のケースが一意な正確なラベル、有効性、操作可能性、3行の実枠と高さ・間隔、15秒と最大6回のドラッグ、詳細・復旧と6枚の撮影を検査する。[UIテスト失敗索引](ui-test-failures.md#243-小型画面の初期設定で認証失敗後のデータ行のax枠と失敗画像が異なる2026-12-02)
- Debian 13／Swift 6.1.2／Python 3.12.14で、Foundationの一時OpenStep変換と実生成器を使い、日英のVoiceOverプロファイルそれぞれで製品214ファイルとUIテスト17ファイルのSwift構文を確認した。生成した2カタログを製品と照合し、1,304件の翻訳キーの検査、ローカライズ10件、UIマニフェスト61件、アプリランナー19件、撮影台帳と収集19件、表示範囲のSwift XCTest 13件、テスト台帳516ファイルの基点差分検査が成功した。実際の行観測ヘルパーと架空AX要素による一時XCTest 3件で、日英のフッターに隠れた3行をドラッグ後に再計測する条件と、重複フッター時に実ボタン照会・ドラッグを見送る条件を確認した。Apple SDKでの型検査、実Simulatorでの行高・初期可視範囲・日英撮影・VoiceOverの読み上げは未確認。

### #246 初期設定の状態行と週警告の行余白の統合（2026-12-02）

- `79fea557` のテスト修正を統合した。実行46933139446・試行1のiPhone SE（第3世代）／iOS 26.5では、初期設定の警告へ進んだ後、3回目のドラッグが実際に届いた時点で15秒を超え、移動後のAX枠を確認できなかった。同じ実行のiPhone 16 Pro Max／iOS 27.0は必須の6枚を撮影して成功した。`verifyDataRows|ACQUISITION_ROWS|testAuthenticationFailureIsVisibleInSettingsAndSetup|scrollDrag|Identity Binding` でN47・N96・N97、実行46861139154の設定入口、`bd620582` の一覧観測と照合した。今回は初期設定の「更新を確認」を1回操作し、状態3行を観測してから警告本文へ進む。一度のAXスナップショットから表示を遮る要素と状態行を取得し、完全に見えてから実ボタンを照合する。既存のケースが、一意のラベル、有効性、操作可能性、実枠、高さと間隔、15秒と最大6回のドラッグ、詳細・復旧・6枚の撮影を確認する。[UIテスト失敗索引](ui-test-failures.md#243-小型画面の初期設定で認証失敗後のデータ行のax枠と失敗画像が異なる2026-12-02)
- `1b1b460c` の観測と `50552a67` の週警告修正を統合した。`testCompactWeekWarningPreview|52\.5|52\.3333|TimetableView\+WeekSection|defaultMinListRowHeight|listRowInsets` で、iPhone SEの実行46895276881とiPhone 16の実行46895277148・46906232508・46942100269を照合した。iPhone 16では最小高さを44ptに指定する前後で52.3333ptのままだった。警告行の上下余白を0pt、左右を20ptと個別に指定し、警告のボタンラベルを44pt以上の必要な高さで表示する。既存の `testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery` が標準文字の44〜52pt、スクロール前の授業の文字、最大文字での拡大、開閉、保存後の復旧を照合する。[UIテスト失敗索引](ui-test-failures.md#243-44ptの最小高さを指定した後もiphone-16の週警告が52ptを超える2026-12-02)
- Debian 13／Swift 6.1.2／Python 3.12.14で、生成した架空Xcodeプロジェクトの製品213ファイル・UIターゲット16ファイルの構文、表示範囲のXCTest 13件、UIマニフェスト58件、アプリランナー19件、撮影台帳と収集15件、テスト台帳507ファイルを基点 `14df4480` と比較して確認した。実際のテストヘルパーと架空のAX観測を組み合わせた一時検査12件では、ドラッグ後の再観測、状態の順次反映、重複・無効・操作不可・枠の不一致の拒否、フッターの遮り、行高と間隔の判定を確認した。一時検査の初回は組み立てたSwiftの宣言間の改行不足で、改行を補って12件を実行した。統合後のApple SDKの型検査、Simulatorでの実操作と撮影、週警告の行高と小型画面の初期可視範囲は未確認。

### #243 認証復旧の状態記号を標準の倍率にする

- [実行46945263569・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/46945263569/attempts/1) の `79fea557`／SDK 27.2。iPhone SE（第3世代）／iOS 26.5の `small-dark` は、設定と初期設定の「要確認」各76.5ptおよび警告本文・詳細・離脱を確認した。復旧後の「更新確認済み」3行は操作可能で本文内に収まったが、各79.0ptで、通常行69.5pt＋8ptの上限を超えた。iPhone 16 Pro Max／iOS 27.0の `large-light` は要確認63.0pt、復旧64.67ptで全6枚。小型端末の画像のSHA-256をmanifestと照合した。
- `AcquisitionStatusRow|testAuthenticationFailureIsVisibleInSettingsAndSetup|imageScale|チェック記号|scrollDrag` で `c49d9dae` と実行46933139446の記録、N47・N96・N97を照合した。今回は実ドラッグ後に表示・操作を確認済みで、測定した行の高さが上限を超えた。通常の更新ボタンと各行は同じListの標準部品を使い、個々の記号を表示するImageにだけ `.imageScale(.large)` がある。共有行のSF Symbolを標準の `.medium` に設定する。項目名の文字サイズ・折り返し、状態に対応する既存の記号と色、VoiceOver用の項目名と状態名を含むラベルは同じ。
- 既存の `testAuthenticationFailureIsVisibleInSettingsAndSetup` がこの高さ超過を検出したため、テストを追加せず、同じ44pt以上・通常行との差8pt以下、間隔、全行の表示・操作、警告本文、復旧の必須撮影を再検証に使う。Debian 13／Swift 6.1.2で架空アプリの生成、最終AppChecksプロジェクトの参照、アプリ213ファイルと設定テストの構文、撮影台帳・収集15件とテスト台帳507ファイルを確認した。修正後のApple SDKビルド、実測の行高、撮影、VoiceOverの実読み上げは未確認。

### #243 設定の状態行と標準行の高さを2端末で照合

[限定実行46954833109・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/46954833109/attempts/1) は `4396a3cf09b4942a9144da1105e24cd38e1b05fd` の日本語の設定・初期設定・認証復旧を検証した。実データは使わず、警告と復旧の6枚ずつを記録した。各画面で3行の表示・操作可能性、各詳細への実タップと保存済みデータの説明を確認した。

| Simulatorと設定 | 比較した通常行 | 設定の警告・初期設定の警告・復旧後の各行 | 結果 |
| --- | ---: | ---: | --- |
| iPhone SE（第3世代）、iOS 26.5、ダーク、アクセシビリティの大きな文字 | 69.5pt | 69.5pt | 6枚、259.775秒で成功 |
| iPhone 16 Pro Max、iOS 27.0、ライト、XXXL | 59.33pt | 59.33pt | 6枚、196.981秒で成功 |

Codexは両端末の画像を直接確認した。SEの設定で3種類のエラーを並べた撮影位置では、最後の本文が画面下に続く。各詳細・初期設定では本文を最後まで確認できる。項目名と状態名はアクセシビリティツリーで照合した。VoiceOverの実発話、他言語、および正式な公開対象画像の承認は、この限定実行の対象外。

### #243 週警告を同じ画面の通常行と比較し、iPhone SEで1限まで縦に移動する（2026-12-03）

- 基点 `0722ce8f`。`testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery|testCompactWeekWarningPreview|52\.5|52\.3333|No visible list label` で、iPhone SE／iOS 26.5の46895276881と、iPhone 16／iOS 27.0の46906232508、46942100269、46946417263、診断専用46955918302を照合した。iPhone 16の計測なしの折りたたみ画像46895277148では、クラス選択行の白い面と警告の上下近傍の濃度帯の間隔が、いずれも3倍表示で157px（52.3333pt）だった。固定値52ptは従来のテスト判定で、製品の案内は1行の警告と展開を記載している。計測viewを差し込んだ診断専用ソースでは実警告が74ptになった。診断コードは今回の実行対象に含まれない。[UIテスト失敗索引](ui-test-failures.md#243-標準の週警告の固定52pt判定と診断時のみの行高増加2026-12-03)
- 利用者の判断に従い、通常の週警告ケースは初期の実Listを一度読み、警告Buttonとクラス選択Buttonをそれぞれ所有する一意のCellを実枠で照合する。その2行の高さは画面の実倍率で差1物理pxまでとし、実警告Buttonの44pt、1行の集約表示、実タップと対象日・確認先、最大文字での拡大、復旧確認を保持する。通常のiPhoneはスクロール前の火曜1限の実テキスト全体を引き続き必須とする。
- iPhone SE（第3世代）はSimulatorのモデル `iPhone14,6` と実画面375×667pt・2倍表示をすべて満たす場合に限る。まず折りたたんだ警告の初期の実枠を測り、従来のPNGを撮る。その後、実際に縦に移動し、同じ週の火曜1限の科目・教員・教室と、本文とグリッドの交差内への実テキスト全体の包含を照合する。見出し、余白、状態記号の製品コードには手を加えていない。旧SEの試行は高さ検査で止まり、今回の縦操作と実文字検査はこれからSimulatorで確認する。
- Debian 13／Swift 6.1.2の画面幾何XCTestは14件成功した。新しいケースは3倍と2倍のちょうど1pxを受理し、1pxを超える分数・2px・74pt・無効枠を拒否した。架空Xcodeプロジェクトが参照する製品複製213ファイルとUIターゲット16ファイルのSwift構文、テスト台帳507ファイルの差分検査も成功した。Apple SDKの型検査と、実機・Simulatorでの行や撮影は未確認。
- 同じローカル環境でUIマニフェスト58件と画像収集・照合15件も成功した。配布用ケースと既存の撮影名は従来の登録を使う。

### 日英公開候補へ学校行事と週警告の実画面検査を統合（2026-12-03）

- `d5b7023c` に `e687e95b` を統合した。失敗索引で `settings-status|testEventCacheCorruptionKeepsHealthyYearAndAllowsExplicitRepair|testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList|testStatusShowsDeviceNetworkAndStorageFailures|testRecoveryAdoptionWriteFailureKeepsPreviewAndCanRetry|52\.3333|AcquisitionStatusRow|plutil` を検索した。#246の実行46895096665、N47・N48・N60・N96・N190、#243の週警告実測と設定行の2端末観測を照合した。[失敗索引](ui-test-failures.md)
- 学校行事の専用設定リンクを日英で選び、同じ復旧ケースで4桁の入力、実キーボードの消失、別年度の正常データと警告の保持、再取得と再起動後の結果を照合する。カウントダウンと復旧は現在のシートの表示範囲を測り、ステータスは既存の探索回数を保って端末の2行を探す。iPadは元の互換ウインドウを使う。
- 標準文字の週警告とクラス選択行は実Listで高さを比較し、1物理ピクセル以内とする。iPhone SE（第3世代）の実サイズ・倍率では同じ週を縦にスクロールして火曜1限の科目・教員・教室を照合する。ほかの標準文字の端末では初期表示を、最大文字では既存の拡大と操作を検査する。設定の状態記号と保存処理は日英版の基点とバイト単位で一致した。
- Debian 13／Swift 6.1.2で画面幾何XCTest 15件、Pythonの通常UI台帳61件・撮影と公開条件19件・ローカライズ11件、日英カタログ1,304項目、テスト台帳516ファイルを確認した。Foundationの一時変換で日英の通常・手動プロジェクトを作成し、それぞれ製品側214 Swiftファイル、通常21／手動15のテスト側Swiftファイルの構文と翻訳リソースを照合した。Apple SDKの型検査、実Simulatorの入力配送・描画・撮影、実機は別途確認する。

## 2026-12-03 複数資料が並ぶ週の撮影（#246）

- `testMergedCardsFromAllSources` は標準・拡大それぞれで通常・変更・試験・返却の4枠を同時に表示し、週末は別の1枚で撮影する。表示位置が合わないときは同じ週の実枠を読み、既存の縦ドラッグ計算でリストを移動する。撮影の前に4枠すべてと週グリッドの包含を判定する。横移動や各カードの詳細操作は元のケースで確認する。[失敗索引](ui-test-failures.md#246-複数資料の週表示で標準文字の撮影範囲検査が不成立2026-12-02)
- Debian 13、Swift 6.1.2で対象Swift構文とテスト一覧を確認した。架空の4枠では最後の1件が初期画面の下にあり、既存の縦ドラッグ計算後には4件が同一表示領域に収まった。幅または高さが足りない対照ではスクロール計算が不成立だった。既存の撮影要件とケース登録のPython検査2件が成功した。新しいiOS画面での枠・ドラッグ・画像は未確認。

## 2026-12-02 認証終了後に戻るブラウザー応答（#233）

- `MappingOIDC` の認証ブラウザー開始・継続・中止処理を、架空のブラウザーと明示的に発火する待ち時間で実行した。アプリからの中止と待ち時間切れを別々に起こし、どちらも旧セッションを一度だけ中止した。次のセッションを開始してから旧応答を戻し、新セッション自身のコールバックだけを採用すること、完了後の追加応答が継続を再度完了しないことを確認した。
- Linux／Swift 6.1.2で認証の架空境界検査3件が成功。検査の時間条件は制御された信号で、実機の `ASWebAuthenticationSession` の認証画面、OSのコールバック配送、実際の10分待機は未確認。

## 2026-12-02 Draft PR #245の通常UI・手動訂正の照合

- 同じ時間割訂正ケースはiOS 26.5で424.539秒、iOS 27.0で683.926秒で完了した。両OSで実反映、再起動後の保持、保存済み変更の再編集を確認した。[通常A iOS 26.5](https://github.com/n624-dev/takupoke-ios/actions/runs/46852366520/job/143363122268) · [通常A iOS 27.0](https://github.com/n624-dev/takupoke-ios/actions/runs/46852366520/job/143363122211)
- 既存の高信頼OCR訂正ケースは教室を最後に確認する際、教員から一覧上方へ探し始める。教室編集直後の科目は従来の下方探索を使う。実ボタン操作、独立した三つの確認、4項目目の拒否、採用、再起動と既存の上限を維持する。iOS 26.5の過去の限定成功は1073.824秒で、同じ開始ヒントを持つ別のソースでの観測。 [限定実行](https://github.com/n624-dev/takupoke-ios/actions/runs/46848833790)
- 通知日の訂正では、一度の実入力後に10秒以内に同じTextFieldが返す文字列と入力値の一致を確認する。空欄もAXが実際に返した空文字列で確認する。空欄・入力上限で保存できないことと、保存して両エディタを開き直した際の値を検査する。通知予約のアプリ再起動後の保持は `testScheduledCountdownReservationsUseNativeCenterAndCancelOnlyTheirOwnAfterRelaunch` が検査する。先行実行では削除後の画面は空欄で、AXは直前の7を返した。 [先行iOS 27.0通常B](https://github.com/n624-dev/takupoke-ios/actions/runs/46845439230/job/143339174845)
- Linux／Swift 6.1.2で手動訂正関連52件、UI manifest 56件、変更したXCTestの構文検査、カタログ499登録と比較基点の照合に成功した。両方の候補についてiOSの実操作の再確認が残る。
- 通知日の照会式を取り出したLinux Swift 6.1.2の検査で、取得できない値、文字列以外、古い「7」、欄が見つからない場合を退け、実空文字列と正しい数値文字列で成功することを確認した。XCTestソースでは一度の接触・入力、10秒の照会、保存の既存条件を確認した。Swift構文検査とカタログ499登録の基点比較も成功した。

### 破損カウントダウンの通知取消

- `372f4b18` のiOS 27.0通常Aは、破損警告と再読込を確認し、「通知を取り消す」の接触が届いた後に再試行の案内が出て47.554秒で停止した。`testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration|countdown-storage-preparation-pending|pendingStorageRecoveryIdentifiers` で #134・#157・N183-CI3 を照合した。 [#245全体46892941993・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/46892941993/job/143504830206) · [到達点と過去の比較](ui-test-failures.md#pr-245のios-27通常aで破損カウントダウンの予約取消が完了しない2026-12-02)
- iOS 27.0／SDK 27.2の限定では、`467c862d` の初回準備が「確認中」で約24秒後に停止し、`e6a603b1` の状態を照合する版でも実保留一覧が90秒以内に返らず、両方とも取消確定に進まなかった。`87cf80bf` の同OS・SDKの通常Aは、元の通知経路で取消完了と初期化、実登録、再起動後の表示まで118.219秒で到達した。同じジョブの変更行は失敗した。 [最初の限定46913195868](https://github.com/n624-dev/takupoke-ios/actions/runs/46913195868/attempts/1) · [同じ表示を照合した限定46944934030](https://github.com/n624-dev/takupoke-ios/actions/runs/46944934030/attempts/1) · [#244全体46891711658のiOS 27通常A](https://github.com/n624-dev/takupoke-ios/actions/runs/46891711658/job/143500567566)
- #245からは診断用の事前照会とその合否条件を外した。通常の取消確定で製品が実保留一覧を6秒以内に照会し、XCTestは10秒以内の取消完了文を要求する。破損状態の追加制限、再読込、初期化の取消と確定、登録と再起動の条件は基点 `2ec1f1e8` と同じ。
- `8f3cf78a` の専用 `countdown-storage-service` はiOS 27.0／SDK 27.2の新規シミュレーターで2ケースを比較した。破損復旧では準備の実要求に53.78秒後に応答があり、取消確定前の画面照会で停止した。学校通知では2件の要求が同期復帰し、観測内に応答がなく、初期通知状態の照合で停止した。この比較で通常の取消確定後の照会期限を見直す根拠は得られなかった。 [専用診断46952489430・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/46952489430/attempts/1) · [ケースごとの到達点](ui-test-failures.md#専用診断のios-27で準備応答後の画面照会と学校通知の別ケースが停止2026-12-02)
- Linux x86_64／Swift 6.1.2で通常UIと限定 `countdown-storage` の生成プロジェクトを確認した。基点と一致するテスト・fixtureが選択され、Swift構文検査、UI manifest 56件、UIランナー18件、通知ライフサイクル16件、テスト一覧499登録の基点比較が成功した。通知ライフサイクルは対象の保留予約だけを取り消すこと、元ファイルに書き込まないこと、無応答時の終了と期限後の応答を採用しないことを確認する。現在のPRでのiOS通常Aは未再実行。

### 変更行と通知の操作前の画面照会

- #244の `d6bbbf5d` と `a9f70722` を取り込んだ。`この行を除外|予約済み通知を取り消す|countdown-delete-reminder-0|Timed out while evaluating UI query` でN153・N239と該当する実行を照合した。変更行の4行目、通知取消、個人予定の通知日削除は、現在の対象と可視範囲を同じ実スナップショットから読む。4行目には操作準備の45秒内の外枠・値・有効状態と、内部スイッチの一致・操作可能性を要求し、0.33秒の実操作を一度送る。削除は実キーボードが作る可視範囲で照合し、削除後のキーボード閉鎖と保存を確認する。 [停止箇所と候補](ui-test-failures.md#ios-27の変更行と通知日の操作前に可視範囲の照会が停止2026-12-02)
- 6行目と7行目の学年は、改行による確定後、同じ実スナップショットの値を10秒以内に照合する。通知日の一度の実入力・空文字の照合、通知取消の確定・実照会6秒・表示待機10秒、その後の初期化と再起動の条件も、先行の #245 と同じ。既存3ケースの実入力・実操作と後続の状態検査で、候補の変更範囲を確認できる。
- Linux x86_64／Swift 6.1.2で、通常UIと `rows`・`countdown-storage`・`countdown` の生成、実行対象の登録、変更したSwiftの構文、テスト一覧499登録を確認した。UI manifest 56件、UIランナー18件、通知ライフサイクル16件が成功した。画面型を代替したSwift検査で、4行目の探索と準備はそれぞれ現在の実装を一度のスナップショットで通り、別々の枠照会を呼ばず、内外の値が一致したときに1回だけ0.33秒の操作を送ることを確認した。Apple SDKの型検査と候補の実画面は未実行。

### 公開候補に #245 の通常画面と限定診断を統合（2026-12-03）

- `07096f2f` に `ab6d6fbc` を統合した。失敗索引で `testLinkPreferencesSurviveRelaunch|change-group-value|countdown-delete-reminder-0|予約済み通知を取り消す|matching snapshots` を検索し、実行46963815599のリンク、実行46891711658の変更行と通知日、N153・N239・N242を照合した。既存ケースでは、学年の確定入力、スイッチと内外の値一致、通知取消の実確認と保存、リンクの一度の操作とSafari実本文・閉鎖・一覧復帰を確認する。日英の確認画面と完了の撮影も照合する。[失敗索引](ui-test-failures.md)
- 状態行と週警告の行探索は各ケースの距離と条件を維持する。対象を指定する3操作では、対象・ウインドウ・バー・キーボード・日英のフッターを同じAXスナップショットで観測する。手動訂正の既存日英ケースでは教員・教室とも上方から探索し、同じ採用時の表示順を使う。自然な通知サービスの応答時間と週送りの描画条件は従来どおり実Simulatorで照合する。
- 履歴比較を含む4種類の性能診断はiOS 26・27の手動実行に登録し、通常の検査と公開の25必須ジョブは既存の定義を使う。Debian 13／Swift 6.1.2で日英の通常・手動と、表・ステータス・名称データ・過去ソース比較の計8構成を一時Foundation変換で生成。各215の製品側Swift、通常と診断の22・手動の15のテスト側Swiftで構文を確認した。PythonのUIマニフェスト65件、手動生成器22件、日英文字カタログ1,304項目、テスト台帳518ファイルの差分検査が成功。Apple SDKの型検査、Simulatorでの実操作・撮影・計測、配布と実機は未確認。

### #247 日付fixture修正後のLinuxとiOSの確認（2026-12-03）

- `e32fcd2b` の型修正を含む候補で Linux Swift 6.1.2 の全851件が成功。Pythonは全425件のうち2件が環境条件でskip、Swiftとの並行実行時に模擬Runtime準備 `partial-verifying-stuck` の子プロセスが15秒で停止した。元のテストを単独で再実行すると全モードを145.755秒で完走した。該当テストや待機値に変更はない。
- [iOS 27.0／SDK 27.2 疑似言語の限定実行46964818230・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/46964818230/attempts/1) は型修正済みの診断コミット `98852fda` で成功。Appleの疑似言語オプションが英語を繰り返すことと、実タブが操作できることを検査し、Codexは架空画像1枚を直接確認した。通常英語と公開候補の画像確認には、別の実行を用いる。

### #243 iPhone SEの縦スクロール後に火曜1限を直接確認する（2026-12-03）

- 基点 `a37808df`。`testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery|small-dark-timetable|火曜1限|52\.5` で失敗索引、旧SE実行46895276881と診断専用46955918302、現行の19撮影箇所を照合した。旧SE画像は初期の警告行で止まり、現行の初期画面・展開・最大文字・復旧の撮影には、同じ週を縦に動かした直後の火曜1限を確認する箇所がなかった。[UIテスト失敗索引](ui-test-failures.md)
- 既存のSEケースの実縦操作後に、週と日付、1限の架空科目・教員・教室、実テキストとカード全体の可視範囲を照合してから、観測した同じカードのラベルで全画面を保存する。操作前後の稼働時刻とY座標を、既存のSimulator入力配送ログと照合できるように記録する。入力の追加待機はない。既存19箇所と製品の表示は従来どおり。
- 撮影台帳は299件から300件になった。新しい1件はiPhone SE（第3世代）／iOS 26.5／SDK 27.2／ダーク／標準文字に限り、日本語の `small-dark-timetable` と英語の `localization-26-small-timetable` に各1枚を必須とする。通常サイズのiPhone 16を含むほかの環境は従来の19枚を照合する。既存の正式ワークフローの端末・言語マトリクス、元の単独ケース選択、成果物の名前と3日保存、リリースの依存関係を確認した。
- Debian 13／Swift 6.1.2で、日英の架空プロジェクトの製品複製各215ファイル、UIターゲット各19ファイルのSwift構文を確認した。画像収集と公開レビュー契約21件、UIマニフェスト65件、ワークフロー参照6件、公開ゲート13件、ローカライズ11件、文字カタログ1,304項目、テスト台帳518ファイルの差分検査が成功した。架空アーカイブ対照では日英の片方だけの欠落、別の成果物グループ、別機種・OS・SDK・外観・文字サイズ・疑似言語での混入を拒否した。候補のApple SDK型検査と実際のPNG取得・直接レビューは未確認。

### #243 iOS 27の通知許可の実行比較（2026-12-03）

- 基点 `9bf4d8b0`。`testNotificationPermissionPromptAndDenial|notification-auth-returned|SpringBoard` で先行46861139154、U27、U31、N183-CI20を照合した。旧候補の正式実行46895096665では、iOS 27.0で実スイッチの接触、一回の通知許可要求、SDKの同期復帰まで観測し、45秒のダイアログ照会と許可コールバックは成立しなかった。同じ実行のiOS 26.5は実拒否後の案内まで到達した。 [失敗索引](ui-test-failures.md#246-正式実行のios-27で通知許可ダイアログを再び観測できない2026-12-03) · [iOS 26.5の撮影artifact](https://github.com/n624-dev/takupoke-ios/actions/runs/46895096665/artifacts/15661292541)
- 先行の正式通常BはiPhone 16／iOS 27.0／SDK 27.2／headlessの同じ所有Simulatorで通常画面・設定・VoiceOverの後に実Allowと通知設定の保存・再起動確認が成立した。限定の学校カウントダウンも同じOS・SDK・headlessで実Allowとコールバックを観測した。限定の設定ケースに先行画面を加えた45243562141は許可応答未観測。これらの差からGUIへの変更や事前の許可操作、判定変更で今回の拒否ケースを直す根拠は得られなかった。提示と応答が観測できなかった下位原因は未確定。 [正式通常Bの成功](https://github.com/n624-dev/takupoke-ios/actions/runs/45527221520/job/138915388234) · [限定の実Allow](https://github.com/n624-dev/takupoke-ios/actions/runs/45058953653/job/137320333439) · [先行画面付きの限定](https://github.com/n624-dev/takupoke-ios/actions/runs/45243562141/job/137934317377)
- 既存の `warning-notification-denial` は `remaining` フェーズでこのケースだけを選び、`test-app-ui.sh` が新規所有端末を作成する。正式の `permission-ios27` はiPhone 16／iOS 27.0／XcodeとSDK 27.2／headless／ライト／標準文字 `large`／撮影有効で、この限定選択を使う。ケースは事前許可を用いず実スイッチに一回接触し、45秒以内のSpringBoardの実ダイアログ、実拒否操作と消失、OFF・案内・設定ボタン、2枚の撮影を要求する。Linuxでは選択結果とシェル構文を確認し、UIマニフェストの65件が成功した。候補のApple Simulatorでの操作・撮影、今回の失敗画像の直接確認は未実施。

### #243 所有Simulatorの端末型を週警告のXCTestと照合する（2026-12-03）

- 基点 `1a6bb6fc`。`testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery|SIMULATOR_MODEL_IDENTIFIER|52\.5|47045433830` で失敗索引と、旧46895276881、46946417263、診断専用46955918302を照合した。限定47045433830・試行1（`ce642fa7`）ではビルドの端末モデルは `iPhone14,6` で、ビルドとXCTestの実行後照合に使う端末UUIDは一致した。警告行とクラス選択行はともに52.5ptで高さ判定を通り、2倍表示でも `scroll=false` のため通常iPhone向けの初期授業テキスト検査で停止した。XCTest側の従来のモデル環境変数と画面寸法は、失敗ログから個別に判定できない。[失敗索引](ui-test-failures.md#243-実iphone-seが標準iphone側の初期表示検査へ進む2026-12-03)
- 名前はSimulatorが登録した端末型の選択に使う。iPhone SE（第3世代）の正規型を選択した場合は、ビルド前に `simctl` で新規の所有UUIDに対する実端末型とRuntimeを照合し、生成したテストターゲットのSE分岐を有効にする。XCTestは実アプリ枠375×667ptと2倍の倍率を確認し、不一致なら失敗する。実テストのUUIDとRuntimeを所有端末に照合する既存の完了判定は維持する。通常iPhoneの初期表示、SEの実縦スクロール・同一週・火曜1限の描画文字、日英の専用撮影と台帳、製品側の表示も維持する。
- Debian 13／Swift 6.1.2で、模擬runnerのSE一致・SE型不一致・通常端末の対照、週警告の構成検査、画像収集・公開レビュー21件、テスト台帳518ファイルの差分検査が成功した。日英のSEと英語の通常機種の3構成を生成し、各215の製品複製と各19のテストSwiftの構文を確認した。SE条件は期待した生成テストターゲットだけに入る。Apple SDKの型検査、所有SEでの実アプリ枠・スクロール・撮影は未確認。

### 英語の曜日付き日付と週送り（2026-12-03）

- 英語のホームでは、学校日付を日本時間のまま、端末の地域に合わせて `Thu, Dec 3`（米国）や `Thu 3 Dec`（英国）と表示する。日本語と未対応言語のフォールバックは従来の曜日括弧表記。英語の週送りでは日付選択の左右の矢印を使い、VoiceOverに Previous Week／Next Week を渡す。日付ボタンは幅に応じて月名表記、数値表記、折り返しを使う。
- `weekControls|週送り|testHomeTimetableAndWeekCalendar|testNativeLocalizedTabRoutesKeepSchoolData` で #241 の週選択、#243 の初期表示、および [47048896027](https://github.com/n624-dev/takupoke-ios/actions/runs/47048896027/attempts/1) の通常英語4ケースの成功と独立VoiceOverケースの失敗を照合。既存の英語の実画面ケースに、ホームの日付順と、日付ボタンの左右・同じ高さにある44pt以上の操作枠を確認する検査を加えた。従来の日付ボタンの実タップと週選択を維持する。
- Linux Swift 6.1.2で日付表示の実XCTest 6件、生成対象のSwift構文、ローカライズ検査11件、日英1,304項目、UIマニフェスト65件、テスト台帳518ファイルを確認した。修正後のApple SDKビルドと英語の撮影は限定CIで確認する。
- AppleのXCTest APIでは `currentSpeech()` は現在フォーカス中の要素の発話を返す。47048896027の英語VoiceOver失敗で対象の科目と時刻を読み上げた後の部分を確認するため、元の45秒以内で同じカードの発話を追加観測する。科目・時刻・教員・教室の元の照合条件と実VoiceOverを維持し、次の要素へ進んで得た読み上げを合算しない。修正後の実発話は未確認。

### #243 文字拡大時の4資料撮影で横にスクロールする（2026-12-03）

- `testMergedCardsFromAllSources|week-multi-source-enlarged|every card` で、[標準文字の先行失敗と拡大時の実枠](ui-test-failures.md#243-文字を拡大した4資料の同時撮影で右端のカードが画面外2026-12-03) を照合した。拡大時に右端が隠れたときだけ、週グリッドを実接触で横に動かせるようにした。4カードすべての完全包含と、撮影後の同じ週の確認を行う。
- Linux x86_64／Swift 6.1.2で、観測した幅329.67ptのカードグループと幅361ptのグリッドを用いる新規ケースを含め、画面座標の16件が成功した。テスト台帳518ファイルとSwift構文を確認した。変更後のiOS Simulatorの操作とPNGは再確認する。

### 公開候補の限定検査（2026-12-03）

- `4e5a816b` のLinux Swift 6.1.2で853件、Pythonで433件中431件が成功した。残るPythonの2件は、専用の固定フォント環境が必要なため既定でスキップした。iOS 26.5／SDK 27.2の学校行事の期間・キャッシュ破損と再起動の2件も成功した。 [学校行事の限定](https://github.com/n624-dev/takupoke-ios/actions/runs/47069505691/attempts/1)
- `e4e32787` のXcode 26.6 macOSホストは977件が成功し、別のSDK 27.2ジョブでiOS向けのビルドも成功した。 [Appleホスト・ビルド](https://github.com/n624-dev/takupoke-ios/actions/runs/47074647874/attempts/1)
- `0052c16c` のiPhone 16／iOS 27.0／SDK 27.2で4種類の授業カードを標準・拡大文字で撮影し、4種類の詳細を開閉した。週末にスクロールし、土曜の補講と日曜の行事を同じ表示範囲に収めて撮影した。 [4資料と週末](https://github.com/n624-dev/takupoke-ios/actions/runs/47076995608/attempts/1)
- Codexは、日本語SEの標準文字で縦スクロールした後の火曜1限と、英語iPhone 16のホームと時間割をPNGで直接確認した。ホームは `Thu, Dec 3`、時間割は日付ボタンの左右に週送りの矢印を表示する。これらは限定実行の画像で、公開コミットの画像承認には使わない。 [日本語SE](https://github.com/n624-dev/takupoke-ios/actions/runs/47069151401/artifacts/15702807136) · [英語iPhone 16](https://github.com/n624-dev/takupoke-ios/actions/runs/47069175810/artifacts/15702752774)
- 統合PRの `bac07ee8`、試行1で、iPad（A16）／iOS 27.0／米国英語のiPhone互換ホームの実画像2枚を直接確認した。iPadを縦にしたときは通常どおり読める。iPadを横にした画像では、OSの時刻は横画面で正立し、アプリの窓内は縦向き固定のためOSの時刻に対し90度回転して表示された。配布対象はiPhoneのみで、iPadネイティブの画面回転・全画面・ウインドウサイズ変更は確認対象外。 [統合PRのiPad実画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/artifacts/15706363086)

### 統合PRの通常画面とプレビューの検査（2026-12-03）

- `b3b92bc0` のDebian 13／Swift 6.1.2で全854件が成功した。UI選択65件、公開ゲート13件、画像契約21件、ロケール11件、日英1,304項目とテスト台帳518ファイルの照合も成功した。iPhone SEの復旧PDFを1回だけ生成する差分のSwift構文と一覧を確認した。本番の配布と実機の新規導入・更新は未確認。
- 教室変更の失敗時のPNG（280,169バイト、SHA-256 `5d653dd2fe6c29d8c1170b177f675f14d1da7f51e12c37515b9bd2e362d52001`）をログから復元し、記録されたハッシュと照合して直接確認した。青い時間割タブと実授業を目視した。これはテスト終了時の位置確認であり、45秒の選択待機と後続の詳細の合格には数えない。 [iOS 27通常Aの実行](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/job/144161466198)
- `98e1c610` のiOS 27.0／SDK 27.2限定では、教室変更の3つの詳細と、行事キャッシュを消去した未取得画面が通った。保存期間の実読み取りエラー画面では同じ起動の実言語を照合してPNGを添付した。OSの通知取消待ちで、自動復旧と期間変更の完了画面は未確認。 [教室変更・未取得・保存期間の限定](https://github.com/n624-dev/takupoke-ios/actions/runs/47088795166/job/144191928817)
- `9f0090b9` のLinux Python全433件は、431件が成功し、固定フォント環境を必要とする2件を既定どおりスキップした。新しいタブ選択処理に対して、実接触を共有することと、遷移後に実タブの選択を検査することを確認した。
- iPad（A16）／iOS 27.0／SDK 27.2の `57f0a1ea` の限定で、英語のホーム警告と時間割を開いた実画像2枚、および失敗時の画面をmanifestのSHA-256と照合して直接確認した。互換ウインドウの上半分に展開した週警告、その下に日付・対象クラス・確認先、グリッドの日付に警告記号が見える。日付のVoiceOverラベルの照合が失敗した実行なので公開用の合格には加算しない。 [iPadの撮影artifact](https://github.com/n624-dev/takupoke-ios/actions/runs/47085585182/artifacts/15712370569)
- `9cb6d2ac` のiPhone 16／iOS 27.0／SDK 27.2限定で、時間割を開いたまま色を変更する実操作と、表示画素・実選択・再起動の照合が298.625秒で成功した。 [配色の限定](https://github.com/n624-dev/takupoke-ios/actions/runs/47087646398/attempts/1)
- iOS 26.5の警告画面は、実文言・遷移・スクロールと同一の撮影箇所を元のケースで照合する。編集前の失敗ログでは同じ物理画素を異なる浮動小数点表現で読んだ。テストではこの誤差と、実際に二つの行が重なる場合を区別する。LinuxでSwift構文、UI選択65件、日英1,304項目、テスト台帳518登録を照合した。 [警告画面の失敗と修正](ui-test-failures.md#ios-26通常wの実警告と対象照会2026-12-03)
- `ac3a3e9d` のiPhone 16／iOS 26.5／SDK 27.2では、教室変更・未取得画面・保存期間の自動復旧・読み取り失敗と期間変更の4件が成功した。実言語を照合した自動復旧のダイアログとホーム、読み取り失敗、期間変更ダイアログは同じXCTest実行のPNG添付を確認した。 [保存期間の限定](https://github.com/n624-dev/takupoke-ios/actions/runs/47096300846/job/144218066007)
- 画素位置のローカルSwiftテスト17件はすべて成功した。利用者向け11ファイルの内部リンク71件を見出しと明示アンカーまで確認した。
- `e389bdac` のiPad（A16）／iOS 27.0／SDK 27.2、米国英語、試行1で、iPhone互換ウインドウのホームから時間割を開き、週の警告と対象日見出しを確認する1件が110.183秒で成功した。Codexはホームの警告、展開した週の警告、縦に移動した後の週グリッドのPNG全3枚を直接確認し、各PNGのSHA-256を撮影manifestと照合した。画面右上の「文字サイズ」はテスト専用の操作メニュー。公開するコミットの画像承認は別途行う。 [実行](https://github.com/n624-dev/takupoke-ios/actions/runs/47092623388/attempts/1) · [撮影artifact](https://github.com/n624-dev/takupoke-ios/actions/runs/47092623388/artifacts/15716930724)
- `時間割ファイル|testChangeReviewShowsInvalidItemAndPreviewFailure|cancelled` でU70・N152と通常26 Bの記録を照合した。iOS 26.5の架空行訂正テストで、実ファイル一覧への接触が取り消された。行訂正の入口2箇所では、一意の実ボタンの位置、全体の可視性、有効性を確認し、実枠の中央に0.1秒の接触を一度だけ送る。遷移先の10秒判定、プレビューの実操作、保存と警告の撮影を維持する。 [失敗索引](ui-test-failures.md#ios-26の行訂正限定で時間割ファイルへの接触が取り消された2026-12-03)
- `6a7a36d5` のiPhone 16／iOS 26.5／SDK 27.2限定では、実週送りの往復と、共通時刻・行事だけの週の2件が成功した。画面の着地後の最大フレーム間隔は往路83.320ms、復路66.497msで、既存の90ms以内。実描画は往路33点、復路32点で、幾何の欠測と着地後の週内容再作成は両方0件。週選択の日付を幅の候補で共用する修正を含む一回の限定結果であり、正式公開のCIは別途確認する。 [週送りの限定](https://github.com/n624-dev/takupoke-ios/actions/runs/47097380696/job/144221854857)
- `e7b04781` のiPhone 16／iOS 26.5／SDK 27.2限定では、配信データのエラーと再試行、資料取得と解析失敗の区別、保存先の読み取り失敗、学校行事の再取得失敗と取消しの5件がすべて成功した。同じ限定の行訂正は保存失敗から再試行するケースまで成功し、入口と確認待ちの2件を別に検証している。 [資料と行事の5件](https://github.com/n624-dev/takupoke-ios/actions/runs/47098214424/job/144224756883) · [行訂正の再検証](https://github.com/n624-dev/takupoke-ios/actions/runs/47104609723)
- `8748a493` のDebian 13／Swift 6.1.2で解析・保存・通知モデル等の全855件が成功した。行訂正の実Simulatorだけで動く後続のテスト変更ではSwift構文とテスト台帳518ファイル、診断側のUI選択65件を確認した。
- `fffb0adf` のDebian 13／Swift 6.1.2環境でPython全433件を単独で再実行し、431件が成功、固定フォント環境の2件を既定どおりスキップした。Swift全件と同時に実行した際のランタイム準備の時間切れは再発しなかった。
- `testFirstAcquisitionFailure|一覧を取得できませんでした|Unable to download the links` で英語の限定実画像と、本体の `LinksAPIError.unavailable` の日英文字列を照合した。初回取得ケースではエラーの案内全文を確認する。
- `gridMetrics|timetable-day-|snapshot timeout` で正式505とiPhone SEの限定47100925822の照会を比較した。iPhone SEでは、3件の警告・対象日を確認した後の実日付見出しだけ、ナビゲーションバーと対象日の枠を同じアクセシビリティスナップショットから取得する。完全包含、対象日と「要確認」のラベル、後続の資料復旧と撮影を維持する。両方とも架空アプリの検査変更。 [失敗索引](ui-test-failures.md)
- 限定47100925822のSEのPNGを撮影manifestとハッシュで照合した。火曜1限の画像では実スクロール後に科目・教員・教室の全文が見え、上部にはSimulatorのApple Intelligence通知バナーが写り込んでいた。折りたたみ時と展開後の警告画像を確認した。今回の画像は途中失敗の診断用で、公開前の画像確認には使わない。 [架空データの撮影](https://github.com/n624-dev/takupoke-ios/actions/runs/47100925822/artifacts/15720864841)
- `a4bd9a46` のiPad（A16）／iOS 27.0／SDK 27.2の日本語限定では、iPhone互換ウインドウのホームから時間割を開き、警告と日付見出しを確認するケースが94.289秒で成功した。Codexはホーム、展開した週警告、日付見出しのPNG3枚を直接確認し、ZIPとPNGのSHA-256を照合した。この限定は正式公開コミットの確認と区別する。 [実行](https://github.com/n624-dev/takupoke-ios/actions/runs/47106605437/job/144254377952) · [撮影](https://github.com/n624-dev/takupoke-ios/actions/runs/47106605437/artifacts/15723695415)
- 統合PR `bac07ee8` の日本語で3項目の訂正上限1枚と、英語で元PDF変更を拒否した状態2枚を撮影manifestと照合し、直接確認した。日本語の年度が `2,026年度` と表示されたため、本来の4桁表示に戻す。日英の表示を維持し、解析・年度境界は従来のまま。学校行事の期間と詳細ボタンの読み上げも4桁の年を使う。既存の試験・返却復旧と学校行事のケースに実表示の照合を追加した。 [訂正上限の画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/artifacts/15722647639) · [元資料の変更を検出した画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/artifacts/15723105183)
- `Add Language|ADD_PREFERRED_LANGUAGE|ensureJapaneseIsAPreferred` で正式失敗のAXを照合した。実際のApple設定のナビゲーションバーを確認し、一意のネイティブボタンを識別子・ラベル・表示・有効性から確認して一度押す。既存の日本語追加、英語を端末の主言語として維持、アプリ別切替、保存クラスの照合を変えない。
- `export attachments|Could not export|xcresulttool.*timeout` で、以前の添付名の不一致と今回のApple CLIの時間切れを区別した。成功したXCTestの読み取り専用画像出力だけ、120秒のタイムアウト時に新規一時領域で一度再試行する。成果物のコピー、全画像・manifest・SHA-256、チェックポイント不足時の失敗は維持する。Linuxでは画像契約22件と公開契約13件、UIソースの構文、ローカライズ11件を確認した。 [失敗索引](ui-test-failures.md)
- `通常W|75分|ジョブ全体` で、正式47079164489のiOS 26.5の未完了と以前のジョブ期限を照合した。通常の警告44件は、英語ローカライズが既に使う境界で24件のW1と20件のW2に分ける。元の44件の順序と内容、各OSの実機種・SDK・外観、全300チェックポイントを維持し、既存の英語検査の選択も変わらない。公開前には同じ試行・コミットで全27検査と、通常分24・ローカライズ分36の撮影artifactを照合し、これまでどおり双方の実画像レビューを求める。 [iOS 26の元の実行](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/job/144161466542)
- `preview.*visible|プレビュー.*画面|背後.*Nav` で47104609723と前景シートの既存検査を照合した。行訂正の起点は実タップで確認でき、部分確定のケースは成功した。残る不正見出しのケースでは、背後の画面と区別して訂正画面の実可視領域と一意のプレビューボタンを同時に取得する。実入力・プレビューの実タップ・警告表示と撮影は維持する。 [行訂正の限定](https://github.com/n624-dev/takupoke-ios/actions/runs/47104609723/job/144246970027)
- `e2562f3e` のiPhone SE（第3世代）／iOS 26.5／SDK 27.2、ダーク・標準文字・日本語限定で、日付見出し、資料詳細、試験・返却の復旧、復旧後に残る曜日振替と警告のない次週まで253.859秒で成功。登録20箇所のPNGと撮影manifestのSHA-256を照合し、初期の週間授業を縦に移動した火曜1限、復旧後、警告のない翌週の3枚を直接確認した。今回の火曜1限にSimulator通知の映り込みはなかった。 [日本語SEの画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47110289173/artifacts/15727018847)
- 警告経路の分割後、LinuxでUI選択65件、架空Runner20件、画像22件、公開条件13件、開発版の条件19件、ローカライズ11件が成功した。iOS 26.5で別Simulatorを起動する実通知ケースは、元の条件を持つW1で照合する。W2は同じ既存ケースを一つのSimulatorで完了する。
- 統合PR `bac07ee8` のiPhone 16／iOS 26.5／SDK 27.2、米国英語の背景通知は許可画面から実Allowを押し、OS許可の応答を受けた。アプリの背景遷移後の架空更新を1件・2件とも通知センターで受信し、153.276秒で成功した。Codexは2枚を直接開き、`Check 1 timetable change.` と `Check 2 timetable changes.`、画像とmanifestのSHA-256を確認した。別のOS標準通知も画面下に写っていた。同じ統合PRの日本語iOS 26.5と英語iOS 27.0の許可停止は別結果として記録する。 [iOS 26英語通知](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/job/144161849349) · [実通知の画像2枚](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/artifacts/15724779074)
- 同じiOS 26.5の英語の拒否専用ケースは82.938秒で成功。SpringBoardで実際の「Don’t Allow」を押し、拒否応答、両種類がオフのままの通知画面と「Open iOS Settings」を確認した。撮影した許可ダイアログと拒否後画面の両PNGはCodexが直接確認し、manifestのSHA-256と照合した。 [拒否の実行](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/job/144161849314) · [画像2枚](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/artifacts/15716623091)
- `en_FR|fr_FR|testNativeUnsupportedLanguageFallsBackToJapanese` で実画像、Foundationの地域とバンドルの日本語選択を照合した。フランス語指定・フランス地域・日本語バンドルの3条件は維持し、Foundationの現在ロケールに実測した `en_FR` を加える。実画面でも日本語のタブ、ホーム、曜日付き日付を要求する。英語やフランス語のバンドル、他地域、異なる要求言語は拒否する。 [実行](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/job/144161849400)

### 2026-12-03　日本語・英語の年度表示とiOS 27通常Wの停止点

- iOS 27.0／SDK 27.2の限定47116679159・試行1では、学校行事の年度別保全と復旧は日本語で合格し、試験・返却の復旧にある年度と時刻は日本語・米国英語ともに合格した。英語の学校行事は警告本文がXCTestの識別子上限を超えた。文字列を省略せず、同じ英語・日本語全文を `label ==` で照合する。正常年の更新、異常年の再取得、再起動後の確認を維持する。
- 失敗索引を「CountdownEditorWarnings」「進捗スイッチ」「Browse View」「Cancel」で確認した。通常Wの進捗操作では実Switchの値と枠を取得でき、0.33秒の横移動後も値0だった。iOS 27の実通知設定で使用している50msの接触を進捗のオンとオフに使う。iOS 26.5と日付・通知の操作は従来どおり。進捗の警告とその消失を引き続き確認する。
- ファイル選択はN53、N140と照合した。今回のOS階層にはFilesの画面があったが「キャンセル」は幅1ptの別型で、実ボタンの操作には進んでいない。既存の標準Cancelの試験と同じく、OSの識別子も対象にし、一意で表示内にある操作可能な実ボタンを待ってから接触を送る。幅1ptの別型や案内のジェスチャで合格にせず、両入口で案内の消失と未選択の維持を確認する。限定ではファイル選択の失敗時にも架空の画面を3日保存する。
- 同じ128文字制限に該当する検索を点検し、試験資料の選択解除、通常時間割の復旧元不明とOCR失敗、カウントダウンの初期化説明も、既存の親画面の中で同じ全文を `label ==` で照合する。学校行事の元PDF差異は既にラベルの述語を使用している。文言や写真の条件は変更しない。Swift構文と登録をLinuxで確認し、実画面の確認はCIに残す。
- iOSのアプリ別言語変更は、既存のiOS 27.0／SDK 27.2限定47118125379のログを「ADD_PREFERRED_LANGUAGE」「Use English」で検索し、前回の実ボタン選択まで成功したことを確認した。実シート内の「Use English (US)」と従来の「Use English」に限定し、キャンセルや日本語を主言語にする操作は選ばない。追加後に英語のOS行が引き続き端末言語であることも確認する。アプリ別言語、保存クラス、既存予約の確認条件はそのまま。
- LinuxのPython検査は434件中432件が成功、固定フォントを使うApple環境向け2件はスキップ（454.700秒）。開始時点の候補は `12bc950b`。実行中のアプリ別言語に関する変更はXCTestソースに限り、Swift構文とテスト登録を別に確認した。iOSの追試 [47124434212](https://github.com/n624-dev/takupoke-ios/actions/runs/47124434212) と [47125790193](https://github.com/n624-dev/takupoke-ios/actions/runs/47125790193) は正式な公開判定には算入しない。
- iOS 27.0／SDK 27.2の米国英語限定 [47110261375](https://github.com/n624-dev/takupoke-ios/actions/runs/47110261375/job/144266848308) で、リンク一覧の最初の取得失敗の全文と、初期設定側の警告を確認する元ケースが成功（106.618秒）。警告の撮影箇所と初期設定への経路が実XCTestに残った。正式版の画像判定には使わない。
- 通知許可の画像を日本語1件・iPad互換表示2件で直接確認した。日本語アプリのiOS 26.5の失敗PNGでは、実OSの許可画面のアプリ名が「Takupoke」だった。許可・拒否の両テストで、純正SpringBoardの通知Alertを、端末側のアプリ名「Takupoke」と「たくポケ」、日英の通知文に基づき照合する。これまでの45秒・操作は一回・実OSの応答と両スイッチ、拒否後の設定への案内、背景配信は維持する。iOS 27の別試行では許可画面自体を確認できなかったため、今回の照会修正だけで解消したとは扱わない。iPad（A16）の日本語は縦・横の2枚がmanifestのSHA-256と一致し、横では以前と同じくiPhone互換ウインドウ内の表示方向に制約がある。 [実行47079164489・iPadの2枚](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/artifacts/15734848293)
- 変更確認プレビューの追試47119557586の画像では、`INVALID` の入力に成功し、見出し編集の入力欄が表示領域を占めていた。元の「シート・見出しの設定」を実操作で閉じてからプレビューへ進む。閉じる前の入力値と、閉じた後も「反映する」が無効であることを確認し、実プレビューの警告と撮影は維持する。ファイル・解析・アプリの挙動は変更しない。Swift構文と検査登録をLinuxで確認し、実表示と操作には新しい限定結果を使う。
- アプリ別言語の限定47125790193・試行1は、対象検査の起動前にAppleのSpringBoardとXCTest runner間で `Host is down` となった。U76と45057062757の起動停止を確認し、今回も製品操作までは進んでいないことを照合した。実際の言語選択に到達した同OS／SDKの47118125379との比較のため、新しい所有Simulatorで同一ソースの1ジョブを1回だけ再実行する。検査条件と公開用の画像要件は維持する。
- 正式iOS 26.5の手動3項目では、設定タブへの接触がUIKitまで届いたあと、選択を読む単独照会が停止した。「Settings tab must be selected」「NativeTabActivation」で正式45248143697の接触取消と比較した。今回は開始・解放とも届いたため、接触の方式は変更しない。通常UIで使用中の現在の画面スナップショットによる一意のタブ選択確認を手動UIにも共用し、元の45秒、選択済みの状態、3箇所の同意・4箇所目の拒否と保存状態の照合を保つ。LinuxではSwift構文と両テストスイートが共有の選択と接触を使う検査を確認。iOS 26.5／SDK 27.2の限定では既存の3項目ケースだけを実行する。
- iPhone 16 Pro Max／iOS 27.0／SDK 27.2、標準の最大文字サイズの [47118125379](https://github.com/n624-dev/takupoke-ios/actions/runs/47118125379/job/144294587437) で認証テストが成功（236.963秒）。先行CIで取り出せなかった6枚の実PNGを取得し、各SHA-256を照合して直接確認した。リンク・名称・授業時刻の失敗詳細、設定の3行と回復後の緑チェック、初期設定の警告は、いずれも本文とアイコンを読める。横幅により設定の大きい画面タイトルには省略が出る。 [6枚の架空データ](https://github.com/n624-dev/takupoke-ios/actions/runs/47118125379/artifacts/15739379312)
- 日本語の通知拒否は [47133167507・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47133167507/job/144348118396)、`afeea012`、iPhone 16／iOS 26.5／SDK 27.2で78.279秒で成功。英語の実OSダイアログと、日本語アプリに戻った時の拒否案内・2種類オフ・設定ボタンを確認した。実PNG2枚（ダイアログ `dfa8dc54bd8de0902cc670dade7ae67c3000932afae84b47fbd03cc152e14db1`、拒否後 `8843df81f8c3bd9fe2321e0d83dac8eebe5da9a97721b7bc59f494d434d3bc29`）をmanifestと照合して直接確認した。 [2枚の実画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47133167507/artifacts/15740297377)
- フランス語フォールバックの限定47122087173では、バンドルの日本語とフランス地域の確認まで通った。AX上にある日本語の日付をXCTestの正規表現述語が取得できなかったため、同じ10秒以内に取得する現在のAXスナップショットの実文字列をSwiftで全文照合する。一意で有限の表示枠にある年月日の日本語順と曜日を要求し、成功画像とバンドル・地域の判定を維持する。
- iPhone SE（第3世代）／iOS 26.5／SDK 27.2、米国英語、ダークの [47120094347・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47120094347/job/144301495443) は339.516秒で成功した。manifestの20枚をSHA-256と照合。通常文字の閉じた警告・展開・火曜1限への実スクロールの3枚を直接確認し、曜日「Thu」、週の左右矢印、警告を開いた後の対象日、科目・教員・教室の表示を観測した。右上の「文字サイズ」は撮影用のテスト操作。 [20枚の架空データ](https://github.com/n624-dev/takupoke-ios/actions/runs/47120094347/artifacts/15743897752)
- 見出しを編集してから閉じる手順で、[47135174976・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47135174976/job/144355226344)、`4c039852`、iPhone 16／iOS 26.5／SDK 27.2の実テストが147.698秒で成功した。曜日の確認事項と、必須見出しのないプレビューでの警告の実PNG2枚をmanifestと照合して直接確認した。 [2枚の架空データ](https://github.com/n624-dev/takupoke-ios/actions/runs/47135174976/artifacts/15745123894)
- フランス語指定の日本語フォールバックは [47140325398・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47140325398)、`c2bedb88`、iPhone 16／iOS 27.0／SDK 27.2で27.678秒で成功した。実PNGのSHA-256 `ce65918bba0597cc47ef2f788924e8e1cf2aea126c55fad1ce88d04963833a4c` と観測 `ja|en_FR|FR|fr` を照合。ホーム、日付「12月4日（金）」、警告、タブが日本語であることを直接確認した。 [実画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47140325398/artifacts/15746931152)
- [47138515227](https://github.com/n624-dev/takupoke-ios/actions/runs/47138515227/job/144367230213) はiOS 26.5／SDK 27.2で、設定タブの選択、3項目の個別同意、4項目目の拒否を337.950秒で確認した。成果物を保存しない限定なので、正式版の画像は別途必要。
- [47124434212](https://github.com/n624-dev/takupoke-ios/actions/runs/47124434212) のiOS 27.0／SDK 27.2のカウントダウン編集は174.556秒で成功し、4枚がmanifestと一致した。進捗をオンにし、開始日より後の起点日で警告が表示された実画面を直接確認した。 [4枚の架空データ](https://github.com/n624-dev/takupoke-ios/actions/runs/47124434212/artifacts/15746149353)
- 英語の学校行事の保存エラーは [47124434212・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47124434212/job/144316842698)、iPhone 16／iOS 27.0／SDK 27.2で221.061秒で成功。入力範囲外の年、2033年度の保存エラー・他年度の保持、再取得と再起動後の復旧を確認した。 [3枚の架空データ](https://github.com/n624-dev/takupoke-ios/actions/runs/47124434212/artifacts/15748143120)
- 日本語背景通知47133167507・試行1はアプリ側の `fixture-ready` まで進んだが、Xcode起動自体は戻らなかった。正式47079164489の同ケースではOSの許可要求まで進んだ記録と、同じ候補の別ジョブが純正拒否操作で成功した記録がある。準備後のOS停止と機能の失敗を区別するため、同一候補・同一SDKとOSの新規所有Simulatorで日本語背景通知の失敗ジョブだけを1回実行する。既存の拒否は再実行せず、成功した場合も公開判定とは別に記録する。
- 英語の通常時間割の復旧と採用は [47142605549・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47142605549/job/144381901805)、iPhone 16／iOS 27.0／SDK 27.2で237.548秒で成功。原本・空欄・明示採用・再起動を確認し、採用前後のPNG2枚をmanifestと照合して直接確認した。画面の端に残る日本語の小さな状態ラベルはXCTest用の重ね表示。製品画面の状態は英語。 [2枚の実画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47142605549/artifacts/15751907348)
- 英語の手動訂正取り下げに関して `manual-ack`、`snapshot`、失敗索引のN126・N174を照合した。今回は同意ボタンが存在する応答の後に個別snapshotが戻らない。既存の一意性、正確なID・ラベル、現在のList本文への完全包含、操作可否と実タッチを維持し、当該ボタンの表示情報だけを現在の所有Listのスナップショットで取得する。対応するボタンを観測できない試行では操作せず、従来の試行回数内で確認する。拒否・空き枠の再利用・採用済みデータの照合は同じ実ケースに残す。
- 日本語の背景通知は同じ `afeea012` の [47133167507・試行2](https://github.com/n624-dev/takupoke-ios/actions/runs/47133167507/attempts/2)、iPhone 16／iOS 26.5／SDK 27.2で102.612秒で成功した。通知Switchから実OSのAllowを押し、許可応答と、アプリを背景にした後の時間割変更の1件・2件の配信を確認した。通知センターの実PNGを2枚とも直接確認し、manifestのSHA-256と照合した。別のOS標準通知も画面下に写っている。 [1件・2件の実画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47133167507/artifacts/15754482782)
- 統合候補 `42d64e1d` はDebian 13／Swift 6.1.2で、Swiftの全855件が161.423秒で成功した。Pythonは432件が成功、固定フォントを使うApple環境向け2件はスキップ（全434件、501.819秒）。テスト登録518ファイルも整合した。iOS 27のAppleサービスを使う検査の結果はこれらと別に扱う。
- `testFileFailuresKeepResultsAndStayInTheirOwnDetails|同じ高さ|警告.*折り返し` でU53・U69、短い実例一覧、元の `bac07ee8` の検査、現行の `InlineWarning` を照合した。旧記録は詳細への接触やAX文言の照合で、今回は同じcallout書体の英語で折り返しの行数が異なる。既存の通常文字と日本語拡大時の高さ一致に加え、英語拡大時はOSが計算するcalloutの1行分の高さの差を確認する。元の1pt精度、両方の文字拡大、警告全文、4撮影、資料別の詳細と保存状態を維持する。製品の表示には差分を加えない。限定CIでは旧実行と同じiOS 27.0／SDK 27.2／米国英語で当該1件を確認する。
- 統合PRの `bac07ee8` で英語の手動同意3項目と4件目の拒否が457.915秒で成功した。iPhone 16／iOS 27.0／SDK 27.2の実PNG（SHA-256 `8cdd7a077d81e10cc22b1e4259f49141e4291d9c5d2e5599bdc19ee305c27181`）のmanifestを照合し、上限・元PDF確認・前回正常結果の保持の英語全文を直接確認した。右上の「Fixture Tools」はテスト専用。個別の取り下げと採用は別ケースで確認する。 [実行](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/job/144161849420) · [実画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47079164489/artifacts/15755914704)
- `testCountdownDeleteWriteFailureKeepsDetailAndCanRetry|countdown-delete-write-restored|保存できません` で統合PRの米国英語A、元のfixture、製品の `CountdownModel.commit` を照合した。以前のカウントダウンの失敗索引に、この解除イベントが翻訳後の値と一致しない記録はなかった。生成アプリの障害fixtureで、フィードバックを製品と同じ既存翻訳キーで照合する。実ファイルの書き込み失敗後だけ障害を解除し、2回の実操作、前回の登録の保持、削除後の別登録と再起動を元のケースで確認する。製品と公開画像の条件は変更しない。
- `testMergedCardsFromAllSources|week-multi-source-enlarged|Merged lesson card has no unique visible hit region` で44019728566、44734888974、46895096665の詳細と `bac07ee8` の現AXを比較した。今回は拡大と復元の後に、元のカードの左端が実グリッドの左端より5pt外に残った。同じ実カードを、既存の撮影に使うグリッドの表示枠と縦・横の最大6回の移動で表示する。元の一意性・完全可視・実接触・4種類の詳細・週末の表示と全撮影を維持する。元の米国英語iOS 27.0／SDK 27.2の1ケースで確認する。
- 英語のホーム警告と資料詳細は `786ed0c9` の [47169444824・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47169444824/job/144478458254)、iPhone 16／iOS 27.0／SDK 27.2で136.753秒で成功した。警告の拡大、取得失敗・解析失敗・前回結果の区別、別々の資料詳細、解析コードの表示を確認した。9枚のmanifestとPNGのSHA-256を照合し、ホームの4枚を直接確認した（標準の2枚は同一PNG値）。拡大位置を変えると7行の変更警告と6行の試験警告をそれぞれ全文で読める。右上の「文字サイズ」はテスト専用。 [限定の9枚](https://github.com/n624-dev/takupoke-ios/actions/runs/47169444824/artifacts/15759129237)
- 英語の4資料カードは `e297b02d` の [47171956308・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47171956308/job/144487429603) でiOS 27.0／SDK 27.2、米国英語、136.255秒で成功。標準・拡大・週末の3枚をmanifestと照合して直接確認した。画像で `Changed` と `Canceled` の語末だけが改行されたため、#247のレイアウト条件を `changeKind|badge|不自然な改行` で過去と製品コードに照合した。この状態名の単語内改行を扱った失敗記録はなかった。横に記号と状態名が収まらない英語カードでは、同じ記号を上に置き、本文にカードの幅を使う。カードの必要高には記号と間隔を計上する。文字の大きさ、色、英語用語、VoiceOverの全文、日本語の配置、クラスと時限の規則を維持する。従来の標準・拡大・週末の撮影が同じ表示を検出できるため、検査は増やさず同ケースの実画像で再照合する。 [修正前の3枚](https://github.com/n624-dev/takupoke-ios/actions/runs/47171956308/artifacts/15760370196)
- カウントダウンの削除失敗からの再試行は、米国英語の `d3d2611e` の [47171038003・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47171038003/job/144484167132)、iPhone 16／iOS 27.0／SDK 27.2で94.185秒で成功した。実ファイルの書き込み妨害が、失敗後に解除されたことをログでも確認した。4枚の実PNGをmanifestと照合して直接確認し、削除失敗文、再試行後のホーム、再起動後の一覧に別の架空予定だけが残ることを確認した。確認ダイアログの画像は出現中で背後の画面タイトルと重なっている。 [限定の4枚](https://github.com/n624-dev/takupoke-ios/actions/runs/47171038003/artifacts/15760224753)
- 時間割の英語の語末改行を修正した `43740200` の [47175327784・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47175327784/job/144499499453) はiPhone 16／iOS 27.0／SDK 27.2で161.960秒で成功した。標準・拡大・週末の実PNG3枚のSHA-256をmanifestと照合して直接確認した。標準で `Changed` と `Canceled` は1行、土曜の `Make-up Lesson` は単語の間で2行、拡大でも `Changed` は1行で、4詳細と横移動も同じ実行で成功した。iPhone 16のこの範囲を確認した。正式配布版の同一試行の全検査・全画像の承認は未成立。 [修正後の3枚](https://github.com/n624-dev/takupoke-ios/actions/runs/47175327784/artifacts/15762445627)
- PR #249のソース `6b815d76` と統合検査用 `743dec8f` のツリー内容が一致することを確認。Debian 13／Swift 6.1.2では全855件に成功した（148.586秒）。[統合検査47207413642](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642)のローカライズ準備では、予定日の保存を確かめるSwiftコンパイルが60秒で停止した。失敗索引を `SchoolCountdownProbe|TimeoutExpired` で検索し、N156の別のSwiftコンパイル停止と資料を比較した。Debian 13で同じ対象を逐次検査したところ、従来のコンパイルは6.672秒、単一モジュールとして最適化なしでコンパイルした場合は4.873秒で成功。使用するSwiftソースと保存・通知日時・学校行事の検証は同じで、コンパイル60秒と実行10秒も維持した。GitHubのUbuntu上で修正後に成功するかは別途確認する。
- 修正後の準備だけを実行した `590e5f2d` の [47209392446・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47209392446/job/144622406129) で、Ubuntu x86_64／Swift 6.4.3を確認した。同じ予定日の保存検査を含む11件が10.508秒で成功し、36構成のローカライズ行列も生成した。この限定ではiOSジョブを起動していない。次の統合検査で実UIを確認する。
- 統合候補の日本語iOS 27.0／SDK 27.2の手動訂正は、[47207413642・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/job/144618756233)で3項目の個別確認と4項目目の拒否が516.174秒で成功した。実PNGのSHA-256 `c4a36a2d223d205b9a0804c71addd2181df9087a44a39e0b08d4bb55d59b42dc`、マージソース `743dec8f` と照合し、確認上限と前回結果保持の全文、右上のテスト専用操作「架空検証」を直接確認した。 [架空の画面](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15777576429)
- 同じ統合候補の [iOS 26.5通知拒否](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/job/144618756284) は178.410秒で成功。設定を日本語で開いた状態の実OS許可ダイアログと、拒否後の日本語案内・オフの2スイッチの実PNG2枚について、manifestのSHA-256（`59ab55f66665eacd0e542f50434a8cf6f7f5c1a2c6c12eb2812bcdf2b2679d2f`、`c30b21fc77e8a6b672cca0764d799e9f14e11895e59d1778921069e0fdc3a30d`）と照合して直接確認した。 [2枚の架空画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15774894985)
- [同候補のiOS 26.5手動訂正](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/job/144618756200) は、指定した項目の入力保持、4件目の拒否と再起動後の保存照合に946.558秒で成功。実PNGのSHA-256 `38917bf2dee2f6fe41e6021b37c1e12caf99deaaad97570fa07638755cdd7026` をmanifestと照合し、上限3項目、2026年度の表記と元PDFの確認ボタンを直接確認した。 [架空の画面](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15779865599) [macOSのNative検査](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/job/144618756263) は978件中977件成功・既定の1件スキップ（180.863秒）。
- [同候補のiOS 27.0の元PDF差し替え検査](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/job/144618756243) は263.257秒で成功。送信前とプレビュー前の実PNGのSHA-256 `d66c75aa13727e5ef1f82ecab9c5f2c6083ec6429d4df517016d926c76803261`、`7160071290a4160f9cb0a436a887f3801a10c0e88fca48fed9f46855f91ab1db` をmanifestと照合し、元PDFまたは入力の確認ができない場合の案内と、前回結果を保持する説明を両方の画像で直接確認した。 [架空の画面2枚](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15777524745)
- `testWithdrawnOptionalCorrectionFreesSlotAndStaysOutOfAdoption|2400|manual-ack-cell|TAKUPOKE-MANUAL-NAVIGATION` で、46827927631、47079164489および今回の47207413642の同ケースを照合した。今回の検索は採用ボタンまで91.459秒・7回、各回で実List内のCellの位置と操作部品を個別に読み直していた。採用ボタンが表示されるまでのスクロールでは、同じ現在のListのAXスナップショットから一度に実枠と操作部品を読み、従来と同じ選択処理を使う。元の接触方式、確認・採用ボタンの可視・操作判定、三つの撮影、実保存、再起動後の照合、2400秒と45分の上限を維持する。LinuxでSwift構文と操作枠29件、生成テスト22件が通った。同じiOS 26.5／SDK 27.2／日本語の単一ケースで実操作を確認する。
- `testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery|UI_VISIBLE|45127238474` で、最大文字時の縦移動が止まった週送り限定と今回の [iOS 26.5 W1](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/job/144618756529) を照合した。今回始点に重なったのは「変更込み」の実ボタンだった。最大文字で開いた警告の全文を表示する操作にも、既存の日付見出しの移動と同じ警告・対象日・セクション名の非操作ラベルを使う。実接触、本文の完全包含、6回の上限、撮影、資料確認と再起動後の検証は維持する。LinuxでSwift構文と画像ワークフロー22件が成功。同じiPhone 16／iOS 26.5／SDK 27.2／日本語で元のケースを限定確認する。
- [47207413642のiPad互換表示・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15777413428) を直接確認した。統合ソース `743dec8f`、iPad（A16）／iOS 27.0／SDK 27.2、日本語、明るい表示。ホームの警告、週の警告、日付とグリッドを表示した3枚のSHA-256（`320a29f10a0a2d13826f43ad8ca1c91c535433787f4348b171dbbeed0b635796`、`f5f2074704a50962a15e1eddd6e3f5428383f197f42b9198777022758a5ecc9a`、`da75c6eb5af8488504a9f493c76946043f90141f486aa439b949f07c22895bc7`）がmanifestと一致した。iPhone互換のウインドウ内で、展開した警告に対象日・対象クラス・確認先が表示された。iPad全画面の専用UIや実機の確認には含めない。
- [同ソースのiPhone 16／iOS 26.5のW1画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15777999225) を照合し、通常文字の折りたたみ（`46e7dcca8fdfba173ee10bbf595cf9f41894b3058f7f7dc28504d8a88d9131a5`）と展開（`36fdb11ec9a2ed67926a773c3e6d03cf9ab6133d1f58389ad43361a94848d985`）、最大文字の折りたたみ（`2f4a6758c502666a2907d6e1dd3aa1a38bdc3be0743ca5bc20ebab883b55848c`）を直接確認した。通常文字では1行の要約、展開後は対象日と確認先が表示され、最大文字では要約が折り返す。manifestの結果は `failed` で、最大文字の展開後と復旧後の画像は欠けており、正式配布の承認には算入しない。
- 最大文字のスクロール変更に合わせ、既存のソース構造検査が、同じ警告ラベルを展開本文と日付見出しの両方の操作に渡すことを検証するよう更新した。日付ID、元のラベル候補、部分表示を許す始点、撮影の可視範囲は引き続き照合する。Debian 13／Swift 6.1.2で、ローカライズ11件、画像証跡22件、登録検査65件、手動訂正Runner 7件が成功。現行Swift構文と登録518ファイルも確認した。
- [英語ローカライズの限定47213442066・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/job/144637065733)、`c4f37ac1`、iPhone 16／iOS 26.5／SDK 27.2／`en_US`。PDFの3項目の個別確認と4項目目の拒否が成功。`recovery-manual-too-many-fields` の実PNG（`1d6970354e27e4b809ec97e03a4b28d16ae2418f3d5d1c6146ead5cfaf5f4ac8`）をmanifestと照合して直接確認し、タイトルと、上限・元PDF・前回結果を示す英文が単語の途中で割れず、全体が表示された。「Fixture Tools」は架空試験用。 [架空のPNG](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/artifacts/15781210979)
- [47207413642・試行1のiPhone SE時間割](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15782405143) は統合ソース `743dec8f`、iPhone SE（第3世代）／iOS 26.5／SDK 27.2、日本語・ダークで成功。標準文字の初期画面では「時間割の警告 3件」の1行（`173b1ac5676680336d5aaecda0dc261fb969ae0aae32961fdf462d6176f88918`）。縦スクロール後に火曜1限の科目・教員・教室が読める（`1b40c0d9eda073cb49d241901320987e098024a730873a98cd843d47aae0e61a`）。最大文字の展開後は曜日振替の案内が全文表示され、下に対象日がある（`801cf5ce25a221061480fad7125e8316bae50c0c109159379c3bc522975cf5de`）。復旧後には警告が曜日振替1件に減り（`da2ad2803392ddd0a133a177c0f0d6faaf4bb6d6227c9e1b974c339ed7231bf2`）、同時限の試験と返却が横に重ならず並んだ（`f66f11ca60b3aff7288e7de7a00c5403979329197a82552a27781acab385063f`）。各PNGをmanifestと照合し直接確認した。
- [同候補のiPhone SE設定と初期設定](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15782175499) は日本語・ダーク・アクセシビリティの大きい文字で成功。リンク一覧（`b0c4442a8eb41d23c5798da44a082d2a663e2685562f739502825b07385a0cb0`）、授業時刻（`984bec35efa3fc930a18ca8fc786bf1e988b0dbd904612a6de921a689ceb48a2`）、名称データ（`25bfa586ae9e3795d586af6ba9a71a2f69401e0fddb165ceb34fbee21f91d514`）の状態行は警告記号と項目名の1行。設定（`e1be24cd6a7b774f36c41d632e95c1c1adbde6267c0c069d78aba98023a2a608`）と初期設定（`6599ee38384f1055478874869407be40fa961470d5ed0dd4f25eef7454d4c463`）は3つの警告全文がスクロール先の画面に表示された。再取得後（`9b4060ea98d55afc85acceef592218fd4a0c5315422b91a7b6945f9ba586f415`）はチェック記号のある3行が読みやすい間隔で収まった。6枚をmanifestと照合し直接確認した。
- Linuxの全Python検査では仮想iOS 26.5の `partial-verifying-stuck` と `partial-verifying-expired-ready` の子プロセスが15秒で停止した。失敗索引の旧4e2852f1、6164d371と照合し、今回もAppleランタイムの取得とは無関係な模擬の検査だった。仮想時刻で読み取る再登録後の状態は同じ模擬CLIから取得し、状態の観測だけを模擬プロセス内に移した。同じ180回の観測と境界、所有・削除・importの判定、実時間30秒の別ケース、外側15秒を維持した。単独の既存4検査は104.009秒ですべて成功。Appleの準備スクリプトは変更していない。
- 修正後の `2d1608b1` を Debian 13／Swift 6.1.2／Python 3.12で再確認した。Linuxの全434件は421.951秒、432件成功、Apple環境向け2件はスキップ、失敗0。仮想ランタイムの180秒条件2件も完了した。Apple SDK・iOSシミュレーター・公開の成功とは別の記録。
- [iPhone 16／iOS 26.5／SDK 27.2限定47217662284・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47217662284/job/144651336425)、`f2f41bea`。元の最大文字・警告展開・日付見出し・保存後復旧の同一ケースが286.311秒で成功。展開の全画面（`f14deee9d414d4b8d79e698028e24fce18df140044265bfd9db7152ddae9f0b5`）では全文、日付見出し（`a811c10ca28098e6839c367afa1cf3eef5126707288f1a1723ff5c31736a2d32`）では警告記号と長い行事名が読める。復旧後（`c87809e3d4c7b8e9136caa48e62878b3743a66a6a0f32ecee0670c6c5564ec83`）には曜日振替の警告だけが残り、週移動後（`33ee96b4ea7b1a5d96833a7bffd14b25bd80740e35ecdc12733dddad6663c9a6`）には警告行がない。切り抜きだけ左端が欠けることを直接確認したため、標準文字と最大文字の展開時は、同じ実ラベルを持つ行を表示してから行全体を撮るよう変更する。LinuxのSwift構文、撮影22件、該当の登録検査を確認した。新しい撮影の結果は別途照合する。 [架空の画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47217662284/artifacts/15783430435)
- [ローカライズ限定47213442066・試行1の日本語UI](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/job/144637065753) は `c4f37ac1`、iPhone 16／iOS 26.5／SDK 27.2 で成功し、44枚のmanifestに欠落はなかった。ホーム（`fa44f4e7f1330a0a2e7ec3be15ca3f7738ad82f842bb4416264ee51b9da0f974`）、時間割（`00436893e36066b04c89b8a003793c94f1d6064386976e94ab8e73f7cb81ec9c`）、週選択（`7697024e96dc224928ed97ca6e7d88e99a8bcf1af625e24eca260d4b5558f05e`）、設定（`d40aa06b74726c7e3d217627aa8fa1582b7bc19ba4b1dd00c7a48d8cddc1e172`）、データ取得（`d347319d01006ed2c4e4dd1ac3ca64cda1a52b97cf685041e1534a2f9d47e6e1`）を直接確認した。日本語の日付と週送り、警告から資料を開く案内、設定の3つのチェック行を確認した。 [画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/artifacts/15782633219)
- [iOS 26.5の週警告限定](https://github.com/n624-dev/takupoke-ios/actions/runs/47217662284/job/144651336425) は、最大文字で展開した本文が y=630.3〜931.3pt、当時の本文範囲 y=113〜769ptの状態で、見えている非操作ラベルの範囲内から `(182.5, 699.7)` → `(182.5, 481.0)` をドラッグした。本文を完全に表示して撮影できた。先行のW1で動かなかったモードボタンの座標 `(196.5, 441)` とは異なる。親行の切り出し対応後のローカル登録検査65件も成功した。
- [英語iOS 27の限定エラーA](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/job/144637065715) は最大文字の通常週でセクション名から実縦ドラッグを始められなかった。同じ週の先頭の日付見出しが本文に部分表示されていたため、その非操作の識別子を候補に追加した。45127238474と45131022827で確認した選び方と同じく、既存関数で始点と終点を本文内に保ち、日付見出しの完全表示、横スクロール・週送り往復、行事だけの週の検査を維持した。別件のカウントダウン通知はアプリの実再試行案内を確認した。通知の実予約と取消に関する製品・検査条件には手を加えず、確認ダイアログ後のOSコールバックを診断用の生成アプリで照合する。
- [統合候補47207413642・試行1のiOS 27.0訂正取り下げ](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/job/144618756305) は、同じ `743dec8f`、iPhone 16／SDK 27.2／日本語で、任意訂正の取り下げ、空いた枠を使った別項目の訂正、採用、再起動後の保持を確認した。取り下げ後の確認欄（`1068a9ea8fe076299e60188b3e159cd68f01a87304cc6b33467c8c2dbf9e3323`）、原文の教室を含むプレビュー（`53aaea362f3bb00db1629ef4556db01f06f5b1a810158011e8a5cf30e81fa2f5`）、採用の完了文（`b63c82476c3b6de53c6e39be55b97d7ca56f1d36018914b6846b07178b5d3249`）の3枚をmanifestと照合して直接確認した。 [架空の画像3枚](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15783198902)
- [iPhone 16／iOS 26.5の週警告の行撮影限定47224424689・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47224424689/job/144674842897) は `a86e8b98`、SDK27.2／日本語、334.670秒で成功。最大文字の行を表示する実ドラッグは `(182.5, 699.7)` → `(182.5, 481.0)`、次に `(182.5, 572.2)` → `(182.5, 413.3)`。先行のテキスト要素画像で欠けた文字を、行全体の画像では標準（1082×264、`dd070000810083e46cada7d306dabed6397963202e166644013f5f00d095eb9f`）と最大（1082×1159、`989b547aa7f7a485eaae170e2b9e9d5e3995389d7a354cac3b7cc520c55de23c`）の両方で全文と日付まで直接確認した。対応する全画面（`433449f12ee393ddc7a2ed5e6969691052f587e3c0d41dcf6afaf514d94097da`、`745208d495e17d8e6c2dd16e3d63771f33fc092e4de1c0c172ade7d2fb91409b`）もmanifestと照合した。アプリの表示・復旧の判定は同じ。 [架空の画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47224424689/artifacts/15783849619)
- [統合47207413642・試行1のiOS 26.5の1項目確認](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/job/144618756241) は `743dec8f`、iPhone 16／SDK 27.2／日本語で成功。未確認の訂正には本人の確認が必要で、バックグラウンドから復帰した後の採用結果を確認した。実PNG `87a47e32a914d17a12da237f648f8ced404c977bc5c3c72d949ab5d97147d9dd` をmanifestと照合して直接開き、文字拡大で採用完了文全体と次の操作が表示されることを確認した。 [架空の画面](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15785015118)
- [米国英語のiOS 27.0手動訂正](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/job/144637065847) は `c4f37ac1`、試行1、iPhone 16／SDK 27.2で成功。確認を必要とする訂正をバックグラウンドから復帰後に採用できた。画像 `6945c7fc0866d9779ed14ce1b9374c7ab8a2e0a4afa2c53bc9d203bfe2123540` を照合して直接開き、英語の完了文と「Start On-Device Recovery」は全文が表示された。試験用の右側 `Fixture Tools` がある撮影では中央のナビゲーションタイトルが省略されている。 [架空の画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/artifacts/15786650669)
- [iOS 27.0英語の基本画面とVoiceOverの実行](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/job/144637065688) は 44枚の通常画面を保存。iPhone 16／SDK 27.2、`c4f37ac1`／試行1。ホーム（`e1c0e97385fd03bc805ce2d3d66f5fd8fcc061ed491232edf474433011a8dbfd`）では `Fri, Dec 4`、時間割（`8fc94d8f480511917f8411cb3ea9b45890eead575a77eff4dd2b424ca7ffb8a9`）では括弧のない `Thu` と週の左右矢印、原文の架空科目を直接確認。週を選ぶシート（`b6051129bf552da00a95829a0a56d5df79406288ceae28852596ad79827ca182`）とデータ取得（`4952037234ec6fc7f2350cca4075df0d3fb97f7d0638170bd6d54e09db3e8776`）は見出しだけ末尾が省略された。本文やデータ行と別に記録した。VoiceOverフェーズの試行はケース開始前に停止した。 [架空の画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/artifacts/15786237176)
- [統合47207413642・試行1のiOS 26.5 W2](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/job/144618756652)、`743dec8f`／日本語のiPhone 16／SDK 27.2は成功。設定からの標準Filesの取消（`cf5a142ea53679baaa56b4e1714c8c4d737a492c9be0f14f67e164c612946bfb`）と初期設定からのFilesの取消（`28f313977e4ce193d555a0f969050c3c3d8180a8f89246b199ae21aa78317e38`）は、配布ファイルの案内と実際の閉じる操作がともに表示された。曜日が一致しない行の編集（`a465fd00ae81147b5c7f668a9781bdd76bb1029712a59f217a073f4ea0c10cae`）と「全」の確認待ち（`95b63cf205787d83400e98a7f02992fb2d640c2e2af03e03fbb8c2a3fd9687c0`）、該当クラス（`6228f6799e1d117d26dfe7af8ad6cc677ff65a0861b6188b51832bccdcc6df34`）、該当外（`5b570d12222047e76da0e86a07128520b0a1c2fdd1189789a50c05abe7b7dca3`）を直接確認した。該当クラスでは別の確認待ち行の警告と確定済み変更が同時に表示された。 [架空の画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15786676132)
- [統合iOS 27.0の高信頼欄の任意訂正](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/job/144618756249) は `743dec8f`／試行1、iPhone 16／SDK 27.2／日本語で成功。入力保持、上限、再起動後の保存を確認。撮影PNG `5d0a87a8d541775b12ed3a17f6b8d213eb6929e6cf4dacc2ac8afe26882d8983` をmanifestと照合し、訂正の上限と原本・対象クラスの情報が隠れていないことを直接確認した。 [架空の画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15786741431)
- [英語iOS 27.0通知取消の限定47225674757・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47225674757/job/144679208170) で、確定操作後のApple通知APIの呼出しと同期復帰を同じ要求IDで照合した。結果のコールバックは検査終了まで得られず、アプリは元ファイルを保持し再試行を案内した。この結果だけでは通知の取消は確認できない。未応答を成功と見なす変更を加えていない。
- [iOS 27.0英語の時間割限定47225674757・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47225674757/job/144679208432)、`b297d97a`／iPhone 16／SDK 27.2は242.981秒で成功。最大文字の見出しの実表示、横スクロール、別の週から戻る操作、行事だけの週を確認した。通常授業が抑制された行事だけの週のPNG `144df5a0e4057dcac0c54edcae427b4e284215245ae1f287300e1e60fbcca975` をmanifestと照合して直接開き、英語の日付見出しと原文の架空行事が表示されたことを確認した。 [画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47225674757/artifacts/15788085014)
- [統合iOS 27.0通常Bの画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642/artifacts/15782707368) で失敗段階を絞り込んだ。`743dec8f`／試行1の週送りフェーズは成功。`before-settings` は失敗し、学校行事の更新待ちに関する設定・ホーム・週の3画像が欠落。復旧の採用前と採用後の登録画像は存在。失敗画像 `37f1a4a77984296b790ab8ed3308dc01c32175ee664c6d00a39cfe9084b9f0c8` は学校行事の実「更新待ち」と現在・最終成功の説明を示すが、診断の割当は別の復旧ケース。複数の検査の結果や停止点をこの画像だけから断定できない。この試行では後続のVoiceOverや通知フェーズのmanifestはない。
- [iOS 27.0のアプリ別言語](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/job/144637065880) のOSログを、47125790193試行2と照合した。今回も、アプリ別の設定へ進む前に端末全体の追加シートで `Use English (US)` を実操作した後で `Host is down` となった。対象の限定比較では、使い捨てのSimulatorだけに英語を優先、日本語を次に用意する。英語が本体の言語で日本語が選択肢にあることをSettingsで確認し、元のテストの実際のアプリ別設定・両言語での起動・保存クラス・撮影をそのまま使う。実製品の起動引数は使わず、他の配布条件には変更を加えない。

### 2026年12月4日 公開作業の一時停止

- [公開候補PR #249](https://github.com/n624-dev/takupoke-ios/pull/249) はドラフトのまま。PRの先端は `6b815d76aa95cf2f96c8bad008609e66b9e90ae5`、統合テストのソースは `743dec8f0b64f24cbb4aa2f7f60f9c32775d68de`。修正と検証記録は `codex/release-candidate-next` の `b7c1bd56e0cd549808a95236fabb503de48b4ea6` 以降に保持。指定の利用者ガイド11点と実装に合わせた訂正は候補に含む。#232は配信側の [takupoke-api #89](https://github.com/n624-dev/takupoke-api/issues/89) の確認後に別途扱う。`main`へのマージと配布は未実施。 [公開中の版](https://github.com/n624-dev/takupoke-ios/releases/tag/v0.1.563-build.563.2)
- Luna MediumへのCI監視は利用者の指示で停止した。[統合47207413642](https://github.com/n624-dev/takupoke-ios/actions/runs/47207413642) と [ローカライズ47213442066](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066) の開始済みジョブには取消操作をしていない。再開時は残ったジョブの完了結果から照合する。Linuxは修正時点で434件中432件成功、Apple環境向け2件スキップ。公開前の全検査が同一コミットで通った記録はまだない。
- [iOS 26.5任意訂正の限定47216762566・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47216762566/job/144648215283) は `ff37dec5`、iPhone 16／SDK 27.2／日本語、1162.190秒で成功。取り下げ後に別の訂正を採用し、再起動後の照合まで完走した。初回の採用ボタン探索は45.883秒・6回、採用後の状態行は3.195秒・1回。3日保存の [架空画像](https://github.com/n624-dev/takupoke-ios/actions/runs/47216762566/artifacts/15786244490) は取得済みで直接確認は未了。この限定結果は公開判定には算入しない。
- 再開時の未解決事項は、iOS 27の実通知許可・取消の応答、英語のVoiceOver、iOS設定でのアプリ別言語切替、統合通常Bの失敗箇所の特定。英語の週選択とデータ取得の見出しは実画像で末尾の省略を確認し、文言案は本人確認待ち。使い捨てSimulatorで優先言語を先に用意する比較は準備の記録までで、変更や実行はしていない。
- 正式版の画像は、同一コミット・実行・試行の全画像と集合SHA-256の照合、Codexと本人の直接確認、本人のチャットでの明示承認が未了。AltStoreの実機での導入・更新も未確認。架空画像はActionsの3日保存を適用し、機密原本は再取得していない。

### 2026年12月4日 失敗対応と次の統合検証

- 前回の修正候補を統合検証へ含める。ローカライズ準備のSwift生成は1回のフロントエンドで行い、元の60秒を維持する。iOS 26.5の最大文字の週警告と手動訂正の取り下げは、上記の限定実行で元の操作に成功した。今回の統合結果には限定成功を加算しない。
- 47213442066の英語W2では、実カタログと一致する英語の句点を行警告とプレビューの期待値に使う。初期設定と設定のFiles取消は、有効で完全に表示された実ボタンの枠から1回接触し、元の画面と未選択状態へ戻ることを確認する。手動訂正で操作せずに有効・無効を読む段階は実枠と実状態を照会し、送信の実操作とは分けた。停止位置と以前のケースは [失敗索引](ui-test-failures.md) に記録した。
- アプリ別言語の2検査は、生成したSimulatorの起動前に英語・日本語を優先言語として指定する。テスト内でiOSの言語一覧を照合し、アプリ別の言語をSettingsで切り替えて、元の保存状態と画像を確認する。英語の通常画面・VoiceOverのジョブは、先行の `XCTWaiter(StallHandling)` 停止との比較のため、同じビルドとケースの順番を保持し、VoiceOverだけ新しい所有Simulatorで開始する。実読み上げと操作の条件は維持する。
- Debian 13／Swift 6.1.2で変更Swiftの構文、Bash構文、カタログ1303項目・登録518ファイル、ローカライズ11件、UI Runner 22件、手動訂正ナビゲーション4件（別途Swiftの枠検査29件）、Files取消の検査を確認した。Apple Simulatorの実操作は新しい統合CIで確認する。iOS 27の通知許可・取消のOS応答、および詳細ログを取得できなかった統合通常Bの原因は未確定。

### 2026年12月4日 通常UI Bの試行別ログと限定再検証

- 47207413642・試行1の全ログを取得した。通常Bの両OSで「学校行事を更新」がタブバーの下に残り、完全表示の確認で停止していた。画面の実ボタンと枠を取り直し、スクロール後に更新操作を送る。設定の現在の警告は完全一致で選び、同文を含む「最終成功の結果」と区別する。iOS 27では並記授業の復旧も別に失敗した。復旧開始後、復旧シートのList内にプレビューの実見出しが出たことを確認してから、従来の可視性・並記・保存・再起動の検査を行う。以前の並記画像はログに載せていたため、撮影台帳に登録し、既存の3日間の保存先で扱う。失敗PNGの所有ケースは撮影時のXCTestの名前から決める。 [失敗索引](ui-test-failures.md#通常ui-bの学校行事更新ボタンが両osでタブバーの下に残った2026-12-04)
- 限定CIはiPhone 16／SDK 27.2のiOS 26.5と27.0で学校行事ケースのみを個別に実行し、iOS 27.0で並記授業の復旧ケースも別ジョブで実行する。標準文字と3日間の架空画像保管を維持する。公開前には同じ公開候補の全必須検査を改めて確認する。
- Debian 13／Swift 6.1.2で変更Swiftの構文、限定セレクター2件、撮影契約23件、失敗画面7件、Runnerの対象2件、登録518ファイルを確認した。前の形式のRunner画像も取り込み、後から別ケース名を付けないことを架空ログで確認した。Appleの実スクロール、復旧、撮影の結果は限定CIで確認する。
- iOS 27の取消は旧46891711658試行1のログで完走（118.219秒）を再確認し、限定47225674757試行1の実一覧要求・同期復帰・コールバック未観測と照合した。許可ダイアログも実機能を確認した過去実行と、実要求に応答がなかった直近の試行がある。`528875a7` の統合CIでは確認時点で関連ジョブが進行中または待機中だったため、同じ条件を重ねて投入せず、製品や合格条件は変更していない。 [取消の成功](https://github.com/n624-dev/takupoke-ios/actions/runs/46891711658/job/143500567566) · [取消の限定](https://github.com/n624-dev/takupoke-ios/actions/runs/47225674757/job/144679208170) · [統合CI](https://github.com/n624-dev/takupoke-ios/actions/runs/47266473918)

### 2026年12月4日 英語の見出しと撮影Actionの更新

- `Select W…|Links, Name Data|testNativeLocalizedDataSettingsRoutes` で失敗索引の [47213442066・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47213442066/artifacts/15786237176) と #248 の過去例を照合した。今回は英語の画面見出し3箇所を修正し、実一覧の一意なデータ詳細への遷移は維持する。週選択の表示を `Go`、アクセシビリティラベルを `Go to Selected Week` にする。データ画面は `Data & Updates`、試験の自動表示は `Exam Countdown` と `Automatic Countdown` を使い、英語で重複する見出しを省く。日本語と各機能の操作は従来どおり。
- Node.js 20の警告に対応し、`actions/upload-artifact` の全10箇所を、公式の `node24` を指定するv7.0.2のコミットに固定した。既存の撮影ファイル名・保存先・3日の保持と、欠落時のエラーを維持する。 [公式Actionの定義](https://github.com/actions/upload-artifact/blob/cf430e030ddbb5b0abf93d22962f4752f3646cd9/action.yml)
- Linuxで日英カタログ1306項目、ローカライズ11件、撮影契約23件、配布契約32件、開発用配布契約19件、登録518ファイルと対象Swiftの構文を確認した。生成アプリで置換する時間割・カウントダウン・データ画面のSwiftも構文を確認した。限定CIは `localization-english-headings` の2ケースだけをiPhone 16／iOS 26.5と27.0／SDK 27.2／標準文字の英語で実行する。見出しの描画、実操作とNode.js 24でのアップロード結果はApple環境で確認する。

### 2026年12月6日 統合47493110578の失敗整理と英語の並記復旧

- 失敗索引「公開候補の統合CI 47493110578・試行1の失敗15件」に全件を記録した。検索語は各ケース名、`Mach error -308|server died`、`Files navigation bars|Cancel`、`Native notification switch activation`。
- 英語のerrors-Bで止まった `testParallelRecoveryKeepsBothLessonsInPreviewAndFormalAnalysis` は、復旧画面の題名・採用ボタン・採用後の案内の3箇所だけを、同じファイルの他ケースと同じ `ui(日本語, 英語)` に揃えた。英語は `Localizable.xcstrings` の値と一致する。再起動後は元から日本語で起動するため変更しない。並記の架空資料・fixture専用の表示も原文のまま。検証の条件・待ち時間・撮影は変えていない。
- 英語で実行されるerrors-A／B／W1／W2の全ケースを機械的に走査し、日本語を直接指定した残りは架空資料・fixture専用の操作・文字サイズ選択だけで、今回の実行でも成功したケースに含まれることを確認した。
- Linux（Python 3.13.5）で配布検査一式442件（85スキップ）、日英カタログ1306項目、ローカライズ11件、UI関連94件、`test_catalog.py check` が成功。`swiftc` がないため生成UIの構文検査は未実行で、CIの `Distribution tests` で確認する。
- 26英語errors-Aの打ち切りとiOS 27手動訂正のMach error -308は、テストの停止ではなく環境障害と判断し、コードは変更しない。OSの画面に依存する失敗の扱いは、同じコミットのまま失敗ジョブと依存ジョブを再実行する既存の方針（test-maintenance-policy）に従う。再実行でも通らない場合の例外承認を、2026-12-06に利用者が承認した。

### 2026年12月6日 UIジョブの失敗要約と無音区間の観測

- 47493110578の失敗15件を調べた結果、詳細ログは出ていたが、(1) 20,000行前後のジョブログから失敗ケースを探す必要がある、(2) 26英語errors-Aの `xcodebuild` 開始後29.6分の無音区間に状態の記録がない、(3) 期限で取消されたジョブは後片付けの診断が出る前に止まり、実行中のケースが分からない、の3点を確認した。
- `tools/ci_failure_summary.py` を追加し、アプリUI・手動訂正のRunnerの後片付けの最初に呼ぶ。失敗ケース・最初の検証行・秒数、`Testing failed:` の内容、期限、実行中だったケースを、ジョブログ・注釈・ジョブのSummaryへ出す。終了値は変えない。`tools/watch_silent_log.py` を追加し、xcodebuildの出力が5分止まったときにプロセス名・経過時間・状態と起動中のSimulatorを出す。観測だけで停止・再試行はしない。停止要求には0.5秒以内に応じ、各段階の終了を遅らせない（初版は最大15秒遅れ、Runnerのテストが時間切れになったため修正）。
- 47493110578の実ジョブログ4件（27通常W2、27手動訂正のMach error -308、26英語errors-Aの打ち切り、26英語errors-B）で要約を実行し、それぞれ「テストの失敗」「テスト結果の前のRunner・Simulatorの異常」「実行中のケース `testTimetableCommonClocksAndEventOnlyWeekScale`」「テストの失敗」と分類・表示されることを確認した。
- Linux（Python 3.13.5）で全453件（85スキップ）が成功。新規10件、アプリRunnerの合成22件と手動Runnerの合成で失敗時だけ要約が1回出ること、手動訂正の後片付けで要約が最初に呼ばれ元の終了値を保つことを確認した。`test_catalog.py check` 成功。macOSのCIでの実動作は未確認。

### 2026年12月7日 統合47663822093の結果と英語の並記復旧（再起動後）

- [47663822093・試行1](https://github.com/n624-dev/takupoke-ios/actions/runs/47663822093)、`967213c9`。66ジョブ中20件失敗・1件打ち切り。失敗索引「公開候補の統合CI 47663822093・試行1の失敗21件」に全件を記録した。差分レビューは、Codexが利用できないため利用者の指示で省略して起動した。
- 前回追加した失敗要約は、ログを取得できた20件すべてで失敗ケース・最初の検証行・分類を出した。期限で停止した手動訂正では、実行中のケースを `UNFINISHED` で示した。打ち切りのsmall-darkは、GitHub側でログ本体を取得できず、要約も確認できない。
- 並記復旧の採用後の再起動を、実行中の言語のまま行うよう変更し、再起動後の照合を `ui(日本語, 英語)` に揃えた。英語の授業行は文字列カタログの値と `pdfWeekday` の英語略称から `3-IT · Mon · Period 1`。fixture専用の採用状態の表示は原文のまま。検証の条件・待ち時間・撮影は変えていない。
- Linuxで日英カタログ1306項目と `test_catalog.py check` が成功。`swiftc` がないため構文はCIで確認する。

### 2026年12月7日 週送りの到着直後の1フレームの上限

- 失敗索引「週送りの到着直後の1フレームに別の上限を設定」の集計に基づき、到着から最初の高さ調整フレームまでを120ms以下、それ以降を従来の90ms以下とした。利用者が3案（別上限・アプリ側の短縮・変更なし）から選択した。
- Linuxで `test_ui_test_manifest.py` が成功。`swiftc` がないため構文とSimulatorでの実動作はCIで確認する。

### 2026年12月7日 アプリUIステップの自己停止とジョブ上限

- 47707026731のiOS 26通常Aは24件成功後にジョブ上限80分で打ち切られ、後片付けと失敗要約が出なかった。GitHubのジョブ上限による取消では後片付けの時間がない。
- アプリUIを実行する全ステップ（通常A・B、W1・W2、撮影境界、ローカライズ）を `timed_command.py --timeout <秒> --cleanup-grace 120` で包み、ジョブ上限より前に自ら停止させる。Linuxで、`test-app-ui.sh` と同じ `trap 'exit 143' TERM` の形のスクリプトに `timed_command.py` の期限を当て、EXITの後片付けが状態143で動くことを確認した。
- ステップ上限は直近5回（47707026731・47663822093・47493110578・47266473918・46447871307の試行1）のステップ最大所要時間を上回るよう設定した：iOS 27 A 4200秒（最大62.7分）、iOS 27 B 4500秒（68.2分、ジョブ上限を75→80分）、iOS 26 A 5100秒（77.2分で打ち切り、ジョブ上限を80→95分）、iOS 26 B 4800秒（44.8分）、W1・W2 3900秒（61.4分）、撮影境界1800秒（成功の最大24.2分）、ローカライズ3900秒（59.9分）。検証の内容と各ケースの期限は変えていない。
- Linuxで全453件のうち予算の検査を更新して成功。macOSのCIで実際に期限に達したときの動作は未確認。

### 2026年12月7日 入力直後の値照会

- 失敗索引「入力直後の値照会がキー処理の完了前に行われていた」の通り、3箇所で完全一致の値を最大10秒待ってから照会する。宣言名が各関数内で重複しないことを確認した。Linuxで `test_catalog.py check` とUI関連の検査が成功。`swiftc` がないため構文とSimulatorでの動作はCIで確認する。

### 2026年12月7日 失敗要約の空配列とbash 3.2

- 47707026731試行2の27英語errors-W1で、ログがない状態の失敗要約が `logs[@]: unbound variable` で止まり、後片付けが中断した。空配列を `${logs[@]+"${logs[@]}"}` で展開し、要約をサブシェルで実行する。ログなし・ありの両方を `set -euo pipefail` で実行するテストと、展開形・サブシェル化を固定するテストを追加した。Linuxのbash 5では元の不具合は再現しないため、展開形の固定で防ぐ。全454件成功。

### 2026年12月7日 起動時間切れのSpindumpの表示

- `tools/xctest_spindump_excerpt.py` を追加し、失敗した段階の撮影の取り出し（`ui_warning_evidence.py`）で、XCTestが添付したSpindumpの先頭と関係プロセスの部分をジョブログへ出す。ファイルの場所を含む行を除き、プロセスごと60行、全体400行、ファイル64MBの上限を設けた。成功時は読まない。表示の失敗は撮影の結果を変えない。
- Linuxで新規5件を含む全459件が成功（85スキップ）。`test_catalog.py check` 成功。macOSのCIでの実際のSpindumpの書式は未確認で、書式が想定と違う場合も先頭30行は出る。

### 2026年12月8日 変更表の確認画面の限定診断ケース

- 47800801613の通常W2で、変更表の確認画面の2件がUI照会の時間切れとなり、Spindumpではアプリのメインスレッドが5秒間ほぼ連続で実行中だった（CPU 4.955秒／4.607秒）。同じ実行の手動訂正iOS 27・27英語errors-Aの照会の時間切れでは、アプリのメインスレッドはほぼ停止していた（CPU 0.001秒未満）。前者はアプリ側の継続的な処理、後者はXCTest・アクセシビリティ側として分けて扱う。
- 限定診断 `application-relaunch-native-probe.yml` に `change-review`（上記2件、iOS 27のみ撮影可）を追加した。`2a266142` 以降のSpindumpでアプリ自身のフレームを確認する。限定の結果は公開判定に算入しない。Linuxで全460件成功。

### 2026年12月8日 アプリのメインスレッド採取の判定

- `watch_app_hang.py` の同一アプリ判定にSimulator内の実行ファイルの位置による判定を加え、simctlの終了値を記録する。対象ケースに変更表の確認画面の2件を加え、限定 `change-review` でも有効にした。判定の3通り（当該端末・別端末・プロセスなし）と対象ケースのテストを追加し、Linuxで全462件成功。

### 2026年12月8日 例外承認と失敗後の残り段階の実行

- 利用者の承認（2026-12-06：Appleの画面に依存する4件を、再実行でも通らない場合に例外とする。通知の配信2件は対象外。2026-12-08：失敗後も残りの段階を実行する、例外のテストの画面はレビュー対象外とする）に基づき実装した。
- `tools/test-app-ui.sh`：段階が失敗しても残りの段階とOS文字サイズの確認を一度ずつ実行し、`TAKUPOKE_UI_SELECTED`（段階ごとの選択）・`TAKUPOKE_UI_PHASE_FAILED`・`TAKUPOKE_UI_FAILED_PHASES` を出してから、端末を削除する前に終了値1で終わる。後片付けの診断は従来通り端末が残った状態で集める。失敗した段階の照合は行わず、成功扱いにはしない。macOSのbash 3.2のため配列を使わない。
- `tools/release_waiver.py`：例外の入力と承認文の照合、ジョブのログからの判定（例外のテストだけが失敗、他の選択ケースが選択回数どおり成功、全段階の実行報告あり、`Testing failed:`・期限なし、UIテストのステップだけが失敗）。`release_gate.py` と `review_ui_warning_evidence.py` が使う。ローカライズの集約ジョブが未実行の場合は、各ローカライズジョブを個別に判定する。
- `ios-release.yml`：公開実行の入力 `waived_tests`・`waiver_approval` を追加。例外がある場合だけ、失敗した検査の後も公開ジョブを開始し、ゲートが判定する。例外がない場合の条件は従来通り。
- Linuxで新規・更新のテスト（例外の判定8件、レビューの受理範囲3件、Runnerの失敗後の継続）を含め全473件が成功した（85スキップ）。macOSのCIと実際の公開実行では未確認。

### 2026年12月8日 iOS 27.2ランタイムでの通知許可の比較準備

- 5回の統合実行でiOS 27.0 Simulatorの通知許可ダイアログが一度も表示されず、`requestAuthorization` の応答もなかった。同じ症状の外部報告（GitHubのxcode-27 runner、iOS 27.2では表示されたという別環境の報告）がある。実行イメージ `xcode-27-arm64` 20261123.0387.2 にはiOS 27.0・27.1・27.2のランタイムがある。iOS 27.0固定は2026-10-23（Xcode 27.0でiOS 27.1にiPhone 16を作成できなかったため）から。
- `prepare-ios27-runtime.py`・`test-app-ui.sh`・`test-manual-ui.sh` は `TKPK_IOS27_RUNTIME`（既定27.0、限定比較で27.2のみ許可）で選ぶ。公開ワークフローは変更せず27.0のまま。限定診断に `runtime27` 入力と、通知許可・通知配信の2件をまとめた `ios27-notifications` を追加した。限定の結果は公開判定に算入しない。Linuxで全件成功。

### 2026年12月8日 iOS 27の通知配信ケースの仮許可

- 利用者の選択（2026-12-08）により、iOS 27の通知配信の2件（`testNativeLocalizedBackgroundUpdateDeliversOneAndMultipleChanges`・`testNativeSettingsLanguageChangeDeliversExistingCountdownOnce`）は、テスト用アプリだけで `UNAuthorizationOptions.provisional` を加えて通知を有効にする。iOS 27.0・27.2のSimulatorでは許可ダイアログがほぼ表示されないため。配信・言語・一回だけの通知の検証は変えない。アプリ本体の要求（`[.alert, .sound]`）は変更せず、仮許可を許可済みとして扱う既存の判定を使う。許可ダイアログそのものは `testNotificationPermissionPromptAndDenial`（例外承認の対象）で扱う。iOS 26は従来通り実ダイアログ。
- 生成コードの差し替え範囲（options式の1箇所のみ、診断記録は維持）と、対象ケースの限定をテストで固定した。Linuxで全件成功。macOSのCIでの実動作は未確認。

### 2026年12月8日 iOS 27のテストランタイムを27.2へ

- 利用者の選択（2026-12-08、今回の公開から）により、`ios-release.yml` と `ios-localization.yml` で `TKPK_IOS27_RUNTIME: '27.2'` とし、汎用ランタイム `com.apple.CoreSimulator.SimRuntime.iOS-27-2`（24B8117、iPhone 16対応）で実行する。端末はiPhone 16のまま。スクリプトの既定値と限定比較は27.0も選べる。画面レビューのmanifestはiOS 27を `27.2` として照合する。iOS 27.0固定（2026-10-23）の理由だった作成失敗は、iPhone Duo専用の同じ版のランタイムを選んでいたことが原因と判明し、端末に対応する候補だけを選ぶよう修正済み。
- 例外承認の入力を追加した際（`143858c4`）、`user_review` の `type: string` が `waiver_approval` の後ろへ移り、同じ入力に `type` が2つ、`user_review` に0という状態になっていた。修正し、全ワークフローで同じ階層のキーの重複を検出するテスト（PyYAMLに依存しない）を追加した。修正前のファイルで27行目の重複を検出することを確認した。
- Linuxで全件成功。macOSのCIでの27.2実行は未確認。

### 2026年12月9日 失敗後の診断の期限とiOS 27通知の条件付き例外

- 48018339785のiPad撮影で、失敗後の `simctl spawn ... log show` が20分応答せず、終了の合図にも応じなかったため後片付けと要約が出なかった。このログ読取りと、後片付けの `simctl shutdown`・`delete` を `timed_command.py`（60秒）で区切った。出力停止時の観測は、`ps`・`simctl` が使えなかった理由（例外の種類）を残す。
- 利用者の承認（2026-12-09）に基づき、iOS 27の通知の有効化を要する3件を厳しい条件で例外対象に加えた（`release_waiver.py`）。ケースの区間に許可要求があり応答がないこと、iOS 27のジョブであること、同じ試行のiOS 26の対応ジョブで同じケースが成功していることを、公開ゲートがログから照合する。応答があった失敗、要求に至らない失敗、iOS 26の失敗・不在、iOS 26のジョブ自体は拒否する。iOS 27だけの言語切替後の通知ケースは対象外。Linuxで判定の新規3件を含め全件成功。

### 2026年12月9日 iOS 27.2のiPadと英語の折り返しへの対応

- 48018339785の画面写真で、iPadOS 27.2はiPhone互換アプリを画面中央のウィンドウ（左上にウィンドウ操作）として表示し、アプリの内容は正常だった。iPadの2ケースは表示範囲の計算結果が無効になり失敗した（ナビゲーションバー `(205,32,410,106)`、タブバー `(205,1097,410,83)`、ウィンドウ `(205,0,410,1180)`）。無効になる入力を特定するため、表示範囲を決められない場合にアプリ・ウィンドウ・各バー・キーボード・画面の枠を `TAKUPOKE_VIEWPORT_INPUTS` として出す。限定診断に `ipad-compatibility`（2ケース）と端末 `iPad (A16)` を追加した。
- 英語・特大文字で「Timetable Changes」の警告がiOS 27.2では試験の警告より2行多く折り返され（差78.0pt、行の高さ38.19pt）、ちょうど1行の差を求める比較が失敗した。表示は正常。利用者の承認（2026-12-09）により、1行以上かつ行の高さの整数倍（2pt以内）の差を求める形にした。日本語は従来通り差0。
- 利用者の承認（2026-12-09）により、iOS 27だけの言語切替後の通知ケースも条件付き例外の対象に加え、iOS 26の証拠として同じ試行の日本語の通知配信ケースの成功を使う。
- Linuxで全485件成功。

### 2026年12月10日 全体CIでの事前起動

- 限定 [48428253630](https://github.com/n624-dev/takupoke-ios/actions/runs/48428253630)・[48428271950](https://github.com/n624-dev/takupoke-ios/actions/runs/48428271950)（iOS 26.5・英語、事前起動あり）は4ジョブとも成功した。事前起動はインストール17〜70秒・起動5〜60秒で、その後のXCTestの起動は依頼から6〜34秒で準備できた。事前起動なしの限定2回は1回失敗していた。回数は少なく、恒常的な解消とは扱わない。
- 利用者の判断（2026-12-10）により、`ios-release.yml`・`ios-localization.yml` で `TKPK_UI_WARM_LAUNCH: '1'` とし、アプリUIの各ジョブで最初のテストの前に一度だけ `simctl install`・`launch`・`terminate` を行う。検証内容は変えない。単体テストは `env -u TKPK_IOS27_RUNTIME -u TKPK_UI_WARM_LAUNCH` で実行し、その形を検査で固定した。両変数を与えた環境でもLinuxで全486件成功。

### 2026年12月10日 Codexの代わりにClaudeが画像をレビューする

- Codexが利用できないため、利用者の決定（2026-12-10）により、公開前の1人目の画像レビューをClaudeが同じ手順で行えるようにした。`review_ui_warning_evidence.py` は `codex_review` 入力に `Codex approved ...` または `Claude approved ...` を受け付ける。利用者の `User approved ...` は常に必要で、他の文言・大文字小文字違い・余分な空白は拒否する。Linuxでテストが成功。

- 2026-12-12：iOS 27の通知配信ケースの仮許可による回避（`0777317c`）を取り消した。iOS 27.2 Simulatorは仮許可を報告しながら `UNUserNotificationCenter.add` を `UNErrorDomain 2003`（Source is not authorized）で拒否することを診断で確認した（詳細は失敗索引）。iOS 26.5では同じ再起動後の予約が1秒以内に成立した。iOS 27の配信と言語切り替え後の通知は公開後の実機確認で扱う。

### 2026年12月21日 #237 ステータスの一括確認・操作範囲・行事の確認記録

- 本文1〜12章と受け入れ条件をブランチのコードと照合し、未実装と不具合を直した。
  - ステータスの「更新状況を確認」は共有の実行として持ち、画面を離れても進み具合と結果が残る。中止を付け、結果にはファイル・配信データ（更新あり→学校アカウントで更新）・学校行事（配信元で確認中・更新待ち）を出す。
  - この確認のファイルは時間割ファイル画面の一括確認とは別の範囲で持ち、互いの結果を置き換えない。
  - 他の処理中に押した確認は捨てずに既存の待ち行列へ入れる。詳細画面の中止では、始まっていないファイルを失敗ではなく中止とする。中止時の完了数は実際に確認できたファイルだけを数える。再試行待ち・終了待ちを「保存中」と出さない。
  - 待ち行列が5分を過ぎても始まらない場合は、確認できなかったとして結果を出す。確認中にファイルを選び直したときは、古い結果を新しいファイルに使わない。
  - 監視登録に失敗したファイルを、時間割ファイル画面と各詳細に表示する。
  - 試験・返却の「直近の確認」は、保存済みの試行記録も使う。
  - 学校行事の版の観測を端末に保存する。サービス情報の期限切れだけでは確認済みの記録を失わず、古い記録との違いは「更新あり」にしない。
- 失敗索引の検索語：`testStatusScreenUsesPublicResourcesAndDataRoutes|testSettingsGroupsAndCompactDataOverviews|testSettingsAccountDataAndFileDetails|testFileOperationShowsCancellation|status-check|file-check`。
  - 290行目の記録（集計の「更新確認済み」が10秒以内に成立しない）は先行ケースの行事の持ち越しが原因で、今回の追加操作は集計の確認の後に置いた。
  - ファイル詳細の過去の失敗は表示範囲の判定で、今回のボタン名変更とは別の段階。
- 文言の各結果（変更なし・一部更新・一部失敗・再解析・中止・選び直し・再試行待ち）は `FileCheckRunTests` で検証する。UIテストでは、ファイル一括確認とステータスの確認が完了時刻付きの結果を残すことを確認する（撮影 `files-check-completed`・`status-check-completed`）。監視登録の失敗を起こす架空の入力はないため、その表示はUIテストで未確認。
- CI前の差分レビュー（別エージェント）の指摘を受けて、次を直した。
  - ステータスの中止がモデル全体の中止（選択中の取り込み・自動確認の待ち行列の破棄）を呼んでいた点。今は自分の順番待ちを外し、自分の手動確認の実行中ファイルだけを止める。
  - 別画面での中止で見出しが「確認が完了しました。」になる点。
  - 中止後に実行中ファイルの終了を待たない点。
  - 5分の上限を開始時刻から数えていた点。今は待ち行列が止まった時刻から数える。
  - 確認を飛ばした配信データの古い状態を結果に出していた点。
  - 終わった自分の学校行事の確認の代わりに、別の確認を中止し得た点。
  - 学校行事の版の記録に期限がない点は、「確認した時点の証拠として保持する」という本文の方針どおりとし、変えていない。
- 修正分の2回目のレビュー（別エージェント）の指摘を受けて、次を直した。
  - 中止しても、同じ処理の中でまだ始まっていないファイルが確認されていた点。
  - 終了待ちの状態にある自分のファイルを止めていなかった点。
  - 他の画面の確認も待っているファイルを待ち行列から外していた点。
  - 期間の切り替えなど利用者の操作以外による中止でも、見出しが「中止」になっていた点。
  - 5分の上限がモデルの処理のたびに数え直されていた点。今は、最後にファイルの確認が終わった時刻から数える。
- 修正分の3回目のレビュー（別エージェント）の指摘を受けて、次を直した。
  - 更新状況の確認を中止すると、まだ始まっていない自動確認など、別の処理のファイルまで飛ばされることがあった点。今は、この確認が最初に要求した処理と、開始時に要求して未着手のファイルだけを止める。待ち行列にあるファイルは列から外すだけにした。
  - 利用者が後から始めた再取得を、この確認の処理として止め得た点。今は、要求IDで自分の処理かを判定する。
  - 期間の切り替えによる中止でも、利用者の中止として扱っていた点。今は通知に中止した主体を含め、利用者の中止だけを記録する。対象のファイルが終わっている確認は、中止したことにしない。
  - Linuxで `swift test` の全873件が成功した。
- 修正分の4回目のレビュー（別エージェント）の指摘を受けて、次を直した。
  - 最初に見えた手動の要求を自分の処理とみなしていたため、待ち行列にあった利用者の再取得を自分の処理として止め得た点。今は、モデルが更新確認として開始した処理のIDを記録し、そのIDの状態だけを自分の結果として扱う。
  - 自分の処理が終わった後に始まった自動確認の中で、未着手のファイルを飛ばさせ得た点。未着手のファイルを止めるのは、自分の処理がまだ動いている間だけにした。
  - 待ち行列から取り出されたばかりの確認を中止しても止まらなかった点。取り出し時に開始した処理も記録するため、自分の処理として止まる。
  - 期間の切り替えで止まったファイルの結果の文言（「中止」「確認できませんでした」）は、期間の切り替え自体がまれで、見出しは中止にならないため、今回は変えていない。
  - Linuxで `swift test` の全件が成功した。
- 修正分の5回目のレビュー（別エージェント）の指摘を受けて、次を直した。
  - 自分の処理が動いている間に中止すると、別の要求（再試行待ちの再取得など）が扱っているファイルまで止め得た点。今は、別の要求が動いているファイルは止めない。
  - 後から始まった確認が、まだ再試行中の前の確認を置き換え、その結果を受け取れなくなっていた点。今は、ファイルごとに自分の確認をすべて覚え、そのどれかの結果を受け取る。
  - Linuxで `FileCheckRunTests` と `StatusPresentationTests` が成功した。
- 修正分の6回目のレビュー（別エージェント）では重大な指摘はなく、軽微な2点を直した。
  - 状態と処理中のファイルを別々に読んでいたため、ずれ得た点。1回の観測から両方を読むようにした。
  - 別の要求に任せたファイルを、中止後に自分の処理が後から確認し得た点。処理ごとに飛ばすファイルを持たせ、自分の処理だけがそのファイルを飛ばす。他の要求の再試行には触れない。
- 修正分の7回目のレビュー（別エージェント）でも重大な指摘はなかった。飛ばす判定と処理の開始の間に中止した場合に備え、処理の開始後も飛ばす指定を確認するようにした（任意の軽微な指摘）。
- 2026-12-21 公開後の追加（#237に統合）。
  - 0.1.623（main 689e8c2d、run 50637194318・試行2、所有者の例外で公開）の更新がAltStoreで `AltStore.AppleDeveloperError 3009`（The name “ ” contains invalid characters.）になった。AltStoreは拡張機能のApp IDを「本体の名前 + 空白 + 拡張機能の名前」で新しく登録し（`FetchProvisioningProfilesOperation`）、AltSignが英数字と空白以外を除いてAppleへ送る。#250で初めて入ったウィジェットは名前が「たくポケ たくポケ」で、Appleに拒否された。本体とウィジェットのInfo.plistの基本の名前を `Takupoke` にした。ホーム画面などの表示名は既存のInfoPlist.stringsの日本語・英語訳のまま。`tools/release.py` は本体とウィジェットの名前が英数字と空白だけであることを確認する。実機のAltStoreでの更新は、次の公開で確認する。
  - 失敗したジョブだけを再実行した試行では、引き継いだジョブの画像が前の試行の名前のまま残り、`review_ui_warning_evidence.py`（公開時の `publish.py`）が照合できなかった。GitHubは引き継いだジョブも新しい試行の番号で返すため、試行の開始前に終わったジョブを引き継ぎとみなす。再実行したジョブがすべて成功した場合に限り、各撮影グループで最新の試行の画像を使い、その試行の番号で中身を照合する。公開候補689e8c2dのツールでrun 50637194318・試行2を照合し、画像集合のSHA-256 `89164c34db6d4ae0299a149a446963435ec04addbfdcca34656c6f5fa59ee6e2` を得た。
  - 公開前の画像確認で切れていた2画面を直した。英語の変更一覧のクラス画面の名前を「Classes for Changes」にし、「オープンソースライセンス」の画面は小さい見出しにした（利用者の選択）。
  - 修正分のレビュー（別エージェント）の指摘を確認した。AltSignは名前を端末の言語に合わせた値ではなく、Info.plistのファイルから直接読む（`ALTApplication.mm` の `initWithFileURL:`）ため、日本語の端末でもApp IDの名前は「Takupoke Takupoke」になる。使わない古い試行の画像が失効していても照合を止めないようにした。引き継いだ画像を、そのグループのジョブが引き継がれたことと結び付けて照合していない点は、再実行した成功ジョブが必ず新しい試行の画像を上げる（`if: always()`・ファイルなしはエラー）ことと、再実行したジョブが1つでも失敗すれば引き継ぎを使わないことで防いでいる。例外承認で失敗を残した再実行では引き継ぎを使わず、従来どおり照合できない（安全側）。
  - PythonのテストがUIテストの実行スクリプトに偽の結果（1.234秒）を流すとき、CIのジョブの本物の結果ページ（`GITHUB_STEP_SUMMARY`）へ偽の失敗の表を書いていた。CIでPythonのテストを実行する3か所で `GITHUB_STEP_SUMMARY` を外し、`tests/test_ci_failure_summary.py` で全ワークフローの該当行を確認する。`tests/test_workflow_keys.py` の確認は、外す変数を1つずつ照合する形にした。Pythonのテストが成功（585件、修正前の失敗2件は確認の形式のみ）。
- #259（#237に統合、2026-12-21）: 時間割変更の時限を1〜12まで読み、時間割表は最低8限から、表示中の週の最大時限まで行を増やす（上限12限は利用者の決定）。8限より後の時限には標準の授業時刻を作らず、資料の時刻だけを使う（`TimetableSchedule.normalPeriodTime`）。日ごとの配置は `DayLayout.periodCount` を持ち、週で行が多い日は短い日の追加行を空欄にする。ホームは同じ `blocks(for:)` を使う。PDF（通常・試験・返却）の解析契約は8限のまま。Linuxで関連テスト（`TimetableScheduleTests`・`TimetableTimesTests` ほか95件）が成功。iOSの画面（行数の違う週への移動、時間割表の高さ）はCIで確認する。
- #260（#237に統合、2026-12-21）: サービス詳細の「日別の内訳」を廃止し、稼働履歴の各日をボタンにしてポップオーバーで日付・曜日・状態・停止時間・メンテナンス時間を表示する（大きな文字ではシート）。過去の日は `ServiceStatusSnapshot.historyPresentation` で過去形、Better Stackの自動生成文は `incidentText` で日本語にし、独自の文はそのまま。経過時間は `JapaneseDateDisplay.duration`（英語は "1h 11m 47s"、利用者の決定）。Linuxで `JapaneseDateDisplayTests`・`ServiceStatusTests`（19件）が成功。ポップオーバーの表示・切替・閉じる操作・VoiceOverはシミュレーターCIで確認する。
- #261（#237に統合、2026-12-21）: ネットワーク（接続あり緑・なし赤・接続の確立が必要橙・未確認灰、`NetworkPathState`）、ローカル保存データの確認中を青、時間割ファイル画面に「ファイルの自動確認」（有効緑・一部一時停止中灰・一時停止中灰）。「アプリを閉じている間の更新」を「バックグラウンド更新」に改名し、ステータスの行は短い状態だけ（更新予約済み・無効・利用できません・許可されていません・上限・予約できませんでした・未確認）、詳細画面に依頼・受付・現在の予約・実行の開始と完了・結果・エラーの種類とコード。背景への移行で画面とアプリの通知が両方届いても予約は1回（`scheduleOnEnteringBackground`、前景で解除、背景の実行では毎回予約し直す）。配布前検証（`tools/release.py`）で `UIBackgroundModes` の fetch と `BGTaskSchedulerPermittedIdentifiers` を必須にした。Linuxで `StatusPresentationTests`（13件）、`test_notification_settings_lifecycle.py`（16件、予約の重複防止・状態判定・実行結果の記録）、`test_distribution.py`（39件）が成功。画面の表示はシミュレーターCIで確認する。実機でのバックグラウンド実行（予約の保持・実行・時間切れ）は未確認。
- #262（#237に統合、2026-12-21）: `JapaneseDateDisplay` に日付・曜日付き日付・月日・日時（秒付き）・時刻・時刻の範囲・期間（同月・月またぎ・年またぎ）・学校年度・経過時間の共通書式をそろえ、`timestamp` を共通の日時書式にした。日本語は「2026年12月1日 21:34」の形（以前の「2026-12-01」「2026/12/01」表記を置き換え）、英語は #247 を維持して地域の並びと24時間制（利用者の決定）。ステータス・カウントダウン・学校行事・解析・復旧・時間割変更の詳細の日付と期間、授業時刻の範囲、学校年度を共通書式へ移した。時間割表の中と週移動の短い表示は変えていない。`tools/check_date_formatting.py` を追加し、ローカライズCIの準備ジョブとPythonテストで実行する。Linuxで全Swiftテスト881件、`test_date_formatting.py` が成功。両言語の実画面はシミュレーターCIで確認する。
- #258（#237に統合、2026-12-21）: 時間割変更の種別を「変更内容」欄の休講・補講・変更・教室変更と「-」（種別名なし）だけにし、科目・教員・教室の比較から作っていた独自の種別（科目変更など6種）を廃止（#116を置き換え）。英語は Cancelled／Make-up／Changed／Room change（利用者の決定、`docs/localization.md` の用語集も更新）。教室変更は「科目（担当教員）」欄のコロン区切りとかっこの2書式を表示時に読み、かっこ1つは名称データで判定して不一致なら教室（利用者の決定）。科目・教員は元の授業から補い、教室は正式名称。一覧は日付ごとにまとめて時限番号順、種別ごとの表示と強調、種別と同じ備考は非表示。詳細は種別ごとの構成で、空欄の項目と「変更理由：記載なし」「更新日時：記載なし」を並べない。Linuxで `MappingRulesTests`（種別・2書式・かっこ1つ・並び順の追加テスト）ほか変更関連のテストが成功。一覧・詳細の実画面と通知・複数クラス・「全」の回帰はシミュレーターCIで確認する。
- #258〜#262 の差分レビュー（新しいサブエージェント、2026-12-21）の指摘を修正: コロン区切りの教室変更でも留学生向けの授業を名称データで判定して表示設定に従う（`isInternationalStudentChangeField`、時間割の短い科目名も同様）／稼働履歴のポップオーバーを開いたまま別の日を選べる（`presentationBackgroundInteraction`）、ポインターが離れたら閉じる／一覧の行の強調を `AttributedString` で組み、iOS 26 で非推奨の `Text` 連結を使わない／準備できずに何も確認しなかったバックグラウンド実行を「完了」でなく「省略」と記録／「-」の行の VoiceOver 名を「授業・行事」にそろえる／時限列の幅を12限まで測る／一覧の区切りの言語判定を `JapaneseDateDisplay.locale` にそろえる（Linux の全件テストで3件失敗していた）。「is down」で終わる自作の障害名も「サービス障害」になる点は仕様の判定どおりのため変えていない。#237 の取消修正と #258 で古くなっていた Python の検査プログラム（`test_change_preview_actions.py`・`test_timetable_change_names.py`）を追従。Linuxで全Swiftテスト884件、関連する Python テストが成功。ポップオーバーの日の切替はシミュレーターで確認する。
- #262 の漏れ（2026-12-21、#243・#250・#256・#257 の照合中に発見）: 学校行事の詳細画面（`SchoolEventsResultView`）で、行事の開始日・終了日を学校行事APIの形（「2026-04-01〜2026-04-03」）のまま表示していた。`JapaneseDateDisplay.period(iso8601:_:)` で共通の期間書式にした（同じ日は日付だけ、日付として読めない値はそのまま）。`tools/check_date_formatting.py` に、保存した日付（`startDate`・`endDate`）を文字列へそのまま埋め込む書き方の検査を足した。修正前のコードで2行が検出されることを確認した。Linuxで `JapaneseDateDisplayTests` など39件、`test_date_formatting.py` が成功。実画面はシミュレーターCIで確認する。

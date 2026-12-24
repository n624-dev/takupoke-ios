# 開発環境と検証手順

[README に戻る](../README.md)

日本語・英語のUI、通知、アクセシビリティを編集する場合は[ローカライズの開発手順](localization.md)を参照してください。

## 必要な環境

| 作業 | 環境・ツール |
| --- | --- |
| ソース編集、Git 操作 | Linux または Windows、Git、任意のエディター |
| 配布処理のローカルテスト | Python 3.11 以降、標準ライブラリのみ |
| ワークフローの追加チェック | 任意で actionlint |
| iOS ビルド | Actions の `xcode-27` と Xcode 27.2 |
| 通常アプリ画面の検証 | 両OSとも`xcode-27`・Xcode 27.2。実Runtime26.5（正式build23F77）／27.0を事前確認 |
| 手動訂正の正式検証 | 両OSとも`xcode-27`・Xcode 27.2。実Runtime26.5（正式build23F77）／27.0を事前確認 |
| 旧SDKの比較 | Native解析と任意の手動26 probeは`macos-26`・Xcode26.6/実SDK26.5 |
| 実機導入・更新 | iOS 26・27のiPhone、AltStore Classic。[導入手順](altstore-pal-install.md)を参照 |

Linux / Windows では SwiftUI のビルドを行わず、配布スクリプトのテストとソース編集を行います。XLSX展開にはZIPFoundation 0.9.20、SQLite保存基盤にはGRDB 7.11.1をコミット固定のSwift Packageとして使用します。共通ソースのテストにはSwift 6.1以降が必要です。

現在の作業はiOSだけを対象に、このLinux環境とActionsで進めます。Androidは凍結し、Windows作業も再開しません。
下のWindows手順は既存環境向けの参考として保持します。

Actionsでは `/Applications/Xcode_27.2.app/Contents/Developer` を指定し、Runner搭載のXcode 27.2（確認時27B52）を使用します。`xcode-27` runnerは公開プレビューです。最低対応OSはiOS 26、アプリのSwift言語モードは5を維持します。
UI・配布のmacOS jobでは準備前にsystem側のXcodeも一回選択し、環境変数を外した実パスとの一致を確認します。GUIサービスとCLIの選択を揃えるためです。

## clone とメールアドレスの非公開設定

```sh
git clone https://github.com/n624-dev/takupoke-ios.git
cd takupoke-ios
```

最初のコミット前に、自分の公開用ユーザー名と GitHub の `noreply` アドレスを設定します。下記のプレースホルダーは自分の値に置き換えてください。他人の作者情報を使用しないでください。

```sh
git config --local user.name "YOUR_PUBLIC_NAME"
git config --local user.email "YOUR_GITHUB_NOREPLY_ADDRESS"
git config --local user.useConfigOnly true
```

設定は clone ごとに必要です。メンテナーの同一アカウント用設定と確認方法は [情報管理ルール](public-repository.md#コミットのメールアドレス) に記載しています。認証には各開発環境の GitHub 認証を使用し、トークンを remote URL やファイルへ埋め込みません。

## ローカル検証

Linux:

```sh
python3 -B -m unittest discover -s tests -v
bash -n tools/build-ios.sh
bash -n tools/build-ios-app.sh
bash -n tools/test-picker-ui.sh
bash -n tools/test-app-ui.sh
bash -n tools/test-materials.sh
bash -n tools/test-parsing.sh
git diff --check
```

Windows PowerShell:

```powershell
py -3 -B -m unittest discover -s tests -v
git diff --check
```

Windows でシェルスクリプトを変更した場合は Git Bash で `bash -n tools/build-ios.sh`、`bash -n tools/test-materials.sh`、`bash -n tools/test-parsing.sh` も実行します。`actionlint` がある環境ではリポジトリのルートで `actionlint` を実行します。

テストは架空の IPA を OS の一時ディレクトリに作成し、正常終了・テスト失敗のどちらでも後片付けします。`-B` は Python のバイトコードキャッシュ作成を抑止します。これらのテストは実際の SwiftUI ビルドや AltStore インストールの代わりにはなりません。

### Linuxだけで動くCI

`.github/workflows/test-tools.yml` を標準の入力のまま手動で動かすと、Macを使わずに次を確かめます（Macを使うジョブは入力で選んだときだけ動きます）。

- テスト一覧、空白、日本語と英語の文言、日付の書式、PDFの枝番号、シェルとSwiftの構文（Linuxでビルドできない画面とウィジェットのコードも構文だけ見る）
- Pythonの全テスト。3台に分け、1件15秒の制限がある `test_application_ui_runner` には1台を割り当てます
- Linuxで動くSwiftの全テスト（`tools/test-parsing.sh`）

画面、ウィジェットの見た目、アプリのビルドは確かめません。公開前の検査（`ios-release.yml`）の代わりにはなりません。

### UIテスト用ソースの変更を確認する

生成器と対象テストを調べ、SwiftをPATHに追加した環境で関連する検査を実行します。

```sh
swiftc --version
python3 -B tools/test_catalog.py search tools/app_test_project.py
python3 -B -m unittest discover -s tests -p test_ui_test_manifest.py -v
python3 -B -m unittest discover -s tests -p test_application_ui_runner.py -v
```

変更に対応するSwiftの検査が実際に走ったことをテスト結果で確認します。SwiftがPATHにないためにskipされた検査は、PATHを直して実行し直します。

`tools/app_test_project.py` は本体をコピーし、架空データや受動観測を加えます。対応する `plutil` がある環境では一時ディレクトリに生成し、変更箇所の生成済みSwiftを確認します。日付参照や初期値を変更した場合は、置換後の式が元と同じactorで評価されるかを確認してください。Linuxで実行できる検査は手元で済ませ、Apple SDKを使う生成アプリのビルドとSimulator操作をmacOSの関連ケースで確認します。判定の詳しい区分は[テスト保守と検証実行の方針](test-maintenance-policy.md#生成したテストアプリの確認)を参照してください。

### CI の操作ログを読む

通常・手動訂正・ファイル選択の全UIジョブで、成功時も失敗時も、専用Simulatorの操作を実行中にジョブログへ流します。XCTestの送出・照会・検証と `CI_SIMULATOR_EVENT` を時刻で照合し、アプリにイベントが届いた時点、UIKitの処理から戻った時点、画面や保存に反映された時点を追います。`pid` は起動ごとのプロセス、`seq` はその中の通し番号、`time` はUNIX時刻、`uptime` と `event` は端末起動からの秒数です。`dispatch` と `delivered` がイベントの処理前後に対応します。タッチの `phase` は開始0、移動1、静止2、終了3、取消4です。キーボードは表示や編集の段階とキー操作の状態を記録します。テキストやキーの値は記録しません。

`CI_SIMULATOR_TRACE` の `sequence-gap`、`observer-install-unseen`、ゼロ件、予期しない `ended` は収集状況を示します。`stopped` の `exit` はログ収集の子プロセスの終了値で、ケースの合否はXCTestとジョブの結果で確認します。再起動を含む各テストアプリの `pid` に `event-observer-installed` があるか確認し、観測できない範囲はXCTest側の記録も参照してください。標準ファイル選択や通知許可など別プロセスの操作はXCTest側の送出・照会とテストアプリへの復帰・結果で追います。記録先は通常のActionsログです。観測は架空データを使うテストアプリで有効になります。

Pythonの出力はOCRや配布検査を含む全ワークフローでバッファリングせず、実行中に表示します。ビルド・準備はランナーの段階表示と `TIMING`、ロジック検査は各テストの実行結果を確認してください。

失敗したアプリUI・手動訂正のジョブは、Simulatorの後片付けより先に失敗の要約を出します。実行ページの注釈とジョブのSummaryに、失敗ケース・最初の検証行・秒数を表で示し、ジョブログでは `TAKUPOKE failure summary` の折りたたみ内の `TAKUPOKE_FAILURE_SUMMARY` 行に同じ内容を残します。分類は、テストの失敗、テスト結果の前のRunner・Simulatorの異常（`Testing failed:` の内容）、期限・取消による停止（実行中だったケースを `UNFINISHED` で表示）を区別します。要約は既にジョブログへ出た内容から作り、XCTestの要素ツリーは省きます。終了値は変えません。詳細は従来どおりジョブログで確認してください。

アプリの起動待ちの時間切れなどでXCTestがSpindumpを添付した失敗では、撮影の取り出し時に `TAKUPOKE_SPINDUMP` として、報告の先頭と、アプリ・SpringBoard・runningboardd・testmanagerdなど起動と操作に関わるプロセスの部分だけを、ファイルの場所を除いて上限付きで出します。ファイル自体は保存しません。

xcodebuildの出力が5分止まると、`TAKUPOKE_SILENT_LOG` に止まっている秒数、開発ツール関連プロセスの実行ファイル名・経過時間・状態（引数は出さない）と起動中のSimulatorを出し、止まっている間は5分ごとに繰り返します。観測だけを行い、処理の停止・再試行はしません。ジョブの期限で取消された場合も、それまでの状態がログに残ります。

ジョブ単位で長いログの取得が切断された場合は、GitHub RESTの試行別ZIP `GET /repos/{owner}/{repo}/actions/runs/{run_id}/attempts/{attempt}/logs` を所有する一時領域へ取得し、完了した対象ジョブのログを確認します。正式529では他のジョブが実行中の時点でも取得できました。取得時の認証情報や一時ダウンロードURLは表示・保存せず、調査後は一時ファイルを削除します。

## Swift の保存処理テスト

`bash tools/test-materials.sh` は共通のSwift Packageから資料のテストだけを実行します。アプリ本体の `MaterialLibrary` で保存・再読み込み・書き込み失敗時の保持・途中終了の回収・破損時の停止を確認します。`WebPDFDownloader` では架空のHTTP応答からPDF取得・条件付きGET・304時の保持・HTTPエラー・サイズ上限・中止を検証します。Nativeの必須検査とIPA作成前には、同じケースを含むPackageの全テストを実行します。学校サイトへの通信や実資料の取得は行いません。SwiftUI や File Provider はこのテストの対象外です。

Swift 6.1以降をPATHに追加して実行します。

```sh
bash tools/test-materials.sh
```

コンパイラーのモジュールキャッシュ・実行ファイル・テストデータは専用の一時ディレクトリに置き、終了時に削除します。

学校サイトの本番URLをテスト・疎通確認に使いません。HEADや条件付きGETも禁止です。通信テストのURLProtocolはすべてのリクエストを捕捉し、`example.invalid`以外を拒否します。学校サーバーへの定期確認・負荷試験はCIへ追加しないでください。実装の調査で本番資料を取得する場合は必要な回数に限定し、実資料をリポジトリ・CIへ持ち込みません。

## Swiftの解析・保存テスト

`bash tools/test-parsing.sh` はSwift Package経由で、本体のXLSX読み取り・正規化・PDFの位置情報解析・保存処理を検証します。GitHubから固定したZIPFoundationとGRDBを取得しますが、学校サイトや学校資料にはアクセスしません。教師名・科目名を含め、テスト入力・期待結果は架空です。

LinuxではSwift 6.1以降に加えてzlib・SQLiteの開発ファイルが必要です。Ubuntuでは `zlib1g-dev`、`libsqlite3-dev`、`pkg-config` を導入してください。

```sh
bash tools/test-parsing.sh
```

依存ライブラリを独自のディレクトリへ配置する場合は、`TKPK_ZLIB_PREFIX` にzlib・SQLiteのヘッダーとライブラリの配置先を指定します。

PDFの公開テストは架空の文字と罫線から生成します。macOSではPDFKitによる読み取りと回転も検証します。

macOS CIでは標準のCompressionを使うため、この追加導入は不要です。解析テストもIPA作成前に実行し、失敗時は配布を止めます。パッケージcheckout、ビルド、モジュールキャッシュ、架空XLSXは専用一時ディレクトリにまとめ、終了時に削除します。SwiftPMの共有依存キャッシュは無効にします。通常の `swift test` を直接実行すると既定のキャッシュ・`.build`が残るため、このスクリプトを使ってください。

Xcode側も依存のcheckout・キャッシュをビルド用一時ディレクトリへ指定し、repository cacheを無効にしています。Actions cache・artifactの保存は追加していません。`Package.swift`、Xcodeプロジェクト、2か所の `Package.resolved` は同じコミットに揃えます。

### 復旧の負荷と中止を確認する入力

`RecoveryBuilderTests` は680セル・各3項目24群の完全架空の返却PDFレイアウトから、前処理・Rules・Validatorを通す。iOSでは固定項目の行をSourceへまとめるため、実Builderの出力は2,388件。49,308の独立Source入力は同じ架空文字と群の位置を使う別の契約回帰であり、Builderの実到達件数やモデルの精度として報告しない。背の高い跨セルSource、原順、共有の比較・文字列上限、内側取消、上限時に次のモデルを読み込まないことも検証する。初期接続時にはLinux295件、Native Mac343件が成功した。最新の件数・ソース別結果は[検証記録](verification.md)を参照する。Apple SDKのiPhoneビルドでworkerと各Providerの接続を確認し、OS26/27の実アプリUIで安定した詳細表示、採用・再起動後の保持を確認した。物理端末のモデル推論・メモリ・取消は別に確認する。

## このLinux環境のSwift

2026-10-15の管理環境はDebian13/x86_64。公式Swift6.1.2を`/workspace/toolchains/swift-6.1.2`へ導入した。
SQLite3.53.4のheaderと共有library、Ubuntu ICU74を`/workspace/toolchains/build-deps`へ展開した。
システムSQLite3.46.1と新header／static libraryが混ざる構成ではDB検査が異常終了したため、同じ版の共有libraryを使う。

```sh
export PATH="/workspace/toolchains/swift-6.1.2/usr/bin:$PATH"
export LD_LIBRARY_PATH="/workspace/toolchains/build-deps/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export TKPK_ZLIB_PREFIX="/workspace/toolchains/build-deps"
swift --version
bash tools/test-materials.sh
bash tools/test-parsing.sh
```

以下は以前の環境の設置場所。今回の環境では存在しなかった。

この開発環境ではSwift 6.1.2を `/home/ubuntu/.local/share/swift-6.1.2` に配置しています。既定のPATHには含まれていません。zlib・SQLiteの開発ファイルは `/home/ubuntu/.local/share/takupoke-build-deps` にあります。

現在のOSにはSwift Package Managerが必要とする `libxml2.so.2` がないため、Ubuntuの公式パッケージ `libxml2`・`libicu74` を `/home/ubuntu/.local/share/swift-6.1.2-compat` に展開しています。システムのライブラリは変更せず、実行時だけ参照します。

```sh
export PATH="/home/ubuntu/.local/share/swift-6.1.2/usr/bin:$PATH"
export LD_LIBRARY_PATH="/home/ubuntu/.local/share/swift-6.1.2-compat/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export TKPK_ZLIB_PREFIX="/home/ubuntu/.local/share/takupoke-build-deps"
swift --version
bash tools/test-materials.sh
bash tools/test-parsing.sh
```

これらはこの端末の設置先です。別のLinux環境では実際の設置先に合わせます。LinuxのSwiftではPDFKit・SwiftUI・iOSの実行検証はできないため、該当部分はmacOS・Xcodeで確認します。

## UI検証とビルドの並列実行

通常画面はiOS 26・27で各2組、手動訂正は各OSで5ケースに分けて実行します。
明示選択訂正と、任意訂正を外して選び直す操作は別々に実行します。配布用Runnerは既存の配布検査とNative検査、通常UI、手動訂正、警告経路の追加8件とローカライズを含む全25検査の成功後に割り当てます。同一コミットのスクリーンショットに対するCodexと利用者の直接レビューを確認します。
公開前にも同じ実行・試行・コミットの成功を照合します。
対象は[シミュレーター検証](simulator-verification.md)、
測定結果は[CIの実行時間](ci-performance.md)を参照してください。

`tools/build-ios.sh` は同じRunner内で次の順に実行します。標準ファイル画面の表示とアクセシビリティ取得が、保存・解析テストのSwiftコンパイルとCPU・メモリを競合しないようにします。別Runnerの実アプリUI4組との並行実行は維持します。

- `tools/test-picker-ui.sh`：使い捨てのiPhoneシミュレーターで標準ファイル選択画面を検証。XCUITestでボタンをタップし、別の検証で表示領域・遅れたキャンセル・表示拒否後の再選択・選択結果の引き継ぎを確認。
- `tools/build-ios-app.sh`：保存・解析テストの後にiPhone向けReleaseビルドを実行。

UI検証用のXcodeプロジェクトは `tools/picker_test_project.py` が一時ディレクトリへ生成します。検証後はプロジェクト・テスト結果・シミュレーターを削除します。

`tools/parallel_build.py` が各処理の終了結果を確認し、すべて成功した場合だけIPA作成へ進みます。先の処理が失敗したら次の処理を開始せず、中止時には子プロセスも停止します。処理ごとのログは実行中に出力し、一時ディレクトリとシミュレーターは後片付けします。プロセス制御とBash実行のテストはmacOS・Linuxで実行し、Windowsでは省略します。

## ファイルを変更するとき

- SwiftUI 画面は `Takupoke/` に追加する。新しい Swift ファイルは Xcode プロジェクトの Sources にも登録する。
- Bundle ID と最低 iOS は `distribution/config.json` と Xcode の設定を一致させる。導入済みアプリの更新を維持するため、Bundle ID は安易に変更しない。
- バージョンの major / minor は `distribution/config.json` の `versionPrefix` で管理する。patch と build は CI が付与する。
- 権限、拡張機能、署名設定を追加するときは、Source の `appPermissions` と IPA 検証処理も更新する。`Info.plist` に `…UsageDescription` を足したら、同じキーと文を `tools/release.py` の `PRIVACY` にも書く（違うとAltStoreがインストールを拒否する。`tests/test_distribution.py` が一致を確認する）。現在はカレンダーの読み取り（#254）・通知許可・バックグラウンド更新の登録と、Required Reason APIのプライバシー宣言を含む。
- 配布や機能の挙動を変えたらREADMEと関連手順、`distribution/release-notes.txt` を更新する。

アイコンはWeb版のクラシックを元にした `Takupoke/AppIcon.icon` です。Xcode 27.2でLiquid Glass用にコンパイルします。素材の出典・更新方法・各外観の指定は[アプリアイコン](app-icon.md)を参照してください。

## push と CI

`main` へpushすると自動検査と架空の画面撮影を実行します。公開は同じ`main`コミットの画像をCodexと利用者が直接レビューし、両者の承認を指定した手動実行で行います。Pull Requestでは検査とビルドを確認できます。 [公開判定](ui-warning-evidence.md#公開判定)

OCRの研究用ワークフローは必要なときにActionsから手動実行できます。一時的な `research/ocr/` 配下のブランチでは、従来と同じ対象ファイルの変更に限り、自動実行も利用できます。独立生成した架空PDFの追加検証は[原行順による復旧](ordered-row-recovery-contract.md)を参照してください。

既存の`GH_TOKEN`が利用できてもGitのcredential helperが未設定なら、HTTPSのpushだけが認証エラーになる場合があります。
秘密値を表示せず認証の有効性とhelper設定を確認し、既存認証が使える場合はコマンド限定で
`git -c credential.helper='!gh auth git-credential' push`を使えます。グローバル設定の変更や利用者の再接続を先に求めません。

コード変更後は対象コミットのActionsが完了するまで確認し、失敗時はログを調べて修正します。文書のみのpushではActionsを監視しません。取得したログは確認後に削除し、共有する情報に個人情報を含めないでください。

## Mac が利用できる場合の任意のビルド

Mac の所有は必須ではありません。Xcode 27.2 を利用できる場合のみ、次のようにローカルビルドできます。

```sh
export TKPK_VERSION=0.1.1
export TKPK_BUILD=1.1
export TKPK_COMMIT="$(git rev-parse HEAD)"
bash tools/build-ios.sh ./dist
```

これは動作検証用です。配布は Actions から行います。ビルド途中のファイルは専用一時ディレクトリを終了時に削除します。指定した出力先の IPA などは成果物として残るため、確認後に不要な `dist/` を削除してください。

## 参照

- [PDF復旧・OCR・ローカルAIの未実装方針](https://github.com/n624-dev/takupoke-win/blob/codex/pdf-local-recovery/documentation/pdf-recovery-pending-policy.md)
- [OCR・PDF精度改善の未実装参考候補と色比較の条件](https://github.com/n624-dev/takupoke-win/blob/codex/pdf-local-recovery/documentation/ocr-improvement-reference.md)。参考案は今すぐ全項目を実装する指示ではない。実装できた項目は参考一覧から削除する。OCR・AIの推論は端末内のみとし、学校資料・画像・OCR文字・Prompt・結果を外部へ送信しない。モデル取得通信を資料解析から分離し、Private Cloud Computeを含むリモート推論へ切り替えない。

- [GitHub の macOS runner 構成](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)
- [GitHub のコミットメール設定](https://docs.github.com/en/account-and-profile/how-tos/email-preferences/setting-your-commit-email-address)
- [actionlint](https://github.com/rhysd/actionlint)

### OCRの全ページ取得証明

OCR復旧では、認識できたセル内だけでなく、全ページの非罫線インクが取得文字の箱で覆われることを確認します。クラス行全体やセル外注記の未取得を、残りの文字だけで成功扱いしません。非OCR経路の条件、既存の32M上限・中止処理、認識信頼度のしきい値は維持します。

取得成功後にアプリ内部の `ocrCoverageProof` version 2へページ番号・元グレースケール寸法・SHA256を記録します。モデル応答のSchema2と、文字・箱・順序・セル証明・取得証明を結び付けるscope fingerprintは従来どおりです。版2は罫線に接続しないインクを検査した後に発行します。版1と証明のない旧OCR結果は元PDFと手動訂正を含む採用記録を端末に保持し、再検証まで時間割・ホーム・通知から除外します。以前の画像ハッシュや採用記録から版2へ変換する経路は設けません。正しく確認された非OCR結果は、従来どおり採用日時と確認履歴を保持して再検証できます。版1の導入時は通常Parser25・特殊Parser22でした。

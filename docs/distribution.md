# PC経由のインストールと配布の仕組み

このページは2部構成です。

- **前半（利用者向け）**: WindowsまたはMacのPCを使って iPhone に入れる手順
- **後半（開発者向け）**: 配布物が自動で作られ公開される仕組み

> **まずはこれだけ**
> - iOS 26・27 で使える、標準の手順です。
> - Windows または Mac に **AltServer** を入れて、iPhone に **AltStore Classic** を入れます。
> - 次に、Source を追加して たくポケ をインストールします。
> - 無料の Apple Account の場合、**7日ごとの署名更新**が必要です。

> [!NOTE]
> iOS 27 以降で LocalDevVPN をすでに持っている場合は、PCを使わない [AltStore PAL経由の導入](altstore-pal-install.md) も使えます。LocalDevVPN は App Store から削除されたため、新しく入手できません。

---

# 利用者向け

## 配布元

| 項目 | 値 |
| --- | --- |
| 入手元 | [GitHub Releases](https://github.com/n624-dev/takupoke-ios/releases) |
| Source URL | `https://github.com/n624-dev/takupoke-ios/releases/latest/download/altstore-source.json` |
| 対応端末 | iOS 26・27 の iPhone |
| アプリの表示言語 | 日本語・英語 |

---

## PCとiPhoneの準備

必要なものは、WindowsまたはMacのPC、PCとつなぐUSBケーブル、Apple Account（無料で構いません）です。

### Windowsの場合

1. [AltStore 公式の Windows 導入手順](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows) にあるリンクから、iTunesとiCloudをインストールします。Microsoft Store版は使いません。
2. [AltStoreのダウンロードページ](https://altstore.io/download) から、**AltServer** をインストールします。
3. AltServerを起動します。ネットワークへのアクセスを確認されたら、「プライベート ネットワーク」を許可します。
4. iPhoneをUSBケーブルでPCにつなぎ、iPhoneのロックを解除して「信頼」を押します。
5. iTunesを開き、Apple Accountでサインインします。
6. iTunesでiPhoneの画面を開き、「Wi-Fi経由で同期」をオンにします。

### Macの場合

1. [AltStoreのダウンロードページ](https://altstore.io/download) から、**AltServer** をダウンロードします。
2. AltServerを「アプリケーション」フォルダーに入れて、起動します。
3. iPhoneをUSBケーブルでMacにつなぎ、iPhoneのロックを解除して「信頼」を押します。
4. FinderでiPhoneを開き、「Wi-Fi接続時にこのiPhoneを表示」をオンにします。

ほかの操作を求められた場合は、[AltStore 公式の Mac 導入手順](https://faq.altstore.io/altstore-classic/how-to-install-altstore-macos) に従ってください。

### iPhoneにAltStore Classicを入れる

1. PCでAltServerのアイコンを押します。Windowsは画面右下の通知領域、Macは画面上のメニューバーにあります。
2. 「Install AltStore」から、つないだiPhoneを選び、Apple Accountを入力します。
3. iPhoneの「設定」→「一般」→「VPNとデバイス管理」を開き、自分のApple Accountを信頼します。
4. 「設定」→「プライバシーとセキュリティ」→「デベロッパモード」をオンにします。
5. iPhoneを再起動し、表示された確認でもう一度オンにします。
6. AltStore Classicを開き、Apple Accountでサインインします。

> [!IMPORTANT]
> Apple Accountのパスワード・確認コード・証明書・端末識別子は公開Issueに貼らないでください。

接続や署名でつまずいた場合は、[AltStore 公式のトラブルシューティング](https://faq.altstore.io/altstore-classic/troubleshooting-guide) を参照してください。

---

## インストールする

PCのAltServerは起動したままにして、iPhoneを同じWi-FiかUSBケーブルでつないでおきます。

1. [最新のRelease](https://github.com/n624-dev/takupoke-ios/releases/latest) を開き、公開版を確認します。
2. iPhone の AltStore Classic で **Sources** を開き、上の Source URL を追加します。
3. Source 内の「たくポケ」をインストールします。
4. アプリを開き、初期設定に沿って「データの取得 → OneDriveの準備 → 時間割ファイルの選択 → クラスの選択 → 通知 → 学校行事の取得」を進めます。あとで設定することもできます。
5. 「設定」→「サポート」→「このアプリについて」で、バージョンとビルドが Release の内容と一致することを確認します。

---

## アップデートする

1. AltStore Classic で **Source / 更新一覧** を更新します。
2. 新しいバージョンが表示されたらインストールします。
3. 「設定」→「サポート」→「このアプリについて」で、バージョンとビルドが更新されたことを確認します。

同じ署名用アカウントを使い、アプリを削除せずに上書きすると、クラス・お気に入り・メインカラーなどの個人設定を引き継げます。学校の非公開資料は、日本時間の4月1日・10月1日を過ぎてアプリが新しい半期を確認した際に削除されます（[データの保存期限](private-data-lifecycle.md)）。

> [!TIP]
> **「署名の更新」と「アプリの更新」は別の操作です。** 無料の Apple Account では、7日ごとに署名を更新する必要があります。PCでAltServerを起動し、同じWi-FiまたはUSBでiPhoneを接続して、AltStore Classicの「My Apps → Refresh All」を実行します。Classic自体の署名も切れた場合は、既存のClassicを削除せず、PCのAltServerから再インストールして更新します。[AltServer公式ガイド](https://faq.altstore.io/altstore-classic/altserver)

---

## うまくいかないとき

| 症状 | 対処 |
| --- | --- |
| Source は見えるがインストールできない | 表示されたエラー、AltServerとの接続、署名期限、対応iOSを確認する |
| 更新が表示されない | Source を読み込み直し、インストール済みと公開版のバージョン／ビルドを比べる |
| Source URL が 404 になる | URLを確認し、最新のReleaseに `altstore-source.json` があるか確認してから再取得してください |
| たくポケの署名が切れて起動できない | PCでAltServerを起動し、iPhoneを接続して、Classicの「My Apps → Refresh All」を実行してください |
| AltStore Classicも署名切れで開けない | 既存のClassicを残したまま、PCのAltServerから同じApple AccountでClassicを上書きインストールします。その後に「My Apps → Refresh All」を実行してください |

---

# 開発者向け

<details>
<summary>自動化の構成</summary>

ワークフローは [ios-release.yml](../.github/workflows/ios-release.yml) です。

1. **checks**: 架空データで配布スクリプトをテストします。
2. **Native・simulator・manual**: Native PDF／復旧検査、iOS 26・27の通常UI、手動訂正、警告画面の検証・撮影を実行します。日本語・英語の検査は同じ実行から [ローカライズ検査](../.github/workflows/ios-localization.yml) を呼びます。対象の全ジョブは [配布ワークフロー](../.github/workflows/ios-release.yml) と [公開前の検査定義](../tools/release_gate.py) で確認できます。
3. **release ジョブ内のビルド**: 公開前のすべての必須検査が成功したら、ホストテスト・ファイル選択UI検証・iPhone向けReleaseビルドを実行し、`Payload/Takupoke.app` を IPA 化します。署名用の Secrets は不要です。
4. **Source 生成**: IPA の Info.plist、対象OS、実行ファイル、サイズを検査して Source を生成します。不一致があれば停止します。
5. **公開前の検証確認**: `tools/release_gate.py` は同じ実行ID・試行番号・コミットの必須検査を確認します。失敗・中止・想定外のスキップ・APIエラー・時間切れでは公開を止めます。
6. **画像の確認と公開**: 公開前に、mainで `iOS build and AltStore release` を手動実行して全体の検査・撮影を行います（mainへのpushでは変更に応じた検査だけを実行します。[CIの実行時間](ci-performance.md#変更に応じた検査の選択2026-12-19利用者決定)）。Codexが画像ごとに所見を記録し、依頼者も同じ画像を直接開いて元の依頼チャットで明示承認します。対象コミット・撮影実行ID・試行番号・画像集合のSHA-256に両方の記録を結び付け、同じコミットの `workflow_dispatch` で公開します。公開時はApple側の検査を繰り返さず、撮影した実行の全必須チェックの結果を `release_gate.py` で照合してからビルドします。公開ジョブは証跡を照合し、draft に4個の配布物を添付します。再ダウンロードした内容のSHA-256が一致したら公開し、Latestを切り替えます。[画像の公開判定](ui-warning-evidence.md#公開判定)利用者が `owner_override` で例外を指定した場合だけ、検査済みの実行のソースを画像確認と必須チェックの判定なしで公開します（同じ節の7）。公開ジョブと `build-check` は、IPAを作る前にファイル選択画面の実画面のテスト（Picker UI、`tools/test-picker-ui.sh`）を実行します。このテストは25分で打ち切ります。失敗か打ち切りでビルドは止まりますが、公開の手動実行の `picker_waiver` に利用者の正確な文 `User waived <コミット> Picker UI` があるときだけ、結果をログに残してIPAのビルドに進みます（2026-12-20利用者決定。過負荷の実行マシンでこのテストが失敗せずに止まり続け、ジョブが期限まで終わらなかったため。テスト自体は毎回実行し、UIテストの例外と同じく、失敗を認めるのは利用者の文があるときだけです）。また、公開の手動実行の `picker_skip` に利用者の正確な文 `User skipped <コミット> Picker UI` があるときは、このテストを実行せずにIPAのビルドに進みます（2026-12-20利用者決定。過負荷の実行マシンでは、このテストの途中で実行マシン全体が止まり、25分の打ち切りやログの出力も止まったため）。公開ジョブの期限は75分です。

PR、またはmain以外を対象に配布ワークフローを起動した場合は、読み取り権限だけの `build-check` ジョブでビルドします。ジョブ間の IPA 受け渡し用 artifact は作成しません。

Source は IPA と同じ Release を参照します。IPA・アイコンの URL には固有のタグが入り、後の配布で中身を上書きしません。固定 Source URL だけが Latest に追従します。Source は最新の1版を掲載し、過去の IPA と各時点の Source は各 Release に残ります。

計測方法と改善前後の所要時間は [CIの実行時間](ci-performance.md) を参照してください。アプリのコードを変えない配布処理の変更では、利用者向け更新内容を新しい機能として記載しません。

</details>

<details>
<summary>表示言語の配布前確認</summary>

配布用IPAに日本語・英語のアプリ内文言と名称が含まれることを確認します。同じ候補の日本語・英語の画面と通知、iOSのアプリ別言語変更、未対応言語での日本語表示を確認し、結果を[検証記録](verification.md)に残します。画面・エラー・アクセシビリティの確認範囲は[ローカライズの開発手順](localization.md)を参照してください。

</details>

<details>
<summary>バージョン・build番号</summary>

更新内容は `distribution/release-notes.txt` に記載し、配布する変更ごとに見直します。生成時の文面を `release.json` に保存し、GitHub Releases と AltStore のバージョン説明へ同じ内容を反映します。空欄・欠落では生成を停止し、検証時は生成済みの文面と Source の一致を確認します。

`distribution/config.json` の `versionPrefix` が `0.1`、Actions の run number が `12`、run attempt が `1` の例です。

| 項目 | 例 |
| --- | --- |
| CFBundleShortVersionString | `0.1.12` |
| CFBundleVersion | `12.1` |
| Release タグ | `v0.1.12-build.12.1` |
| 新しいワークフロー実行 | `0.1.13` / `13.1` |
| 同じ実行の全ジョブ再実行 | `0.1.12` / `12.2` |

番号は CI で生成し、IPA と Source の両方に反映します。番号更新の Git コミットは作りません。PR や失敗により欠番が発生することがあります。現在は run number 1〜9999、attempt 1〜99 に限定しています。

</details>

<details>
<summary>失敗・再実行・復旧</summary>

新しい draft は作成APIの応答から Release ID を受け取り、そのIDで取得・添付・照合・公開します。作成直後の draft を一覧やタグで再検索しません。添付ファイルも asset ID で読み戻して SHA-256 を照合します。APIや照合の失敗時は公開せず停止します。

| 状況 | 動作・対応 |
| --- | --- |
| テスト・ビルド・検証が失敗 | 新しい Release は公開されず、前の Source を維持 |
| アップロード・照合に失敗 | draft のまま停止し、前の Latest は変更しない |
| release ジョブを再実行 | 同じジョブ内で再ビルドし、新しい build 番号を付与。同じ版の既存 draft に再送する場合も、公開済みの成果物は置き換えない |
| 新しい `main` が先に存在 | 古いコミットの実行は公開を見送る |
| 最新より古い番号の再実行 | 最新の配布を巻き戻さず公開を見送る |
| Xcode が見つからない | runner の提供バージョンと `DEVELOPER_DIR` を照合 |

最終 API 呼び出しで通信が切れた場合は公開できている可能性もあるため、メンテナーが Release の状態を確認します。再実行時はバージョンとビルドを照合し、公開済みと同じか、それより古い組み合わせなら公開を見送ります。

公開後に不具合が判明したら、修正後のコミットで検査・画像レビューと承認を済ませ、新しい番号で配布します。緊急時は GitHub で前の正常な Release を Latest に戻せますが、端末のアプリが自動でダウングレードされるわけではありません。公開済み IPA の差し替えは行いません。

</details>

<details>
<summary>キャッシュと一時保存</summary>

Actions のビルド・依存関係キャッシュやジョブ間のIPA受け渡し用artifactは使いません。架空データだけを写した確認用PNGと撮影manifestは、直接レビューのためGitHub Actions Artifactsに3日間保存します。正式配布のIPAは同じmacOSジョブ内でビルドから公開まで完結し、終了時にrunner内の成果物を削除します。

GitHub Releases の添付は Actions のキャッシュ・artifact と別の配布用保存です。正式な Release を件数制限で自動削除することはしません。ビルド用の一時ファイルと照合用のダウンロードも、処理終了時に削除します。

</details>

<details>
<summary>過去の開発版</summary>

開発版の配布は終了しました。公開済みの開発版は GitHub Releases の履歴から取得できます。正式配布は `main` の配布ワークフローで行います。

</details>

## 関連リンク

- [AltStore PAL経由の導入](altstore-pal-install.md)
- [ファイル選択と取得](materials.md)
- [困ったとき](troubleshooting.md)
- [検証記録](verification.md)

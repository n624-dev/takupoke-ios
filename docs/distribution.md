# AltStore Classic による導入・更新と配布の仕組み

[README に戻る](../README.md)

新規導入は [AltStore PAL 経由のインストール手順](altstore-pal-install.md) を主な案内とします。この文書には、WindowsのAltServerを使う導入手順と、開発者向けの生成・公開方法を記載しています。

## 配布先

| 項目 | 値 |
| --- | --- |
| リポジトリ | [n624-dev/takupoke-ios](https://github.com/n624-dev/takupoke-ios) |
| 公開成果物 | [GitHub Releases](https://github.com/n624-dev/takupoke-ios/releases) |
| Source | `https://github.com/n624-dev/takupoke-ios/releases/latest/download/altstore-source.json` |
| 元の Bundle ID | `io.github.n624dev.takupoke` |
| 対象端末 | iOS 26・27のiPhone |
| アプリの表示言語 | 日本語（開発言語・既定）・英語 |
| 配布方式 | AltStore Classic が導入時に署名する IPA |

## Windows と iPhone の準備

1. [AltStore 公式の Windows 導入手順](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows) に従い、Windows に AltServer を準備し、iPhone に AltStore Classic を導入します。関連する Apple ソフトウェアや接続設定は公式手順に合わせます。
2. AltStore / AltServer 側で必要なサインインと端末側の設定を済ませます。Apple ID・パスワード・証明書を GitHub や CI に登録しないでください。
3. AltStore Classic 自体がアプリをインストールできる状態にします。接続や署名の問題は [公式トラブルシューティング](https://faq.altstore.io/altstore-classic/troubleshooting-guide) を参照します。

ここではWindowsのAltServerを使う経路を説明します。AltStore 自体の署名更新と、たくポケの新しいバージョンへのアップデートは別の操作です。

## 初回導入

1. [最新Release](https://github.com/n624-dev/takupoke-ios/releases/latest)を開き、公開版を確認します。
2. iPhone の AltStore Classic の Sources 画面で Source を追加し、上記の固定 URL を入力します。
3. Source 内の「たくポケ」をインストールします。
4. アプリを開き、初期設定に沿って認証・ファイル選択・クラス選択を行います。あとで設定することもできます。
5. 「設定」→「サポート」→「このアプリについて」で、バージョン・ビルドが Release と一致することを確認します。

初回導入の確認には個別 IPA の手動インポートだけでなく、Source からの導入が必要です。

## アップデート確認

1. `main` に次の変更をpushし、対象コミットの検査・撮影後にCodexが画像別に所見を記録します。利用者が同じ画像を直接開き、このチャットで承認します。公開担当者は両方の記録をコミットSHA・実行ID・試行番号・画像集合のSHA-256に結び付け、同じコミットの`workflow_dispatch`で公開します。 [公開判定](ui-warning-evidence.md#公開判定)
2. メンテナーが新しい Release と Source の生成を確認します。
3. AltStore Classic で Source / 更新一覧を更新し、新しいバージョンをインストールします。
4. 「設定」→「サポート」→「このアプリについて」でバージョン・ビルドが新しくなったことを確認します。クラス・お気に入り・メインカラーなどの個人設定は保持します。学校由来の保存データには [半期ごとの削除](private-data-lifecycle.md) が適用されます。確認中にアプリを削除しないでください。
5. iOS / AltStore / AltServer のバージョンと結果を [検証記録](verification.md) に残します。

## 自動化の構成

ワークフローは [ios-release.yml](../.github/workflows/ios-release.yml) です。

1. **checks**：架空データで配布スクリプトをテスト。
2. **Native・simulator・manual**：Native PDF／復旧検査、iOS 26・27の通常UI各2組、手動訂正各5ケースと、警告経路の追加8件を専用Runnerで実行。日本語・英語のローカライズ検査は同じ実行から [ios-localization.yml](../.github/workflows/ios-localization.yml) を呼びます。
3. **release ジョブ内のビルド**：公開前の全25検査が成功してから、ホストテスト・ファイル選択UI検証・iPhone向けReleaseビルドを実行し、`Payload/Takupoke.app` をIPA化。署名用Secretsは不要。
4. **Source 生成**：IPA の Info.plist、対象 OS、実行ファイル、サイズを検査して Source を生成。不一致があれば停止。
5. **公開前の検証確認**：`tools/release_gate.py`が同じ実行ID・再実行回・コミットの配布検査・Native・通常UI・手動訂正・警告経路の追加検査・ローカライズを含む全25検査の成功を確認します。未完了なら60秒間隔で待機し、失敗・中止・想定外のスキップ・APIエラー・時間切れでは公開を停止します。
6. **同じ release ジョブ内の公開**：撮影台帳、対象コミットと画像集合、Codex・利用者の両方の承認を検証した後、Releaseをdraftとして作成して4個の成果物をアップロード。再ダウンロードした内容のSHA-256が一致した後に公開し、Latestを切り替え。

PR と配布対象外のブランチは、読み取り権限だけの `build-check` ジョブでビルドします。ジョブ間の IPA 受け渡し用 artifact は作成しません。

計測方法と改善前後の所要時間は[CIの実行時間](ci-performance.md)を参照してください。アプリのコードを変えない配布処理の変更では、利用者向け更新内容を新しい機能として記載しません。

Source は IPA と同じ Release を参照します。IPA・アイコンの URL には固有のタグが入り、後の配布で中身を上書きしません。固定 Source URL だけが Latest に追従します。

Sourceは最新の1版を掲載します。過去の IPA と各時点の Source は各 Release に残ります。major / minor や最低 OS の変更時には、旧端末向けの履歴掲載方針を改めて検討します。

## 表示言語の配布前確認

配布用IPAに日本語・英語のアプリ内文言と名称が含まれることを確認します。同じ候補の日本語・英語の画面と通知、iOSのアプリ別言語変更、未対応言語での日本語表示を確認し、結果を[検証記録](verification.md)に残します。画面・エラー・アクセシビリティの確認範囲は[ローカライズの開発手順](localization.md)を参照してください。

## バージョン・build 番号

更新内容は `distribution/release-notes.txt` に記載し、配布する変更ごとに見直します。生成時の文面を `release.json` に保存し、GitHub ReleasesとAltStoreのバージョン説明へ同じ内容を反映します。空欄・欠落では生成を停止し、検証時は生成済みの文面とSourceの一致を確認します。既存draftの再試行でもその版の文面を反映します。

`distribution/config.json` の `versionPrefix` が `0.1`、Actions の run number が `12`、run attempt が `1` の例です。

| 項目 | 例 |
| --- | --- |
| CFBundleShortVersionString | `0.1.12` |
| CFBundleVersion | `12.1` |
| Release タグ | `v0.1.12-build.12.1` |
| 新しいワークフロー実行 | `0.1.13` / `13.1` |
| 同じ実行の全ジョブ再実行 | `0.1.12` / `12.2` |

番号は CI で生成し、IPA と Source の両方に反映します。番号更新の Git コミットは作りません。PR や失敗により欠番が発生することがあります。現在は run number 1〜9999、attempt 1〜99 に限定しています。ワークフロー名の変更や番号上限への到達時は採番方針を見直してください。

## 失敗・再実行・復旧

新しい draft は作成APIの応答から Release ID を受け取り、そのIDで取得・添付・照合・公開します。作成直後の draft を一覧やタグで再検索しません。添付ファイルも asset ID で読み戻して SHA-256 を照合します。一覧は処理開始時の既存 Release 確認に使用します。APIや照合の失敗時は公開せず停止します。

| 状況 | 動作・対応 |
| --- | --- |
| テスト・ビルド・検証が失敗 | 新しい Release は公開されず、前の Source を維持 |
| アップロード・照合に失敗 | draft のまま停止し、前の Latest は変更しない |
| release ジョブを再実行 | 同じジョブ内で再ビルドし、新しい build 番号を付与。同じ版の既存 draft に再送する場合も、公開済みの成果物は置き換えない |
| 新しい `main` が先に存在 | 古いコミットの実行は公開を見送る |
| 最新より古い番号の再実行 | 最新の配布を巻き戻さず公開を見送る |
| Source URL が 404 | 初回公開未完了、Latest 未設定、または該当添付がない状態を確認 |
| Xcode が見つからない | runner の提供バージョンと `DEVELOPER_DIR` を照合 |
| Source は見えるが導入できない | AltStore のエラー、署名・接続、iOS、IPA と Source の整合を確認 |
| 更新が表示されない | Source を再取得し、インストール済みと公開版の version / build を比較 |

最終 API 呼び出しで通信が切れた場合は公開できている可能性もあるため、メンテナーが Release の状態を確認します。再実行時は同じ版が公開済みならスキップします。

公開後の不具合は、修正を push して新しい番号で配布するのが基本です。緊急時は GitHub で前の正常な Release を Latest に戻せますが、端末のアプリが自動でダウングレードされるわけではありません。公開済み IPA の差し替えは行いません。

## キャッシュと一時保存

Actions のビルド・依存関係キャッシュと受け渡し用artifactは使用しません。架空の警告画面と撮影manifestだけは、直接レビューのため3日間GitHub Actions artifactへ保存します。正式配布のIPAは同じ macOS ジョブ内でビルドから公開まで完結し、終了時に runner 内の成果物を削除します。

GitHub Releases の添付は Actions のキャッシュ・artifact と別の配布用保存です。正式な Release を件数制限で自動削除することはしません。不要な失敗 draft は公開されず、正常な Source からも参照されません。保存の区分は [Actions のストレージ](https://docs.github.com/en/billing/concepts/product-billing/github-actions) と [Releases の説明](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases) を参照してください。

公開内容の照合では、その実行でアップロードした成果物を取得します。IPA は版ごとに固有の URL を使い、同一 URL の中身を差し替えません。

GitHub 側の配信キャッシュをこのリポジトリから完全に無効化することは保証しません。固定 Source URL の反映が遅れる場合は、Release の Source と AltStore の表示を照合し、時間をおいて再取得します。

ビルド用一時ファイル・照合用ダウンロードも処理終了時に削除します。Actions の実行ログは GitHub の保持期限に従います。キャッシュや artifact の使用量を手動で整理する運用は設けません。

## 過去の開発版

開発版の配布は終了しました。公開済みの開発版はGitHub Releasesの履歴から取得できます。正式配布は `main` の配布ワークフローで行います。

## 公式資料

- [AltStore Source の仕様](https://faq.altstore.io/developers/make-a-source)
- [AltStore のアプリ更新判定](https://faq.altstore.io/developers/updating-apps)
- [GitHub CLI の Release 公開・Latest 設定](https://cli.github.com/manual/gh_release_edit)

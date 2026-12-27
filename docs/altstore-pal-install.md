# AltStore PAL経由のインストール

PCを使わずに、たくポケを iPhone に入れるための手順です。**AltStore PAL → AltStore Classic → たくポケ** の順に進めます。

> [!IMPORTANT]
> この手順で使う **LocalDevVPN は App Store から削除されたため、新しく入手できません。** すでに端末にある場合や、App Store の購入済みの一覧から再ダウンロードできる場合だけ使えます。それ以外の場合は [PCを使うインストール手順](distribution.md#pcとiphoneの準備) を使ってください。

> **まずはこれだけ**
> - 使うのは **iOS 27 以降の iPhone** です（iOS 26 は [PCを使うインストール手順](distribution.md#pcとiphoneの準備) を使ってください）。
> - **AltStore PAL** と **AltStore Classic** を入れてから、たくポケの Source を追加します。
> - 一度設定すれば、署名の更新に PC を起動しておく必要はありません。
> - 無料の Apple Account の場合、たくポケは **7日ごとに署名の更新**が必要です。

> [!NOTE]
> このページは**新規インストール**の方向けです。以前の AltStore Classic から署名証明書やアプリを引き継ぐ手順は扱いません。

---

## 必要なもの

| 項目 | 内容 |
| --- | --- |
| iPhone | iOS 27 以降 |
| Apple Account | 無料のアカウントで可 |
| App Store | Apple Accountの国・地域が日本で、日本国内で利用 |
| ネットワーク | Wi-Fi 接続（4G/5G のみでは進まないことがあります） |
| アプリ | AltStore PAL、AltStore Classic 2.3 以降、LocalDevVPN |

たくポケ本体は iOS 26・27 に対応していますが、この手順では PC を使わずに署名更新できる設定まで行うため、iOS 27 以降を前提にしています。

---

## 全体の流れ

| 手順 | やること |
| --- | --- |
| 1 | AltStore PAL を入れる |
| 2 | AltStore PAL から AltStore Classic を入れる |
| 3 | AltStore Classic の案内を確認し、求められたらサインインする |
| 4 | 求められたら UDID を入力する |
| 5 | Remote AltServer の設定を始める |
| 6〜7 | 必要に応じてペアリングし、LocalDevVPN を接続する |
| 8〜10 | Wi-Fi・VPN・サーバーを確認する |
| 11〜12 | たくポケの Source を追加してインストールする |
| 13 | 初期設定を行う |

---

## 1. AltStore PAL をインストールする

1. iPhone の Safari で [AltStore 公式ダウンロードページ](https://altstore.io/download) を開きます。
2. **Download** を押します。
3. 「AltStore LLC からの Marketplace を許可」のような確認が出たら、画面の案内に従って設定アプリで許可します。
4. もう一度ダウンロードページに戻り、**Download** を押して AltStore PAL をインストールします。

AltStore PAL は日本で正式に利用できます。

---

## 2. AltStore Classic をインストールする

1. iPhone で [AltStore Classic の公式 PAL Source](https://api.altstore.io/source/marketplace.altstore.io?app=com.rileytestut.AltStore) を開きます。
2. AltStore PAL に Source を追加します。
3. 表示された **AltStore Classic** をインストールします。

PAL 経由で入れた AltStore Classic 自体には、7日ごとの Refresh は必要ありません。無料のApple Accountでそこから入れた**たくポケは7日ごとの署名更新**が必要です。

---

## 3. AltStore Classic の初期設定を行う

1. AltStore Classic を起動します。
2. サインインを求められたら Apple Account を使います。Classicのバージョンと設定状態によっては、Remote AltServer の設定が先に表示されます。
3. 「Signing Certificate を Import するか」と聞かれたら、新規インストールで引き継ぐ証明書がなければ **Skip** を選びます。

新しい署名証明書が必要になったときは、Classic の案内に従って作成します。

---

## 4. UDID を入力する

「Please enter your device's UDID.」と表示された場合だけ、次の手順で入力します。**表示されなければ、この手順は不要です。**

<details>
<summary>Windows の iTunes で UDID を確認する</summary>

1. iPhone を USB で Windows PC に接続します。
2. 「このコンピュータを信頼しますか？」と出たら **信頼** を選びます。
3. Windows で iTunes を開きます。
4. iPhone のデバイス画面 → **概要** を開きます。
5. **シリアル番号の表示部分をクリック**します。
6. 表示が **UDID** に切り替わったら、その文字列を確認します。
7. AltStore Classic に戻り、確認したUDIDを入力します。コピーできる場合は貼り付けてもかまいません。

> [!IMPORTANT]
> UDID は環境によってはコピーできません。表示内容を確認して入力してください。**IMEI・EID・シリアル番号は UDID ではありません。**

UDID そのものについては、Apple の [Locating device identifiers](https://developer.apple.com/documentation/xcode/locating-device-identifiers) も参照できます。

</details>

---

## 5. Remote AltServer の設定を始める

AltStore Classic で **Settings → Set-Up Remote AltServer** を開きます。

Remote AltServer は、PC の AltServer を常時起動していなくても、アプリのインストールや Refresh ができる仕組みです。詳しくは [公式セットアップ手順](https://faq.altstore.io/altstore-classic/remote-altservers) を参照してください。

---

## 6. 必要に応じてペアリングとVPN設定へ進む

Classicが先にペアリングを求めた場合は、手順7で完了してからLocalDevVPNに戻ります。すでにペアリング済みの場合は、表示に従ってVPNの設定に進みます。

1. LocalDevVPNが端末にない場合は、App Storeの購入済みの一覧から再ダウンロードします。
2. 初回に VPN 構成の追加を求められたら許可します。
3. 画面が **Current status: Connected** になることを確認します。

LocalDevVPN は、iPhone の中にローカルネットワークのトンネルを作るために使います。

---

## 7. デベロッパモードを有効にしてペアリングする

たくポケを起動するには、**デベロッパモードを有効にする必要があります**。

### デベロッパモードを有効にする

1. AltStore Classic の Remote AltServer 設定画面で **Start Pairing** を押します。
2. iPhone の「設定」→「プライバシーとセキュリティ」→「デベロッパモード」を開きます。
3. **デベロッパモードをオン**にし、確認画面で再起動を選びます。
4. 再起動後に iPhone のロックを解除し、確認画面で有効化を選んでパスコードを入力します。
5. 「設定」に戻り、デベロッパモードがオンになっていることを確認します。

すでにオンの場合は、次のペアリングへ進みます。

### ペアリングを完了する

1. 再起動した場合は Wi-Fi の接続を確認し、Classic の設定画面を開き直します。
2. AltStore Classic の設定画面に戻り、**Start Pairing** を押します。
3. iPhone の「設定」→「プライバシーとセキュリティ」→「デベロッパモード」→ **Pair with AltStore** を開きます。
4. **Pair with AltStore** を選び、求められたらパスコードを入力します。
5. AltStore Classic に戻り、案内に沿って設定を続けます。

参考：[Apple のデベロッパモード有効化手順](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)、[On-Device Pairing の説明](https://www.patreon.com/rileyshane/posts/altstore-classic-169262530)

---

## 8. Wi-Fi と LocalDevVPN を接続する

Remote AltServer を使うときは、次の状態にします。

```text
Wi-Fi: 接続済み
LocalDevVPN: Connected
```

4G / 5G のみの状態では、LocalDevVPN が Connected でも `Status: Not Connected` と表示されることがあります。その場合は Wi-Fi に接続してください。

---

## 9. サーバーを選ぶ

AltStore Classic の **Settings → Server** を開きます。複数の Anisette Server が表示されますが、通常は**自動選択のままで問題ありません**。接続できない場合だけ、別の Popular サーバーに変更します。

あわせて **Prefer Remote AltServer** をオンにします。

---

## 10. 接続を確認する

AltStore Classic の Settings で、次の状態を確認します。

```text
Status: Connected
Wi-Fi: 接続済み
LocalDevVPN: Connected
Prefer Remote AltServer: ON
```

ここまで完了すれば、PC の AltServer を起動していなくてもインストール・Refresh ができます。

---

## 11. たくポケの Source を追加する

AltStore Classic の **Sources** 画面で Source を追加し、次の URL を入力します。

```text
https://github.com/n624-dev/takupoke-ios/releases/latest/download/altstore-source.json
```

公開中のバージョンや配布ファイルは [GitHub Releases](https://github.com/n624-dev/takupoke-ios/releases) で確認できます。

---

## 12. たくポケをインストールする

1. 追加した Source を開きます。
2. **たくポケ** のインストールボタン（表示例 **FREE**／**Install**）を押します。
3. 完了したら、ホーム画面から起動します。

### 「開発元を信頼していません」と表示されたら

1. iPhone の「設定」→「一般」→「VPNとデバイス管理」を開きます。
2. 「デベロッパAPP」で、**AltStore Classic の署名に使った自分の Apple Account** を選びます。
3. 信頼する操作を選び、確認画面の案内に従います。
4. ホーム画面に戻り、たくポケを開き直します。

---

## 13. インストール後に確認する

1. たくポケを起動し、初期設定に沿って進めます（データの取得 → OneDriveの準備 → 時間割ファイルの選択 → クラスの選択 → 通知 → 学校行事の取得）。
2. 「あとで設定」で終えた場合は、「設定」→「サポート」→「初期設定」から再開できます。
3. 「設定」→「サポート」→「このアプリについて」で**バージョン**と**ビルド**を確認できます。必要に応じて GitHub Releases の内容と照合してください。

---

## 7日ごとの署名更新

無料の Apple Account で入れたたくポケには、**7日間の署名期限**があります。期限が切れる前に次を行います。

1. 次の状態にします。

```text
Wi-Fi: 接続済み
LocalDevVPN: Connected
```

2. AltStore Classic を開きます。
3. **My Apps → Refresh All** を実行します。
4. たくポケの署名の残り日数が更新されたことを確認します。

Remote AltServer を設定済みなら、この操作のために PC の AltServer を起動しておく必要はありません。

> [!NOTE]
> 「署名の更新」と「アプリの更新（新しいバージョンへのアップデート）」は別の操作です。

---

## アプリをアップデートする

1. AltStore Classic で Source を更新します。
2. 新しいバージョンが表示されたら **Update** を押します。

> [!IMPORTANT]
> 通常のアップデートでは、先にたくポケを削除しないでください。上書きインストールすることで、端末内の設定を引き継げます。アプリに保存した学校ファイルや解析結果は、日本時間の4月1日・10月1日を過ぎてアプリが半期の切り替わりを確認した際に削除されます（[データの保存期限](private-data-lifecycle.md)）。

---

## うまくいかないとき

| 症状 | 対処 |
| --- | --- |
| LocalDevVPN を入れたのに設定が進まない | LocalDevVPN を `Connected` にする → AltStore Classic を完全に終了 → 開き直す → `Set-Up Remote AltServer` を開き直す |
| Remote AltServer が `Not Connected` になる | Wi-Fi と LocalDevVPN の両方が接続されているか確認する（4G/5G のみでは進みません） |
| Remote AltServer のサーバーにつながらない | `Settings → Server` で別の Popular サーバーを選ぶ |
| 「デベロッパモード」や `Pair with AltStore` が表示されない | iOS 27 以降・AltStore Classic 2.3 以降か確認 → Wi-Fi と LocalDevVPN を接続 → **Start Pairing** → 設定アプリを開き直す |
| 「デベロッパモードが必要」と出て起動できない | 手順7に戻り、**再起動後の有効化確認とパスコード入力まで**完了させてから開き直す |
| UDID が分からない | Windows の iTunes → iPhone → 概要 → シリアル番号の表示部分をクリック（IMEI・EID・シリアル番号は不可） |

---

## 関連リンク

- [たくポケ GitHub リポジトリ](https://github.com/n624-dev/takupoke-ios)
- [たくポケ GitHub Releases](https://github.com/n624-dev/takupoke-ios/releases)
- [AltStore PAL 公式ダウンロード](https://altstore.io/download)
- [PCを使うインストール手順](distribution.md#pcとiphoneの準備)
- [困ったとき](troubleshooting.md)

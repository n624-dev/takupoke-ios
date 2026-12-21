# ホーム画面ウィジェットの試作（#250）

AltStore Classic で配布するアプリにウィジェット拡張を足して動くかを、本実装の前に確かめるための試作です。動かなければウィジェットは見送り、他の機能には影響させません。

## 内容

- WidgetKit 拡張 `TakupokeWidget`（`io.github.n624dev.takupoke.widget`）を1つ追加し、アプリに埋め込みます。ウィジェットは「次の授業」の小サイズ（`systemSmall`）だけです。
- 拡張の対象端末はアプリと同じ iPhone と iPad です（`TARGETED_DEVICE_FAMILY = "1,2"`、#252）。iPad のホーム画面にも同じ小サイズで置けます。
- アプリと拡張は App Group `group.io.github.n624dev.takupoke` を共有します（`Takupoke/Takupoke.entitlements`、`TakupokeWidget/TakupokeWidget.entitlements`）。
- 共有するのは App Group に置く JSON（`widget-snapshot.json`、`Takupoke/WidgetSnapshot.swift`）だけです。SQLite のデータベースは共有しません。
- アプリはホームの「今日の予定」を組み立てるときに、その日の授業（休講を除く）を書き出し、内容が変わったときだけウィジェットの再読み込みを頼みます。資料の読み込み中や失敗時は書き出さず、前回の内容を残します。表示する名称と時刻はホームの授業の行と同じです。
- ウィジェットは授業の開始・終了の時刻と翌日0時（日本時間）に表示を切り替えます。授業中はその授業を、授業の前は次の授業を表示します。その日の授業が終わると「今日の授業は終わりました。」、日付が変わってアプリを開いていないときは「アプリを開くと今日の予定を表示します。」と表示します。複数のクラスを選んでいるときはクラス名も表示します。
- 文言はアプリの文字列カタログ（`Takupoke/NextLessonWidgetText.swift`）を共有し、日本語と英語で表示します。

## AltStore と署名

- AltStore は実行ファイルの署名に含まれる entitlements から App Group を登録し、署名チームを付けた実際の識別子を各バンドルの `Info.plist` の `ALTAppGroups` に書き込みます。アプリと拡張は `ALTAppGroups` の識別子を優先し、なければ宣言どおりの識別子を使います（`WidgetAppGroup.identifier`）。
- CI のビルドは署名なしのため、`tools/build-ios.sh` で拡張、アプリの順に entitlements 付きのアドホック署名をします。署名用のプロファイルは含めません。
- AltStore はソースに書かれていない entitlements を持つアプリを導入しないため、`altstore-source.json` の `appPermissions.entitlements` に `com.apple.security.application-groups` を書きます。`tools/release.py` は、IPA に入る拡張がこのウィジェット1つだけで、アプリと拡張の entitlements がこの App Group だけであることを確かめます。
- 拡張の分、無料の Apple Account で使う App ID が1つ増えます（本体と合わせて2つ）。
- UI テスト用のアプリ（`tools/app_test_project.py`）は拡張と App Group を外してビルドします。このときアプリは App Group を持たず、スナップショットを書きません。

## 確認項目

- [x] CI（`xcode-27`）でビルドでき、IPA に拡張が含まれる（0.1.623・0.1.628 として公開）
- [ ] AltStore Classic への導入と署名の更新ができる（導入は 2026-12-21 に実機で確認。署名の更新は未確認）
- [x] ホーム画面にウィジェットを追加できる（2026-12-21、実機。授業中の表示と「今日の授業は終わりました。」を確認）
- [x] アプリの更新後も App Group のデータが保たれる（2026-12-21、0.1.628 への更新後も実機で表示が続いた）

署名・導入の確認は実機が必要です。シミュレーターでの成功は代わりにしません。

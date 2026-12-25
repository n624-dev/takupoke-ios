# アプリアイコンと画面方向

iPhone（iPhone Duo を含む）と iPad のすべての向きに対応します（#252）。`Info.plist` の `UISupportedInterfaceOrientations` と `UISupportedInterfaceOrientations~ipad` に4方向を指定し、iPad では複数のウインドウを開けます（`UIApplicationSupportsMultipleScenes`）。

## 元素材と加工

Web版「クラシック」を使用します。出典は `n624-dev/takupoke-astro` のコミット `e08b9d65c83613b12a90259d426bfcdd51e5c22f`、`public/takupoke-1024.png`（角丸マスクを付ける前の1024px素材）です。

- 「たくポケ」の文字、赤い線、鉛筆の配置と配色を基にしています。
- 白い背景・焼き込まれた影を分離し、文字・線・鉛筆の面を均一な色にしています。元画像の色領域を抽出したPNGを使用します。
- 前景は `Takupoke/AppIcon.icon/Assets/` 内の `ClassicArtwork.png`（赤い輪と鉛筆）、`ClassicTaku.png`、`ClassicPoke.png` の3レイヤーです。
- 文字を必ずアイコン中央に置きます。1024px素材上で「たく」「ポケ」の各行の可視範囲の中心をx=512にそろえ、2行全体の上端267px・下端757pxから縦の中心もy=512にしています。鉛筆を含む外形の中心に合わせて文字を移動しません。
- 文字の位置を基準に赤い輪を拡大・配置し、鉛筆は縦横比を保って8度起こし、先端と赤い線のつながりを維持します。元の輪の内側に残った抽出時の小さな点も除去しました。
- 円形と角丸のプレビュー、大きな表示と60px相当の表示で確認します。円形の外へ前景が欠けないこと、文字と輪・鉛筆が重ならないことを画素でも検査します。円形マスクは確認用で、アプリ素材自体には焼き込みません。
- 通常は白背景・茶色の「たく」、ダークはシステムが用意する暗い背景（`system-dark`。色は指定しない）・温かみのあるグレー（#B6AC96）の「たく」です。「ポケ」・赤い線・鉛筆の配色は維持します。`icon.json` のappearance指定を使用し、ホーム画面で選んだアイコン外観に従ってOSが切り替えます。文字2レイヤーはLiquid Glassを無効にし、赤い輪・鉛筆には効果を残します。角丸マスクと有効な効果の描画はOSへ任せます。

クリア／色付き表示の基となるMono（ファイル内の `appearance: tinted`）では、「たく」「ポケ」を不透明な白の濃淡素材として明示します。濃い茶色の自動変換に任せず文字形状を維持するための指定で、通常・ダークの文字色には影響しません。クリアの明暗や壁紙に応じた最終描画はOSが行うため、端末での表示確認を必要とします。

## ビルドと配布

`AppIcon.icon` はXcodeのResourcesへ登録し、`ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` を使用します。Xcode 27.0でLiquid Glass用にコンパイルします。対応OSはiOS 26・27で、最低対応OSはiOS 26です。

`Assets.xcassets/AppIcon.appiconset/AppIcon.png` は同じ前景を白背景に合成した不透明PNGです。AltStore Source / Releaseの `icon.png` にも使用します。ネイティブの動的な光沢をPNGへ焼き込んではいません。

将来変更するときは `.icon` の前景・設定と配布用PNGを合わせて更新してください。旧カレンダーアイコンの生成スクリプトは削除しました。macOSではIcon Composerで各外観をプレビューできます。Linuxでの素材確認・CIでのコンパイルと、実機での明暗・色合い・クリア外観の確認は区別します。

参照: [Apple: Creating your app icon using Icon Composer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer)。ファイル構造はAppleの[Landmarksサンプル](https://developer.apple.com/documentation/swiftui/landmarks-building-an-app-with-liquid-glass)も参照しています。

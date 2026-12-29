# Strict PDF解析の詳細番号

通常・試験・試験返却のStrict解析と共通判定の拒否箇所を示す一覧。
原PDFは239.1で読めた時から不変。番号付き版の実機では3種類すべてP12／R126で拒否された。

画面のP01〜P25は大分類、R番号は実装内の失敗生成箇所を示す。
例えばP12とR127なら、罫線の変換・線幅を確認する条件で拒否された。
資料の種類・P番号・R番号・ページ番号だけを伝えればよく、本文や画像は不要。
複合guardは1箇所として扱う。その中のどの条件かまでは番号だけで断定しない。
R126の条件は四隅／R263の辺／R264の根拠／R265の重なりに分離した。旧保存番号は変更しない。
呼出元が分類を付け直した場合、画面のP番号と表の生成時分類が異なる場合がある。

番号は固定enum。既存番号を別の条件へ転用せず、新しい箇所は未使用番号を追加する。
本文・座標・フォント名・色・原本情報を番号に含めず、自動送信や診断コピーを追加しない。
旧保存エラーは番号なしで復元する。手動の解析は新たにReaderを実行する。
番号は拒否理由の識別用。幅広矩形の扱いを修正しても、実資料の復旧は別に確認する。

外部エラーが診断helperで変換された場合、番号は変換箇所を示す。元エラーの原因までは示さない。
共通ヘルパーを復旧処理が使う場合も同じ番号になるため、番号だけで経路は判断しない。

更新: `python3 -B tools/pdf_branch_catalog.py write`。
整合性: `python3 -B tools/pdf_branch_catalog.py check`。学校資料は読み込まない。

## 対応一覧（441箇所）

### 239.1のStrict判定（原条件と固定番号）

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R272 | P01 | `guard CGPDFScannerPopNumber(scanner, &value), value.isFinite else { throw PDF239TextFailure.unsupported(.b272) }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L26) |
| R273 | P01 | `guard CGPDFScannerPopName(scanner, &pointer), let pointer = pointer else { throw PDF239TextFailure.unsupported(.b273) }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L33) |
| R274 | P01 | `guard CGPDFScannerPopString(scanner, &value), let value = value else { throw PDF239TextFailure.unsupported(.b274) }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L38) |
| R284 | 分類なし／呼出元 | `guard length <= 200_000 else { throw` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L43) |
| R275 | P01 | `guard let bytes = CGPDFStringGetBytePtr(value) else { throw PDF239TextFailure.unsupported(.b275) }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L45) |
| R276 | P01 | `CGPDFArrayGetCount(array) <= 100_000 else { throw PDF239TextFailure.unsupported(.b276) }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L51) |
| R277 | P01 | `else { throw PDF239TextFailure.unsupported(.b277) }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L57) |
| R278 | P01 | `guard !CGPDFDictionaryGetObject(dict, key, &object) else { throw PDF239TextFailure.unsupported(.b278) }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L65) |
| R279 | P01 | `throw PDF239TextFailure.unsupported(.b279)` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L68) |
| R280 | P01 | `guard let table = CGPDFOperatorTableCreate() else { throw PDF239TextFailure.unsupported(.b280) }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L72) |
| R281 | P01 | `guard CGPDFScannerPopString(scanner, &text), let text = text else { throw PDF239TextFailure.unsupported(.b281) }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L128) |
| R282 | P01 | `CGPDFOperatorTableSetCallback(table, op) { _, p in PDF239DrawnTextReader.run(p) { _ in throw PDF239TextFailure.unsupported(.b282) } }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L138) |
| R283 | P01 | `guard succeeded else { throw PDF239TextFailure.unsupported(.b283) }` | [確認条件](../Takupoke/PDF239DrawnTextReader.swift#L146) |

### 239.1のStrict判定（原条件と固定番号）

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R285 | P01 | `guard let object = CGPDFContentStreamGetResource(stream, category, name) else { throw PDF239TextFailure.unsupported(.b285) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L10) |
| R286 | P01 | `guard CGPDFObjectGetValue(object, .dictionary, &dict), let dict = dict else { throw PDF239TextFailure.unsupported(.b286) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L12) |
| R287 | P01 | `guard !CGPDFDictionaryGetObject(dict, key, &object), let fallback = fallback else { throw PDF239TextFailure.unsupported(.b287) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L23) |
| R304 | 分類なし／呼出元 | `guard fonts.count < 128 else { throw` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L29) |
| R288 | P01 | `throw PDF239TextFailure.unsupported(.b288)` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L33) |
| R289 | P01 | `guard let data = CGPDFStreamCopyData(mapStream, &format), format == .raw else { throw PDF239TextFailure.unsupported(.b289) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L36) |
| R440 | 分類なし／呼出元 | `guard tableEntries.reserve(entries) else { throw` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L39) |
| R290 | P01 | `throw PDF239TextFailure.unsupported(.b290)` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L51) |
| R291 | P01 | `throw PDF239TextFailure.unsupported(.b291)` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L56) |
| R292 | P01 | `throw PDF239TextFailure.unsupported(.b292)` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L61) |
| R303 | 分類なし／呼出元 | `guard count <= 200_000 else { throw` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L68) |
| R293 | P01 | `throw PDF239TextFailure.unsupported(.b293)` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L73) |
| R294 | P01 | `throw PDF239TextFailure.unsupported(.b294)` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L79) |
| R295 | P01 | `guard i < count else { throw PDF239TextFailure.unsupported(.b295) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L88) |
| R296 | P01 | `guard length > 0, length <= 65536 - start else { throw PDF239TextFailure.unsupported(.b296) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L91) |
| R297 | P01 | `guard CGPDFArrayGetNumber(list, offset, &value) else { throw PDF239TextFailure.unsupported(.b297) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L94) |
| R298 | P01 | `guard end >= start, i < count, CGPDFArrayGetNumber(array, i, &value) else { throw PDF239TextFailure.unsupported(.b298) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L101) |
| R299 | P01 | `guard !CGPDFDictionaryGetObject(metrics, "W", &object) else { throw PDF239TextFailure.unsupported(.b299) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L108) |
| R300 | P01 | `CGPDFArrayGetCount(array) == Int(last - first + 1) else { throw PDF239TextFailure.unsupported(.b300) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L114) |
| R301 | P01 | `guard CGPDFArrayGetNumber(array, index, &value) else { throw PDF239TextFailure.unsupported(.b301) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L118) |
| R302 | P01 | `guard mapping.values.keys.allSatisfy({ widths[$0] != nil }) else { throw PDF239TextFailure.unsupported(.b302) }` | [確認条件](../Takupoke/PDF239DrawnTextReader+Fonts.swift#L121) |

### 239.1のStrict判定（原条件と固定番号）

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R305 | P01 | `guard n.count == 6, n.allSatisfy(\.isFinite) else { throw PDF239TextFailure.unsupported(.b305) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L15) |
| R323 | 分類なし／呼出元 | `guard operations <= 1_000_000 else { throw` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L46) |
| R306 | P01 | `guard let count = counts[op], n.count == count, n.allSatisfy(\.isFinite) else { throw PDF239TextFailure.unsupported(.b306) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L50) |
| R322 | 分類なし／呼出元 | `guard stack.count < 64 else { throw` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L53) |
| R307 | P01 | `guard let saved = stack.popLast() else { throw PDF239TextFailure.unsupported(.b307) }; state = saved` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L56) |
| R308 | P01 | `guard !inText else { throw PDF239TextFailure.unsupported(.b308) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L60) |
| R309 | P01 | `guard inText else { throw PDF239TextFailure.unsupported(.b309) }; inText = false` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L63) |
| R310 | P01 | `guard inText else { throw PDF239TextFailure.unsupported(.b310) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L65) |
| R311 | P01 | `guard inText else { throw PDF239TextFailure.unsupported(.b311) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L68) |
| R312 | P01 | `guard [0, 1, 2].contains(n[0]) else { throw PDF239TextFailure.unsupported(.b312) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L78) |
| R313 | P01 | `default: throw PDF239TextFailure.unsupported(.b313)` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L80) |
| R314 | P01 | `guard size.isFinite, size > 0 else { throw PDF239TextFailure.unsupported(.b314) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L84) |
| R315 | P01 | `guard inText, amount.isFinite else { throw PDF239TextFailure.unsupported(.b315) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L88) |
| R316 | P01 | `throw PDF239TextFailure.unsupported(.b316)` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L94) |
| R317 | P01 | `textUnits + text.utf16.count <= 100_000 else { throw PDF239TextFailure.unsupported(.b317) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L100) |
| R318 | P01 | `guard (xs + ys).allSatisfy({ $0.isFinite && abs($0) < 10_000_000 }) else { throw PDF239TextFailure.unsupported(.b318) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L108) |
| R319 | P01 | `right > x, upper > y else { throw PDF239TextFailure.unsupported(.b319) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L111) |
| R320 | P01 | `guard !inText, stack.isEmpty, !glyphs.isEmpty, expectedText.utf16.count <= 100_000 else { throw PDF239TextFailure.unsupported(.b320) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L123) |
| R321 | P01 | `guard content(drawnText) == content(expectedText) else { throw PDF239TextFailure.unsupported(.b321) }` | [確認条件](../Takupoke/PDF239TextGeometry.swift#L131) |

### 239.1のStrict判定（原条件と固定番号）

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R324 | P01 | `throw PDF239TextFailure.unsupported(.b324)` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L18) |
| R325 | P01 | `throw PDF239TextFailure.unsupported(.b325)` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L31) |
| R326 | P01 | `!tokens.contains("beginnotdefchar") else { throw PDF239TextFailure.unsupported(.b326) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L49) |
| R327 | P01 | `guard value.first == "<", value.last == ">" else { throw PDF239TextFailure.unsupported(.b327) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L62) |
| R328 | P01 | `guard !body.isEmpty, body.count % 2 == 0, body.count <= 128 else { throw PDF239TextFailure.unsupported(.b328) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L64) |
| R329 | P01 | `guard let b = UInt8(body[cursor..<end], radix: 16) else { throw PDF239TextFailure.unsupported(.b329) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L68) |
| R330 | P01 | `guard let count = byteCount, b.count == count else { throw PDF239TextFailure.unsupported(.b330) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L75) |
| R331 | P01 | `throw PDF239TextFailure.unsupported(.b331)` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L84) |
| R332 | P01 | `guard i < tokens.count else { throw PDF239TextFailure.unsupported(.b332) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L90) |
| R333 | P01 | `guard try next() == "0" else { throw PDF239TextFailure.unsupported(.b333) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L96) |
| R334 | P01 | `guard i >= 2, let count = Int(tokens[i - 2]), (1...65536).contains(count) else { throw PDF239TextFailure.unsupported(.b334) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L99) |
| R335 | P01 | `byteCount == nil &#124;&#124; byteCount == low.count else { throw PDF239TextFailure.unsupported(.b335) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L104) |
| R336 | P01 | `guard try rangeAvailable(l, h) else { throw PDF239TextFailure.unsupported(.b336) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L107) |
| R337 | P01 | `guard high >= low, high - low < 65536 else { throw PDF239TextFailure.unsupported(.b337) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L117) |
| R338 | P01 | `guard try next() == "]" else { throw PDF239TextFailure.unsupported(.b338) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L121) |
| R339 | P01 | `guard !carry else { throw PDF239TextFailure.unsupported(.b339) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L131) |
| R340 | P01 | `guard try next() == ending else { throw PDF239TextFailure.unsupported(.b340) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L138) |
| R341 | P01 | `guard let bytes = byteCount, !values.isEmpty else { throw PDF239TextFailure.unsupported(.b341) }` | [確認条件](../Takupoke/PDF239UnicodeMap.swift#L140) |

### 239.1のStrict判定（原条件と固定番号）

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R353 | 分類なし／呼出元 | `if s.operations > 1000000 { s.failure =` | [確認条件](../Takupoke/PDF239PathReader.swift#L212) |
| R352 | 分類なし／呼出元 | `guard CGPDFScannerPopNumber(scanner, &n), n.isFinite else { failure =` | [確認条件](../Takupoke/PDF239PathReader.swift#L220) |
| R351 | 分類なし／呼出元 | `if lines.count > 100000 { failure =` | [確認条件](../Takupoke/PDF239PathReader.swift#L235) |
| R350 | 分類なし／呼出元 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239PathReader.swift#L279) |
| R349 | 分類なし／呼出元 | `guard let table = CGPDFOperatorTableCreate() else { throw` | [確認条件](../Takupoke/PDF239PathReader.swift#L368) |
| R348 | 分類なし／呼出元 | `if s.stack.count >= 64 { s.failure =` | [確認条件](../Takupoke/PDF239PathReader.swift#L372) |
| R347 | 分類なし／呼出元 | `if let value = s.stack.popLast() { s.ctm = value.ctm; s.clip = value.clip; s.lineWidth = value.lineWidth } else { s.failure =` | [確認条件](../Takupoke/PDF239PathReader.swift#L376) |
| R346 | 分類なし／呼出元 | `if s.paths.count > 10000 { s.failure =` | [確認条件](../Takupoke/PDF239PathReader.swift#L391) |
| R345 | 分類なし／呼出元 | `if s.paths[s.paths.count - 1].count > 10000 { s.failure =` | [確認条件](../Takupoke/PDF239PathReader.swift#L396) |
| R344 | 分類なし／呼出元 | `if s.paths.count > 10000 { s.failure =` | [確認条件](../Takupoke/PDF239PathReader.swift#L402) |
| R343 | P12 | `PDF239PathReader.state(p)?.failure =` | [確認条件](../Takupoke/PDF239PathReader.swift#L429) |
| R342 | 分類なし／呼出元 | `guard succeeded else { throw` | [確認条件](../Takupoke/PDF239PathReader.swift#L440) |

### 239.1のStrict判定と確定した原文行順の保持

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R360 | P06 | `let r = vs.filter({ $0.x1 > x + 0.5 }).map(\.x1).min() else { throw` | [確認条件](../Takupoke/PDF239Grid.swift#L56) |
| R359 | P07 | `guard let b = hs.filter({ $0.y1 > y + 0.5 }).map(\.y1).min() else { throw` | [確認条件](../Takupoke/PDF239Grid.swift#L61) |
| R358 | P08 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239Grid.swift#L72) |
| R357 | P13 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239Grid.swift#L95) |
| R356 | 分類なし／呼出元 | `guard input.reduce(0, { $0 + $1.text.utf8.count }) <= 4096 else { throw` | [確認条件](../Takupoke/PDF239Grid.swift#L122) |
| R355 | P21 | `guard aligned.count <= 1 else { throw` | [確認条件](../Takupoke/PDF239Grid.swift#L151) |
| R354 | P20 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239Grid.swift#L156) |

### 239.1のStrict判定（原条件と固定番号）

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R369 | 分類なし／呼出元 | `guard kind != .changes, !pages.isEmpty, pages.count <= 12 else { throw` | [確認条件](../Takupoke/PDF239SchoolParser.swift#L12) |
| R368 | 分類なし／呼出元 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser.swift#L23) |
| R367 | P03 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser.swift#L30) |
| R366 | P03 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser.swift#L37) |
| R365 | P04 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser.swift#L45) |
| R364 | P04 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser.swift#L58) |
| R363 | 分類なし／呼出元 | `guard months.isDisjoint(with: parsed.months) else { throw` | [確認条件](../Takupoke/PDF239SchoolParser.swift#L65) |
| R362 | 分類なし／呼出元 | `guard months == Set(1...12), !result.events.isEmpty else { throw` | [確認条件](../Takupoke/PDF239SchoolParser.swift#L71) |
| R361 | 分類なし／呼出元 | `guard result.lessons.count + result.events.count <= maximumRecords else { throw` | [確認条件](../Takupoke/PDF239SchoolParser.swift#L78) |

### 239.1のStrict判定（原条件と固定番号）

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R380 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L14) |
| R379 | P06 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L21) |
| R378 | P14 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L33) |
| R377 | P15 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L39) |
| R376 | P16 | `guard classes.insert(name).inserted else { throw` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L42) |
| R375 | 分類なし／呼出元 | `guard lines.reduce(0, { $0 + $1.utf8.count }) <= 4096 else { throw` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L87) |
| R374 | P17 | `guard lines.count <= 3, !lines[0].isEmpty else { throw` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L88) |
| R373 | P18 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L93) |
| R372 | P19 | `if parallel && parts[0].contains(where: { $0.isEmpty }) { throw` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L95) |
| R371 | 分類なし／呼出元 | `if output.count > maximumRecords { throw` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L103) |
| R370 | 分類なし／呼出元 | `guard !classes.isEmpty, !output.isEmpty else { throw` | [確認条件](../Takupoke/PDF239SchoolParser+Timetable.swift#L116) |

### 239.1のStrict判定（原条件と固定番号）

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R384 | P09 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SchoolParser+Events.swift#L21) |
| R383 | P10 | `guard dateRows.map(\.0) == Array(1...31) else { throw` | [確認条件](../Takupoke/PDF239SchoolParser+Events.swift#L29) |
| R382 | P11 | `guard monthTexts.count == 1 else { throw` | [確認条件](../Takupoke/PDF239SchoolParser+Events.swift#L40) |
| R381 | P11 | `let month = Int(monthText.dropLast()), months.insert(month).inserted else { throw` | [確認条件](../Takupoke/PDF239SchoolParser+Events.swift#L43) |

### 239.1のStrictと返却のみの見出し取得範囲分離

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R396 | P04 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L29) |
| R395 | 分類なし／呼出元 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L46) |
| R394 | P04 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L55) |
| R393 | P03 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L59) |
| R392 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L66) |
| R391 | P10 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L76) |
| R390 | P16 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L82) |
| R389 | 分類なし／呼出元 | `guard lessons.count <= PDF239SchoolParser.maximumRecords else { throw` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L86) |
| R388 | 分類なし／呼出元 | `(kind == .exam &#124;&#124; coveredClasses.count == 17), !lessons.isEmpty else { throw` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L89) |
| R427 | P16 | `guard analysis.validScopes else { throw` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L98) |
| R434 | P04 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L109) |
| R387 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L142) |
| R386 | P17 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L180) |
| R385 | P08 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser.swift#L186) |

### 239.1のStrictと返却のクラス表上端・学年の所属範囲

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R442 | P08 | `時限の間の罫線がセルの一部だけにあり、1つの授業か2つの授業か確認できない` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L66) |
| R404 | P14 | `guard labels.count == columns else { throw` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L80) |
| R429 | P07 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L83) |
| R403 | P10 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L91) |
| R438 | P10 | `試験の日付セル全体から一日を確認できない。離れた注記・別の日付を読み飛ばさない` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L98) |
| R430 | P10 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L112) |
| R435 | P10 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L115) |
| R431 | P14 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L122) |
| R432 | P08 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L151) |
| R402 | P05 | `guard step > 5 else { throw` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L227) |
| R401 | P10 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L234) |
| R400 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L244) |
| R399 | P14 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L258) |
| R398 | P15 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L270) |
| R436 | P15 | `返却の学年帯とクラス行を実罫線または行ごとの区切りから一意に対応できない` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L272) |
| R397 | P16 | `guard seenClasses.insert(name).inserted else { throw` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L279) |
| R439 | P14 | `返却のクラス名のない欄の授業が、どのクラスのものか罫線から確認できない` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Pages.swift#L349) |

### 239.1のStrict時刻と数値途中の採用拒否

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R424 | P05 | `Strictの時限・時刻が数字・時限列挙の途中から始まる、または数字・追加の時刻成分の途中で終わる` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Times.swift#L19) |
| R407 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Times.swift#L28) |
| R406 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Times.swift#L42) |
| R405 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239SpecialScheduleParser+Times.swift#L49) |

### 239.1のStrict判定（原条件と固定番号）

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R422 | 分類なし／呼出元 | `guard let size = size, size > 0, size <= MaterialLibrary.maximumBytes else { throw` | [確認条件](../Takupoke/PDF239KitReader.swift#L40) |
| R421 | 分類なし／呼出元 | `document.pageCount > 0, document.pageCount <= 12 else { throw` | [確認条件](../Takupoke/PDF239KitReader.swift#L44) |
| R420 | 分類なし／呼出元 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239KitReader.swift#L51) |
| R419 | P02 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239KitReader.swift#L56) |
| R418 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239KitReader.swift#L74) |
| R417 | P13 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239KitReader.swift#L78) |
| R416 | 分類なし／呼出元 | `guard textLines.count <= 100000 else { throw` | [確認条件](../Takupoke/PDF239KitReader.swift#L83) |
| R415 | 分類なし／呼出元 | `guard count <= 100000 else { throw` | [確認条件](../Takupoke/PDF239KitReader.swift#L89) |
| R414 | P13 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239KitReader.swift#L95) |
| R413 | 分類なし／呼出元 | `guard coveredUnits <= ns.length * 2 else { throw` | [確認条件](../Takupoke/PDF239KitReader.swift#L98) |
| R412 | P13 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239KitReader.swift#L105) |
| R411 | P13 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239KitReader.swift#L123) |
| R410 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239KitReader.swift#L131) |
| R409 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDF239KitReader.swift#L138) |
| R408 | 分類なし／呼出元 | `guard !glyphs.isEmpty, !lines.isEmpty else { throw` | [確認条件](../Takupoke/PDF239KitReader.swift#L155) |

### ページの文字・罫線が表示範囲に入るか

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R001 | P22 | `guard width.isFinite, height.isFinite, width > 0, height > 0 else { throw` | [確認条件](../Takupoke/PDFAnalysis.swift#L44) |
| R002 | P22 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFAnalysis.swift#L49) |
| R003 | P22 | `guard inside(line.x1,line.y1), inside(line.x2,line.y2) else { throw` | [確認条件](../Takupoke/PDFAnalysis.swift#L54) |

### 文字と選択範囲の対応

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R004 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFCharacterGeometry.swift#L9) |
| R005 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFCharacterGeometry.swift#L16) |

### 色・破線・clip・表示タグ

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R006 | P23 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFContentVisibility.swift#L64) |
| R007 | P23 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFContentVisibility.swift#L73) |
| R008 | 分類なし／呼出元 | `guard clips.count <= 128 else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L102) |
| R009 | 分類なし／呼出元 | `guard comparisons <= 1_000_000 else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L107) |
| R010 | P24 | `guard contains(clip, box) else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L109) |
| R011 | P01 | `guard phase.isFinite, phase >= 0, count <= 256 else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L121) |
| R012 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFContentVisibility.swift#L126) |
| R013 | P01 | `guard hasPositive else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L130) |
| R014 | P23 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFContentVisibility.swift#L155) |
| R015 | P23 | `guard CGPDFScannerPopName(scanner,&name), let name else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L161) |
| R016 | P23 | `guard CGPDFDictionaryGetName(dictionary,"RI",&name), let name else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L167) |
| R017 | P23 | `guard CGPDFScannerPopName(scanner,&pointer), let pointer else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L178) |
| R018 | 分類なし／呼出元 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFContentVisibility.swift#L197) |
| R019 | P23 | `guard CGPDFScannerPopNumber(scanner,&value) else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L202) |
| R020 | P24 | `guard let candidate else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L230) |
| R021 | 分類なし／呼出元 | `guard depth < 64 else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L238) |
| R022 | P25 | `guard CGPDFScannerPopObject(scanner, &object), let object else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L241) |
| R023 | P25 | `CGPDFObjectGetValue(resource, .dictionary, &dictionary) else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L247) |
| R024 | P25 | `} else if !CGPDFObjectGetValue(object, .dictionary, &dictionary) { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L248) |
| R025 | P25 | `guard let dictionary else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L249) |
| R026 | P25 | `guard CGPDFDictionaryGetInteger(dictionary, "MCID", &value), value >= 0 else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L255) |
| R027 | P25 | `CGPDFStringGetLength(language) <= 256 else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L261) |
| R028 | P25 | `guard CGPDFDictionaryGetCount(dictionary) == known else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L264) |
| R029 | P25 | `guard CGPDFScannerPopName(scanner, &tag), let tag, String(cString: tag) != "OC" else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L267) |
| R030 | P25 | `guard depth > 0 else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L271) |
| R031 | P25 | `guard depth == 0 else { throw` | [確認条件](../Takupoke/PDFContentVisibility.swift#L275) |

### PDF以外のエラーを失敗表示へ変換

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R032 | 分類なし／呼出元 | `var failure = (error as? PDFParseError) ??` | [確認条件](../Takupoke/PDFDiagnostics.swift#L105) |

### 字体・文字対応表・幅の読み取り

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R033 | P01 | `guard let object = CGPDFContentStreamGetResource(stream, category, name) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L8) |
| R034 | P01 | `guard CGPDFObjectGetValue(object, .dictionary, &dict), let dict = dict else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L10) |
| R035 | P01 | `guard !CGPDFDictionaryGetObject(dict, key, &object), let fallback = fallback else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L21) |
| R036 | 分類なし／呼出元 | `guard selectedFontKeys.count < 128 else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L27) |
| R037 | 分類なし／呼出元 | `guard fonts.count < 128 else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L31) |
| R038 | P01 | `guard !CGPDFDictionaryGetObject(dict, "ToUnicode", &object) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L38) |
| R039 | P01 | `guard let mapStream = mapStream else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L42) |
| R040 | P01 | `guard let data = CGPDFStreamCopyData(mapStream, &format), format == .raw else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L44) |
| R441 | 分類なし／呼出元 | `guard tableEntries.reserve(entries) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L47) |
| R041 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L59) |
| R042 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L64) |
| R043 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L69) |
| R044 | 分類なし／呼出元 | `guard count <= 200_000 else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L76) |
| R045 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L81) |
| R046 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L87) |
| R047 | P01 | `guard i < count else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L96) |
| R048 | P01 | `guard length > 0, length <= 65536 - start else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L99) |
| R049 | P01 | `guard CGPDFArrayGetNumber(list, offset, &value) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L102) |
| R050 | P01 | `guard end >= start, i < count, CGPDFArrayGetNumber(array, i, &value) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L109) |
| R051 | P01 | `guard !CGPDFDictionaryGetObject(metrics, "W", &object) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L116) |
| R052 | P01 | `CGPDFArrayGetCount(array) == Int(last - first + 1) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L122) |
| R053 | P01 | `guard CGPDFArrayGetNumber(array, index, &value) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L126) |
| R054 | P01 | `guard mapping.values.keys.allSatisfy({ widths[$0] != nil }) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader+Fonts.swift#L129) |

### PDF文字描画命令・描画状態

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R055 | P01 | `guard CGPDFScannerPopNumber(scanner, &value), value.isFinite else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L33) |
| R056 | P01 | `guard CGPDFScannerPopName(scanner, &pointer), let pointer = pointer else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L40) |
| R057 | P01 | `guard CGPDFScannerPopString(scanner, &value), let value = value else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L45) |
| R058 | 分類なし／呼出元 | `guard length <= 200_000 else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L50) |
| R059 | P01 | `guard let bytes = CGPDFStringGetBytePtr(value) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L52) |
| R060 | P01 | `CGPDFArrayGetCount(array) <= 100_000 else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L58) |
| R061 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L64) |
| R062 | P01 | `guard !CGPDFDictionaryGetObject(dict, key, &object) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L73) |
| R063 | P01 | `} else if CGPDFDictionaryGetObject(dict,"LW",&widthObject) { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L78) |
| R064 | P01 | `else if CGPDFDictionaryGetObject(dict, key, &object) { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L82) |
| R065 | P01 | `CGPDFArrayGetNumber(dash,1,&phase) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L89) |
| R066 | P01 | `guard PDFPaintColors.hasNormalBlendMode(dict) else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L92) |
| R067 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L94) |
| R068 | P01 | `guard let table = CGPDFOperatorTableCreate() else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L111) |
| R069 | P01 | `guard CGPDFScannerPopString(scanner, &text), let text = text else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L167) |
| R070 | P01 | `guard CGPDFScannerPopArray(scanner,&pattern), let pattern else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L187) |
| R071 | P01 | `guard s.engine.glyphs.isEmpty &#124;&#124; s.deferFillValidation else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L201) |
| R072 | P24 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L230) |
| R073 | P01 | `CGPDFOperatorTableSetCallback(table, op) { _, p in PDFDrawnTextReader.run(p) { _ in throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L241) |
| R074 | P01 | `guard succeeded else { throw` | [確認条件](../Takupoke/PDFDrawnTextReader.swift#L251) |

### セルの境界・原文の行・授業欄の対応

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R075 | P08 | `guard visits <= 64_000_000 else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L15) |
| R076 | P08 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFGrid.swift#L34) |
| R077 | P08 | `glyph.y + glyph.height <= box.bottom else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L70) |
| R078 | P06 | `let r = vs.filter({ $0.x1 > x + 0.5 }).map(\.x1).min() else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L83) |
| R079 | P07 | `guard let b = hs.filter({ $0.y1 > y + 0.5 }).map(\.y1).min() else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L88) |
| R080 | P08 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFGrid.swift#L99) |
| R081 | P13 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFGrid.swift#L124) |
| R082 | 分類なし／呼出元 | `guard input.reduce(0, { $0 + $1.text.utf8.count }) <= 4096 else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L153) |
| R083 | P21 | `guard aligned.count <= 1 else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L183) |
| R084 | P20 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFGrid.swift#L188) |
| R085 | P08 | `guard cell.top >= row.top-0.8, cell.bottom <= row.bottom+0.8 else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L209) |
| R086 | 分類なし／呼出元 | `guard boxes.count <= 10_000 else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L211) |
| R087 | P17 | `guard !lines.isEmpty, lines.count < 3 else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L222) |
| R088 | P08 | `guard seen.count <= 10000 else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L229) |
| R089 | P17 | `guard rows.count == lines.count else { throw` | [確認条件](../Takupoke/PDFGrid.swift#L246) |
| R090 | P17 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFGrid.swift#L264) |

### ファイル・ページ・PDFKit選択・表示領域

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R091 | 分類なし／呼出元 | `guard let size = size, size > 0, size <= MaterialLibrary.maximumBytes else { throw` | [確認条件](../Takupoke/PDFKitReader.swift#L56) |
| R092 | 分類なし／呼出元 | `document.pageCount > 0, document.pageCount <= 12 else { throw` | [確認条件](../Takupoke/PDFKitReader.swift#L60) |
| R093 | 分類なし／呼出元 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L68) |
| R094 | P22 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L75) |
| R095 | P22 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L79) |
| R096 | P02 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L84) |
| R097 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L114) |
| R098 | P13 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L118) |
| R099 | 分類なし／呼出元 | `guard textLines.count <= 100000 else { throw` | [確認条件](../Takupoke/PDFKitReader.swift#L123) |
| R100 | 分類なし／呼出元 | `guard count <= 100000 else { throw` | [確認条件](../Takupoke/PDFKitReader.swift#L129) |
| R101 | P13 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L135) |
| R102 | 分類なし／呼出元 | `guard coveredUnits <= ns.length * 2 else { throw` | [確認条件](../Takupoke/PDFKitReader.swift#L138) |
| R103 | P13 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L145) |
| R104 | P13 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L163) |
| R105 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L171) |
| R106 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFKitReader.swift#L178) |
| R107 | P22 | `guard !glyphs.isEmpty else { throw` | [確認条件](../Takupoke/PDFKitReader.swift#L221) |
| R108 | P08 | `guard !lines.isEmpty else { throw` | [確認条件](../Takupoke/PDFKitReader.swift#L222) |

### 色空間・ICCプロファイルの支持範囲と上限

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R109 | 分類なし／呼出元 | `guard cache.count < 128 else { throw` | [確認条件](../Takupoke/PDFPaintSpace.swift#L56) |
| R110 | P23 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPaintSpace.swift#L58) |
| R111 | 分類なし／呼出元 | `guard length <= 1_048_576 else { throw` | [確認条件](../Takupoke/PDFPaintSpace.swift#L110) |
| R112 | 分類なし／呼出元 | `guard bytes <= 1_048_576, profileBytes <= 4_194_304 - bytes else { throw` | [確認条件](../Takupoke/PDFPaintSpace.swift#L114) |

### 罫線・塗り図形・文字との重なり

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R113 | 分類なし／呼出元 | `guard boxes.count <= 100000 else { throw` | [確認条件](../Takupoke/PDFPathReader.swift#L14) |
| R114 | 分類なし／呼出元 | `(box.right-box.left).isFinite, (box.bottom-box.top).isFinite else { throw` | [確認条件](../Takupoke/PDFPathReader.swift#L20) |
| R115 | 分類なし／呼出元 | `(query.right+pad).isFinite, (query.bottom+pad).isFinite else { throw` | [確認条件](../Takupoke/PDFPathReader.swift#L45) |
| R116 | 分類なし／呼出元 | `if s.operations > 1000000 { s.failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L145) |
| R117 | 分類なし／呼出元 | `guard CGPDFScannerPopNumber(scanner, &n), n.isFinite else { failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L153) |
| R118 | 分類なし／呼出元 | `if lines.count > 100000 { failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L168) |
| R119 | 分類なし／呼出元 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L176) |
| R120 | 分類なし／呼出元 | `guard consumePaintWork() else { throw failure ??` | [確認条件](../Takupoke/PDFPathReader.swift#L199) |
| R121 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L213) |
| R122 | P23 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L221) |
| R426 | P12 | `復旧用の複合塗りのsubpathが重なり、各矩形の可視な罫線を証明できない` | [確認条件](../Takupoke/PDFPathReader.swift#L240) |
| R123 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L246) |
| R124 | P12 | `塗り矢印が元文字に重なる、または範囲を取得できない` | [確認条件](../Takupoke/PDFPathReader.swift#L256) |
| R125 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L264) |
| R126 | P12 | `矩形の四隅が各1回の対応でない。旧版では辺・原文字範囲・重なりも同じ番号` | [確認条件](../Takupoke/PDFPathReader.swift#L274) |
| R263 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L277) |
| R264 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L280) |
| R265 | P12 | `文字と重なる塗りが文字描画後、線付き、または細い罫線` | [確認条件](../Takupoke/PDFPathReader.swift#L289) |
| R270 | P12 | `背景の塗りに複数subpathがあり、偶奇／windingの穴や消去を除外できない` | [確認条件](../Takupoke/PDFPathReader.swift#L294) |
| R271 | P23 | `背景の単色描画だけでは有効／未知のoverprint合成を確認できない` | [確認条件](../Takupoke/PDFPathReader.swift#L297) |
| R268 | P12 | `背景より前の罫線・矢印・他の描画が背景で消える可能性がある` | [確認条件](../Takupoke/PDFPathReader.swift#L302) |
| R266 | P23 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L306) |
| R127 | P12 | `罫線の変換が角度保持でない、または変換後の線幅が支持範囲外` | [確認条件](../Takupoke/PDFPathReader.swift#L326) |
| R128 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L334) |
| R129 | 分類なし／呼出元 | `if collisionBoxes.count > 100_000 { failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L341) |
| R130 | 分類なし／呼出元 | `if failure == nil { failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L349) |
| R269 | P23 | `背景と後続の罫線・矢印・装飾の色のコントラストを保証できない` | [確認条件](../Takupoke/PDFPathReader.swift#L452) |
| R131 | P24 | `guard let box = rectangularPathBox() else { failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L473) |
| R132 | P24 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L476) |
| R133 | 分類なし／呼出元 | `guard clips.count < 128 else { failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L478) |
| R134 | 分類なし／呼出元 | `guard let table = CGPDFOperatorTableCreate() else { throw` | [確認条件](../Takupoke/PDFPathReader.swift#L549) |
| R135 | 分類なし／呼出元 | `if s.stack.count >= 64 { s.failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L553) |
| R136 | 分類なし／呼出元 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L567) |
| R137 | 分類なし／呼出元 | `if s.paths.count > 10000 { s.failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L576) |
| R138 | 分類なし／呼出元 | `if s.paths[s.paths.count - 1].count > 10000 { s.failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L581) |
| R139 | 分類なし／呼出元 | `if s.paths.count > 10000 { s.failure =` | [確認条件](../Takupoke/PDFPathReader.swift#L587) |
| R140 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L613) |
| R141 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L620) |
| R142 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L623) |
| R143 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L627) |
| R144 | P12 | `ExtGStateの透明度・mask・blend・字体・線幅等が支持範囲外` | [確認条件](../Takupoke/PDFPathReader.swift#L632) |
| R145 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L637) |
| R146 | P23 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L646) |
| R267 | P23 | `背景と後続文字の実描画色のコントラストを保証できない` | [確認条件](../Takupoke/PDFPathReader.swift#L649) |
| R147 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L654) |
| R148 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L695) |
| R149 | 分類なし／呼出元 | `guard succeeded else { throw` | [確認条件](../Takupoke/PDFPathReader.swift#L712) |
| R150 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L714) |
| R151 | 分類なし／呼出元 | `guard self.consumePaintWork() else { throw self.failure ??` | [確認条件](../Takupoke/PDFPathReader.swift#L718) |
| R152 | 分類なし／呼出元 | `guard consumePaintWork() else { throw failure ??` | [確認条件](../Takupoke/PDFPathReader.swift#L730) |
| R153 | P12 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFPathReader.swift#L737) |

### 旧行事PDFの列・日付・行

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R154 | P09 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser+Events.swift#L19) |
| R155 | P10 | `guard dateRows.map(\.0) == Array(1...31) else { throw` | [確認条件](../Takupoke/PDFSchoolParser+Events.swift#L27) |
| R156 | P11 | `guard monthTexts.count == 1 else { throw` | [確認条件](../Takupoke/PDFSchoolParser+Events.swift#L38) |
| R157 | P11 | `let month = Int(monthText.dropLast()), months.insert(month).inserted else { throw` | [確認条件](../Takupoke/PDFSchoolParser+Events.swift#L41) |

### 通常時間割のクラス・曜日・時限・授業

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R158 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L10) |
| R159 | P06 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L16) |
| R160 | P14 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L35) |
| R161 | P15 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L41) |
| R162 | P16 | `guard classes.insert(name).inserted else { throw` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L44) |
| R163 | 分類なし／呼出元 | `guard lines.reduce(0, { $0 + $1.utf8.count }) <= 4096 else { throw` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L67) |
| R164 | P17 | `guard lines.count <= 3, !lines[0].isEmpty else { throw` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L68) |
| R165 | P17 | `guard !lines.contains(where:RecoveryRole.hasLabelPrefix) else { throw` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L69) |
| R166 | P18 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L74) |
| R167 | P19 | `if parallel && parts[0].contains(where: { $0.isEmpty }) { throw` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L76) |
| R168 | 分類なし／呼出元 | `if output.count > maximumRecords { throw` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L84) |
| R169 | 分類なし／呼出元 | `guard !classes.isEmpty, !output.isEmpty else { throw` | [確認条件](../Takupoke/PDFSchoolParser+Timetable.swift#L88) |

### 文書全体・年度・資料名・ページ数

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R170 | P03 | `guard normalized.count == originalRanges.count else { throw` | [確認条件](../Takupoke/PDFSchoolParser.swift#L26) |
| R171 | P03 | `!era &#124;&#124; (1...99).contains(value) else { throw` | [確認条件](../Takupoke/PDFSchoolParser.swift#L35) |
| R172 | P03 | `guard (1900...9998).contains(year) else { throw` | [確認条件](../Takupoke/PDFSchoolParser.swift#L37) |
| R173 | P03 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser.swift#L39) |
| R174 | P03 | `guard let first = markers.first, markers.contains(where:\.isReiwa) else { throw` | [確認条件](../Takupoke/PDFSchoolParser.swift#L48) |
| R175 | P03 | `guard markers.allSatisfy({ $0.year == first.year }) else { throw` | [確認条件](../Takupoke/PDFSchoolParser.swift#L49) |
| R176 | 分類なし／呼出元 | `guard kind != .changes, !pages.isEmpty, pages.count <= 12 else { throw` | [確認条件](../Takupoke/PDFSchoolParser.swift#L71) |
| R177 | 分類なし／呼出元 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser.swift#L82) |
| R178 | P03 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser.swift#L99) |
| R179 | P03 | `do { guard try uniqueTitleYear(rawHeading,check:check) == year else { throw` | [確認条件](../Takupoke/PDFSchoolParser.swift#L107) |
| R180 | P03 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser.swift#L112) |
| R181 | P04 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser.swift#L121) |
| R182 | P04 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFSchoolParser.swift#L130) |
| R183 | 分類なし／呼出元 | `guard months.isDisjoint(with: parsed.months) else { throw` | [確認条件](../Takupoke/PDFSchoolParser.swift#L137) |
| R184 | 分類なし／呼出元 | `guard months == Set(1...12), !result.events.isEmpty else { throw` | [確認条件](../Takupoke/PDFSchoolParser.swift#L143) |
| R185 | 分類なし／呼出元 | `guard result.lessons.count + result.events.count <= maximumRecords else { throw` | [確認条件](../Takupoke/PDFSchoolParser.swift#L150) |

### 文字の描画状態・文字位置・Unicode照合

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R186 | P01 | `guard n.count == 6, n.allSatisfy(\.isFinite) else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L40) |
| R187 | 分類なし／呼出元 | `guard operations <= 1_000_000 else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L83) |
| R188 | P01 | `guard let count = counts[op], n.count == count, n.allSatisfy(\.isFinite) else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L89) |
| R189 | 分類なし／呼出元 | `guard stack.count < 64 else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L94) |
| R190 | P01 | `guard let saved = stack.popLast() else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L97) |
| R191 | P01 | `guard !inText else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L101) |
| R192 | P01 | `guard inText else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L104) |
| R193 | P01 | `guard inText else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L106) |
| R194 | P01 | `guard inText else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L109) |
| R195 | P01 | `guard n[0] >= 0 else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L119) |
| R196 | P01 | `guard [0.0, 1, 2].contains(n[0]) else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L122) |
| R197 | P01 | `guard n[0] >= 1 else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L125) |
| R198 | P01 | `guard [0.0, 1, 2].contains(n[0]) else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L130) |
| R199 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFTextGeometry.swift#L132) |
| R200 | P01 | `guard size.isFinite, size > 0 else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L136) |
| R201 | P01 | `guard inText, amount.isFinite else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L140) |
| R202 | P01 | `guard inText, state.size > 0, state.scale > 0 else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L145) |
| R203 | P23 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFTextGeometry.swift#L148) |
| R204 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFTextGeometry.swift#L152) |
| R205 | P01 | `textUnits + text.utf16.count <= 100_000 else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L159) |
| R206 | P01 | `guard (xs + ys).allSatisfy({ $0.isFinite && abs($0) < 10_000_000 }) else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L167) |
| R207 | P01 | `guard validGeometry else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L174) |
| R208 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFTextGeometry.swift#L181) |
| R209 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFTextGeometry.swift#L190) |
| R210 | P01 | `guard boxes.count == occlusionBounds.count else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L222) |
| R211 | 分類なし／呼出元 | `guard workCount <= 1_000_000 else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L226) |
| R212 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFTextGeometry.swift#L233) |
| R213 | P01 | `guard !inText, stack.isEmpty, !glyphs.isEmpty, expectedText.utf16.count <= 100_000 else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L239) |
| R214 | P01 | `guard content(drawnText) == content(expectedText) else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L247) |
| R215 | 分類なし／呼出元 | `guard clips.count < 128 else { throw` | [確認条件](../Takupoke/PDFTextGeometry.swift#L254) |

### ToUnicodeの書式・重複・範囲・文字幅

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R216 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L31) |
| R217 | P01 | `box.left < box.right, box.top < box.bottom else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L37) |
| R218 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L44) |
| R219 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L56) |
| R220 | P01 | `!tokens.contains("beginnotdefchar") else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L68) |
| R221 | P01 | `guard value.first == "<", value.last == ">" else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L79) |
| R222 | P01 | `guard !body.isEmpty, body.count % 2 == 0, body.count <= 128 else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L81) |
| R223 | P01 | `guard let b = UInt8(body[cursor..<end], radix: 16) else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L85) |
| R224 | P01 | `guard let count = byteCount, b.count == count else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L92) |
| R225 | P01 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L100) |
| R226 | P01 | `guard i < tokens.count else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L108) |
| R227 | P01 | `guard try next() == "0" else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L114) |
| R228 | P01 | `guard i >= 2, let count = Int(tokens[i - 2]), (1...65536).contains(count) else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L117) |
| R229 | P01 | `byteCount == nil &#124;&#124; byteCount == low.count else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L122) |
| R230 | P01 | `guard l <= h else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L125) |
| R231 | P01 | `guard !covered[code] else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L128) |
| R232 | P01 | `guard high >= low, high - low < 65536 else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L136) |
| R233 | P01 | `guard try next() == "]" else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L140) |
| R234 | P01 | `guard !carry else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L150) |
| R235 | P01 | `guard try next() == ending else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L157) |
| R236 | P01 | `guard let bytes = byteCount, !values.isEmpty else { throw` | [確認条件](../Takupoke/PDFUnicodeMap.swift#L159) |

### 試験・返却のページ構成・日付・クラス

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R237 | P14 | `guard names.count == periods.count / 6 else { throw` | [確認条件](../Takupoke/SpecialScheduleParser+Pages.swift#L7) |
| R238 | P10 | `guard !dateRuns.isEmpty && Set(dateRuns.map { $0.1 }).count == dateRuns.count else { throw` | [確認条件](../Takupoke/SpecialScheduleParser+Pages.swift#L8) |
| R433 | P08 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser+Pages.swift#L28) |
| R239 | P05 | `guard step > 5 else { throw` | [確認条件](../Takupoke/SpecialScheduleParser+Pages.swift#L46) |
| R240 | P10 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser+Pages.swift#L54) |
| R241 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser+Pages.swift#L62) |
| R242 | P14 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser+Pages.swift#L76) |
| R243 | P15 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser+Pages.swift#L84) |
| R437 | P15 | `返却の学年帯とクラス行を実罫線または行ごとの区切りから一意に対応できない` | [確認条件](../Takupoke/SpecialScheduleParser+Pages.swift#L86) |
| R244 | P16 | `guard seenClasses.insert(name).inserted else { throw` | [確認条件](../Takupoke/SpecialScheduleParser+Pages.swift#L91) |

### 試験・返却の時刻・時限

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R245 | P05 | `guard (1...8).contains(count) else { throw` | [確認条件](../Takupoke/SpecialScheduleParser+Times.swift#L6) |
| R425 | P05 | `復旧用の時限・時刻が数字・時限列挙の途中から始まる、または数字・追加の時刻成分の途中で終わる` | [確認条件](../Takupoke/SpecialScheduleParser+Times.swift#L18) |
| R246 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser+Times.swift#L27) |
| R247 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser+Times.swift#L41) |
| R248 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser+Times.swift#L48) |
| R249 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser+Times.swift#L55) |

### 試験・返却の文書全体と授業欄

| 詳細番号 | 生成時分類 | 拒否条件／コード抜粋 | 実装 |
|---|---|---|---|
| R250 | P04 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L36) |
| R251 | 分類なし／呼出元 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L52) |
| R252 | P04 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L62) |
| R253 | P03 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L68) |
| R254 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L75) |
| R255 | P10 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L85) |
| R256 | P16 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L90) |
| R257 | 分類なし／呼出元 | `guard lessons.count <= PDFSchoolParser.maximumRecords else { throw` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L94) |
| R258 | 分類なし／呼出元 | `(kind == .exam ? coveredClasses.isSubset(of:Set(RecoveryValidator.specialClasses)) : coveredClasses == Set(RecoveryValidator.specialClasses)), !lessons.isEmpty else { throw` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L97) |
| R428 | P16 | `guard analysis.validScopes else { throw` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L104) |
| R259 | P05 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L132) |
| R260 | P17 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L154) |
| R261 | P17 | `guard !rawLines.contains(where:RecoveryRole.hasLabelPrefix) else { throw` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L157) |
| R262 | P08 | `複合条件の拒否。実装リンクの条件全文を参照` | [確認条件](../Takupoke/SpecialScheduleParser.swift#L162) |

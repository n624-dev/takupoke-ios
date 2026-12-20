# 日本時間・学校年度・日付表示

対応関係・宣言名・実行方法のSHA-256：
`a41508b22d608c01b6033a8da7759df1fb568b4e40a5e66954489747b86959ec`

環境：Linux Swift／Apple Native（PDFKit・VisionはApple限定）

```bash
bash tools/test-parsing.sh
```

## 変更時に確認するソース

- [Takupoke/JapaneseDateDisplay.swift](../../Takupoke/JapaneseDateDisplay.swift)
- [Takupoke/SchoolDate.swift](../../Takupoke/SchoolDate.swift)

## [tests/JapaneseDateDisplayTests.swift](../../tests/JapaneseDateDisplayTests.swift)

- `testTimestampUsesJapaneseDateAcrossMidnightWithForeignDeviceZone`
- `testTimestampUsesNextSchoolYearDateWithForeignDeviceZone`
- `testSchoolDatesUseAppLanguageAndRegionWithJapaneseFallback`
- `testParsedPDFDatesUseLocaleAndPreserveJapaneseAndUnrecognizedDates`
- `testWeekRangeUsesBothMonthsAcrossSchoolYearBoundary`
- `testClocksUseTwentyFourHoursInJapaneseAndEnglish`
- `testDurationsLeaveOutZeroUnits`
- `testFullDateWithWeekday`

## [tests/SchoolDateTests.swift](../../tests/SchoolDateTests.swift)

- `testJapaneseSchoolYearAndAutomaticChangeYear`
- `testInvalidNonemptyConfiguredYearNeverFallsBackToToday`
- `testStrictCivilDateParsingAcrossLeapAndSchoolYearBoundary`
- `testApplicabilityBoundariesAndOverlap`
- `testMondayAndWeekNavigationAcrossYearBoundary`
- `testDisplayedWeekAdvancesOnWeekend`
- `testUnknownConfiguredYearCannotMatchAttemptOrRequestAutomaticReanalysis`

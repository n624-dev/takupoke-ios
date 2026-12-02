# 日本時間・学校年度・日付表示

対応関係・宣言名・実行方法のSHA-256：
`2a31c8c44e7612ecaed8f30a496209e8b5b36d023ceaa6d53188786b35975932`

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

## [tests/SchoolDateTests.swift](../../tests/SchoolDateTests.swift)

- `testJapaneseSchoolYearAndAutomaticChangeYear`
- `testInvalidNonemptyConfiguredYearNeverFallsBackToToday`
- `testStrictCivilDateParsingAcrossLeapAndSchoolYearBoundary`
- `testApplicabilityBoundariesAndOverlap`
- `testMondayAndWeekNavigationAcrossYearBoundary`
- `testDisplayedWeekAdvancesOnWeekend`
- `testUnknownConfiguredYearCannotMatchAttemptOrRequestAutomaticReanalysis`

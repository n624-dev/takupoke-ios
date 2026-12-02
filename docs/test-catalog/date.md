# 日本時間・学校年度・日付表示

対応関係・宣言名・実行方法のSHA-256：
`23820ff49d05ff90ce7859e4e6ce49adb91d6571ba254ae9786d63174926ec6e`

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

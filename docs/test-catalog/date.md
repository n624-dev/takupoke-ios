# 日本時間・学校年度・日付表示

対応関係・宣言名・実行方法のSHA-256：
`71908c5e64deb3c06d2a4b89ca367c4ad6bcf69d2d674193620debc730c0813c`

環境：Linux Swift／Apple Native（PDFKit・VisionはApple限定）

```bash
bash tools/test-parsing.sh
python3 -B tools/check_date_formatting.py
python3 -B -m unittest discover -s tests -p test_date_formatting.py
```

## 変更時に確認するソース

- [Takupoke/JapaneseDateDisplay.swift](../../Takupoke/JapaneseDateDisplay.swift)
- [Takupoke/SchoolDate.swift](../../Takupoke/SchoolDate.swift)
- [tools/check_date_formatting.py](../../tools/check_date_formatting.py)

## [tests/JapaneseDateDisplayTests.swift](../../tests/JapaneseDateDisplayTests.swift)

- `testTimestampUsesJapaneseDateAcrossMidnightWithForeignDeviceZone`
- `testTimestampUsesNextSchoolYearDateWithForeignDeviceZone`
- `testCommonFormatsFollowTheAgreedTable`
- `testEnglishFollowsTheRegionWithTwentyFourHours`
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

## [tests/test_date_formatting.py](../../tests/test_date_formatting.py)

- `test_the_app_uses_only_the_common_formats`
- `test_formatting_outside_the_common_formats_is_found`

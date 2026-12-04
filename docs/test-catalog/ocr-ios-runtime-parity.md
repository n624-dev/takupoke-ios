# iOS CPU Runtimeの原確率・CTC照合（研究）

対応関係・宣言名・実行方法のSHA-256：
`f5d0455dcedb5168e102abb7a3e81217e40995ae743a635a0d85e526d28906d5`

環境：iOS26／27 Simulator実プロセス＋実iPhoneSDKリンク。物理iPhone・全文書採用は別確認

```bash
bash tools/ocr-ios-runtime-parity/run.sh
python3 -B -m unittest discover -s tests -p test_ocr_ios_runtime_parity.py -v
python3 -B -m unittest discover -s tests -p test_ocr_simulator_cancellation.py
python3 -B -m unittest discover -s tests -p test_workflow_source_paths.py
```

## 変更時に確認するソース

- [.github/workflows/ocr-ios-runtime-parity.yml](../../.github/workflows/ocr-ios-runtime-parity.yml)
- [tools/ocr-ios-runtime-parity/compare.py](../../tools/ocr-ios-runtime-parity/compare.py)
- [tools/ocr-ios-runtime-parity/prepare.py](../../tools/ocr-ios-runtime-parity/prepare.py)
- [tools/ocr-ios-runtime-parity/protocol.json](../../tools/ocr-ios-runtime-parity/protocol.json)
- [tools/ocr-ios-runtime-parity/rasterize.swift](../../tools/ocr-ios-runtime-parity/rasterize.swift)
- [tools/ocr-ios-runtime-parity/run.sh](../../tools/ocr-ios-runtime-parity/run.sh)
- [tools/ocr-ios-runtime-parity/runner.cpp](../../tools/ocr-ios-runtime-parity/runner.cpp)
- [tools/ocr-ios-runtime-parity/tensor-main.swift](../../tools/ocr-ios-runtime-parity/tensor-main.swift)
- [tools/ocr-ios-runtime-parity/tensor.swift](../../tools/ocr-ios-runtime-parity/tensor.swift)

## [tests/test_ocr_ios_runtime_parity.py](../../tests/test_ocr_ios_runtime_parity.py)

- `test_runtime_selection_excludes_model_specific_and_other_os_runtimes`
- `test_full_probability_drift_rejects_even_when_greedy_text_is_unchanged`
- `test_crossing_selected_piece_floor_rejects_within_numeric_tolerance`
- `test_identical_native_probabilities_keep_spaces_and_ctc_intervals`
- `test_losing_nan_is_rejected_instead_of_ignored`
- `test_framework_archive_cannot_escape_the_owned_slice`
- `test_owned_simulator_delete_still_runs_after_shutdown_timeout`
- `test_failed_owned_delete_is_not_counted_as_clean_success`
- `test_shutdown_nonzero_does_not_replace_successful_owned_delete`
- `test_selected_xcode_frontend_preserves_bootstatus_and_owned_device`
- `test_missing_frontend_fails_before_boot_instead_of_substituting_xcode`
- `test_native_transform_claim_cannot_hide_different_tensor_bytes`
- `test_native_transform_requires_inventory_and_actual_widths`
- `test_native_process_identity_rejects_another_device_or_host_os`

## [tests/test_ocr_simulator_cancellation.py](../../tests/test_ocr_simulator_cancellation.py)

- `test_term_during_create_and_boot_removes_only_the_owned_device`

## [tests/test_workflow_source_paths.py](../../tests/test_workflow_source_paths.py)

- `test_release_approval_probe_requires_the_exact_receipt_and_has_read_only_permissions`
- `test_new_nested_code_starts_development_catalog_checks`
- `test_original_code_recognition_tracks_its_shared_implementations`
- `test_v6_parity_tracks_shared_input_preparation_and_numerical_runtime`
- `test_both_ocr_simulator_workflows_track_the_shared_failure_screenshot`
- `test_ocr_checks_can_run_without_a_permanent_research_branch`
- `test_ordered_row_proof_is_manual_and_requires_generated_pdf_fixtures`

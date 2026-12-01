# Retest local — 2026-12-01

**Source:** detached checkout `.worktrees/sync-20261201`, SHA `5a1c1c76908aa6d51028b0ff5a10fb540f307d1d` (merge từ `2692eee1b9d5cf26005da3c9b3e826ffd07e117d`). Môi trường Linux x86_64 / WSL2, Flutter 3.41.6 stable, Dart 3.11.4. Các lượt local dùng fixture/mock; không có API host hoặc thiết bị native.

## Kết quả

| Issue | Kết quả quan sát |
|---|---|
| QH-QA-001..004, 006..008 | **Retest Pass (local):** suite tập trung 47/47 test đạt. Bao phủ lifecycle, kiểm tra đáp án chỉ có ảnh, thông báo lỗi launcher, phân biệt role, push settings/saved search và hàng đợi notification. |
| QH-QA-009 | **Retest Pass (QA harness):** fixture đã sửa host đạt 3/3. Đây là xác nhận test host, không phải thay đổi sản phẩm. |
| QH-QA-010 | **Retest Fail (local widget):** hàng conversation tràn ngang 161 px ở viewport 320×640 dp, text scale 2. |
| QH-QA-011 | **Không tái hiện trong empty state (local):** sau khi nhập chuỗi không có kết quả, thông báo “Không tìm thấy cuộc trò chuyện” hiện và hit-test được; `tester.takeException()` là null. Lỗi 161 px được ghi riêng ở bước render danh sách ban đầu. |
| QH-QA-012 | **Retest Fail (local widget):** PostCard tràn ngang 71, 67, 179 và 123 px ở `post_card.dart:380` và `:479`, viewport 320×640 dp, text scale 2. Hai lỗi hit-test comments và thao tác form ngoài viewport là giới hạn của harness. |
| QH-QA-014/015 | **Retest Pass (local assertion):** hai test hiện có xác nhận chặn redirect khác origin và trả `noConnection` cho cả hai caller khi refresh timeout. |
| QH-QA-016 | **Retest Fail (local widget, thẻ Game 2 cô lập):** ở viewport thường 360×800 dp, text scale 1, GameCard số 2 riêng lẻ tái hiện overflow 244 px trong hàng reward/action (`GameCard` dùng `QbankChip`, lỗi tại `qbank_widgets.dart:36`). Đây là quan sát widget local; native retest **NOT RUN**. |

QH-QA-005, 013 và 017 do delegate khác xử lý. Lệnh, exit code, hash log và fixture nằm trong [evidence](../evidence/2026-12-01/local-suite/results.txt); raw logs ở `qa-artifacts/2026-12-01/suite/`.

# Retest layout — 2026-12-01

**Source:** `b1d745a98ce297a6a80895fb0969134fc2d59ea6` (merge source `5ff0edc3ae41a448de5d071f9dd5eebaabfa582a`). Ran from isolated checkout `qa-artifacts/2026-12-01-main-5ff0edc.0IZFsp/source`; tracked worktree clean. **Environment:** Linux x86_64 / WSL2, Flutter 3.47.9, Dart 3.13.7. Local Flutter widget tests with fixtures/fakes; no API host or native device. Each test sets a 320×640 physical test view at devicePixelRatio 1 (320×640 dp) and text scale 2.0.

## Results

| Issue | Result |
|---|---|
| QH-QA-010 | **Retest PASS (local widget):** hàng hội thoại dài không phát sinh exception; ô tìm kiếm và bộ lọc “Chưa đọc” xuất hiện; nhập truy vấn không khớp hiện “Không tìm thấy cuộc trò chuyện”. Regression test tương ứng xác nhận thao tác lọc “Chưa đọc”/“Tất cả” và tìm kiếm. |
| QH-QA-012 | **Retest PASS (local widget):** tác giả và bài viết dài không phát sinh exception; “Xem thêm” mở rộng nội dung và “Bình luận” truy cập được. Regression test tương ứng xác nhận “Bình luận”, nút “Chia sẻ” hit-test được và callback chia sẻ chạy một lần. Fixture có `reactCount=3`, `commentCount=2`; test không assertion nội dung các số đếm. |

No overflow/layout exception was observed in these cases. These are local widget results only; device/native and API acceptance remain unverified.

Exact commands, exit codes, log hashes, and bounded test outputs are in [evidence](../evidence/2026-12-01/ready-layout/results.txt); raw logs are ignored under `qa-artifacts/2026-12-01-ready-layout/`.

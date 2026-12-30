# Retest web `origin/main` — 06/12/2026

Lưu trữ ngày 30/12/2026 từ lần kiểm thử ngày 06/12/2026. Không chạy lại khi lưu trữ.

**Kết quả ngày 06/12/2026** — `COMM-LIKE-01` và `S-QB-04 / QUESTION-01` đều **FAIL** trên web/live API. Đây là lượt retest web, không chạy native.

## Build và môi trường

- `git ls-remote origin refs/heads/main` — exit 0; SHA: `05130d126bd313553bf0ed248537140a0dc1c89d`; app version `1.2.0+2003`.
- Chromium 149 trên Linux WSL, viewport 480×920; Playwright từ `.qa-tools/mobile-mcp`.
- Flutter 3.47.9: `build web --no-pub -t lib/main.dart --no-web-resources-cdn --no-wasm-dry-run --dart-define=API_BASE_URL=http://127.0.0.1:4186/api/v1 --output=../../web-retest/build` — exit 0. Archive lib/web/assets/pubspec đã được kiểm tra khớp byte.
- `node /tmp/quizhub-05130d-web-run.cjs` — browser/static và loopback proxy tới `https://snsqb.duckdns.org/api/v1`; chạy và thoát exit 0. Proxy ban đầu chỉ dùng để setup bị treo response; đã sửa trước cả hai lượt retest.

## Phát hiện

### COMM-LIKE-01 — FAIL

Sinh viên vào Home, mở bài có hai comment; `GET comments` trả 200. Hai lần bấm Thích riêng biệt trên cùng bình luận gốc, mỗi lần từ mức 0 lượt thích, đều gửi một request `POST /react` với JSON `target_type: COMMENT`, `reaction_type: LIKE`. API trả HTTP 400, code `1003`, message `Dữ liệu JSON gửi lên không đúng định dạng`; lượt UI không tăng like. Không thấy snackbar trong modal comment. Ảnh chỉ hiển thị ô nhập bình luận nên được loại khỏi bản lưu này.

### S-QB-04 / QUESTION-01 — FAIL

Sinh viên mở Ngân hàng đề, chọn session seed Chương 1 IT4409 số 53, vào câu 2 (question ID 54) đã trả lời. Nút Đánh giá bật. Chọn `4 Câu hỏi hay`, gửi đánh giá; request `POST /questions/54/rate` có rating 4, `is_error: false`, không ghi chú. API trả HTTP 400, code `1003`, cùng thông báo JSON không đúng định dạng. UI hiện snackbar đỏ và nút Đánh giá vẫn bật. [Ảnh thông báo lỗi đã cắt](rating-feedback.png) cho thấy phản hồi trên giao diện.

Không gửi đáp án mới và không có reaction/rating ghi thành công. UI logout trả HTTP 200/code `1000`, quay về màn đăng nhập; browser và proxy đã dừng. Quan sát này xác nhận lỗi request/response trên lượt retest, chưa xác định nguyên nhân gốc.

## Test baseline mock

Trên archive cô lập SHA `05130d126bd313553bf0ed248537140a0dc1c89d`, bốn file test sau đều qua: 60/60, exit 0.

```sh
XDG_CONFIG_HOME=/tmp/quizhub-release-test-config ../../../../.qa-tools/sdk-3.47.9/flutter/bin/flutter test --no-pub --no-test-assets test/data/comment_reactions_test.dart test/shared/comment_reactions_test.dart test/data/qbank_test.dart test/features/question_bank_ui_test.dart
```

Bản lưu này chỉ trích kết quả kiểm thử mock từ báo cáo gốc.

Các test này dùng mock/preview backend hoặc fake repository; kết quả không chứng minh API live hoạt động. Kết quả live ở trên là web-only, không có native/device run.

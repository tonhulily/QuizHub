# Retest viền avatar sau khi merge main — 2026-12-06

## Source và môi trường

- Main trước khi cập nhật QA là `f175909e27dce339fdb4316efcb620bac9a6da0e`. PR #15 sửa ảnh avatar chồng lên viền trắng, commit main đã merge `689f352406df0fac78fa3c93aefaa5d301584084`. QA trước merge `de227f37d0e70b393fe4ebf4ae434096cc7806a6`; merge sạch và source đã chạy `e975a74ce073339e82cf9becf7c55f57077d37c9`.
- Ngày chạy: 06/12/2026, Asia/Bangkok. Linux WSL2 x86_64, Flutter 3.41.6, Dart 3.11.4 từ `.qa-tools/flutter`. Các Flutter test dùng widget test và fake cục bộ, không dùng điện thoại hay API thật.
- Tracker `TESTING LỖI` đã được đọc tại A1:H45, gồm 18 issue có ID ổn định. Không tìm thấy issue tương ứng với viền avatar trắng; chưa tạo hoặc cập nhật issue.

## Kết quả kiểm tra tự động

Các lệnh chạy trên source SHA `e975a74ce073339e82cf9becf7c55f57077d37c9`.

| Phạm vi / case IDs | Lệnh | Kết quả | Log |
|---|---|---|---|
| Avatar, profile privacy UI, remove photos, crop ảnh, media validation. `user_avatar_test.dart`, `profile_privacy_ui_test.dart`, `remove_photos_test.dart`, `image_crop_page_test.dart`, `media_validation_test.dart` | `flutter test --no-pub --concurrency=2 --reporter expanded test/core/user_avatar_test.dart test/features/profile_privacy_ui_test.dart test/features/remove_photos_test.dart test/shared/image_crop_page_test.dart test/data/media_validation_test.dart` | Exit 0, 29/29 đạt (2 + 6 + 5 + 10 + 6) | `qa-artifacts/2026-12-06-avatar/focused.log` |
| Facebook UI, chat navigation, messenger UI. `facebook_ui_test.dart`, `chat_navigation_test.dart`, `messenger_ui_test.dart` | `flutter test --no-pub --concurrency=2 --reporter expanded test/shared/facebook_ui_test.dart test/features/chat_navigation_test.dart test/features/messenger_ui_test.dart` | Exit 0, 15/15 đạt (8 + 1 + 6) | `qa-artifacts/2026-12-06-avatar/shared-ui.log` |
| Phân tích widget avatar và test. `user_avatar.dart`, `user_avatar_test.dart` | `flutter analyze --no-pub lib/core/widgets/user_avatar.dart test/core/user_avatar_test.dart` | Exit 0, không có vấn đề | `qa-artifacts/2026-12-06-avatar/analyze.log` |

## Kiểm tra ảnh kết xuất

- Case `RENDER-AVATAR-01` chạy trên baseline `de227f37d0e70b393fe4ebf4ae434096cc7806a6` và merge source `e975a74ce073339e82cf9becf7c55f57077d37c9`. Lệnh `timeout 45s .qa-tools/flutter/bin/flutter test --no-pub test/avatar_render_probe_test.dart --reporter expanded` dùng probe Flutter trên fixture tổng hợp 32×32, trong screenshot kết xuất 200×200. Baseline exit 1, merge source exit 0.
- **PASS trên source merge.** Ảnh baseline cho thấy các vùng đỏ/xanh phủ lên viền trắng chéo; ảnh sau sửa giữ viền trắng liên tục. Lấy mẫu độc lập tại (32,32), (167,32), (32,167), (167,167) cho baseline các giá trị đỏ/xanh luân phiên `(255,40,40,255)` và `(40,80,255,255)`, trong khi sau sửa cả bốn là `(255,255,255,255)`. Ảnh: [baseline lỗi](../evidence/2026-12-06/avatar-border/before-failure.png), [sau sửa, ngữ cảnh](../evidence/2026-12-06/avatar-border/after-context.png). Probe và log giữ trong ignored `qa-artifacts/2026-12-06-avatar/render/`.
- Đây là kiểm tra clipping/render cục bộ với ảnh tổng hợp. Native app/device **NOT RUN**.

## Kiểm tra API ảnh bằng tài khoản Student

- Python 3.12.3, API host `https://snsqb.duckdns.org/api/v1`. Cả hai lần chạy `python3 -c` thoát 1 do request Python mặc định nhận HTTP 403 khi tải ảnh. Mã probe dùng lại nằm trong ignored `qa-artifacts/2026-12-06-avatar/student-live-api-probe.py`. Diagnostic đã che thông tin cá nhân và không chứa credential: [student-live-api.json](../evidence/2026-12-06/avatar-border/student-live-api.json).
- `AVATAR-API-AUTH`, đọc `/users/me` xác nhận role STUDENT và có `avatar_url`, cùng logout đều HTTP 200, code 1000. Tải ảnh bằng HTTP client với header mặc định trả HTTP 403; thử lại với `User-Agent: Dart/3.11 (dart:io)` và `Accept: */*` trả HTTP 200, content type ảnh và có bytes. Kết quả diagnostic là 4 PASS, 1 FAIL. Không suy luận nguyên nhân chính xác từ khác biệt header.
- Tải ảnh thành công bằng header tương tự Dart không xác nhận app thật render ảnh đúng; kiểm tra trên thiết bị vẫn **NOT RUN**.

## Kết luận

Các regression test cục bộ liên quan avatar và UI đạt. Probe ảnh tổng hợp PASS trên source merge; API ảnh bằng request có header tương tự Dart trả về bytes, còn request header mặc định nhận 403. Native app/device chưa chạy. Chưa tạo hoặc cập nhật issue trên tracker vì không có issue avatar phù hợp trong danh sách đã rà soát.

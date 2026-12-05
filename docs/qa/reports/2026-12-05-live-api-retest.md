# Retest API live — danh sách và chi tiết đề thi — 05/12/2026

## Kết quả

**QH-QA-018: API retest PASS cho danh sách và chi tiết đề của giảng viên.** Probe đọc trực tiếp API bằng tài khoản student và lecturer. Student bị từ chối đúng ở danh sách đề giảng viên; lecturer nhận danh sách 3 đề và mở được chi tiết một đề có trong danh sách. Cả hai phiên QA đăng xuất thành công. Tổng cộng **10/10 PASS**, exit code `0`.

Đây chỉ là xác nhận API/backend, không xác nhận giao diện Android. Retest Android hiện tại **NOT RUN**; lỗi native trước đó vẫn được ghi riêng tại [báo cáo native 02/12](2026-12-02-lecturer-native.md). Generation và export **NOT RUN** vì chưa có fixture QA chuyên dụng. Lượt này không tạo hoặc sửa dữ liệu nghiệp vụ.

## Phạm vi và môi trường

- Tested QA SHA: `3f7b164cb12d11e99a8eac89f4cd5d24cb2a0798`.
- Source đối chiếu: merge SHA `355ebfa263e9cedcbde1bccffbdc0638817c025c`; tag `v1.1.0` / main SHA `f175909e27dce339fdb4316efcb620bac9a6da0e`. `git diff --quiet v1.1.0 HEAD -- lib pubspec.yaml pubspec.lock` trả exit code `0`.
- Môi trường: Python 3.12.3, Linux x86_64 WSL2; API `https://snsqb.duckdns.org/api/v1`.
- Thời điểm: `2026-12-05 08:30:20 UTC+7`.
- Lệnh: `python3 qa-artifacts/2026-12-05-live-api-retest/auth/probe.py` (JSON tài khoản truyền qua stdin); exit code `0`.
- SHA-256 probe: `6ae8c24a197925edc8ceec027f93f2d91107a2a8c991b8597410aa668b54aa47`.
- Probe kiểm tra trực tiếp backend; không chạy app/native. Route được đối chiếu với client ở tag `v1.1.0`.

## Case đã chạy

| Case | Kết quả quan sát | Trạng thái |
|---|---|---|
| Student login và xác nhận role qua `/users/me` | HTTP 200, code `1000`, role đúng | PASS |
| Lecturer login và xác nhận role qua `/users/me` | HTTP 200, code `1000`, role đúng | PASS |
| Student đọc danh sách môn học | HTTP 200, code `1000` | PASS |
| Student gọi danh sách đề giảng viên | HTTP 403, code `1009` | PASS |
| Lecturer đọc danh sách đề của mình | HTTP 200, code `1000`, 3 mục | PASS |
| Lecturer đọc chi tiết một đề trong danh sách | HTTP 200, code `1000`, ID khớp mục đã liệt kê | PASS |
| Logout hai phiên probe | HTTP 200, code `1000` mỗi phiên | PASS |

Evidence đã loại bỏ ID đề, thông tin tài khoản, token và nội dung phản hồi: [retest.json](../evidence/2026-12-05/live-api/retest.json).

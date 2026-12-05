# Retest Android QH-QA-018 — 05/12/2026

## Kết quả

**QH-QA-018: PASS trên Android cho danh sách và chi tiết đề thi của giảng viên.** Từ Menu > Đề thi của tôi, UI hiển thị 3 thẻ đề có thể mở dưới tab Tất cả; lỗi `Resource not found` ghi nhận ngày 02/12 không còn xuất hiện. Mở thẻ đầu tiên hiển thị trang Chi tiết đề thi với tiêu đề khớp đề đã chọn, header `20 câu hỏi`, nội dung được render và nút xuất hiện diện. Generation và export **NOT RUN**. Không tạo hoặc sửa dữ liệu nghiệp vụ.

## Thiết lập và kiểm tra cài đặt

- Ngày chạy: 05/12/2026 (Asia/Bangkok). Thiết bị: RMX3370, Android 13 / API 33. API host: `https://snsqb.duckdns.org/api/v1`.
- APK QA được build từ GitHub main SHA `f175909e27dce339fdb4316efcb620bac9a6da0e`; package `vn.edu.hust.quizhub.qa.retest`, versionCode `2002`, ABI arm64.
- `adb -d install -r -t <APK>` — exit 0. `adb -d shell sha256sum <base.apk>` — exit 0, SHA-256 `9cdf2e4b74916f8a05c60f6144a964484462c007429b3167f5d43775d9e77be1`, trùng APK nguồn đã xác minh.
- Lượt này: `adb -d shell pm list packages --show-versioncode vn.edu.hust.quizhub.qa.retest` — exit 0, package/version hiện diện.

## Case và bằng chứng quan sát

| Case | Kết quả | Ghi nhận |
|---|---|---|
| Đăng nhập lecturer QA | PASS | Nhập và đăng nhập bằng tài khoản lecturer QA được ủy quyền; tắt tùy chọn ghi nhớ đăng nhập trước khi gửi form. Không ghi lại định danh tài khoản hoặc credential. |
| QH-QA-018 — Menu > Đề thi của tôi | PASS | Ba thẻ đề có thể mở dưới Tất cả; không xuất hiện lỗi tài nguyên trước đó. |
| QH-QA-018 — mở chi tiết | PASS | Trang chi tiết tải; tiêu đề khớp với thẻ đã mở (đối chiếu hash đã khử định danh), header báo 20 câu hỏi, nội dung hiển thị và nút xuất hiện diện. |
| Logout và trạng thái đăng nhập | PASS | UI trở về form email/mật khẩu trống, không hiện tùy chọn đăng nhập đã lưu. Gói QA được giữ cài theo yêu cầu. |
| Sinh đề và xuất đề | NOT RUN | Không gọi chức năng có thể tạo/xuất dữ liệu nghiệp vụ. |

Các thao tác `adb -d shell input tap ...` và `adb -d exec-out uiautomator dump /dev/tty` kèm parser đã khử định danh trả exit 0 cho login, danh sách, chi tiết và logout. Đây là retest UI trên thiết bị native với API thật; không có screenshot được lưu kèm báo cáo. Nhật ký thô nằm trong vùng ignored và không được dẫn làm evidence chia sẻ. Không ghi serial, thông tin tài khoản, nội dung đề hay dữ liệu cá nhân.

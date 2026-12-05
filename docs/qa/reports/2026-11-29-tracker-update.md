# Bàn giao cập nhật QA tracker — 2026-11-29

## Thay đổi đã xác minh

Coordinator đã cập nhật tab [TESTING LỖI](https://docs.google.com/spreadsheets/d/1URTpbSX2k_04dvurVlJUbkP2iDILs618CKItSpDxjq4/edit#gid=2122578546) sau khi QA commit `5ee644fef32c5a021f74594add432cf05963fea8` được push thành công lên `origin/qa/khanhson2005` (push exit 0; remote SHA khớp). Remote `main` vẫn ở `82ef14f38e086d6b558b392fc54a328c3d7f26a2`.

- Hàng 26: tạo `QH-QA-017`, nhóm Friend/Follow/Block, API Integration, Major/Medium, trạng thái Open, chưa retest; reporter Sơn, owner Quốc Anh. Cột D dùng nhãn ngắn `NR-FOLLOW-DIRECTION` để tránh tràn dòng; P/V có context/progress và ngày 29/11. Pinned evidence ở hàng này gồm native failure screenshot, API JSON, API report và native report, đều trỏ tới commit đã push.
- Hàng 22: nối thêm context/progress và ngày 29/11 cho `QH-QA-013`; trạng thái vẫn Open / chưa retest, không đổi kết luận.
- Readback xác nhận validations/formatting còn nguyên, không ghi tab/cột khác. Dashboard formulas không đổi; kết quả là **17 total, 8 Open, 0 In progress, 0 Blocked, 1 Ready, 0 Fixed, 8 Closed, 0 Critical Blocker**.

Coordinator xem dashboard và hàng 26 trong Google Sheets ở mức zoom 100%; dropdown Open/Major, màu trạng thái và summary đọc được. Các cột mở rộng được đối chiếu qua API metadata/format; không xác nhận trực quan toàn bộ nội dung cột mở rộng. Nhãn D được rút ngắn sau lần xem đầu để xử lý cắt dòng; kiểm tra cuối của coordinator đang diễn ra tại thời điểm bàn giao. Không có retest sản phẩm nào được thực hiện trong bước cập nhật tracker.

## Kết luận được ghi

`QH-QA-017` là một mismatch đã tái xác nhận bằng native/API, không phải hai issue vì probe có hai hướng FAIL. Read-only API probe tại source `8c25719b3ed566886734a344dbfe84dfacb68d1b` có 16 PASS / 2 FAIL, exit 1; không có follow mutation và pending request Nam→Sơn được giữ nguyên. Issue vẫn Open / chưa retest; không đánh dấu Fixed hay Closed. Chi tiết kết quả và redacted evidence trong [API report](2026-11-29-student-api-remaining.md) và [native report](2026-11-28-native-real-student.md).

Sau cleanup cuối, ADB server đã dừng; không còn tiến trình adb Windows/WSL được thấy. QA app vẫn ở Home và được giữ cài; fixture folder vắng, Wi-Fi/mobile data bật, airplane mode tắt, notification permission được cấp. Các điều kiện này là readback cleanup, không phải test acceptance.

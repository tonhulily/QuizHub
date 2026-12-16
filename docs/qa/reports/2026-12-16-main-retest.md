# Retest main — 16/12/2026

**Kết luận** QH-QA-019 được xác nhận đã sửa qua kiểm thử widget local. QH-QA-020 đạt 9/9 tổ hợp trên SHA mới, còn baseline cũ tái hiện lỗi nhãn tại 360 dp. QH-QA-020 giữ trạng thái `Ready for Retest` đến khi kiểm tra native. Bộ kiểm thử đầy đủ còn 4 lỗi. QH-QA-021 là lỗi tràn ô thêm ảnh đã có trên cả hai bản.

| Trường | Giá trị |
|---|---|
| SHA QA trước | `c29c17b48a4a73bd71e2bb70f3b165a86fed7180` |
| Main trước | `01139101ee36db0f86decffd01e33341ad1675fc` |
| Main đã tích hợp | `ff04c4aa779b32f66808c205db1107fafb0db829` |
| SHA đã kiểm thử | `63a9175929809c0fbc54b35a6009aeaddd6ce171` |
| Môi trường | Linux, Flutter 3.47.9, Dart 3.13.7. Không chạy điện thoại hoặc API. |

## QH-QA-019 / EX-GEN-SUBJECT-SCROLL

Kiểm thử widget local dùng dữ liệu giả và tap hợp lệ sau khi cuộn nút `Sinh đề` vào màn hình. Nút có rect `(16.0,548.0)-(304.0,592.0)`, đang bật và nhận tap. Sau tap, offset list đổi từ `912.8` về `0.0`. Lỗi `Hãy chọn môn học.` xuất hiện tại `(36.0,152.8)-(284.0,188.8)` và nhận hit test ngay sau settle, không cần cuộn tay. Đóng QH-QA-019 theo kiểm tra widget local này. Không có xác nhận từ API hoặc thiết bị thật.

Diagnostic đầu tiên thất bại trước submit vì locator cũ tìm `Scrollable` trong `ListView` không còn ở merged view. Bản diagnostic tạm dùng `Scrollable` và chạy thành công. Chi tiết tại [bằng chứng focused](../evidence/2026-12-16/focused.txt).

## QH-QA-020

Trên SHA mới, `practice_action_bar_test.dart` đạt 9/9 ở 320, 360 và 411 dp, mỗi độ rộng với cỡ chữ 1.0, 1.3 và 2.0. Baseline app `01139101ee36db0f86decffd01e33341ad1675fc` cùng test lấy từ snapshot `ff04c4aa779b32f66808c205db1107fafb0db829` tái hiện lỗi ở 360 dp, cỡ chữ 1.0. Nhãn `Đánh giá` rộng 52.0, thấp hơn mức cần 52.0383 nên bị cắt. Trạng thái vẫn là `Ready for Retest` đến khi kiểm tra native. Xem [bằng chứng baseline](../evidence/2026-12-16/practice-baseline.txt) và [bằng chứng focused](../evidence/2026-12-16/focused.txt).

## QH-QA-021 / QB-FORM-ADD-IMAGE-OVERFLOW

Ghi issue cho Dũng, Minor/Low/Open. Trên widget 320×640, cỡ chữ 2.0, mở form đề xuất bằng vai trò sinh viên rồi cuộn tới ô `Thêm ảnh` trống. Mong đợi icon và nhãn nằm gọn trong ô. Thực tế `Column` cố định 76×76 tại `question_editor.dart:662` tràn đáy 50 px với font kiểm thử mặc định và 18 px với Roboto của SDK. Lỗi xảy ra trước khi gửi. Lần chạy ghi log bắt ngoại lệ nên trả mã 0. Khi để Flutter báo trực tiếp, cả hai phông đều trả mã 1 và cùng chỉ tới dòng 662. Xem [bằng chứng diagnostic form](../evidence/2026-12-16/form-diagnostic.txt).

Đây là lỗi đã tồn tại trên main cũ. Hai log baseline xác nhận cùng widget tràn 50 px với font kiểm thử mặc định và 18 px với Roboto SDK. Xem [bằng chứng baseline form](../evidence/2026-12-16/form-baseline.txt).

## Kiểm thử tập trung

71 test pass là một phần của bộ kiểm thử đầy đủ, không phải toàn bộ suite. Ba file focused đều exit 0. `exam_ui_test.dart` đạt 13 test, gồm các case thiếu môn và màn hẹp với cỡ chữ 200%. `question_bank_ui_test.dart` đạt 49 test, gồm case bấm `Gửi` ở cuối trang thì cuộn tới lỗi trường bắt buộc. `practice_action_bar_test.dart` đạt 9/9 như trên.

Trong `question_bank_ui_test.dart`, khung 384×640 xác nhận cả hai nút `Gửi` và `Gửi đề xuất` đều cuộn tới trường lớp học phần. Lỗi `Hãy chọn lớp học phần.` hiện trên màn hình sau thao tác. Chi tiết các lệnh và kết quả tại [bằng chứng focused](../evidence/2026-12-16/focused.txt).

## Bộ kiểm thử đầy đủ

Lệnh `.qa-tools/sdk-3.47.9/flutter/bin/flutter test --no-pub --concurrency=3 --reporter expanded` exit 1 với 604 pass và 4 fail.

| Lỗi quan sát | Kết quả |
|---|---|
| Bình luận dài, `Xem 1 phản hồi` | Không nhận hit test. Candidate local như 15/12. |
| Đóng sheet khi reaction đang chờ | Assertion về nút `Thích` ẩn trong sheet là hành vi đã chủ ý, không tính là lỗi mới. Candidate local như 15/12. |
| Exam generator | Locator QA cũ tìm `ListView` trước khi tap và hỏng. Diagnostic tap hợp lệ riêng ở trên đạt. |
| Form thêm ảnh | Ô trống tràn 50 px như QH-QA-021. |

Lệnh `.qa-tools/sdk-3.47.9/flutter/bin/flutter analyze --no-pub lib test qa/repro` exit 0. Chi tiết tại [bằng chứng regression](../evidence/2026-12-16/regression.txt).

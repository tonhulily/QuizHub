# Retest main — 17/12/2026

**Kết luận** QH-QA-021 / QB-FORM-ADD-IMAGE-OVERFLOW đạt kiểm tra lại trong phạm vi widget local trên SHA đã kiểm thử. Có thể đóng theo môi trường widget tái hiện lỗi. Kết quả không bao gồm xác nhận trên thiết bị hoặc API. Toàn bộ bộ kiểm thử còn ba ca thất bại đã ghi nhận ngày 16/12.

| Trường | Giá trị |
|---|---|
| SHA QA trước | `203b3ced09c508b721d5249a006beddd22b4d0d3` |
| Main baseline | `ff04c4aa779b32f66808c205db1107fafb0db829` |
| Main snapshot | `5dfdf875dfcbd19fbd160799a225c74047b3a8ce` |
| SHA đã kiểm thử | `76bab85d0eb3462c705294f985b8e78de6b55d69` |
| PR | #23 |
| Môi trường | Linux, Flutter 3.47.9, Dart 3.13.7, widget test, viewport 320×640 dp, text scale 2.0. Không chạy thiết bị hoặc API. |

## QH-QA-021 / QB-FORM-ADD-IMAGE-OVERFLOW

Trên SHA kiểm thử, `question_bank_ui_test.dart` đạt 52/52. Case `question form: submit error scrolls to required field` đạt 1/1. Diagnostic với Roboto từ SDK đạt 1/1. Ở ô trống “Thêm ảnh”, icon và nhãn nằm gọn trong InkWell, đều hit-testable, và không xuất hiện exception trước hoặc sau submit. Sau submit, lỗi trường lớp học phần hiện trên màn hình. Ba nhóm focused test đều exit 0, gồm kiểm tra ô “Thêm ảnh” ở 320 dp với cỡ chữ 100%, 130% và 200%.

Trên main baseline `ff04c4a`, cùng vùng form tràn đáy 50 px với font mặc định và 18 px với Roboto trong widget test. So sánh này ghi trong [chẩn đoán form ngày 16/12](../evidence/2026-12-16/form-diagnostic.txt). [Ảnh lỗi cũ](../evidence/2026-12-16/form-overflow.png) ghi lại lỗi trên bản QA `63a9175` tích hợp `ff04c4a`. Lỗi không còn trong widget retest sau thay đổi PR #23. Xem [log retest](../evidence/2026-12-17/form-retest.txt) và [ảnh minh họa sau sửa](../evidence/2026-12-17/form-retest.png). Ảnh mới là kết quả minh họa từ widget test, không phải ảnh thiết bị thật.

## Regression suite

Lệnh full suite trên checkout QA chính dùng Flutter 3.47.9 với `--no-pub --concurrency=3 --reporter expanded`, kết quả exit 1 với 608 passed và 3 failed. Lệnh `flutter analyze --no-pub lib test qa/repro` exit 0. Ba nhóm focused test đều exit 0. Log và lệnh cụ thể ở [bằng chứng regression](../evidence/2026-12-17/regression.txt) và [bằng chứng form](../evidence/2026-12-17/form-retest.txt). Lần chạy đầu trong archive bị sandbox chặn loopback và không tính là kết quả kiểm thử hợp lệ.

Ba ca thử còn thất bại, không cộng QH-QA-021 lần nữa. Ca bình luận dài không tìm thấy nút `Xem 1 phản hồi` có thể nhận thao tác, nên nguyên nhân chưa rõ. Ca đóng bảng bình luận khi đang chờ phản hồi lượt thích dừng ở thao tác cuộn vì không tìm thấy phần tử, chưa tới bước kiểm tra trạng thái lượt thích. Ca sinh đề không tìm thấy phần tử con để cuộn tại line 410. Các kết quả này chưa xác nhận lỗi sản phẩm mới và chưa được kiểm chứng trên thiết bị.

Lượt 16/12 ghi bốn ca thử thất bại gồm hai ca bình luận, exam generator và form thêm ảnh. Hôm nay ba ca đầu vẫn thất bại, còn case form đạt trong suite và các lượt kiểm tra tập trung. Kết quả chỉ áp dụng cho kiểm thử widget local.

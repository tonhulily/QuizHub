# QA giảng viên — 2026-12-02

## Phạm vi và nguồn

- Nhánh QA `qa/khanhson2005` được kiểm tra tại source `9a3f2d7100a635a43aa48c434fa92192b67b98b6`.
- Main `5ff0edc3ae41a448de5d071f9dd5eebaabfa582a` đã được xác minh. Lệnh `git ls-remote --heads origin refs/heads/main refs/heads/qa/khanhson2005` exit 0. GitHub branch compare khớp refs local đã cache. Lệnh `git merge-base --is-ancestor 5ff0edc3ae41a448de5d071f9dd5eebaabfa582a 9a3f2d7100a635a43aa48c434fa92192b67b98b6` xác nhận main nằm trong lịch sử source QA.

## Local widget UI — PASS, phạm vi fixture/mock

- Môi trường dùng Flutter 3.41.6 stable, Dart 3.11.4, Linux x86_64 / WSL. Không resolve package và không dùng API host, credentials hoặc thiết bị.
- Lệnh chạy bên dưới dùng XDG paths trong `qa-artifacts`.
  `XDG_CONFIG_HOME="$PWD/qa-artifacts/2026-12-02-lecturer-native/xdg-config-3416-batch" XDG_CACHE_HOME="$PWD/qa-artifacts/2026-12-02-lecturer-native/xdg-cache-3416-batch" PUB_CACHE="$PWD/.qa-tools/pub-cache" CI=true FLUTTER_SUPPRESS_ANALYTICS=true FLUTTER_SKIP_UPDATE_CHECK=true timeout 240s ./.qa-tools/flutter/bin/flutter test --no-pub --reporter expanded test/features/question_bank_ui_test.dart test/features/exam_ui_test.dart test/qa/exam_export_regression_test.dart`
- Kết quả exit 0 với **41/41 tests passed**. Các case giảng viên quan sát đạt gồm:
  - `màn hình luyện tập: nguồn câu hỏi ẩn với lecturer`
  - `màn hình form: báo cho sinh viên giảng viên không thấy nguồn`
  - `màn hình đề của tôi: lọc theo môn mình dạy`
  - `màn hình chi tiết đề: giảng viên có nút AI gợi ý`
  - `export launcher PlatformException shows feedback without escaping`
- Evidence local UI ở [bản ghi test](../evidence/2026-12-02/lecturer/local-ui.txt). Full log nằm trong ignored `qa-artifacts/2026-12-02-lecturer-native/lecturer-ui-batch-3416.log`.

## API smoke ban đầu — kết quả quan sát

- Probe ban đầu chạy `python3 qa-artifacts/2026-12-02-lecturer-api/readonly_probe.py` — exit 0 lúc `2026-12-02 21:34:01 UTC+7`. Cả năm tài khoản có role `LECTURER`. Login, `/users/me`, `/subjects`, danh sách lớp của giảng viên và logout đều trả HTTP 200 / code 1000. Đã gửi 5 yêu cầu đọc chi tiết lớp, tất cả trả 200 / 1000. Số lớp trả về lần lượt 3/2/0/0/0, hai môn mỗi tài khoản.
- Ở lượt đầu, `GET /exams/my-exams?limit=20` và `/sessions/pending?limit=20` đều trả 404 / code 1012 trên 5/5 tài khoản. Client `MyExamsView → ExamRepository.myExams` gọi path legacy `/exams/my-exams`; source cấu hình page size tối đa 20.
- Evidence API smoke nằm tại [api-smoke.json](../evidence/2026-12-02/lecturer/api-smoke.json). Probe chạy bằng Python 3.12.3 trên Linux x86_64 / WSL.

### API follow-up và route comparison

- Lệnh `python3 qa-artifacts/2026-12-02-lecturer-api/followup_probe.py` — exit 0 lúc `2026-12-02 21:38:04 UTC+7`, Python 3.12.3, Linux x86_64 / WSL, HTTPS host `https://snsqb.duckdns.org/api/v1`.
- OpenAPI GET trả HTTP 200, OpenAPI 3.1.0, 160 paths, SHA-256 `4cc3e1747798bfc7a3c3aecdb7e14fa0416ea6f042f522f56cfe77cf415b4688`. Snapshot ngày 28/11 cũng là 3.1.0 / 160 paths, SHA-256 `e10d1c6555d61ab2d34daa5b90da84d1ce5661e61d981d7e8d29115511c25404`. Cả hai snapshot có `/lecturer/exams/my-exams` và `/lecturer/sessions/reviewable`; không có hai path legacy tương ứng.
- Trên 5/5 tài khoản, `/exams/my-exams?limit=10` trả 404/1012. `/lecturer/exams/my-exams?limit=10` trả 200/1000. Số đề lần lượt là 3/2/0/0/0.
- `/sessions/pending` trả 404/1012, trong khi `/lecturer/sessions/reviewable` trả 200/1000 trên cả năm. Constant `sessionsPending` không có caller trong ứng dụng; không tạo issue từ route này.
- Các kiểm tra follow-up khác gồm danh sách lớp HTTP 200 với số lượng 3/2/0/0/0, `/subjects` trả hai môn mỗi tài khoản, enrolled class và own submissions đều rỗng. Bốn bank summaries trả 200. Hai loại search trả 200 nhưng không có kết quả. Practice catalog trả 10 mục và session detail trả ba câu mỗi tài khoản. Statistics, ratings và logout trả 200. Tổng cộng 69 checks HTTP 200 và 10 legacy comparisons HTTP 404. Đây không phải số acceptance cases.
- Detail-route probe chạy bằng inline Python 3.12.3 lúc `2026-12-02 21:43:23 UTC+7`, exit 0. Với account 01, `/exams/my-exams?limit=20` trả 404/1012. Current `/lecturer/exams/my-exams?limit=20` trả 200/1000 và 3 đề. Với một đề trong danh sách, legacy `GET /exams/{id}` trả 404/1012; current `GET /lecturer/exams/{examId}` trả 200/1000 với 20 câu. Tên, nội dung, ID đề và dữ liệu định danh không được lưu. Logout trả 200/1000.
- Danh sách và chi tiết xác nhận một mismatch tích hợp live. Đề xuất QH-QA-018 ở trạng thái **Open**, owner Dũng. Chưa có native reproduction và chưa ghi nhận cập nhật tracker. Route export và generation chưa được kiểm chứng live.
- Các luồng chưa chạy gồm proposal CRUD vì không account nào có lớp enrolled với `can_propose=true`, review detail vì có thể đổi trạng thái proposal, generation vì lưu dữ liệu bền vững mà không có route xóa, export vì không có đề QA fixture, AI có tính phí và luồng ADMIN vì không có fixture. Không thử các thao tác này.
- Evidence follow-up và detail comparison nằm tại [api-followup.json](../evidence/2026-12-02/lecturer/api-followup.json).

## Native/device

- Native UI vẫn **NOT RUN**. Mobile MCP không có local device. Lệnh chỉ đọc `timeout 20s ./.qa-tools/android-sdk/platform-tools/adb devices -l` exit 0 nhưng danh sách thiết bị rỗng. Không cài, mở hoặc sửa app/device.
- Flutter 3.47.9 chạy `test/features/exam_ui_test.dart` exit 1 trước khi test. Package `flutter_test` đang được resolve từ SDK Flutter 3.41.6 và thiếu `FlutterView.displayCornerRadii` theo yêu cầu của SDK 3.47.9. Lượt ba file bằng Flutter 3.41.6 ở trên là kết quả hoàn tất.

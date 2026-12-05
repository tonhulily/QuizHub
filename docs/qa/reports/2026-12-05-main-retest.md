# Retest sau khi merge main — 2026-12-05

## Source và môi trường

- Trên nhánh `qa/khanhson2005`, main `f175909e27dce339fdb4316efcb620bac9a6da0e` đã được xác minh trùng GitHub main. Main baseline trước merge: `5ff0edc3ae41a448de5d071f9dd5eebaabfa582a`; QA baseline trước merge: `7f5c627ad20720874db9678422c21f6423ad8dee`; merge commit và source được test: `355ebfa263e9cedcbde1bccffbdc0638817c025c`.
- Test chạy trên archive đúng SHA `355ebfa` tại `/tmp/quizhub-runtime-355ebfa`, không đổi branch/worktree. Flutter 3.41.6 stable, Dart 3.11.4, Linux x86_64; dùng package cache có sẵn, không cài package. Không gọi API hoặc thiết bị trong lượt test.
- OpenAPI công khai được lấy ngày 05/12/2026 bằng `curl --silent --show-error --fail --max-time 15 --max-filesize 4000000 --output "$out" --write-out 'HTTP %{http_code}\n' https://snsqb.duckdns.org/api/v1/docs/openapi.json`; exit 0, HTTP 200, OpenAPI 3.1.0, 160 paths, SHA-256 `6355b6e36f27968dc6077ed2a10b68fa8e100602e3bd8f4e99d1e22552e9e3df`.

## Retest tự động

Lệnh chính, exit 1: `flutter test --no-pub --concurrency=1 --reporter expanded test/data/qbank_test.dart test/features/exam_ui_test.dart test/qa/exam_export_regression_test.dart test/shared/image_crop_page_test.dart test/features/remove_photos_test.dart test/qa/ui_layout_regression_test.dart`.

- **51/54 đạt; 3 thất bại.** Năm suite QBank, exam UI, export launcher, crop ảnh và gỡ ảnh đạt 47/47. Log layout và command đầy đủ nằm trong ignored `qa-artifacts/2026-12-05-main-retest/runtime/`.
- Ba thất bại thuộc cùng các test layout đã lỗi ở lượt 01/12: comments không hit-test được `Xem 1 phản hồi`; thao tác reaction trong comments không hit-test được `Thích`; form sinh đề thử bấm tại y=642.8 trong viewport 320×640 nên validation `Hãy chọn môn học.` không được quan sát. Hai lỗi comments và lỗi hit-test form giới hạn kết luận layout; không phải lỗi route đề thi mới. So sánh lịch sử: [suite ngày 01/12](../evidence/2026-12-01/main-5ff0edc/suite.txt).
- Minigame chạy riêng: `flutter test --no-pub --concurrency=1 --reporter expanded test/features/minigame_ui_test.dart`, exit 0, 6/6 đạt. Có kiểm tra no-overflow ở 360 dp với text scale 1.0 và 1.3, nhưng không có assertion riêng cho Game 2. Vì vậy QH-QA-016 chỉ còn bằng chứng native cũ; chưa có retest tự động mới cho thẻ Game 2. Log trong `qa-artifacts/2026-12-05-main-retest/runtime/minigame.log`.
- Cross-SDK rerun đúng archive `355ebfa` với Flutter 3.47.9 / Dart 3.13.7: `flutter pub get --offline --enforce-lockfile` exit 0 bằng cache có sẵn, không tải/cài package; năm suite lõi chạy `flutter test --no-pub --concurrency=1 --reporter expanded test/data/qbank_test.dart test/features/exam_ui_test.dart test/qa/exam_export_regression_test.dart test/shared/image_crop_page_test.dart test/features/remove_photos_test.dart`, **47/47 đạt, exit 0**. Không chạy suite layout ở SDK này. Evidence trong `qa-artifacts/2026-12-05-main-retest/runtime/flutter-3479/`.

## Kết quả theo luồng

| Luồng / issue | Kết quả | Ghi nhận |
|---|---|---|
| QH-QA-018 — danh sách/chi tiết đề | **Local PASS; API/native NOT RETESTED** | Main đổi client sang `/lecturer/exams/...`; unit test kiểm tra list, detail và generate gọi đúng các route mới. Public OpenAPI hiện có đủ `POST /lecturer/exams/generate`, `GET /lecturer/exams/my-exams`, `GET /lecturer/exams/{examId}` và `GET /lecturer/exams/{examId}/export`. Lượt này không có credential giảng viên và không chạy app/thiết bị, nên chưa xác nhận lỗi UI/retry đã hết trên API thật. Báo cáo native cũ ghi lỗi trên APK từ source `b1d745a98ce297a6a80895fb0969134fc2d59ea6`; kết quả này không phải retest SHA hiện tại. |
| Sinh và xuất đề | **Partly verified locally; live behavior NOT RUN** | Mock test xác nhận route và tham số export hiện tại. OpenAPI mô tả định dạng `pdf` hoặc `excel/xlsx`, nhưng chưa xác định chuỗi Excel nào được backend chấp nhận. OpenAPI export không khai báo `paper_size`, trong khi app gửi giá trị này (`A4` mặc định, có lựa chọn khác). Không có fixture an toàn để tạo đề hoặc export; giữ format Excel và tác động của `paper_size` ở trạng thái **WAITING** để backend/owner xác nhận. |
| Crop avatar/cover và gỡ ảnh | **Local PASS** | Crop suite đạt 10/10; remove-photo suite đạt 5/5. Đây là widget/unit với ảnh fixture, không chứng minh chọn ảnh từ native picker, lưu qua API, hay nội dung upload thực tế. |
| QH-QA-010 / QH-QA-012 layout | **Local PASS trong các ca đã chạy** | Ca chat list/feed tương ứng trong batch đạt; chưa có kết luận native. Hai ca comments lỗi finder/hit-test như trên, không chuyển issue sang PASS. |
| QH-QA-016 Game 2 | **NOT RETESTED** | Suite minigame đạt nhưng không có assertion Game 2 cụ thể. |
| MEDIA-01 — GIF và ảnh biên | **Codec repro PASS; luồng picker/upload NOT RUN** | Repro offline Flutter 3.41.6 trên GIF hai frame: `flutter test --no-pub --reporter expanded test/shared/gif_crop_repro_test.dart`, exit 0, 1/1. Flutter codec báo 2 frame; lấy frame đầu rồi encode PNG thành công. Điều này khớp với nhánh crop trong app (xuất PNG, tên `avatar.png`/`cover.png`) nên GIF động sẽ thành ảnh tĩnh nếu crop thành công; đây là rủi ro có căn cứ, chưa phải issue xác nhận vì chưa hoàn tất UI picker/save/upload trên app. Nhánh upload thẳng giữ `file.name`, và `MediaRepository.uploadImageBytes` từ chối `.gif`; web plugin khóa `image_picker_for_web 3.1.1` giữ GIF và tên gốc. Chưa thử upload bytes thật/native/web, không tạo issue mới từ repro codec. Repro trong ignored `qa-artifacts/2026-12-05-main-retest/gif/checkout/`; lần thử điều hướng widget đến crop/save bị dừng mà không có kết quả. |
| Ảnh trên viewport tablet rộng | **Candidate, chưa kiểm tra** | Đọc code không xác nhận được aspect/layout trên tablet. Không có widget/device run ở kích thước tablet trong lượt này; chưa tạo bug từ quan sát tĩnh. |

## Giới hạn và evidence

- QH-QA-018 chưa được chạy lại trên API hoặc native vì không có credential/thiết bị trong lượt này. Generation và export cũng chưa gọi live API do không có fixture đề QA; tạo đề lưu dữ liệu bền vững.
- Bản OpenAPI đã tải tại ignored `qa-artifacts/2026-12-05-main-retest/openapi.json`; logs cũng nằm trong ignored `qa-artifacts/2026-12-05-main-retest/`. Không ghi credential hay token. Mobile MCP báo `devices: []`, nên không có local device để chạy native retest. Kết quả local chỉ xác nhận code với fake/mock và không thay cho acceptance trên server hoặc thiết bị.

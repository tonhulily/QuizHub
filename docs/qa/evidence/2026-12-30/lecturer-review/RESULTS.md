# Kiểm thử web luồng duyệt câu hỏi giảng viên — 07/12/2026

> Bản lưu ngày 30/12/2026 của lượt kiểm tra ngày 07/12/2026. Không chạy lại khi lưu. Các lệnh và đường dẫn bên dưới thuộc môi trường cũ. Tên và lớp trong ảnh web thuộc dữ liệu mẫu của bản preview.

Nguồn là commit `fb1e58ff6fcf38104ba9de8b84b0ceb163b49efe` của nhánh `feature/lecturer-review-and-rate-fix`, được xác nhận qua GitHub và build từ Git archive cô lập. Môi trường là Linux x86_64 / WSL, Flutter 3.41.6, Chromium 149.0.7827.22 với cửa sổ 1440×900 và 1024×768. API thật tại `https://snsqb.duckdns.org/api/v1`.

| Case | Kết quả quan sát |
|---|---|
| RVIEW-LIVE-DIRECT — BLOCKED | Trình duyệt tại `http://127.0.0.1:4198` chặn đăng nhập trực tiếp do CORS. UI hiện “Lỗi kết nối. Vui lòng kiểm tra mạng và thử lại.” Kiểm tra OPTIONS cho origin localhost trả HTTP 403. |
| RVIEW-LIVE-API — PASS | Cả 5 tài khoản thử nghiệm đăng nhập và tải hàng đợi HTTP 200/code 1000. Tài khoản 02 có 2 phiên đang duyệt, bốn tài khoản kia có hàng đợi trống. Hai phiên có 3 câu mỗi phiên, với số câu chờ duyệt lần lượt 0 và 3. |
| RVIEW-LIVE-QUEUE / DETAIL — PASS | Chromium dùng relay QA cho API thật. Mở được hai phiên đã ở trạng thái đang duyệt, bộ đếm 0 và 3 khớp API, nội dung đầu phiên hiển thị, các mục tham chiếu cảnh báo trùng quan sát được khi cuộn khớp số ID tham chiếu phân biệt trong phản hồi. Ở 1024×768, nút chốt duyệt còn hiển thị và hộp lý do từ chối mở được. Hủy hộp thoại, quay lại hàng đợi và đăng xuất HTTP 200/code 1000. |
| RVIEW-APPROVE / REJECT / COMPLETE — PASS trên dữ liệu mẫu | Duyệt một câu làm bộ đếm cập nhật. Gửi từ chối với lý do “Đáp án sai” và ghi chú QA, ghi chú hiện ở thẻ câu hỏi. Khi cuộn tới câu 3, cảnh báo giống câu 9101 (93%) hiển thị. Chốt phiên có cảnh báo về câu còn chờ và phiên biến mất khỏi hàng đợi sau xác nhận. |
| RVIEW-A11Y — FAIL trên dữ liệu mẫu | Ngân hàng đề → Duyệt phiên đề xuất → Ôn tập Stack và Queue → Câu 1. Kỳ vọng Chromium công bố phương án A là đáp án đúng trong cây trợ năng. Trên màn hình, A có nền xanh và dấu tích. Cây trợ năng chỉ liệt kê “A Phương án A” và các phương án còn lại, nên trình đọc màn hình thiếu tín hiệu đáp án đúng. |

Quan sát bố cục desktop. Thẻ câu hỏi và các nút trải gần hết chiều ngang ở 1440 px. Nội dung và nút thao tác vẫn đọc được ở cả hai kích thước đã thử.

## Lệnh đã chạy

`qa_root` là đường dẫn tuyệt đối tới root repo. `qa_run` là `$qa_root/qa-artifacts/2026-12-07-lecturer-review`.

- Từ archive nguồn, `"$qa_root/.qa-tools/flutter/bin/flutter" build web --no-pub --no-web-resources-cdn --no-wasm-dry-run -t lib/main.dart --output "$qa_run/web-live"`, exit 0.
- Từ archive nguồn, `"$qa_root/.qa-tools/flutter/bin/flutter" build web --no-pub --no-web-resources-cdn --no-wasm-dry-run -t lib/main_preview.dart --dart-define=PREVIEW_ROLE=LECTURER --output "$qa_run/web-preview"`, exit 0.
- Từ root repo, `node qa-artifacts/2026-12-07-lecturer-review/browser.cjs direct`, `node qa-artifacts/2026-12-07-lecturer-review/browser.cjs relay` và `node qa-artifacts/2026-12-07-lecturer-review/browser.cjs preview`, từng lệnh exit 0 ở lượt cuối. Chế độ direct exit 0 sau khi tái hiện blocker.
- Từ root repo, `python3 qa-artifacts/2026-12-07-lecturer-review/live_api.py`, exit 0.

Thao tác duyệt, từ chối và chốt chạy trên preview. Lượt API thật chỉ đọc hai phiên đã ở trạng thái REVIEWING và dùng đăng nhập/đăng xuất. Native và rating nằm ngoài lượt kiểm tra này.

## Bằng chứng lỗi trợ năng

[Ảnh phương án đúng](preview-detail-1440.png) · [Trích đoạn cây trợ năng](accessibility.txt)

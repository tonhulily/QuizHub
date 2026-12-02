# QA giảng viên native — 2026-12-02

## Thiết lập

- Nhánh `qa/khanhson2005`, HEAD `6bde6a4d756f7d28e0c92eadc1d7c03aab3bd587` (QA docs). Gói đang cài `vn.edu.hust.quizhub.qa.retest`, versionCode `2001`; APK tham chiếu `qa-artifacts/2026-12-01-qa-apk-b1d745a/quizhub-qa-b1d745a-arm64.apk`, SHA-256 `a768267c7531d1245b633eead841463443814f237685b9ff908e95cf9c39aaa6`, source build `b1d745a98ce297a6a80895fb0969134fc2d59ea6`.
- Thiết bị RMX3370, Android 13 / API 33, Mobile MCP reported emulator, 1080×2400. Windows ADB shim `timeout 20s ./.qa-tools/android-sdk/platform-tools/adb devices -l` exit 0; package readback `pm list packages --show-versioncode vn.edu.hust.quizhub.qa.retest` exit 0, versionCode 2001.
- Host API cấu hình: `https://snsqb.duckdns.org/api/v1`. Dùng tài khoản lecturer QA 01 được user/coordinator xác nhận; không lưu password, token hoặc ảnh màn hình đăng nhập. Profile UI xác nhận role `Giảng viên` trước khi chạy case.

## Kết quả

| Case | Kết quả | Quan sát |
|---|---|---|
| Khởi chạy và login lecturer | PASS | App QA mở qua Mobile MCP. Đăng nhập bằng form native; Home hiển thị bình thường. Sau khi logout, xác nhận tài khoản QA không còn lưu ở login screen. Profile UI xác nhận vai trò Giảng viên. |
| QH-QA-018 / N-018 Menu → Đề thi của tôi, retry | FAIL, tái hiện | Từ Menu, tap card `Đề thi của tôi` mở trang `Đề thi của tôi`; trang hiển thị `Đã có lỗi xảy ra`, `Resource not found: exams/my-exams`, và nút `Thử lại`. Tap `Thử lại` không làm mất lỗi; cùng thông báo và retry còn hiển thị. Ảnh crop chỉ giữ vùng lỗi, không chứa profile/header/feed: [QH-QA-018-menu-error.png](../evidence/2026-12-02/lecturer-phone/QH-QA-018-menu-error.png). Native repro xác nhận lỗi trong UI client tại gói/build đang cài, không tự nó xác nhận HTTP status/response từ API. Chi tiết đề không mở được nên detail acceptance BLOCKED; export và generator creation không chạy. |
| Bank/search/session/profile summary | PASS/PARTIAL | Chi tiết theo bảng luồng bổ sung bên dưới; không gửi đáp án hay tạo dữ liệu. |
| Generator required-field validation | PASS | Khi thiếu môn, UI báo `Hãy chọn môn học.` và dừng trước generation. |
| Logout và xóa credential đã lưu | PASS | Logout qua UI về login; sau đó dùng `Bỏ tài khoản đã lưu`, xác nhận account QA không còn ở login screen. |

## Lệnh, evidence và giới hạn

- `git rev-parse HEAD` — exit 0, `6bde6a4d756f7d28e0c92eadc1d7c03aab3bd587`.
- `sha256sum qa-artifacts/2026-12-01-qa-apk-b1d745a/quizhub-qa-b1d745a-arm64.apk` — exit 0, hash nêu trên.
- `timeout 20s ./.qa-tools/android-sdk/platform-tools/adb devices -l` — exit 0, RMX3370 device online; `./.qa-tools/android-sdk/platform-tools/adb -t 1 shell pm list packages --show-versioncode vn.edu.hust.quizhub.qa.retest` — exit 0, `package:vn.edu.hust.quizhub.qa.retest versionCode:2001`.
- Mobile MCP native steps: launch app, đăng nhập account QA lecturer bằng native form, mở profile UI để xác nhận role, vào Menu > `Đề thi của tôi`, tap `Thử lại`; các thao tác hoàn tất. Evidence thô được giữ trong ignored `qa-artifacts/2026-12-02-lecturer-phone/qh-qa-018-failure-raw.png`; crop đã loại profile/feed/status bar.
- Ngày chạy: 2026-12-02 (local Asia/Bangkok). Không lưu request logs, token, credential hoặc dữ liệu đề. Kết quả là native UI trên thiết bị, API host thực cấu hình của app; chưa capture HTTP riêng trong case.

## Các luồng lecturer bổ sung

| Luồng | Kết quả | Quan sát |
|---|---|---|
| N-BANK-01 Ngân hàng đề | PASS, mở trang | Tab Ngân hàng đề mở được; hiện các entry phiên đã duyệt. Không mở thao tác tạo dữ liệu. |
| N-SEARCH-01 Tìm kiếm theo môn | PASS, kết quả hiển thị | Search `IT4409` trả về các phiên đóng góp IT4409 và nội dung liên quan. Dùng từ khóa môn học; không chụp/lưu kết quả có thông tin tác giả. Query có thể được thêm vào search history trong tài khoản QA. |
| N-SESSIONS-01 Phiên của tôi | PASS, trang rỗng đúng state UI | Mở được các tab Tất cả/Chờ duyệt/Đang duyệt/Đã xử lý; UI báo chưa đề xuất phiên nào. Không gửi đề xuất. |
| N-PRACTICE-01 Chi tiết luyện tập | PARTIAL, detail mở được | Mở entry phiên đã duyệt IT4409; trang hiện câu 1/4, trạng thái `Đã làm 0/4`, lựa chọn và nút `Nộp đáp án`. Không chọn đáp án, không submit. Không xác nhận thống kê backend ngoài counter UI. |
| N-STATS-01 Thống kê profile | PARTIAL, profile summary hiển thị | Profile UI xác nhận role lecturer; summary hiển thị các counter điểm/câu hỏi/huy hiệu. Đây không phải trang statistics riêng hoặc kiểm chứng API. |
| N-PROPOSAL-01 Đề xuất câu hỏi | BLOCKED theo điều kiện tài khoản | Mở được form; thông báo tài khoản chưa tham gia lớp học phần nào trong học kỳ này và chỉ có thể đề xuất cho lớp hiện tại. Không nhập hay gửi nội dung. |
| N-GEN-01 Sinh đề / required-field validation | PASS, validation client-side | Form Sinh đề thi mở; khi chưa chọn môn, bấm `Sinh đề` hiển thị `Hãy chọn môn học.`. Theo flow quan sát trong UI, validation dừng trước khi gọi generate; không tạo đề. |

Sau lượt bổ sung, đã logout qua Menu > Đăng xuất, xác nhận dialog, và trở về login. Login screen hiện không còn tài khoản đã lưu; mục QA lecturer đã được bỏ bằng hành động UI `Bỏ tài khoản đã lưu` để credential không còn lưu trên app. Không uninstall app.

# Kiểm thử Android luồng duyệt câu hỏi — 07/12/2026

> Bản lưu ngày 30/12/2026 của lượt kiểm tra ngày 07/12/2026. Không chạy lại khi lưu. Các lệnh và đường dẫn bên dưới thuộc môi trường cũ.

Commit `fb1e58ff6fcf38104ba9de8b84b0ceb163b49efe` trên nhánh `feature/lecturer-review-and-rate-fix`. RMX3370, Android 13/API 33, 1080×2400. APK `vn.edu.hust.quizhub.qa.review` 1.2.0 (2003), API thật `https://snsqb.duckdns.org/api/v1`. SHA-256 của APK trên thiết bị trùng gói build `82b91899a0e0de43c0450dec15ad4e09fa86abbfc32af69593d3aac95c7f561b`.

| Case | Kết quả quan sát |
|---|---|
| RVIEW-NATIVE-INSTALL / LOGIN — PASS | Sau khi mở khóa điện thoại, ADB cài và mở đúng gói QA. Đăng nhập tài khoản giảng viên thử nghiệm 02 qua form và vào được Ngân hàng đề. |
| RVIEW-NATIVE-QUEUE / DETAIL — PASS | Hàng đợi có 2 phiên Đang duyệt. Một phiên có 3 câu chờ duyệt, cuộn thấy câu 1–3 với phương án và cảnh báo trùng. Phiên kia có 2 đã duyệt, 1 từ chối, 0 chờ duyệt. |
| RVIEW-NATIVE-REJECT-CANCEL — PASS | Nút Từ chối mở sheet Lý do từ chối. Bấm Android Back đóng sheet, bộ đếm vẫn 3 chờ duyệt. |
| RVIEW-NATIVE-A11Y — FAIL | Trong phiên có 3 câu chờ duyệt, phương án A ở câu 1 có nền xanh và dấu tích. Kỳ vọng cây trợ năng phân biệt A là đáp án đúng. UIAutomator chỉ có nhãn/phương án A–D, thiếu nhãn đáp án đúng. Kết quả dựa trên cây trợ năng Android, chưa chạy TalkBack. |
| RVIEW-NATIVE-LOGOUT / CLEANUP — PASS | Đăng xuất trở về form trống. ADB gỡ đúng gói QA và xác nhận gói đã vắng mặt. |

Duyệt, gửi từ chối và chốt phiên với dữ liệu thật ở trạng thái NOT RUN. Chỉ mở chi tiết của hai phiên đã Đang duyệt và hủy hộp thoại từ chối.

Các lệnh chính đều exit 0 trong lượt thành công. `adb.exe -d install -r -t <APK>`, `adb.exe -d shell pm list packages --show-versioncode vn.edu.hust.quizhub.qa.review`, `adb.exe -d shell sha256sum <base.apk>`, `adb.exe -d shell am start -W -n vn.edu.hust.quizhub.qa.review/vn.edu.hust.quizhub.MainActivity`. Thao tác bằng `adb.exe -d shell input tap/swipe/keyevent` và đọc bằng `adb.exe -d exec-out uiautomator dump /dev/tty` thông qua parser của lượt chạy gốc. `adb.exe -d uninstall vn.edu.hust.quizhub.qa.review` exit 0.

## Bằng chứng lỗi trợ năng

[Ảnh phương án đúng](native-correct-option.png) · [Trích đoạn cây trợ năng](accessibility.txt)

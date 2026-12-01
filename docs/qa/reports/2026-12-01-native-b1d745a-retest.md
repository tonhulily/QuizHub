# Native QA retest — build b1d745a — 2026-12-01

## Thiết lập

- Branch: `qa/khanhson2005`; source commit: `b1d745a98ce297a6a80895fb0969134fc2d59ea6`.
- QA APK: `vn.edu.hust.quizhub.qa.retest`, versionCode `2001`, SHA-256 `a768267c7531d1245b633eead841463443814f237685b9ff908e95cf9c39aaa6`.
- Thiết bị: RMX3370, Android 13 / API 33, 1080×2400, 480 dpi (360 dp), font scale 1.0; transport id 1.
- API host cấu hình: `https://snsqb.duckdns.org/api/v1`.
- APK đã được coordinator cập nhật qua Windows ADB `-t 1 install -r`: exit 0; `pm` versionCode readback 2001. Cold launch bằng `adb -t 1 shell am start -W -n vn.edu.hust.quizhub.qa.retest/vn.edu.hust.quizhub.MainActivity`: exit 0, `Status: ok`. Dung lượng trống hiển thị 52 GiB trước và sau lượt; app được giữ cài đặt theo yêu cầu.
- Đọc hierarchy và chụp màn hình bằng `./.qa-tools/android-sdk/platform-tools/adb -t 1 exec-out uiautomator dump /dev/tty` và `./.qa-tools/android-sdk/platform-tools/adb -t 1 exec-out screencap -p`; các lệnh thu thập hoàn tất exit 0. Hierarchy thô nằm trong `qa-artifacts/2026-12-01-native-b1d745a/ui/` (ignored).

## Kết quả

| Case | Kết quả | Quan sát |
|---|---|---|
| Home/login smoke | PARTIAL | Cold launch tới Home Student với session đang có và feed render. Không chạy lại luồng đăng nhập; không kiểm tra xác thực. |
| QH-QA-016 / S-GAME-LAYOUT-01 | PASS retest hẹp | Mở `Ngân hàng đề` > `Minigame`. Trên Game 2, chip “Điểm cộng khi đoán chính xác” và action “Chọn phiên” cùng hiển thị đầy đủ, không thấy cảnh báo/overlay overflow trong card. Mở selector và dialog của một phiên 3 câu tự soạn; đóng bằng `Huỷ`, không nhập/chốt dự đoán. Ảnh context đã crop status bar/header: [QH-QA-016-game2-layout.png](../evidence/2026-12-01/native-b1d745a/QH-QA-016-game2-layout.png). Chỉ xác nhận layout và điều hướng UI trên thiết bị/build này, không xác nhận API. |
| QH-QA-017 / NR-FOLLOW-DIRECTION | PASS một chiều hẹp; chiều còn lại NOT RUN | Xác nhận session là tài khoản QA Nam qua trang Menu > Xem trang cá nhân. Trang cá nhân Nam có 2 đang theo dõi; danh sách gồm Sơn và một tài khoản QA khác. Mở đúng hồ sơ Sơn từ danh sách cho thấy nút `Đang theo dõi`, khớp với membership Nam→Sơn trong danh sách. Hồ sơ hiện nhãn `Bạn bè`; đây là nhãn quan sát được và không dùng để suy ra trạng thái pending trước đó. Ảnh crop: [QH-QA-017-nam-view-son.png](../evidence/2026-12-01/native-b1d745a/QH-QA-017-nam-view-son.png). Không chứng minh raw API flags hoặc endpoint stats. Chiều Sơn xem Nam và following list của Sơn không kiểm tra vì không đổi tài khoản; profile-vs-stats inconsistency baseline chưa được tái xác nhận bằng API trong lượt này. |

Không ghi nhận hoặc gửi dự đoán Game 2. Không nhập search term mới; đã chọn chip history `nam` có sẵn để kiểm tra kết quả. Theo hành vi source đã kiểm tra, thao tác này có thể refresh/reorder entry trong search history; không xóa thủ công hay sửa nội dung entry. Không dùng raw API credentials hay gọi API trực tiếp.

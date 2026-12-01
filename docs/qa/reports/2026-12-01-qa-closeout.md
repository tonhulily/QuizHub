# QA closeout — 2026-12-01

## Phạm vi và kết quả

- Nhánh QA `qa/khanhson2005`, source đã retest: `b1d745a98ce297a6a80895fb0969134fc2d59ea6`; upstream snapshot: `5ff0edc3ae41a448de5d071f9dd5eebaabfa582a`.
- Báo cáo retest: [tích hợp main](2026-12-01-main-5ff0edc-retest.md), [native](2026-12-01-native-b1d745a-retest.md). Local suite scoped đạt 89/89; toàn suite 440 đạt, 3 lỗi harness; analyzer toàn dự án và layout suite có lỗi như đã phân loại trong báo cáo retest. Các giới hạn đó không được nâng thành kết luận lỗi sản phẩm.
- QH-QA-005 đã được cập nhật `Closed/Pass` trên hàng 14 của TESTING LỖI tab, theo Flutter 3.47.9 đã thống nhất. Flutter 3.41.6 strict-lock trả exit 65; `flutter pub get --offline` thường trả 0. Tài liệu hiện vẫn hướng dẫn Flutter 3.41.x, nên giữ kết quả tương thích có phạm vi như báo cáo retest.
- QH-QA-010 và QH-QA-012 đã được cập nhật `Fixed/Pass` sau local widget retest; xem [báo cáo layout](2026-12-01-ready-layout-retest.md). Kết quả chỉ xác nhận trên widget local, chưa phải API/native acceptance.
- QH-QA-017 đã quan sát cả hai chiều native: profile Sơn có Nam trong following list và nút trên hồ sơ Nam là `Đang theo dõi`; chiều Nam→Sơn cũng khớp giữa list và profile. Tuy nhiên fixture hiện đã mutual, khác điều kiện asymmetric ban đầu; không đọc raw API flags hoặc relationship stats. Giữ trạng thái `Ready for Retest`, chưa kết luận defect đã fixed/closed. Chi tiết tại [báo cáo retest hai chiều](2026-12-01-ready-follow-retest.md).

## Native và thiết bị

- RMX3370, Android 13 / API 33. QA package `vn.edu.hust.quizhub.qa.retest`, versionCode `2001`; APK `qa-artifacts/2026-12-01-qa-apk-b1d745a/quizhub-qa-b1d745a-arm64.apk`, SHA-256 `a768267c7531d1245b633eead841463443814f237685b9ff908e95cf9c39aaa6`.
- APK được giữ cài đặt theo yêu cầu. Device sync exit 0; đọc lại package cho thấy versionCode 2001. `Stop QA app` exit 0 và trạng thái `QA_PROCESS_STOPPED`. Dung lượng trống sau sync là 52 GiB trên phân vùng dữ liệu 107 GiB (52%). Không còn tiến trình Windows `adb.exe` (0, kiểm tra exit 0) hoặc WSL `adb` (0); Windows ADB server đã dừng, exit 0. Thiết bị đã sẵn sàng để eject.
- Các lệnh `adb -t 1 shell sync`, `adb -t 1 shell pm list packages --show-versioncode vn.edu.hust.quizhub.qa.retest`, `adb -t 1 shell am force-stop vn.edu.hust.quizhub.qa.retest` và `adb kill-server` đều trả exit 0. Đếm tiến trình `adb.exe` trên Windows và `adb` trong WSL đều cho 0; kiểm tra tiến trình Windows cũng exit 0. Các kết quả được lưu trong `qa-artifacts/2026-12-01-ready-native/device-release.txt`. Kết quả kiểm tra UI native và giới hạn từng case nằm trong báo cáo native retest liên kết ở trên.

## Kiểm tra local liên quan

- Flutter 3.47.9 / Dart 3.13.7, WSL2 Linux x86_64; fixture/widget/fake adapter, không dùng API host hay thiết bị trong retest local.
- `flutter pub get --offline --enforce-lockfile`: exit 0.
- `flutter test --no-pub --concurrency=2 --reporter expanded test`: exit 1 (440 đạt, 3 lỗi harness).
- `flutter analyze --no-pub`: exit 1 (35 diagnostics trong QA-only `qa/native/generate_plugin_metadata_test.dart`); analyzer scoped `lib test`: exit 0.
- `flutter test --no-pub --concurrency=1 --reporter expanded test/qa/ui_layout_regression_test.dart`: exit 1 (4 đạt, 3 lỗi).
- Bộ 12 file test scoped liệt kê trong báo cáo retest: exit 0, 89/89 đạt. Trên Flutter 3.41.6, strict-lock ở commit retest exit 65; `flutter pub get --offline` thường exit 0.
- Web build exit 0; Chromium điều hướng `http://127.0.0.1:4174/#/main` exit 0. Ảnh là context xác nhận render, không phải bằng chứng lỗi; không đại diện cho API/native acceptance.

## Dọn scratch

- Xóa clone `qa-artifacts/2026-12-01-main-5ff0edc.0IZFsp/source` sau khi xác nhận HEAD `b1d745a98ce297a6a80895fb0969134fc2d59ea6`, không có thay đổi tracked, và bốn report/evidence untracked khớp byte với các file đã lưu trong workspace chính.
- Xóa riêng `qa-artifacts/2026-12-01-main-5ff0edc.0IZFsp/web/build` và bốn nhóm snapshot/trang cùng console log xác nhận lúc 13:43, 14:29, 14:47, 14:52 trong `.playwright-mcp`. Đây là ảnh kiểm tra tracker, không phải ảnh lỗi.
- Dung lượng đã thu hồi khoảng 430 MiB (clone source và web build; cộng thêm snapshot/log nhỏ). Giữ nguyên APK, pre-merge backups, SDK 3.41 logs, suite/native logs, web screenshots/JSON và mọi ảnh lỗi. APK sau dọn vẫn có SHA-256 như trên.
- `df -h .`: trước dọn 65 GiB dùng; sau dọn 64 GiB dùng, 892 GiB trống trên volume 1007 GiB. Chênh lệch hiển thị theo đơn vị làm tròn.

## Evidence

- [Retest local sau tích hợp main](../reports/2026-12-01-main-5ff0edc-retest.md) và [evidence suite](../evidence/2026-12-01/main-5ff0edc/suite.txt).
- [Retest native](../reports/2026-12-01-native-b1d745a-retest.md); kết quả giải phóng thiết bị nằm trong ignored `qa-artifacts/2026-12-01-ready-native/device-release.txt`.
- Tracker: [TESTING LỖI](https://docs.google.com/spreadsheets/d/1URTpbSX2k_04dvurVlJUbkP2iDILs618CKItSpDxjq4/edit#gid=2122578546).

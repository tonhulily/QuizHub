# QH-QA-017 — native follow direction retest — 2026-12-01

## Thiết lập

- Build source `b1d745a98ce297a6a80895fb0969134fc2d59ea6`; package `vn.edu.hust.quizhub.qa.retest`, versionCode 2001, APK SHA-256 `a768267c7531d1245b633eead841463443814f237685b9ff908e95cf9c39aaa6`.
- RMX3370, Android 13/API 33, transport id 1; API host cấu hình `https://snsqb.duckdns.org/api/v1`. Giữ nguyên session hiện có.
- Lệnh đọc hierarchy `./.qa-tools/android-sdk/platform-tools/adb -t 1 exec-out uiautomator dump /dev/tty` — exit 0. Lệnh chụp màn hình `./.qa-tools/android-sdk/platform-tools/adb -t 1 exec-out screencap -p` — exit 0. Raw output chỉ lưu trong ignored `qa-artifacts/2026-12-01-ready-native/`.
- Không gọi API, đổi tài khoản, mở chat, thao tác follow/unfollow hoặc thay đổi quan hệ.

## Kết quả

**Quan sát UI hẹp; defect bất đối xứng chưa retest được.** Menu > trang cá nhân xác nhận session là QA Sơn. Hồ sơ Sơn hiển thị `1 đang theo dõi`; danh sách đầy đủ có đúng một mục là Nam. Mở đúng hồ sơ Nam cho thấy `Đang theo dõi` và `Bạn bè`. Ảnh context đã crop: [QH-QA-017-son-view-nam.png](../evidence/2026-12-01/ready-follow/QH-QA-017-son-view-nam.png). Không suy diễn từ nhãn `Bạn bè` về trạng thái pending.

Trong cùng build, retest chiều Nam→Sơn ghi nhận danh sách Nam có Sơn và nút trên hồ sơ Sơn là `Đang theo dõi` ([report](2026-12-01-native-b1d745a-retest.md)). Vì vậy, cả hai following list quan sát trên build này đều chứa người còn lại; trạng thái hiện tại khác baseline QA 29/11, khi following list của Sơn không có Nam ([native baseline report](2026-11-28-native-real-student.md), [API probe report](2026-11-29-student-api-remaining.md)). Không có thao tác quan hệ trong lượt retest này, nên không xác định nguyên nhân thay đổi trạng thái.

Raw `is_following` / `is_followed` và `/relationship-stats` không được đọc trong lượt này. Baseline defect là mismatch giữa profile và stats ở cả hai hướng; vì điều kiện asymmetric ban đầu (Sơn không theo dõi Nam) hiện không còn, không thể retest invariant bất đối xứng live trên fixture hiện tại. Giữ QH-QA-017 ở **Ready for Retest**; không kết luận Fixed/Closed.

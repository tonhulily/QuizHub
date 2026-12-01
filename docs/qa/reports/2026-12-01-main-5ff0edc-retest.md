# Retest sau khi tích hợp main — 2026-12-01

**Source:** `b1d745a98ce297a6a80895fb0969134fc2d59ea6`, merge của QA_BEFORE `f4aa99ac2dffa69d208999c3f6cdf5c354ad7eb7` và MAIN_SNAPSHOT `5ff0edc3ae41a448de5d071f9dd5eebaabfa582a`. Main đã tích hợp trước đó: `2692eee1b9d5cf26005da3c9b3e826ffd07e117d`.

**Môi trường:** Linux x86_64 / WSL2, Flutter 3.47.9 / Dart 3.13.7; fixture/widget/fake adapter, không có API host hoặc native device. Đối chiếu lock thêm trên Flutter 3.41.6 / Dart 3.11.4. Chi tiết lệnh và exit code: [evidence suite](../evidence/2026-12-01/main-5ff0edc/suite.txt). Raw logs ở thư mục ignored `qa-artifacts/2026-12-01-main-5ff0edc.0IZFsp/`.

## Kết quả local

- Strict lock trên Flutter 3.47.9: exit 0.
- Bộ test đầy đủ: **440 đạt, 3 lỗi**, exit 1. Ba lỗi thuộc UI regression harness: đóng comments sheet khi reaction đang chờ; text dài trong narrow comments sheet; feedback trường bắt buộc của exam generator. Ca exam bấm vào tọa độ y=642.8 ngoài root 320×640 rồi không tìm thấy validation text. Không quy kết hai tương tác comments này thành lỗi sản phẩm nếu chưa xác minh độc lập.
- Layout regression riêng: **4 đạt, 3 lỗi**, exit 1.
- Bộ test scoped **89/89 đạt**, exit 0: `test/core/firebase_messaging_service_test.dart`, `test/core/ink_visibility_test.dart`, `test/features/accessible_layout_test.dart`, `test/features/follow_direction_test.dart`, `test/features/minigame_ui_test.dart`, `test/features/push_settings_view_test.dart`, `test/features/report_sheet_test.dart`, `test/features/exam_ui_test.dart`, `test/qa/exam_export_regression_test.dart`, `test/data/search_repository_test.dart`, `test/features/global_search_cubit_test.dart`, `test/data/preview_posts_test.dart`.
- Analyzer toàn dự án: exit 1, 35 diagnostics tập trung trong QA-only `qa/native/generate_plugin_metadata_test.dart` do import Flutter tool internals không có trong package config dự án. Analyzer scoped `lib test`: exit 0, không có issue trong 2 mục.

## Issue retest

| Issue | Kết quả lượt này |
|---|---|
| QH-QA-005 | Strict lock trên 3.47.9 đạt (0); Android arm64 Dart bundle compile đạt (0), kernel SHA-256 `d75445165f199cbecc8553489c1cd6d347175366b2e2e47bfe2d47cc1e333249`. Đây là compile bundle, không cài/chạy thiết bị. Trên Flutter 3.41.6, lock của QA_BEFORE đạt (0), lock tại SHA retest thất bại (65) do năm pin SDK sẽ bị hạ; `pub get` offline thường không enforce lock đạt (0), chỉ sửa bản manifest cô lập. Hướng dẫn yêu cầu ghi Flutter 3.41.x và dùng `flutter pub get`, nên strict-lock khác biệt không chứng minh regular setup lỗi. |
| QH-QA-010 | Local widget retest PASS: kiểm tra long conversation row và unread filter ở 320×640 dp/text scale 2, không có exception. Không xác nhận trên thiết bị. |
| QH-QA-011 | Local widget retest PASS: empty search hiện trạng thái trống ở 320×640 dp/text scale 2, không có exception. Không xác nhận trên thiết bị. |
| QH-QA-012 | Local widget retest PASS: PostCard counts/actions, expand và share ở 320×640 dp/text scale 2, không có exception. Không xác nhận trên thiết bị. |
| QH-QA-016 | Local widget retest PASS: ở 360×800 dp, scale 1 và 1.3; Game 2 reward/`Chọn phiên` và Game 4 sau khi scroll hiển thị, không exception. Đây là quan sát widget của artifact, native **NOT RUN**. |
| QH-QA-017 | Local fake repository/UI retest PASS trong scoped suite: hai chiều dữ liệu đảo, giữ pending, refresh/retry và follow/unfollow cục bộ được kiểm tra. API thật và native **NOT RUN**. |
| QH-QA-013 | Browser retest PASS: web build exit 0, Chromium điều hướng tới `http://127.0.0.1:4174/#/main` exit 0; ảnh chụp xác nhận Home có navigation, composer, preview post và ảnh. Firebase config có warning, sau đó không có `[core/no-app]` hoặc pageerror. Ảnh là context, không phải bug proof; không phải API/native acceptance. [Screenshot](../evidence/2026-12-01/main-5ff0edc/web/home-rendered-context.png), [console excerpt](../evidence/2026-12-01/main-5ff0edc/web/console-excerpt.txt). |

Các kết quả widget, fake adapter, browser preview và lock được ghi riêng theo từng phạm vi; coordinator sẽ cập nhật tracker sau khi push báo cáo.

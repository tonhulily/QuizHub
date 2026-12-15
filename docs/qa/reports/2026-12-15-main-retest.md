# Retest main — 15/12/2026

**Kết luận:** regression local **FAIL** (594 pass, 3 fail); **QH-QA-019 / EX-GEN-SUBJECT-SCROLL được xác nhận từ local widget** (Exam, Dũng, Open). Hai lỗi comments còn lại là candidate local. Không có xác nhận API/native. QA owner: Sơn. Không chạy APK, API hoặc điện thoại.

| Trường | Giá trị |
|---|---|
| Main đã tích hợp | `01139101ee36db0f86decffd01e33341ad1675fc` |
| Tested SHA | `12b4d0326fd4cbaa9cc76a145d748b97ab767b06` |
| Môi trường | Linux; Flutter 3.47.9; Dart 3.13.7 |
| Dependencies | `flutter pub get --enforce-lockfile` — exit 0; `pubspec.lock` SHA-256 không đổi: `bb98fee708f2cd0c50ead54369a910d4af1a099b2d717b369f55d808865c717e` |
| Static | `flutter analyze --no-pub lib test qa/repro` — exit 0, không có issue |

## Lệnh và kết quả

- `PUB_CACHE="$PWD/.qa-tools/pub-cache" XDG_CONFIG_HOME="$PWD/.qa-tools/config" .qa-tools/sdk-3.47.9/flutter/bin/flutter test --no-pub --concurrency=3 --reporter expanded` — exit **1**, **594 pass / 3 fail**.
- `PUB_CACHE="$PWD/.qa-tools/pub-cache" XDG_CONFIG_HOME="$PWD/.qa-tools/config" .qa-tools/sdk-3.47.9/flutter/bin/flutter test --no-pub --reporter expanded test/qa/ui_layout_regression_test.dart` — exit **1**, **4 pass / 3 fail**.
- Evidence excerpt and static result: [main-retest.txt](../evidence/2026-12-15/main-retest.txt). Full local logs remain in ignored `qa-artifacts/2026-12-15-main/`.

## Regression failures

| Case | Mong đợi | Quan sát được | Bằng chứng |
|---|---|---|---|
| `comments: long root/reply text and input fit narrow sheet` | Control “Xem 1 phản hồi” dùng được ở sheet hẹp | Finder hit-testable không tìm thấy control (`Found 0 widgets`) | Full log quanh dòng 2535; isolated log quanh dòng 14. |
| `closing comments sheet while reaction is pending is safe` | Có thể đóng sheet an toàn khi reaction đang chờ | `StateError: Bad state: No element` trong `scrollUntilVisible` / `dragUntilVisible` (test line 363) | Full log quanh dòng 2604; isolated log quanh dòng 63. Chú ý: test còn expect “Thích” trong comments sheet, nhưng visibility của nút Thích đã chủ ý bị gỡ tại `comments_sheet.dart:246` cùng test liên quan `test/shared/comment_reactions_test.dart:238`; assertion đó là obsolete và không được tính là bug mới. |
| `exam generator: required-field feedback remains reachable` — **QH-QA-019 / EX-GEN-SUBJECT-SCROLL**, Exam, Dũng, Open | Submit rỗng tự cuộn tới môn học và hiển thị “Hãy chọn môn học.” | Tap hợp lệ, nút enabled. Offset danh sách trước/sau tap đều `912.8`; field subject chưa được build và lỗi chưa hiện. Sau thao tác cuộn thủ công về đầu, field/error xuất hiện. | Full log quanh dòng 2660; isolated log quanh dòng 96; diagnostic evidence bên dưới. Local widget only. |

### Diagnostic follow-up — QH-QA-019

Chạy hai bản test diagnostic tạm trong `qa-artifacts/2026-12-15-main/diagnostic/`; không sửa source app hay test chính thức. Bản diagnostic tạm thêm cuộn/settle trước khi đo comments và tap nút exam qua `AppButton` sau khi cuộn nút vào view; follow-up thêm cuộn tay về đầu sau submit. Đây là thay đổi thao tác của test chẩn đoán, không phải fix app. Cả hai dùng Flutter 3.47.9, `--no-pub --reporter expanded`, viewport 320×640, DPR 1, text scale 2, widget host với repositories giả và loopback permission.

- `XDG_CONFIG_HOME="$PWD/qa-artifacts/2026-12-15-main/diagnostic/config" .qa-tools/sdk-3.47.9/flutter/bin/flutter test --no-pub --reporter expanded --name 'comments: long|exam generator' qa-artifacts/2026-12-15-main/diagnostic/ui_layout_regression_diagnostic_test.dart` — exit **1**. Diagnostic thêm logging, extra drag/ensure-visible/settle cho comments và kiểm tra geometry/offset của exam. Comments “Xem 1 phản hồi” thành hit-testable sau `scrollUntilVisible` + settle. Tap gốc ở y=642.8 ngoài viewport là assertion của official test; diagnostic tap qua button sau cuộn hợp lệ, tại `Rect(16,548..304,592)`, enabled và có tap handler. Offset `912.8/912.8`, `subjectFieldCount=0`; lỗi bắt buộc chưa được build. Log: `qa-artifacts/2026-12-15-main/diagnostic/diagnostic-test.log`.
- `XDG_CONFIG_HOME="$PWD/qa-artifacts/2026-12-15-main/diagnostic/config" .qa-tools/sdk-3.47.9/flutter/bin/flutter test --no-pub --reporter expanded --name 'exam generator' qa-artifacts/2026-12-15-main/diagnostic/ui_layout_regression_exam_followup_test.dart` — exit **0**. Sau tap diagnostic hợp lệ, test cuộn thủ công về đầu: error xuất hiện tại `Rect(36,112.8..284,148.8)`. Log: `qa-artifacts/2026-12-15-main/diagnostic/exam-followup.log`.

Đây là bằng chứng local widget xác nhận **QH-QA-019**: lỗi có mặt sau submit hợp lệ, còn thông báo chỉ được dựng sau khi người dùng tự cuộn về đầu. Follow-up exit 0 chỉ xác nhận error có thể hiện sau cuộn tay; **không chứng minh auto-scroll hoạt động hay bug đã fix**. Luồng `_showIssue` tại [exam_generator_view.dart](../../../lib/features/exam/view/exam_generator_view.dart#L83-L115) đặt issue rồi gọi `Scrollable.ensureVisible` cho `_subjectKey` sau frame. Giả thuyết nguyên nhân là context/key hoặc scrollable được ensure-visible không làm dịch chuyển outer list trong trường hợp item đang lazy/off-screen; đây vẫn là giả thuyết, chưa xác định từ kiểm thử widget.

Các lỗi comments còn lại là local regression candidates, chưa lập bug xác nhận trong bản này. Không có xác nhận app/API/native-device; không chạy APK, API hoặc điện thoại.

Báo cáo trước [`2026-12-15-main.md`](2026-12-15-main.md) được supersede cho kết luận dependency blockers: lượt retest sau khi chuẩn bị packages đã nạp được suite và thay bằng ba assertion failures nêu trên.

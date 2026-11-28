# Student API remaining smoke — 2026-11-29

## Kết quả

Lượt smoke có giới hạn tại source `9536566b42659c117a88099c3a82c8f922f2d089`, API `https://snsqb.duckdns.org/api/v1`, Python 3.12.3 / Linux WSL2 x86_64: **41 PASS, 6 WAITING, 0 FAIL, 0 BLOCKED**, command exit `0`. Đây là API smoke, không phải acceptance suite; acceptance matrix giữ **24 NOT RUN, 1 WAITING, 0 PASS, 0 FAIL**.

Lệnh và stdin đã được ghi tại [command evidence](../evidence/2026-11-29/real-api/remaining-command.txt); hai tài khoản student Nhu/Dung được coordinator truyền qua stdin an toàn. Không lưu credentials, IDs hay token. [Redacted runner output](../evidence/2026-11-29/real-api/remaining.json) chứa 47 case summary.

## Các kết quả chính

- Search `it4409` tìm thấy public RESOLVED fixture. GET practice detail, question statistics và ratings đều trả HTTP 200 / business code 1000. Own-resolved detail là WAITING vì fixture không thuộc tài khoản đang xác thực.
- Answer và rating POST được ghi **WAITING** vì các tương tác không có cách khôi phục; hai request này không được gửi.
- Profile bio được đổi tạm thời, đọc lại, sau đó khôi phục đầy đủ các writable fields từ baseline và GET xác nhận khớp; profile cleanup và logout hai tài khoản trả 200.
- Friendship/request/block baseline checks đạt các danh sách đọc được. Following/followers trả 200 nhưng runner không nhận diện được schema item của Nhu, nên hai assertion về tính đầy đủ là WAITING và toàn bộ friendship/block mutation bị bỏ qua. Không có social mutation trong lượt này; pending Nam→Sơn ở cặp tài khoản khác được giữ nguyên.
- Runner báo `cleanup_confirmed=true`; profile đã được khôi phục. Không có quan hệ nào được thay đổi. Backend có thể giữ metadata thiết bị đăng nhập đã logout.

## Giới hạn và việc tiếp theo

Sáu WAITING gồm own detail không thuộc tài khoản, answer/rating không restorable, hai following/followers assertion thiếu schema đã biết, và skip social mutations vì baseline không chứng minh được clear. Chưa kết luận lỗi sản phẩm từ các WAITING.

## Follow-direction diagnostic — QH-QA-017

- Lệnh tại source `8c25719b3ed566886734a344dbfe84dfacb68d1b`: `python3 qa/api/follow_direction_probe.py --output qa-artifacts/2026-11-29-real-api/follow-direction.json`; credentials Sơn/Nam truyền qua stdin an toàn, đường dẫn/giá trị input không lưu. Exit `1`, **16 PASS, 2 FAIL, 0 WAITING/BLOCKED**. Hai FAIL là hai hướng của cùng invariant và tương ứng **một** issue `QH-QA-017`.
- Sơn xem Nam: profile báo `is_following=true`, `is_followed=false`; stats báo `following=false`, `followed_by=true`; following list đầy đủ của Sơn không chứa Nam (`false`). Nam xem Sơn: profile báo `is_following=false`, `is_followed=true`; stats báo `following=true`, `followed_by=false`; following list đầy đủ của Nam có Sơn (`true`). Cả hai stats-vs-list invariant đều PASS, còn profile-vs-stats invariant FAIL. Login/logout hai tài khoản đều HTTP 200.
- Probe chỉ GET profile, relationship stats, và toàn bộ following pages (schema `user_id` nhận diện đầy đủ); không gửi follow/unfollow hay friendship mutation. Pending request Nam→Sơn được giữ nguyên. Không sửa runtime; đây là mismatch đã được quan sát trên native và tái xác nhận bằng API.
- [Redacted JSON evidence](../evidence/2026-11-29/real-api/follow-direction.json). Native screenshot/context và bước UI xem hồ sơ tại [native report](2026-11-28-native-real-student.md) và [failure image](../evidence/2026-11-28/native-real/NR-FOLLOW-DIRECTION-FAIL.png).

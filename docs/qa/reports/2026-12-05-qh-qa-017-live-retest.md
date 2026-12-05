# QH-QA-017 — retest API thật về chiều follow — 05/12/2026

## Kết quả

**Chưa thể đóng QH-QA-017: lỗi profile và relationship-stats vẫn tái hiện với fixture bất đối xứng.** Probe đọc API thật, không thay đổi quan hệ. Hai fixture đối chứng mutual-follow và cả hai chiều unfollow đều đạt 18/18; fixture A→B only có 16 PASS, 2 FAIL, exit 1. Hai lỗi đều là profile flags không khớp stats; danh sách following đầy đủ vẫn khớp stats. Kết quả này ủng hộ mở lại issue API/Integration đang chờ retest. Không có bằng chứng fix backend cho trạng thái bất đối xứng.

## Phạm vi và môi trường

- Tested QA SHA: `a81782647377038e867796799bf22e9976999536`; upstream `main`: `f175909e27dce339fdb4316efcb620bac9a6da0e`.
- Môi trường: WSL2, Python 3.12.3; API host `https://snsqb.duckdns.org/api/v1`; 05/12/2026, giờ Asia/Bangkok.
- Lệnh cho mỗi fixture: `python3 qa/api/follow_direction_probe.py --output <redacted-result.json>`; thông tin fixture được truyền qua stdin. Exit: mutual-follow `0`; unfollow cả hai chiều `0`; A→B only `1`.
- Case IDs: `PROFILE-STATS-INVARIANT-son-TO-nam`, `PROFILE-STATS-INVARIANT-nam-TO-son`, `STATS-FOLLOWLIST-INVARIANT-*`, `FOLLOW-*-LIST-*`, `AUTH-*`, `IDENTITY-*`, `LOGOUT-*` (tên alias chỉ dùng để ánh xạ case; evidence dưới đây chỉ dùng A/B).
- Mỗi lượt chỉ đăng nhập/đăng xuất và gọi GET; không có social mutation. Không chạy native/UI.

## Evidence đã khử định danh

| Fixture | Chiều xem | Profile `is_following / is_followed` | Stats `following / followed_by` | Following list có target | Kết quả invariant |
|---|---|---:|---:|---:|---|
| Mutual | A→B | `true / true` | `true / true` | Có | PASS |
| Mutual | B→A | `true / true` | `true / true` | Có | PASS |
| Cả hai unfollow | A→B | `false / false` | `false / false` | Không | PASS |
| Cả hai unfollow | B→A | `false / false` | `false / false` | Không | PASS |
| Bất đối xứng A→B only | A→B | `false / true` | `true / false` | Có | **FAIL** |
| Bất đối xứng A→B only | B→A | `true / false` | `false / true` | Không | **FAIL** |

Trong lượt bất đối xứng, 16/18 case còn lại PASS: login, identity, response shape/status, stats-list membership, pagination và logout. Báo cáo không lưu thông tin tài khoản, tên, ID hoặc token; bảng trên là evidence đã khử định danh.

## Phạm vi kết luận

Probe xác nhận lỗi backend/API profile-vs-stats trên fixture bất đối xứng tại SHA nêu trên; các case mutual và không-follow không phát hiện mismatch. Kiểm tra code thấy `UserRepository.getUser` dùng relationship-stats để ghi đè hai cờ, nhưng đây chỉ là tham chiếu tĩnh, không phải retest client/native. Native/UI sau merge **NOT RUN**. Lịch sử lỗi đã được xác nhận bằng probe API và native được ghi tại [báo cáo API 29/11](2026-11-29-student-api-remaining.md) và [báo cáo native 28/11](2026-11-28-native-real-student.md); retest local/native ngày 01/12 không thay thế lượt API bất đối xứng hôm nay.

**Khuyến nghị tracker:** chuyển QH-QA-017 từ trạng thái chờ retest sang **Reopened** (hoặc trạng thái tương đương theo validation hiện có), giữ owner hiện tại; chưa đánh dấu Fixed/Closed. Việc đóng cần API profile flags khớp stats trong fixture bất đối xứng và retest đạt. Không có ảnh chụp màn hình trong lượt này.

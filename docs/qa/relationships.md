# Kiểm tra danh sách quan hệ

- Mở trang cá nhân của mình, bấm số người theo dõi / đang theo dõi: đúng danh sách, mở được hồ sơ người trong danh sách.
- Trong Đang theo dõi, chọn Bỏ theo dõi: huỷ xác nhận thì giữ nguyên; xác nhận thành công thì gỡ dòng, trở về hồ sơ cập nhật số đếm.
- Mở menu ba chấm của hồ sơ mình → Người đã chặn: hiển thị danh sách và nút Bỏ chặn, không mở hồ sơ người bị chặn.
- Bỏ chặn thành công thì gỡ dòng. API lỗi thì giữ dòng và báo lỗi, nút được bật lại.
- Kiểm tra kéo làm mới, tải thêm, danh sách rỗng, mất mạng và thử lại.
- Danh sách followers/following hiện áp dụng cho tài khoản đang đăng nhập.

Bản xem trước: `flutter run -d <device-id> -t lib/main_preview.dart`.
Chặn hoặc theo dõi một tài khoản mẫu từ hồ sơ để tạo dữ liệu cho các danh sách.

## QH-QA-017: chiều theo dõi trên hồ sơ

- FE tải `GET /users/{id}/relationship-stats` cùng hồ sơ: dùng
  `relationship_with_me.following` cho trạng thái mình theo dõi họ,
  `followed_by` cho họ theo dõi mình. Giữ nguyên `is_friend` và
  `friend_request_status` của profile, không đảo toàn bộ trường quan hệ.
- Chờ xác nhận stats trước khi hiện hồ sơ/nút; stats lỗi hoặc thiếu boolean thì
  trang hồ sơ hiện lỗi và Thử lại, không suy đoán trạng thái từ response profile.
- Tái kiểm tra cả hai chiều của cặp QA: Sơn xem Nam phải là Theo dõi;
  Nam xem Sơn phải là Đang theo dõi theo baseline đã ghi nhận. Chỉ đọc và so sánh
  với toàn bộ following list; giữ pending Nam→Sơn. Không dùng cặp QA để thử ghi quan hệ.
- Trên tài khoản test được phép thay đổi: Theo dõi gọi POST, Đang theo dõi gọi DELETE;
  lỗi thao tác giữ nhãn cũ. Kéo làm mới/mở lại hồ sơ phải lấy stats mới.
- Hồi quy local: `flutter test --no-pub test/features/follow_direction_test.dart`.
  Đây là fake API/widget test, chưa phải native/live retest của QH-QA-017.
- Thay đổi FE này không sửa invariant của API: backend vẫn cần làm cho
  `/users/{id}.relationships` nhất quán với stats và following list.

## Chặn xuyên các màn FE

1. Mở bài/hồ sơ/chat của một người, gõ một đoạn tin nháp rồi quay về. Từ hồ sơ, chọn Chặn.
2. Quay lại bảng tin: bài viết và hoạt động của người đó biến mất, kể cả bản đã tải/cache.
   Tìm tên/mã của họ không có kết quả; họ cũng không còn trong bạn bè, lời mời hoặc theo dõi.
3. Mở lại hồ sơ, Giới thiệu hoặc bài viết từ đường dẫn/các màn đã mở trước đó: chỉ hiện
   nội dung không khả dụng, không có tên/ảnh/nội dung hay nút tương tác.
   Ảnh/video toàn màn hình của họ đang mở cũng phải ẩn và dừng phát.
4. Trên bài của người khác, bình luận của tài khoản bị chặn không lộ tác giả, chữ, ảnh,
   phản hồi hoặc nút Thích/Trả lời. Có thể giữ chỗ Bình luận không khả dụng để không đổi cấu trúc luồng.
5. Hội thoại của họ biến mất khỏi danh sách. Chat đang mở ẩn lịch sử, tên/ảnh và ô gửi;
   không gửi tin, typing hoặc read tiếp. Xem thêm [chat.md](chat.md).
6. Đóng rồi mở lại app preview: trạng thái chặn vẫn giữ. Chạy lại không cài lại/xóa dữ liệu ứng dụng.
7. Hồ sơ mình → menu ba chấm → Người đã chặn vẫn có tên/ảnh và nút Bỏ chặn để quản lý.
   Bỏ chặn xong xem lại/tìm lại được; bạn bè và theo dõi đã hủy không tự khôi phục.
8. API chặn lỗi: thông báo lỗi, giữ trạng thái cũ. Danh sách `/blocks` tải nhiều trang phải
   đồng bộ đủ; response cũ không được ghi đè lần chặn vừa thực hiện.

Preview đã mô phỏng quy tắc trên và lưu quan hệ trên thiết bị, không cần server riêng.
Đây là phần FE: bản thật đọc `/blocks`, gọi API hiện có và lọc giao diện/cache theo danh sách đó.
Quyền truy cập từ thiết bị/tài khoản đối phương vẫn do backend thật thực thi; chưa xác nhận bằng hai tài khoản thật.
Xóa ứng dụng/dữ liệu sẽ xóa phần lưu preview. Danh sách FE tách theo tài khoản và môi trường preview/server.

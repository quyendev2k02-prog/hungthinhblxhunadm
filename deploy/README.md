# Triển khai HTBLX lên AWS

HTBLX 1.3.22 dùng Node.js 24 LTS, SQLite và thư mục dữ liệu bền vững. Máy chủ Lightsail Linux 2 vCPU, 2 GB RAM, 60 GB SSD tại Singapore là cấu hình triển khai. AWS Amplify (main) hiện là mẫu React/Vite; không đưa dữ liệu nghiệp vụ vào repository công khai.

## Máy chủ

- Dùng bản phát hành HTBLX đã kiểm tra, chứa ứng dụng Node.js đã bổ sung kiểm tra Host, cookie Secure và mã khởi tạo Admin.
- Lưu gói phát hành và dữ liệu nhập riêng tư trong S3 với Block Public Access, không đẩy tệp Excel, SQLite, dữ liệu nhập nguồn, tệp đính kèm, mã khởi tạo, token hay mật khẩu vào Git.
- Máy chủ chạy Node.js trên 127.0.0.1:3000 dưới tài khoản hệ thống htblx; Nginx kết thúc HTTPS. Chỉ mở 80/443 cho web, SSH quản trị qua Lightsail.
- IP tĩnh cần gắn trước khi cấp chứng chỉ. Chứng chỉ IP ngắn hạn của Let's Encrypt dùng Certbot 5.4 trở lên; timer gia hạn định kỳ.
- Khi khởi tạo, truyền HTBLX_RELEASE_URL (URL tải tạm thời), HTBLX_PUBLIC_HOST (IP tĩnh) và HTBLX_SETUP_TOKEN (mã ngẫu nhiên) vào môi trường quản trị an toàn, rồi chạy script lightsail-bootstrap.sh với quyền quản trị. Không lưu các giá trị này trong Git.
- Xác minh HTTPS và /api/status trước khi nhập dữ liệu thật. Tạo tài khoản Admin bằng mã khởi tạo trên phiên HTTPS đã xác minh.

## Dữ liệu

SQLite và ảnh/video lưu trong /var/lib/htblx. Khi chuyển dữ liệu từ localhost, cần sao lưu đầy đủ, dừng máy chủ trong lúc khôi phục và kiểm tra số hồ sơ, học phí, KPI, tệp ảnh/video. Chỉ sao lưu dữ liệu vào nơi riêng tư của tài khoản AWS.

## Trạng thái

Script và hướng dẫn đã chuẩn bị; việc xác nhận vận hành qua HTTPS và liên kết cổng Amplify với ứng dụng HTBLX cần hoàn tất sau khi máy chủ khởi động thành công.

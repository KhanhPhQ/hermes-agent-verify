# Bảng kiểm 10 bước — "cài xong phải kiểm" (macOS / Linux)

Dùng sau khi cài Hermes Agent trên 1 máy macOS hoặc Linux. Mỗi bước có lệnh cụ thể và điều kiện PASS/FAIL rõ ràng. Không hứa hẹn gì thêm: bảng này chỉ xác nhận **cài đặt và kết nối** tại thời điểm kiểm, không bảo đảm mọi tác vụ tùy biến hay kênh chat sẽ chạy.

Ghi chú phạm vi: chỉ Hermes Agent. Windows không có WSL nằm ngoài phạm vi. Không cần cài thêm gói nào để chạy bảng kiểm này.

Quy ước: chạy các lệnh trong terminal của khách, bằng tài khoản sẽ dùng Hermes. PASS = điều kiện đúng hết; FAIL = sai một điều kiện, ghi lại đầu ra thật để người làm xem.

## Bảng kiểm

| # | Việc kiểm | Lệnh | PASS khi | FAIL khi / việc cần làm |
|---|---|---|---|---|
| 1 | Hệ điều hành và kiến trúc | `uname -s; uname -m` | Kết quả là `Darwin` (macOS) hoặc `Linux`, kèm kiến trúc `arm64` / `aarch64` / `x86_64` (`aarch64` là tên ARM 64-bit trên Linux, tương đương `arm64` của macOS) | Mọi giá trị khác (ví dụ `MINGW`, `MSYS`) → dừng, báo lại; Windows chỉ đạt khi chạy trong WSL. Riêng `armv7l` là ARM 32-bit → FAIL (báo lại, không coi là đạt) |
| 2 | python3 có sẵn | `command -v python3 && python3 --version` | In ra đường dẫn và một dòng `Python 3.x.y`, mã thoát 0 | Không in gì hoặc lỗi `command not found` → khách tự cài Python 3 rồi chạy lại bước này |
| 3 | node (không bắt buộc) | `command -v node && node --version` | Có node và in `v…` → ghi nhận; **không có node vẫn không chặn** | Không có node: ghi "không có (không bắt buộc)", tiếp tục |
| 4 | Hermes có trong PATH, đúng phiên bản | `command -v hermes; hermes --version; echo "rc=$?"` | Có đường dẫn; dòng đầu bắt đầu bằng `Hermes Agent v`; `rc=0`. Chạy lại trong shell mới `bash -lc 'command -v hermes'` vẫn ra đường dẫn | `rc` khác 0, không tìm thấy hermes, hoặc shell mới mất lệnh → thêm thư mục cài vào PATH (theo tài liệu chính thức) rồi kiểm lại |
| 5 | `hermes doctor` không lỗi chặn | `hermes doctor; echo "rc=$?"` | `rc=0`; không có dòng nào đánh dấu lỗi (✗ / ✖); dòng cảnh báo (⚠) được ghi lại nguyên văn | Có dòng ✗, hoặc `rc` khác 0 kèm lỗi → chụp đầu ra, xử lý theo mục lỗi; nếu chạy quá 30 giây thì dùng bước 10 (script có giới hạn 30 giây) |
| 6 | Thư mục cấu hình và tệp cấu hình | `test -d ~/.hermes && echo "dir=ok"; ls -l ~/.hermes/config.yaml 2>/dev/null; ls -d ~/.hermes/profiles/*/ 2>/dev/null` | `dir=ok`; thấy `config.yaml` (ở `~/.hermes/` hoặc trong thư mục profile đang dùng) | Không có `~/.hermes` → Hermes chưa chạy lần nào hoặc cài lỗi; mở `hermes` một lần rồi kiểm lại |
| 7 | Cấu hình đúng phiên bản, không khóa lỗi thời | `hermes doctor 2>&1 \| grep -Ei 'config version\|deprecated'` | Có dòng `Config version up to date` và `No deprecated config keys or env vars` | Thiếu một trong hai, hoặc báo `deprecated` → ghi đầu ra thật; không tự sửa `config.yaml` khi chưa sao lưu |
| 8 | Khóa provider đã đặt (CHỈ xem tên biến, KHÔNG in giá trị) | `{ sed -n 's/^[[:space:]]*\(export[[:space:]]*\)\{0,1\}\([A-Za-z_][A-Za-z0-9_]*\)=.*/\2/p' ~/.hermes/.env 2>/dev/null; sed -n 's/^[[:space:]]*\(export[[:space:]]*\)\{0,1\}\([A-Za-z_][A-Za-z0-9_]*\)=.*/\2/p' ~/.hermes/profiles/*/.env 2>/dev/null; } \| sort -u; printenv \| cut -d= -f1 \| grep -E '_API_KEY$\|_TOKEN$'` (quét cả `~/.hermes/.env` lẫn `~/.hermes/profiles/*/.env`; lệnh chỉ in tên biến, không in giá trị; lưu ý: `hermes_check.sh` chỉ tự đọc `~/.hermes/.env`, còn bước tay này quét thêm profile) | Thấy tên biến của provider khách chọn (ví dụ `OPENROUTER_API_KEY`, `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`) trong danh sách | Không thấy tên biến nào của provider đã chọn → khách tự dán khóa vào `~/.hermes/.env` (hoặc `~/.hermes/profiles/<profile>/.env` nếu bản cài dùng profile riêng), không gửi khóa qua chat, không chụp màn hình ô nhập; kiểm lại bước này. Không bao giờ in giá trị khóa |
| 9 | Hermes nhận đúng provider và model | `hermes status` | Dòng `Model:` và `Provider:` đúng lựa chọn của khách (ví dụ provider Nous Portal); không báo lỗi xác thực | Sai provider/model hoặc báo chưa đăng nhập → khách tự đăng nhập lại provider, chạy lại `hermes status` |
| 10 | Chạy thật một tác vụ + xuất JSON hợp lệ | `hermes chat -q "Reply with exactly this line and nothing else: SMOKE TEST PASSED"` rồi `bash hermes_check.sh --json > check.json && python3 -m json.tool check.json > /dev/null && echo "json=ok"` | Chat in ra đúng dòng `SMOKE TEST PASSED`, mã thoát 0; script in `json=ok`, mã thoát 0 | Chat lỗi/timeout/không in đúng dòng → ghi nguyên văn đầu ra và lỗi, không coi là đạt; JSON không hợp lệ → chạy lại `bash hermes_check.sh` (chế độ người đọc) và ghi chú |

## Sau 10 bước

- [ ] Chạy lại bước 4 và bước 10 trong một cửa sổ terminal **mới** — đạt cả hai mới coi là "khách tự làm lại được".
- [ ] Ghi lại đầu ra thật của bước 5, 9, 10 vào biên bản.
- [ ] Trước khi gửi biên bản/ảnh chụp: quét chuỗi bí mật, ví dụ
      `grep -Ein 'sk-[A-Za-z0-9]|gh[pousr]_[A-Za-z0-9]{10,}|Bearer [A-Za-z0-9]|api_key=[A-Za-z0-9]|secret=[A-Za-z0-9]' <file>` — phải 0 dòng khớp.
- [ ] Che tên người dùng máy, đường dẫn nhà, email, hostname, tên thư mục riêng trong đầu ra trước khi đính vào biên bản.

## Không nằm trong bảng kiểm này

Phí model/API (khách trả cho provider), hosting, tích hợp kênh chat (Telegram, Slack, WhatsApp, Discord), tool tùy biến và tài khoản bên thứ ba, bảo trì dài hạn, Windows không có WSL. Bảng kiểm không chứng minh chất lượng câu trả lời của model hay tính đúng của dữ liệu khách đưa vào.

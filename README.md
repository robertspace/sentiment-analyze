# Sentiment Analyze — chấm CSAT tiếng Việt

Model chấm mức hài lòng (CSAT 1–5) của **tin nhắn khách hàng mới nhất**, có đọc kèm ngữ cảnh hội thoại (tối đa 20 tin gần nhất). Chạy hoàn toàn local trên CPU, phục vụ qua API FastAPI ở cổng `8100`.

| Điểm | Ý nghĩa | `overall` |
| --- | --- | --- |
| 1 | Rất không hài lòng | `negative` |
| 2 | Không hài lòng | `negative` |
| 3 | Bình thường | `neutral` |
| 4 | Hài lòng | `positive` |
| 5 | Rất hài lòng | `positive` |

## Yêu cầu

- Python 3.10 – 3.12
- [Git LFS](https://git-lfs.com) (model nằm trong `model.zip`, ~363 MB, lưu bằng LFS)
- ~1,5 GB ổ đĩa (model + thư viện), ~700 MB RAM khi chạy
- Không cần GPU

## Cài đặt và chạy (từng bước)

### 1. Clone repo kèm model

```bash
git lfs install
git clone https://github.com/robertspace/sentiment-analyze.git
cd sentiment-analyze
```

Kiểm tra `model.zip` đã tải đủ (~363 MB). Nếu file chỉ vài trăm byte là mới có con trỏ LFS, chạy:

```bash
git lfs pull
```

### 2. Chạy server

Lần chạy đầu script tự tạo `venv/`, cài thư viện và giải nén `model.zip` vào `model/` (mất vài phút). Các lần sau chỉ khởi động server.

**Windows** (cmd hoặc PowerShell):

```powershell
.\start.bat
```

(Trong cmd gõ `start.bat`, hoặc nhấp đúp file trong Explorer.)

**macOS / Linux:**

```bash
sh start.sh
```

Thấy dòng `Uvicorn running on http://0.0.0.0:8100` là xong. Model nạp mất vài giây.

<details>
<summary>Cài thủ công (không dùng script)</summary>

```bash
python -m venv venv
# Windows: venv\Scripts\activate   |   macOS/Linux: source venv/bin/activate
pip install torch --index-url https://download.pytorch.org/whl/cpu
pip install -r requirements.txt
python -c "import zipfile; zipfile.ZipFile('model.zip').extractall('model')"
uvicorn server:app --host 0.0.0.0 --port 8100
```

</details>

### 3. Gọi thử

Kiểm tra sức khỏe:

```bash
curl http://localhost:8100/health
```

Chấm một hội thoại — **PowerShell:**

```powershell
$body = @{ conversation = @(
  @{ role = "customer"; content = "Hàng giao chưa shop" },
  @{ role = "agent";    content = "Dạ shop kiểm tra giúp mình nhé" },
  @{ role = "customer"; content = "3 ngày rồi chưa thấy gì, chán thật" }
) } | ConvertTo-Json -Depth 3
Invoke-RestMethod http://localhost:8100/analyze -Method Post -ContentType "application/json; charset=utf-8" -Body ([Text.Encoding]::UTF8.GetBytes($body))
```

**macOS / Linux:**

```bash
curl -s http://localhost:8100/analyze -H "Content-Type: application/json" -d '{
  "conversation": [
    {"role": "customer", "content": "Hàng giao chưa shop"},
    {"role": "agent", "content": "Dạ shop kiểm tra giúp mình nhé"},
    {"role": "customer", "content": "3 ngày rồi chưa thấy gì, chán thật"}
  ]
}'
```

Hoặc mở http://localhost:8100/docs để thử ngay trên trình duyệt (Swagger UI).

## API

### `POST /analyze`

Gửi hội thoại theo thứ tự thời gian, chỉ hai vai `customer` / `agent`, kết thúc bằng tin khách cần chấm. Quá 20 tin thì các tin cũ bị bỏ; tin `agent` nằm sau tin khách cuối cùng cũng bị bỏ.

Tin không phải chữ gửi dưới dạng các nhãn model đã học: `[IMAGE DESCRIPTION UNAVAILABLE]`, `[STICKER DESCRIPTION UNAVAILABLE]`, `[AUDIO TRANSCRIPT UNAVAILABLE]`, `[FILE TEXT UNAVAILABLE]`, `[PRODUCT CARD]`, hoặc `[IMAGE DESCRIPTION]` kèm mô tả ảnh nếu có.

Có thể gửi `messages` (danh sách tin của riêng khách, cũ → mới) thay cho `conversation`; khi đó tin cuối được chấm mà không có ngữ cảnh nhân viên.

**Response:**

```json
{
  "messages": [{"text": "3 ngày rồi chưa thấy gì, chán thật", "label": "negative", "score": 0.91, "weight": 1}],
  "overall": "negative",
  "satisfaction": 2,
  "weighted_score": -0.44,
  "latency_ms": 38
}
```

| Trường | Ý nghĩa |
| --- | --- |
| `satisfaction` | Điểm CSAT 1–5 của tin khách mới nhất |
| `overall` | `negative` (1–2), `neutral` (3), `positive` (4–5) |
| `weighted_score` | Kỳ vọng điểm quy về −1…1 (3 → 0) |
| `messages` | Tin được chấm: `label` = `overall`, `score` = xác suất của điểm được chọn |

### `GET /health`

Trả `status`, `model`, `model_loaded`, `test_latency_ms`.

## Cấu trúc repo

| File | Vai trò |
| --- | --- |
| `server.py` | API FastAPI: nạp model, mã hóa hội thoại theo đúng hợp đồng lúc train (384 token, tin cần chấm đặt trước) |
| `model.zip` | Checkpoint `save_pretrained` (config, safetensors, tokenizer), lưu bằng Git LFS |
| `start.bat` / `start.sh` | Cài lần đầu + chạy server local |
| `load-test.sh` | Bắn 100 request (10 luồng) vào server đang chạy để đo tốc độ |
| `install.sh` / `uninstall.sh` | Tuỳ chọn: cài thành service nền (launchd trên macOS, systemd trên Linux) |

## Phát triển tiếp

- Đổi model: thay `model.zip` bằng checkpoint mới cùng định dạng (5 nhãn), xoá thư mục `model/` rồi chạy lại `start`. Server từ chối khởi động nếu checkpoint không phải 5 nhãn.
- Sửa cách ghép ngữ cảnh: xem `encode_conversation()` trong `server.py`. Mọi thay đổi ở đây phải khớp với cách dữ liệu được ghép lúc train.
- Đổi cổng: `APP_PORT=8200 sh start.sh` (macOS/Linux) hoặc sửa `APP_PORT` trong `start.bat`.

## Xử lý sự cố

| Triệu chứng | Cách xử lý |
| --- | --- |
| `model.zip is a Git LFS pointer` / giải nén lỗi | `git lfs install && git lfs pull` |
| `not a five-score CSAT checkpoint` | `model/` đang chứa model khác: xoá `model/`, kiểm tra lại `model.zip` |
| Cổng 8100 bị chiếm | Windows: `netstat -ano \| findstr :8100` · macOS/Linux: `lsof -i :8100` |
| Cài lại từ đầu | Xoá `venv/` và `model/` rồi chạy lại `start` |

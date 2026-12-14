# Sentiment Analyze

Model đánh giá mức hài lòng của khách hàng (CSAT 1–5) qua tin nhắn mới nhất, có đọc ngữ cảnh hội thoại.

| Điểm | 1 | 2 | 3 | 4 | 5 |
| --- | --- | --- | --- | --- | --- |
| Ý nghĩa | Rất không hài lòng | Không hài lòng | Bình thường | Hài lòng | Rất hài lòng |

## Chạy

Cần Python 3.10–3.12 và [Git LFS](https://git-lfs.com).

```bash
git lfs install
git clone https://github.com/robertspace/sentiment-analyze.git
cd sentiment-analyze
.\start.bat      # Windows
sh start.sh      # macOS / Linux
```

Lần đầu script tự cài thư viện và giải nén model. Server chạy ở http://localhost:8100, thử trực tiếp tại `/docs`.

## API

`POST /analyze`

```json
{
  "conversation": [
    {"role": "customer", "content": "Hàng giao chưa shop"},
    {"role": "agent", "content": "Dạ shop kiểm tra giúp mình nhé"},
    {"role": "customer", "content": "3 ngày rồi chưa thấy gì, chán thật"}
  ]
}
```

```json
{ "satisfaction": 2, "overall": "negative", "weighted_score": -0.44, "latency_ms": 38 }
```

Tin cuối của khách được chấm, tối đa 20 tin gần nhất làm ngữ cảnh. `GET /health` kiểm tra trạng thái.

# Sentiment Analyze

Customer satisfaction (CSAT) model for Vietnamese conversations. It scores the customer's latest message on a 1–5 scale, reading the surrounding conversation for context.

| Score | 1 | 2 | 3 | 4 | 5 |
| --- | --- | --- | --- | --- | --- |
| Meaning | Very dissatisfied | Dissatisfied | Neutral | Satisfied | Very satisfied |

## Run

Requires Python 3.10–3.12 and [Git LFS](https://git-lfs.com).

```bash
git lfs install
git clone https://github.com/robertspace/sentiment-analyze.git
cd sentiment-analyze
.\start.bat      # Windows
sh start.sh      # macOS / Linux
```

The first run installs dependencies and unpacks the model. The server listens on http://localhost:8100; try it interactively at `/docs`.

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

The last customer message is scored, with up to 20 recent messages as context. `GET /health` reports status.

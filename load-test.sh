#!/bin/bash
# Load test: 100 concurrent requests (10 parallel workers)

URL="http://localhost:8100/analyze"
TOTAL=100
CONCURRENCY=10
RESULTS_DIR=$(mktemp -d)
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Write payloads to temp files
cat > "$RESULTS_DIR/p1.json" << 'EOF'
{"conversation": [{"role": "customer", "content": "Cho tôi hỏi về đơn hàng #1234"}, {"role": "agent", "content": "Dạ chào anh, em kiểm tra ngay ạ"}, {"role": "customer", "content": "Sao giao chậm quá vậy?"}, {"role": "agent", "content": "Dạ em xin lỗi, do kho hết hàng nên delay ạ"}, {"role": "customer", "content": "Ok cảm ơn, lần sau nhanh hơn nhé"}]}
EOF
cat > "$RESULTS_DIR/p2.json" << 'EOF'
{"conversation": [{"role": "customer", "content": "Sản phẩm này có bảo hành không?"}, {"role": "agent", "content": "Dạ có bảo hành 12 tháng ạ"}, {"role": "customer", "content": "Tốt quá, tôi đặt 2 cái nhé"}, {"role": "agent", "content": "Dạ em đặt giúp anh ngay"}, {"role": "customer", "content": "Giao hàng nhanh ghê, chất lượng rất tốt"}]}
EOF
cat > "$RESULTS_DIR/p3.json" << 'EOF'
{"conversation": [{"role": "customer", "content": "Tôi muốn đổi trả sản phẩm"}, {"role": "agent", "content": "Dạ anh cho em xin lý do đổi trả ạ"}, {"role": "customer", "content": "Hàng bị lỗi, không dùng được"}, {"role": "agent", "content": "Em xin lỗi anh, em xử lý đổi mới ngay ạ"}, {"role": "customer", "content": "Đã nhận hàng mới, ok rồi"}]}
EOF
cat > "$RESULTS_DIR/p4.json" << 'EOF'
{"conversation": [{"role": "customer", "content": "Giá sản phẩm này sao đắt quá?"}, {"role": "agent", "content": "Dạ hiện đang có chương trình giảm 20% ạ"}, {"role": "customer", "content": "Vẫn đắt hơn bên khác"}, {"role": "agent", "content": "Dạ bên em bảo hành 2 năm và freeship ạ"}, {"role": "customer", "content": "Thôi không mua đâu"}]}
EOF
cat > "$RESULTS_DIR/p5.json" << 'EOF'
{"conversation": [{"role": "customer", "content": "Có hỗ trợ cài đặt không?"}, {"role": "agent", "content": "Dạ có ạ, team kỹ thuật sẽ hỗ trợ remote"}, {"role": "customer", "content": "Ok cho tôi lịch hẹn"}, {"role": "agent", "content": "Dạ 2h chiều mai được không ạ?"}, {"role": "customer", "content": "Được, cảm ơn bạn nhiều"}]}
EOF

# Worker script
cat > "$RESULTS_DIR/worker.sh" << 'WORKER'
#!/bin/bash
id=$1; url=$2; dir=$3
pfile="$dir/p$(( (RANDOM % 5) + 1 )).json"
start=$(python3 -c 'import time; print(int(time.time()*1000))')
resp=$(curl -s -w "\n%{http_code}" -X POST "$url" \
  -H "Content-Type: application/json" -d @"$pfile" --max-time 10)
code=$(echo "$resp" | tail -1)
body=$(echo "$resp" | sed '$d')
end=$(python3 -c 'import time; print(int(time.time()*1000))')
overall=$(echo "$body" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['overall'],d['satisfaction'])" 2>/dev/null || echo "- -")
echo "$code $((end - start)) $overall" > "$dir/r_$id.txt"
WORKER
chmod +x "$RESULTS_DIR/worker.sh"

echo "=== Load Test: $TOTAL requests, $CONCURRENCY concurrent ==="
echo "Start: $(date)"
echo ""

START_TOTAL=$(python3 -c 'import time; print(int(time.time()*1000))')

# Fire all requests with concurrency limit
seq 1 $TOTAL | xargs -P $CONCURRENCY -I {} bash "$RESULTS_DIR/worker.sh" {} "$URL" "$RESULTS_DIR"

END_TOTAL=$(python3 -c 'import time; print(int(time.time()*1000))')
WALL_TIME=$((END_TOTAL - START_TOTAL))

# Aggregate results
SUCCESS=0; FAIL=0; TOTAL_MS=0; MAX_MS=0; MIN_MS=999999
POS=0; NEG=0; NEU=0

for f in "$RESULTS_DIR"/r_*.txt; do
  read -r code latency overall csat < "$f"
  [ "$code" = "200" ] && SUCCESS=$((SUCCESS + 1)) || FAIL=$((FAIL + 1))
  TOTAL_MS=$((TOTAL_MS + latency))
  [ "$latency" -gt "$MAX_MS" ] && MAX_MS=$latency
  [ "$latency" -lt "$MIN_MS" ] && MIN_MS=$latency
  case "$overall" in
    positive) POS=$((POS + 1)) ;;
    negative) NEG=$((NEG + 1)) ;;
    neutral)  NEU=$((NEU + 1)) ;;
  esac
done

AVG_MS=$((TOTAL_MS / TOTAL))
RPS=$(python3 -c "print(round($TOTAL / ($WALL_TIME / 1000), 1))")

echo "=== Results ==="
echo "Total:       $TOTAL"
echo "Concurrency: $CONCURRENCY"
echo "Success:     $SUCCESS"
echo "Failed:      $FAIL"
echo ""
echo "Sentiment:   POS=$POS  NEU=$NEU  NEG=$NEG"
echo ""
echo "Latency:"
echo "  Avg:       ${AVG_MS}ms"
echo "  Min:       ${MIN_MS}ms"
echo "  Max:       ${MAX_MS}ms"
echo "  Wall time: ${WALL_TIME}ms"
echo "  Throughput: ${RPS} req/s"
echo ""
echo "End:         $(date)"

rm -rf "$RESULTS_DIR"

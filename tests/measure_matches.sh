#!/usr/bin/env bash
# Dùng: tests/measure_matches.sh [số trận] [số gốc đầu] [số tiến trình, 1 đến 10] [watch]
# Người chơi giả đánh nhiều trận song song rồi in số liệu gộp. Mỗi lô vài trận mỗi tiến trình.
# Thêm `watch` để chiếu đất sụt từng khung hình như lúc chơi. Có lô hỏng thì thoát với mã 1.
cd "$(dirname "$0")/.." || exit 1
godot="${GODOT:-$HOME/apps/godot/Godot_v4.8-stable_linux.x86_64}"
matches="${1:-200}"
first="${2:-1}"
running="${3:-10}"
max_running=10
# Số trận mỗi tiến trình trong một lô, để một lô dưới một phút.
each=5

if [[ ! $running =~ ^[0-9]{1,6}$ ]] || ((10#$running < 1)); then
	echo "Số tiến trình phải từ 1 đến $max_running, không nhận '$running'" >&2
	exit 2
fi
running=$((10#$running))
if ((running > max_running)); then
	echo "Chỉ chạy tối đa $max_running tiến trình" >&2
	running=$max_running
fi

out="$(mktemp -d)" || exit 1
trap 'rm -rf "$out"' EXIT
# Bị ngắt giữa chừng: chỉ dừng các tiến trình do chính lệnh này mở (timeout chuyển tín hiệu cho Godot).
stop() {
	trap '' INT TERM
	local running
	running="$(jobs -p)"
	[[ -n $running ]] && kill -TERM $running 2>/dev/null
	wait
	exit "$1"
}
trap 'stop 130' INT
trap 'stop 143' TERM

# Luôn chạy nền rồi wait, để tín hiệu ngắt được xử lý ngay và timeout là tiến trình con trực tiếp.
engine=(timeout -k 5 100 "$godot" --headless --path .)
script=(--script res://tests/measure_matches.gd --)

done_count=0
failed=0
while ((done_count < matches)); do
	declare -A size_of=() start_of=()
	for ((i = 0; i < running && done_count < matches; i++)); do
		count=$((matches - done_count < each ? matches - done_count : each))
		"${engine[@]}" --log-file "$out/engine.$done_count" "${script[@]}" \
			play $((first + done_count)) "$count" ${4:+watch} >"$out/$done_count.jsonl" 2>"$out/$done_count.err" &
		size_of[$!]=$count
		start_of[$!]=$done_count
		((done_count += count))
	done
	for pid in "${!size_of[@]}"; do
		wait "$pid"
		code=$?
		played="$(grep -c '^{' "$out/${start_of[$pid]}.jsonl")"
		if ((code != 0 || played != size_of[$pid])); then
			echo "HỎNG: lô từ số gốc $((first + start_of[$pid])), mã $code, xong $played/${size_of[$pid]} trận" >&2
			((failed += 1))
		fi
	done
	echo "Xong $done_count/$matches trận, $SECONDS giây" >&2
done
cat "$out"/*.err >&2
[[ -n ${KEEP-} ]] && cp "$out"/*.jsonl "$KEEP"

"${engine[@]}" --log-file "$out/engine.sum" "${script[@]}" sum "$out" >"$out/sum.log" 2>&1 &
wait $!
sum_code=$?
grep -v '^Godot Engine\|^$' "$out/sum.log"
if ((failed > 0)); then
	echo "$failed lô hỏng, số liệu ở trên thiếu trận" >&2
fi
((failed == 0 && sum_code == 0))

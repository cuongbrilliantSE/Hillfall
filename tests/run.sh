#!/usr/bin/env bash
# Dùng: tests/run.sh [tên]   ví dụ: tests/run.sh ballistics
# Nạp dự án một lần, rồi mỗi file kiểm thử (hoặc mỗi phần của file) chạy trong một tiến trình riêng.
cd "$(dirname "$0")/.." || exit 1
godot="${GODOT:-$HOME/apps/godot/Godot_v4.8-stable_linux.x86_64}"
max_running=6
errors='SCRIPT ERROR|Parse Error|^ERROR:'
summary_line='^PASS [0-9]+, FAIL [0-9]+$'

# File chạy lâu được chia phần, mỗi phần một tiến trình; "file:số phần", lâu nhất đứng trước.
slow=(test_villagers.gd:8 test_full_match.gd:2 test_shot.gd:4 test_main.gd:5 test_play.gd:4 test_settler.gd:2 test_props.gd:3 test_crew.gd:4)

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

# Chạy nền rồi wait, để tín hiệu ngắt được xử lý ngay.
timeout -k 5 60 "$godot" --headless --path . --import >"$out/import.log" 2>&1 &
wait $!
import_code=$?
import_log="$(cat "$out/import.log")"
if ((import_code != 0)); then
	tail -20 <<<"$import_log"
	echo "TRƯỢT: bước import lỗi hoặc quá giờ (mã $import_code)"
	exit 1
fi

files=()
for path in tests/test_*.gd; do
	name="${path##*/}"
	[[ -f $path && $name == *"${1-}"* ]] && files+=("$name")
done
if ((${#files[@]} == 0)); then
	echo "Không tìm thấy kiểm thử nào"
	echo "PASS 0, FAIL 1"
	exit 1
fi

declare -A parts
for name in "${files[@]}"; do
	parts[$name]=1
done
queue=()
for entry in "${slow[@]}"; do
	name="${entry%:*}"
	[[ -n ${parts[$name]-} ]] && parts[$name]="${entry#*:}" && queue+=("$name")
done
# Các file còn lại: file lớn thường chạy lâu hơn nên cho chạy trước.
while read -r name; do
	((parts[$name] == 1)) && queue+=("$name")
done < <(cd tests && ls -S "${files[@]}")

declare -A task_of
# Đợi một tiến trình bất kỳ xong và ghi lại mã thoát của nó.
reap() {
	local pid code
	wait -n -p pid 2>/dev/null
	code=$?
	echo "$code" >"$out/${task_of[$pid]}.code"
}

running=0
for name in "${queue[@]}"; do
	for ((part = 1; part <= parts[$name]; part++)); do
		if ((running >= max_running)); then
			reap
			((running -= 1))
		fi
		# Mỗi tiến trình ghi nhật ký riêng, không tranh nhau file trong user://.
		timeout -k 5 60 "$godot" --headless --path . --log-file "$out/$name.$part.engine" \
			--script res://tests/run_tests.gd -- "$name" "$part/${parts[$name]}" >"$out/$name.$part.log" 2>&1 &
		task_of[$!]="$name.$part"
		((running += 1))
	done
done
while ((running > 0)); do
	reap
	((running -= 1))
done

# In gộp từng file theo thứ tự tên để kết quả không xen nhau.
passed=0
failed=0
for name in "${files[@]}"; do
	shown=""
	for ((part = 1; part <= parts[$name]; part++)); do
		log="$(cat "$out/$name.$part.log")"
		code="$(cat "$out/$name.$part.code")"
		summary="$(grep -E "$summary_line" <<<"$log" | tail -1)"
		file_passed=0
		file_failed=0
		if [[ -n $summary ]]; then
			read -r _ file_passed _ file_failed <<<"${summary//,/}"
		fi
		reason=""
		if ((code == 124 || code == 137)); then
			reason="quá giờ (mã $code)"
		elif [[ -z $summary ]]; then
			reason="tiến trình dừng giữa chừng (mã $code)"
		elif grep -qE "$errors" <<<"$log"; then
			reason="có lỗi script hoặc lỗi engine"
		elif ((code != 0 && file_failed == 0)); then
			reason="thoát với mã $code"
		fi
		# Lỗi nằm ngoài các hàm kiểm thử cũng phải hiện trong dòng tổng.
		if [[ -n $reason ]] && ((file_failed == 0)); then
			file_failed=1
		fi
		((passed += file_passed, failed += file_failed))
		rest="$(grep -vE "^Godot Engine v|$summary_line|^$" <<<"$log")"
		if [[ -n $rest || -n $reason ]]; then
			[[ -z $shown ]] && echo "== $name" && shown=1
			[[ -n $rest ]] && echo "$rest"
			[[ -n $reason ]] && echo "TRƯỢT $name: $reason"
		fi
	done
done

if grep -qE "$errors" <<<"$import_log"; then
	grep -E -A2 "$errors" <<<"$import_log" | head -20
	echo "TRƯỢT: bước import có lỗi script hoặc lỗi engine"
	((failed += 1))
fi
echo "PASS $passed, FAIL $failed"
((failed == 0))

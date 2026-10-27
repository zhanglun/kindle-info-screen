#!/bin/zsh
# 跑一轮基准: 对 pages/*.html 用指定引擎逐张截图, 记录单张耗时与进程树内存峰值。
# 用法: bench.sh <chrome|servo|webview> [引擎可执行文件路径]
# 输出: out/<engine>/ 下每页 PNG + report.tsv (模板名 \t 秒 \t 峰值footprintMB \t 状态)
set -e
cd "$(dirname "$0")"
ENGINE="$1"
BIN="$2"
DIR="out/$ENGINE"
mkdir -p "$DIR"
[ -d pages ] || { echo "先跑 ./make_pages.sh"; exit 1; }
PAGE_ABS="$(pwd)/pages"
OUT_ABS="$(pwd)/$DIR"

# 把一次截图作为独立命令启动(前台), 由调用方后台化;
# 用 ( exec ... ) 保证 $! 就是引擎进程本身, memwatch 才能跟对进程树。
launch_shot() {  # $1=in.html $2=out.png
  local in_html="$1" out_png="$2"
  case "$ENGINE" in
    chrome)
      exec "${BIN:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}" \
        --headless=new --disable-gpu --hide-scrollbars \
        --force-device-scale-factor=1 --default-background-color=FFFFFFFF \
        --virtual-time-budget=4000 --user-data-dir="$OUT_ABS/.profile" \
        --window-size=1072,1448 --screenshot="$out_png" \
        "file://$in_html" > /dev/null 2>&1
      ;;
    webview)
      exec "$OUT_ABS/.webview_shot" "$in_html" "$out_png" 1072 1448 15 > /dev/null 2>&1
      ;;
    servo)
      exec "$BIN" -z --window-size=1072x1448 -o "$out_png" \
        "file://$in_html" > /dev/null 2>&1
      ;;
  esac
}

TOTAL_T0=$(python3 -c 'import time;print(time.time())')
printf 'template\tseconds\tpeak_footprint_mb\tstatus\n' > "$DIR/report.tsv"
for page in pages/*.html; do
  name=$(basename "$page" .html)
  png="$OUT_ABS/$name.png"
  rm -f "$png"
  T0=$(python3 -c 'import time;print(time.time())')
  launch_shot "$PAGE_ABS/$name.html" "$png" &
  SHOT_PID=$!
  if [ "$ENGINE" = "servo" ]; then
    # servo 截图后不退出: PNG 尺寸连续两次稳定即认为写完, 停表后杀进程
    zsh memwatch.sh "$SHOT_PID" > "$OUT_ABS/.mw" &
    MW_PID=$!
    LAST=-1
    while true; do
      sleep 0.15
      [ -f "$png" ] || continue
      SIZE=$(stat -f%z "$png")
      if [ "$SIZE" = "$LAST" ] && [ "$SIZE" -gt 1000 ]; then break; fi
      LAST=$SIZE
    done
    T1=$(python3 -c 'import time;print(time.time())')
    kill "$SHOT_PID" 2>/dev/null
    wait "$SHOT_PID" 2>/dev/null || true
    wait "$MW_PID" 2>/dev/null || true
    MEM=$(cat "$OUT_ABS/.mw")
  else
    MEM=$(zsh memwatch.sh "$SHOT_PID")
    if ! wait "$SHOT_PID"; then
      printf '%s\t-\t-\tFAIL\n' "$name" >> "$DIR/report.tsv"
      continue
    fi
    T1=$(python3 -c 'import time;print(time.time())')
  fi
  SEC=$(python3 -c "print(f'{$T1-$T0:.2f}')")
  # vmmap 偶尔返回小数(M 前), 去掉小数部分再取值
  FP=$(echo "$MEM" | sed 's/.*PEAK_FOOTPRINT_MB=\([0-9]*\).*/\1/')
  STATUS="ok"; [ -s "$png" ] || STATUS="NO_PNG"
  printf '%s\t%s\t%s\t%s\n' "$name" "$SEC" "$FP" "$STATUS" >> "$DIR/report.tsv"
done
TOTAL_T1=$(python3 -c 'import time;print(time.time())')
echo "=== $ENGINE 总耗时 $(python3 -c "print(f'{$TOTAL_T1-$TOTAL_T0:.1f}')") 秒 ==="
column -t -s$'\t' "$DIR/report.tsv"

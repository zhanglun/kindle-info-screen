#!/bin/zsh
# 对某个进程树做内存峰值采样, 进程退出后输出结果。
# 用法: memwatch.sh <root_pid>
# 输出: PEAK_FOOTPRINT_MB=峰值(去重真实占用)  PEAK_RSS_MB=峰值(RSS 口径, 共享库重复计)  SAMPLES=次数
ROOT="$1"
[ -z "$ROOT" ] && { echo "用法: memwatch.sh <root_pid>"; exit 2; }

collect_tree() {
  local c="$1"
  for i in 1 2 3 4 5 6; do
    local new=$(ps -axo pid,ppid | awk -v c="$c" \
      'BEGIN{split(c,a," "); for(i in a) want[a[i]]=1} want[$2]{print $1}' | tr '\n' ' ')
    [[ -z "$new" ]] && break
    c="$c $new"
  done
  echo $c | tr ' ' '\n' | sort -u | tr '\n' ' '
}

PEAK_FP=0; PEAK_RSS=0; N=0
while kill -0 "$ROOT" 2>/dev/null; do
  PIDS=$(collect_tree "$ROOT")
  SUM_FP=0; SUM_RSS=0
  for pid in ${=PIDS}; do
    # vmmap: 去重后的真实物理占用(慢但准); vmmap 偶尔输出小数, 截断后取整
    FP=$(vmmap --summary "$pid" 2>/dev/null | awk '/Physical footprint:/{print $3; exit}')
    case "$FP" in
      *.*M) SUM_FP=$((SUM_FP + ${FP%%.*} + 1));;
      *M) SUM_FP=$((SUM_FP + ${FP%M}));; *G) SUM_FP=$((SUM_FP + ${FP%G} * 1024));;
      *K) SUM_FP=$((SUM_FP + ${FP%K} / 1024));;
    esac
    # ps RSS: 采样便宜, 密集记录
    R=$(ps -o rss= -p "$pid" 2>/dev/null | tr -d ' ')
    [[ -n "$R" ]] && SUM_RSS=$((SUM_RSS + R / 1024))
  done
  (( SUM_FP > PEAK_FP )) && PEAK_FP=$SUM_FP
  (( SUM_RSS > PEAK_RSS )) && PEAK_RSS=$SUM_RSS
  ((N++))
  sleep 0.25
done
echo "PEAK_FOOTPRINT_MB=$PEAK_FP PEAK_RSS_MB=$PEAK_RSS SAMPLES=$N"

#!/bin/zsh
# 从现有 rendered.html 提取注入数据(DATA JSON + 朝向), 为 resources 下每套模板
# 生成 pages/<name>.html, 作为三种渲染引擎的共同输入。
# 用法: ./make_pages.sh [已有 rendered.html 路径]
set -e
cd "$(dirname "$0")"

SRC="${1:-/Users/zhanglun/Documents/mine/kindle-info-screen/dashboard/out/rendered.html}"
TPL_DIR="/Users/zhanglun/Documents/mine/kindle-info-screen/dashboard-rs/resources"
mkdir -p pages

[ -f "$SRC" ] || { echo "找不到源 rendered.html: $SRC"; exit 1; }

# JSON 在 rendered.html 里是单行: const DATA = {...};
DATA=$(grep -m1 'DATA *=' "$SRC" | sed 's/.*DATA *= *//' | sed 's/;[[:space:]]*$//')
# 旧版管线留下的 rendered.html 可能未替换朝向占位符, 本轮统一测竖版
ORI=$(grep -o 'data-orientation="[^"]*"' "$SRC" | head -1 | sed 's/.*="//; s/"$//')
[[ "$ORI" == "portrait" || "$ORI" == "landscape" ]] || ORI="portrait"
[ -n "$DATA" ] || { echo "提取 DATA 失败"; exit 1; }
echo "数据大小: ${#DATA} 字节, 朝向: $ORI"

for tpl in "$TPL_DIR"/template*.html; do
  name=$(basename "$tpl" .html)
  python3 - "$tpl" "pages/$name.html" "$DATA" "$ORI" <<'PY'
import sys
tpl, out, data, ori = sys.argv[1:5]
html = open(tpl, encoding="utf-8").read()
if "/*__DATA__*/null" not in html:
    print(f"  跳过(无注入点): {tpl}")
    sys.exit(0)
html = html.replace("/*__DATA__*/null", data)
html = html.replace("/*__ORIENTATION__*/portrait", ori)
open(out, "w", encoding="utf-8").write(html)
print(f"  生成 pages/{out.split('/')[-1]}")
PY
done
echo "--- pages/ 共 $(ls pages | wc -l | tr -d ' ') 个文件"

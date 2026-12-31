#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["fastmcp", "aiohttp"]
# ///
"""homehub — 全屋设备控制台(音箱 / Kodi 电视 / Kindle 墨水屏)

  uv run --script server.py     # http://192.168.1.4:8900 (手机同 WiFi 可开)

- 音箱:复用 xiaomiyinxiang/say.py(云端 MiNA + 本地合成)
- Kodi :代理 kodi_remote.py(8123)的 /api/*,逻辑单一事实源
- Kindle:代理 dashboard-rs(8787)的 /api/status 与 /api/refresh
"""
import asyncio
import json
import sys
import threading
import time
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

BASE = Path(__file__).resolve().parent
REPO = BASE.parent
PORT = 8900
KODI = "http://127.0.0.1:8123"
KINDLE = "http://127.0.0.1:8787"

# --- 音箱(复用已验证的 say.py / mcp_server) ---
sys.path.insert(0, str(REPO / "xiaomiyinxiang"))
sys.path.insert(0, str(REPO / "xiaomiyinxiang" / "xiaomi-home-mcp"))
try:
    import say as speaker  # noqa: E402
    import mcp_server as mi  # noqa: E402
    SPEAKER_OK = True
except Exception as e:
    SPEAKER_OK = False
    SPEAKER_ERR = str(e)[:200]

SPEAKER_DID = "6c24885b-742f-4251-aeb0-f4ad6b234600"

# 播报历史(本地持久化,不入库)与常用语预设
HISTORY_FILE = BASE / "history.json"
PRESETS_FILE = BASE / "presets.json"
DEFAULT_PRESETS = ["张子由,快吃饭", "张子由,快写作业", "张子由,快睡觉",
                   "张子由,快准备出门", "时间到了,该关电视了"]


def load_json(path, default):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return default


def record_say(text: str):
    items = load_json(HISTORY_FILE, [])
    items.insert(0, {"text": text, "ts": int(time.time())})
    HISTORY_FILE.write_text(json.dumps(items[:50], ensure_ascii=False), encoding="utf-8")

# CSRF 防护:浏览器跨站 POST 必带 Origin 头,拒绝非本服务来源;curl/脚本不带则放行
ALLOWED_ORIGINS = {f"http://192.168.1.4:{PORT}", f"http://127.0.0.1:{PORT}",
                   f"http://localhost:{PORT}"}


def proxy(url: str, method="GET", payload=None, timeout=25):
    """转发到本机其他服务,返回 JSON(失败返回 {'ok':False,'error':...})。"""
    data = json.dumps(payload).encode() if payload is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.loads(r.read().decode("utf-8"))
    except Exception as e:
        return {"ok": False, "error": f"{url.split('/')[2]} 不可达: {e}"[:120]}


async def speaker_request(method, message, path="mediaplayer"):
    auth = await mi._get_auth()
    na = mi.XiaomiNAService(auth)
    return await na._request("/remote/ubus", {"deviceId": SPEAKER_DID,
        "message": json.dumps(message), "method": method, "path": path})


async def speaker_status():
    st = await speaker_request("player_get_play_status", {})
    info = json.loads(st.get("data", {}).get("info", "{}"))
    song = info.get("play_song_detail") or {}
    return {"ok": True, "status": info.get("status"), "volume": info.get("volume"),
            "position": song.get("position", 0), "duration": song.get("duration", 0),
            "title": song.get("title")}


# 常驻事件循环:session 绑定首条循环,不能用 asyncio.run(每次新建即关)
# ThreadingHTTPServer 多线程并发,run_until_complete 需锁串行化
LOOP = asyncio.new_event_loop()
LOOP_LOCK = threading.Lock()


def run_async(coro):
    with LOOP_LOCK:
        return LOOP.run_until_complete(coro)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _send(self, body: bytes, ctype="application/json; charset=utf-8"):
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _json(self, obj):
        self._send(json.dumps(obj, ensure_ascii=False).encode("utf-8"))

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        if not n:
            return {}
        raw = self.rfile.read(n)
        try:
            return json.loads(raw)
        except UnicodeDecodeError:
            return json.loads(raw.decode("gbk", errors="replace"))

    def do_GET(self):
        origin = self.headers.get("Origin")
        if origin and origin not in ALLOWED_ORIGINS:
            return self._json({"ok": False, "error": "forbidden origin"})
        p = self.path
        if p == "/" or p == "/index.html":
            return self._send((BASE / "index.html").read_bytes(), "text/html; charset=utf-8")
        try:
            if p == "/api/speaker/status":
                if not SPEAKER_OK:
                    return self._json({"ok": False, "error": SPEAKER_ERR})
                return self._json(run_async(speaker_status()))
            if p == "/api/speaker/history":
                return self._json({"ok": True, "items": load_json(HISTORY_FILE, [])[:20]})
            if p == "/api/presets":
                return self._json({"ok": True, "items": load_json(PRESETS_FILE, DEFAULT_PRESETS)})
            if p == "/api/kindlescreen/status":
                return self._json(proxy(KINDLE + "/api/status", timeout=3))
            if p.startswith("/kodi/api/"):
                return self._json(proxy(KODI + p[len("/kodi"):], timeout=60))
            self._json({"ok": False, "error": "未知路径"})
        except Exception as e:
            self._json({"ok": False, "error": str(e)[:150]})

    def do_POST(self):
        origin = self.headers.get("Origin")
        if origin and origin not in ALLOWED_ORIGINS:
            return self._json({"ok": False, "error": "forbidden origin"})
        p = self.path
        try:
            body = self._body()
            if p == "/api/speaker/say":
                if not SPEAKER_OK:
                    return self._json({"ok": False, "error": SPEAKER_ERR})
                text = (body.get("text") or "").strip()
                if not text:
                    return self._json({"ok": False, "error": "文案为空"})
                mp3 = speaker.synthesize(text)
                speaker.ensure_server()
                run_async(speaker.play(mp3))
                record_say(text)
                return self._json({"ok": True, "msg": "播报中: " + text[:40]})
            if p == "/api/speaker/volume":
                v = max(0, min(100, int(body.get("value", -1))))
                if v < 0:
                    return self._json({"ok": False, "error": "音量需 0-100"})
                r = run_async(_set_volume(v))
                return self._json({"ok": bool(r), "msg": f"音量 {v}"})
            if p == "/api/kindlescreen/refresh":
                return self._json(proxy(KINDLE + "/api/refresh", "POST", {}, timeout=10))
            self._json({"ok": False, "error": "未知路径"})
        except Exception as e:
            self._json({"ok": False, "error": str(e)[:150]})


async def _set_volume(v):
    auth = await mi._get_auth()
    na = mi.XiaomiNAService(auth)
    return await na.player_set_volume(SPEAKER_DID, v)


if __name__ == "__main__":
    ThreadingHTTPServer.allow_reuse_address = True
    srv = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    print(f"homehub 运行中: http://192.168.1.4:{PORT} (手机同 WiFi)", flush=True)
    srv.serve_forever()

#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["fastmcp", "aiohttp"]
# ///
"""让小爱音箱播报任意文案:  uv run --script say.py 要说的话

流程: Windows SAPI(Huihui) 合成 WAV → ffmpeg 转 mp3 → 本机 :8999 伺服 →
MiNA ubus player_play_url 下发。音箱(192.168.1.57)会主动来拉取。
注意:会打断音箱当前正在播放的内容。
"""
import asyncio
import json
import socket
import subprocess
import sys
from pathlib import Path

BASE = Path(__file__).parent
TTS_DIR = BASE / "tts"
PC_IP = "192.168.1.4"
PORT = 8999
SPEAKER_DID = "6c24885b-742f-4251-aeb0-f4ad6b234600"

sys.path.insert(0, str(BASE / "xiaomi-home-mcp"))
import mcp_server as m  # noqa: E402


def synthesize(text: str) -> Path:
    """SAPI 合成中文语音 → mp3,返回 mp3 路径。"""
    wav, mp3, ps1 = TTS_DIR / "say.wav", TTS_DIR / "say.mp3", TTS_DIR / "say.ps1"
    ps1.write_bytes((
        "Add-Type -AssemblyName System.Speech\n"
        "$s = New-Object System.Speech.Synthesis.SpeechSynthesizer\n"
        "$s.SelectVoice('Microsoft Huihui Desktop')\n"
        f"$s.SetOutputToWaveFile('{wav.as_posix()}')\n"
        f"$s.Speak('{text.replace(chr(39), chr(39) * 2)}')\n"
        "$s.Dispose()\n"
    ).encode("utf-8", errors="strict").replace(b"Add-Type", b"\xef\xbb\xbfAdd-Type", 1))
    subprocess.run(["powershell", "-ExecutionPolicy", "Bypass", "-File", str(ps1)],
                   check=True, capture_output=True)
    subprocess.run(["ffmpeg", "-y", "-i", str(wav), "-codec:a", "libmp3lame",
                    "-qscale:a", "4", str(mp3)], check=True, capture_output=True)
    return mp3


def ensure_server():
    """8999 已有监听则复用,否则拉起常驻 HTTP 服务。"""
    s = socket.socket()
    s.settimeout(0.6)
    up = s.connect_ex((PC_IP, PORT)) == 0
    s.close()
    if not up:
        subprocess.run(["powershell", "-Command",
            "Start-Process python -ArgumentList 'serve_tts.py' -WorkingDirectory "
            f"'{TTS_DIR.as_posix()}' -WindowStyle Hidden"], check=True)
        import time; time.sleep(2)
    print(f"HTTP 服务 {'运行中' if up else '已启动'}: http://{PC_IP}:{PORT}")


async def play(mp3: Path):
    auth = await m._get_auth()
    na = m.XiaomiNAService(auth)
    st = await na._request("/remote/ubus", {"deviceId": SPEAKER_DID, "message": "{}",
        "method": "player_get_play_status", "path": "mediaplayer"})
    info = json.loads(st.get("data", {}).get("info", "{}"))
    if info.get("status") not in (None, 0):
        print("⚠ 音箱正在播放其他内容,本次播报会打断它")
    r = await na._request("/remote/ubus", {"deviceId": SPEAKER_DID,
        "message": json.dumps({"url": f"http://{PC_IP}:{PORT}/{mp3.name}", "type": 0}),
        "method": "player_play_url", "path": "mediaplayer"})
    print("下发:", "成功" if r.get("code") == 0 else f"失败 {r}")
    await asyncio.sleep(3)
    st = await na._request("/remote/ubus", {"deviceId": SPEAKER_DID, "message": "{}",
        "method": "player_get_play_status", "path": "mediaplayer"})
    info = json.loads(st.get("data", {}).get("info", "{}"))
    pos = (info.get("play_song_detail") or {}).get("position", 0)
    print("音箱拉取播报中" if pos > 0 else "等待音箱拉取(看 tts/server_log.txt)")


if __name__ == "__main__":
    text = " ".join(sys.argv[1:]).strip()
    if not text:
        print("用法: uv run --script say.py 要播报的文案"); sys.exit(1)
    TTS_DIR.mkdir(exist_ok=True)
    mp3 = synthesize(text)
    print(f"语音合成完成: {mp3.name} {mp3.stat().st_size // 1024}KB")
    ensure_server()
    asyncio.run(play(mp3))

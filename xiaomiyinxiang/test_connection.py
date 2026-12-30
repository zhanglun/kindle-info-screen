#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["fastmcp", "aiohttp"]
# ///
"""小爱音箱打通验证:MiNA 云端 auth → 设备列表 → TTS 播报 → 音量/状态回读。

复用 mcp_server.py 的登录与签名实现(token 来自 ~/.xiaomi-mcp/tokens.json)。
"""
import asyncio
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent / "xiaomi-home-mcp"))
import aiohttp  # noqa: E402
import mcp_server as m  # noqa: E402

TTS_TEXT = "你好,打通验证成功。当前是小米云端接口直连测试。"


async def mina_ubus(na, device_id, method, message="{}", path="mediaplayer"):
    return await na._request(
        "/remote/ubus",
        {"deviceId": device_id, "message": message, "method": method, "path": path},
    )


async def main():
    auth = await m._get_auth()
    na = m.XiaomiNAService(auth)

    # 1. MiNA 设备列表(音箱在 MiNA 服务下,不在 MiIO)
    print("[1] MiNA 设备列表:")
    devices = await na.device_list()
    if not devices:
        print("    账号下没有任何 MiNA 设备"); return
    for d in devices:
        print(f"    name={d.get('name')!r} deviceID={d.get('deviceID')} "
              f"alias={d.get('alias')!r} model={d.get('model')!r} "
              f"online={d.get('presence')} address={d.get('address')}")
    speaker = next((d for d in devices if d.get("presence") == "online"), devices[0])
    did = speaker["deviceID"]
    print(f"[2] 选定音箱: {speaker.get('name')} ({did})")

    # 2. 当前播放状态(含音量)
    st = await mina_ubus(na, did, "player_get_play_status")
    info = json.loads(st.get("data", {}).get("info", "{}")) if st.get("data") else {}
    print(f"[3] 播放状态: code={st.get('code')} status={info.get('status')} volume={info.get('volume')}")

    # 3. TTS 播报(ubus text_to_speech)
    r1 = await mina_ubus(na, did, "text_to_speech", json.dumps({"text": TTS_TEXT}))
    print(f"[4] text_to_speech: code={r1.get('code')} msg={r1.get('message')!r}")

    # 4. 对比:mcp_server 的 MIoT action 路线
    svc = m.XiaomiIOService(auth)
    io_devices = await svc.device_list()
    spk = next((d for d in io_devices if "wifispeaker" in d.get("model", "")), None)
    if spk:
        r2 = await svc.miot_action(str(spk["did"]), [5, 1], [TTS_TEXT + " 这是MIoT通道。"])
        print(f"[5] MIoT siid5 action1: {str(r2)[:120]}")
    else:
        print("[5] MiIO 列表无 wifispeaker 设备,跳过 MIoT 通道对比")

    # 5. 回读状态确认在播
    await asyncio.sleep(2)
    st2 = await mina_ubus(na, did, "player_get_play_status")
    info2 = json.loads(st2.get("data", {}).get("info", "{}")) if st2.get("data") else {}
    print(f"[6] TTS 后状态: status={info2.get('status')} volume={info2.get('volume')}")


asyncio.run(main())

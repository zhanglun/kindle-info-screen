# 小爱音箱(客厅)

> **给 AI 的提示**:处理任何小爱音箱 / TTS 播报 / 语音控制任务前,先读本文档获取设备关系与已验证结论,再动手。凭证与工具见 §2,勿重复扫码登录。
> 状态:**云端链路已打通**(2026-12-30 验证)。TTS 播报、音量控制、播放 URL 音频、状态回读均实测可用。

## 1. 设备与链路(实测)

| 项 | 值 |
|---|---|
| 设备 | Xiaomi 智能音箱 Pro(硬件 OH2P,固件 1.62.41) |
| MiNA deviceID | `6c24885b-742f-4251-aeb0-f4ad6b234600`(ubus 控制用) |
| MiIO miotDID | `981212436`(MIoT spec 用) |
| 局域网 IP | `192.168.1.57`(MAC 90-fb-5d-dc-04-6a) |
| 账号 | 小米 User ID `114727540`,token 在 `~/.xiaomi-mcp/tokens.json`(扫码登录,免密码) |
| 服务器 | MiNA:`api2.mina.mi.com`;MiIO:`api.io.mi.com` |

## 2. 已验证通道(✅ 可用)

- **MiNA ubus**(`POST /remote/ubus`,path=`mediaplayer`,deviceId 用 MiNA deviceID):
  - `player_get_play_status` 读状态/音量/进度 ✓
  - `player_set_volume` 设音量 ✓(57→40→50 实测)
  - **`player_play_url`** 播放 URL 音频 ✓(**TTS 的实际通道**,见 §3)
  - `play_by_url` → 101 不支持;`text_to_speech` → 101/601 **此固件不支持**
- **本地合成 + URL 下发的 TTS 完整配方**(零第三方云依赖):
  1. Windows SAPI 合成 WAV(Huihui zh-CN 声音;.ps1 必须 UTF-8 **带 BOM**,否则中文乱码)
  2. ffmpeg 转 mp3(`ffmpeg -y -i hello.wav -codec:a libmp3lame -qscale:a 4 hello.mp3`)
  3. 本机起 HTTP 服务伺服 mp3(`python serve_tts.py`,绑 `192.168.1.4:8999`)
  4. `player_play_url` 下发 `http://192.168.1.4:8999/hello.mp3`
  5. 音箱(192.168.1.57)主动来拉 → 播放;进度字段(position)推进即为播放证据
  - 依赖:防火墙入站放行 TCP 8999(已建规则 `mina-tts-8999`,全配置文件生效;netsh 需管理员,UAC 提权)
- **工具链**:`xiaomi-home-mcp/`(github.com/744722411/xiaomi-home-mcp,已克隆本目录)提供 `login.py`(`--check` 验 token、`--logout` 清除)与 `mcp_server.py`(可挂进任意 MCP 客户端:`uv run --script mcp_server.py`)
- **一键播报**:`uv run --script say.py 文案` —— 自动合成+伺服+下发,常驻服务 `tts/serve_tts.py`(端口 8999,防火墙规则 `mina-tts-8999` 已建)

## 3. 已验证不可用 / 受限(⚠)

- **MIoT spec 通道(`api.io.mi.com`)对本会话持续限流**:`{"wait_second":30,...}`,冷却 10 分钟无效。siid5/aiid1 TTS action 从未成功过——若将来要试,先让手机米家 App 正常使用一段时间"养号",或换 miservice-fork 账号密码登录(不同客户端指纹)
- 新固件(OH2P)没有 `text_to_speech` ubus 方法,TTS 一律走 `player_play_url` + 本地合成
- 播放 URL 音频时 `status` 字段恒为 1(加载),**看 `position` 推进判断是否在播**

## 4. 脚本说明

| 文件 | 用途 |
|---|---|
| `say.py` | **一键播报任意文案**(合成→伺服→下发全流程) |
| `tts/serve_tts.py` | 常驻 HTTP 伺服器(绑 192.168.1.4:8999,日志 `tts/server_log.txt`) |
| `test_connection.py` | 打通自检:MiNA 列表 → 状态 → 通道对比 |

## 5. 待办

1. [ ] 与 `../kindle/dashboard-rs` 联动:信息屏渲染完 → 合成摘要语音 → 音箱播报(可复用 §2 配方,常驻一个小 HTTP 服务或改用文件共享目录)
2. [ ] 观察 MiIO 限流是否随时间解除,解除后补测 MIoT action 通道
3. [ ] 接入 pi 的 MCP(可选):`claude mcp add xiaomi-home -- uv run --script <path>/mcp_server.py`

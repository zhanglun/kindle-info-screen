# homehub — 全屋控制台

一块页面控制两台设备(手机同 WiFi 可开):**小爱音箱 · Kodi 电视**。(Kindle 墨水屏卡片已移除;dashboard-rs 服务本身不受影响,仍可独立使用 8787)

```bash
uv run --script server.py    # http://192.168.1.4:8900
```

开机自启:`Startup\homehub.vbs`(登录后隐藏窗口拉起,与 kodi-remote.vbs 同款)。

## 页面能力

| 卡片 | 能力 | 数据源 |
|---|---|---|
| 📢 音箱 | 状态/曲目进度、音量滑条(±5)、任意文案播报、**常用语快速发送、播报历史(点击重发)** | 直接复用 `../xiaomiyinxiang/say.py`(MiNA 云端 + 本地合成,见该目录 README) |
| 📺 电视 | Kodi 状态、播放佩奇季/集、提示图/停止/回首页/退出、**检测电视(无线 adb 自动重连)**、**最近播放记录** | 代理 `kodi_remote.py`(8123),逻辑单一事实源 |

某台设备的服务没在跑时,对应卡片显示离线原因,不影响其他卡片。

## API

| 端点 | 说明 |
|---|---|
| `GET /api/speaker/status` | 音箱播放状态(状态/音量/进度) |
| `POST /api/speaker/say` `{"text":"…"}` | 播报文案(会打断当前播放) |
| `POST /api/speaker/volume` `{"value":0-100}` | 设音量 |
| `GET /api/speaker/history` | 播报历史(最近 20 条,存 `history.json`,不入库) |
| `GET /api/presets` | 常用语(chips);自定义:编辑 `homehub/presets.json`(JSON 数组,可省) |
| `GET /kodi/api/*` | 透传 kodi_remote 全部接口(status/episodes/play/message/stop/home/exit/**connect**/**history**) |

## 依赖与前置

- 音箱:`~/.xiaomi-mcp/tokens.json`(扫码登录一次);防火墙入站 `homehub-8900`(已建)与 `mina-tts-8999`(say.py 拉音频用,已建)
- Kodi:8123 服务在跑(`Startup\kodi-remote.vbs`;播放记录接口 `/api/history` 读 Kodi 库的 lastplayed,电视待机时优雅报离线);电视用无线 adb(192.168.1.53:5555),掉线后点「检测电视」或直接播放会自动重连
- 墨水屏:`cargo run --release`(8787)在跑时才有状态与预览

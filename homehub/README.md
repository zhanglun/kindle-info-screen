# homehub — 全屋控制台

一块页面控制三台设备(手机同 WiFi 可开):**小爱音箱 · Kodi 电视 · Kindle 墨水屏**。

```bash
uv run --script server.py    # http://192.168.1.4:8900
```

开机自启:`Startup\homehub.vbs`(登录后隐藏窗口拉起,与 kodi-remote.vbs 同款)。

## 页面能力

| 卡片 | 能力 | 数据源 |
|---|---|---|
| 📢 音箱 | 状态/曲目进度、音量滑条(±5)、任意文案播报 | 直接复用 `../xiaomiyinxiang/say.py`(MiNA 云端 + 本地合成,见该目录 README) |
| 📺 电视 | Kodi 状态、播放佩奇季/集、提示图/停止/回首页/退出 | 代理 `kodi_remote.py`(8123)的 `/api/*`,逻辑单一事实源 |
| 🖼 墨水屏 | 渲染状态、dashboard.png 预览、立刻刷新 | 代理 `dashboard-rs`(8787)的 `/api/status`、`/api/refresh` |

某台设备的服务没在跑时,对应卡片显示离线原因,不影响其他卡片。

## API

| 端点 | 说明 |
|---|---|
| `GET /api/speaker/status` | 音箱播放状态(状态/音量/进度) |
| `POST /api/speaker/say` `{"text":"…"}` | 播报文案(会打断当前播放) |
| `POST /api/speaker/volume` `{"value":0-100}` | 设音量 |
| `GET /kodi/api/*` | 透传 kodi_remote 全部接口(status/episodes/play/message/stop/home/exit) |
| `GET /api/kindlescreen/status` | 透传 dashboard-rs 状态 |
| `POST /api/kindlescreen/refresh` | 触发墨水屏立刻刷新 |

## 依赖与前置

- 音箱:`~/.xiaomi-mcp/tokens.json`(扫码登录一次);防火墙入站 `homehub-8900`(已建)与 `mina-tts-8999`(say.py 拉音频用,已建)
- Kodi:8123 服务在跑(`Startup\kodi-remote.vbs`,2026-12-30 观察到未随登录拉起,待查)
- 墨水屏:`cargo run --release`(8787)在跑时才有状态与预览

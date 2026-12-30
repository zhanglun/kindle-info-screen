# Kodi 影音系统档案（电视 + 电脑）

> **给 AI 的提示**：处理任何 Kodi / 媒体库 / 客厅电视相关任务前，先读本文档获取设备关系与当前状态，再动手。文末附核查命令与修改守则。
> 最后实测更新：2026-12-29

## 1. 设备清单与角色

| 设备 | 标识 | 角色 |
|---|---|---|
| 电脑（Windows 10，主机名 WindowDev） | 局域网 `192.168.1.4` | **媒体仓库与服务端**：存放媒体文件（`E:\Movies` 电影、`E:\TVs` 剧集）；运行 FTP 服务向电视提供取流（`8022`=电影、`8021`=剧集）；用 tinyMediaManager 做刮削并导出 NFO；本机也装了 Kodi 直接观看 |
| 电视（Sony，Android 12） | 局域网 `192.168.1.53`，adb 已授权：`192.168.1.53:5555` | **纯客户端**：Kodi 通过 FTP 从电脑播放媒体，不存媒体文件 |

**关系**：媒体与 NFO 元数据以电脑为唯一源头；电视是无本地库的播放端。两端 Kodi 版本一致（21.3），皮肤均为 Arctic Fuse 3。

## 2. 两端配置快照（2026-12-29 实测）

| 配置项 | 电脑 (PC) | 电视 (TV) | 说明 |
|---|---|---|---|
| Kodi 版本 | 21.3 (Omega) | 21.3 (Omega) | 包名均 `org.xbmc.kodi` |
| 皮肤 | skin.arctic.fuse.3 | skin.arctic.fuse.3 | 见 §4 安装档案 |
| RSS 新闻源 | 关 | 关 | 启动联网卡死元凶之一 |
| 视频库启动扫描 | 关（12-29 曾被改回开，已再次关闭） | 关 | 触发插件重扫描+联网刮削 |
| 音乐库启动扫描 | 关 | 关 | 同上 |
| 插件更新 | 从不 | **自动（0）⚠ 待改** | 启动时连仓库镜像检查更新 |
| `curlclienttimeout` | 15 秒 | **无 advancedsettings.xml ⚠ 待推** | 电视漏网请求按默认超时卡 |
| Kodi 全局 HTTP 代理 | 127.0.0.1:7897 (Clash) | **192.168.1.4:7897**（12-28 修正；曾误配 192.168.1.4:**8080**——那是电脑 Kodi 网页端口而非代理，导致电视全部联网请求超时） | 电视走电脑 Clash 出外网 |
| 全局中文语言包 | resource.language.zh_cn | **12-28 已推送** ✓（此前缺失 → 界面回落英文） | 皮肤自带的 language 目录不能替代全局语言插件 |
| Emby Next Gen 插件 | 已禁用（12-28） | 无 | Emby 残留源曾致 502 请求风暴+界面转圈，源已清除 |

## 3. PC 端启动卡死修复记录（2026-12-26）

**根因链**：「启动时扫描媒体库」→ 触发 TMDb/Universal 等刮削器联网 → 每个联网查询触发一次插件目录重扫描（6~22 秒/次，共 6 次）→ 叠加 RSS 拉取 `feeds.kodi.tv`、仓库更新检查、120 秒 curl 超时 → 启动 69 秒。

**修复**（`guisettings.xml` + `advancedsettings.xml`）：关 RSS、关视频/音乐启动扫描、插件更新改从不、`curlclienttimeout` 120→15（保留 `curllowspeedtime=120` 不影响远程播放缓冲）。**成果：69 秒 → 0.95 秒**。

⚠ **注意**：Kodi **正常退出时会回写 `guisettings.xml`**，设置可能被 GUI 操作改回去（12-29 就发现视频库启动扫描变回开了）。改配置必须先关闭 Kodi；强杀进程（`taskkill //F`）不会回写。`advancedsettings.xml` 不会被 Kodi 回写，改一次长期有效。

## 4. Arctic Fuse 3 安装档案

- **电视**：用户已于 2026-12-28 自行安装并启用 AF3 ✓（Kodi 21.3 自动匹配 omega 分支版本）。
- **电脑**：2026-12-28 手动安装（GitHub 直装，非仓库方式），踩坑记录：
  1. AF3 主线 `piers` 分支要 gui **5.18.0**（Kodi 22 专用），Kodi 21.x 必须用 **`omega` 分支**（gui 5.17.0）。判断依据：`skin.estuary`/`skin.arctic.fuse.2` 的 `xbmc.gui` 要求即本机 GUI 版本。
  2. 手动解压到 `%APPDATA%\Kodi\addons\` 的新插件在 `Addons33.db` 的 `installed` 表里 `enabled=0`，需改库启用，否则皮肤加载报 "Failed to load skin"。
  3. 首次加载会因 `script-skinvariables-generator-includes-*.xml` 缓存缺失而解析报错，skinvariables 生成器跑过一次后自愈。
  - AF3 依赖：`script.skinvariables ≥2.3.25`、`script.texturemaker`、`plugin.video.themoviedb.helper`、`resource.images.arctic.splash`、`resource.font.inter.unicode` 等。
- **结论**：以后装皮肤优先走 Kodi 仓库 GUI 安装（自动处理依赖与版本分支）；本仓库留着这条手动路径以防仓库不可达。

## 5. 媒体库与 NFO 现状

- 两个本地源：`本地电影 → E:\Movies\`、`本地剧集 → E:\TVs\`，刮削器均为 `metadata.local`（仅本地信息），**NFO 缺什么库就缺什么**。
- **12-28 实测（两端一致）**：剧集 16 部 / 584 集 / 电影 141 部，无空剧、海报齐全 ✅
  - 佩奇 253 集 = S1 52 + S2 53 + S3 52 + S4 52 + S5 19（缺 E07/08/09/22，硬盘未下载）+ **S6 25 集（12-28 新增，`build_season.py` 加工）**；S6 全季 TMDB 共 52 集，E26-E52 未下载
  - 老友记仅 S2-S6（122 集），S1/S7-S10 从未下载
  - 磁盘上的垃圾文件（6 个 `.sample.mkv`、3 个 BTHDTV 广告视频）Kodi 正确忽略
- **遗留待修**：127 集缺剧情简介（tinyMediaManager 导出的单集 NFO 无 `<plot>` 但带 TMDB id；TMDB 上有简介可补）→ 对相关 10 部重刮 zh-CN 重导出，修完两端各扫一次库
- **12-29 新增《数字积木》（Numberblocks，TMDB 106009）**：8 季 180 集，入库后剧集共 17 部 / 764 集。TMM v4.3.4（便携版在 `C:\Users\zhang\Downloads\tmm_4.3.4_windows-amd64\`）免费版 TMDB 刮削需 Pro 授权，故元数据为脚本手动生成：标题/简介/图片取自 TMDB 网页（zh-CN 优先，缺中文回退英文），播出日期取自 TVMaze API；产物 `tvshow.nfo` + 180 个单集 NFO（**全部含 `<plot>`**，zh 优先）+ poster/fanart/8 张季海报 + 171 张单集缩略图。
  - ⚠ **单集编号坑**：原始文件按 iPlayer 播放顺序命名，与 TMDB 播出顺序不一致——S6 全季、S7 E01/E02/E05、S8 E18-E20 已按标题对齐重编号（TVMaze 交叉验证）。
  - 剩余缺口：S8 E20-24、27-30 共 9 集 TMDB/TVMaze 均无缩略图（源头缺失）；S8 E16-30 无中文简介（TMDB 无译制，用 TVMaze 英文简介补齐）。
  - **12-29 已入库（PC）**：JSON-RPC `VideoLibrary.Scan` 触发，13 秒完成，实测 180 集 / 剧情中文 / poster+fanart 均 SET；电视端尚未扫描（经 FTP 源扫一次即得同样元数据）。
  - 目录名暂未加年份（有进程占用父目录句柄，TMM 已关仍拒绝改名；Explorer 关闭该窗口后可改名 `数字积木 (2017)`），不影响 Kodi 识别。
- 电视端曾有的 2 个空壳剧（Love, Death & Robots / 王朝，文件夹已删但库行残留）已于 12-28 手术删除

## 6. 运维速查

**工具链**：`C:\Users\zhang\AppData\Local\kodi-tools\`（档案见其 `README.md`）——`tv_verify_all.py` 提供 `tv_rpc()`（电视 RPC 经 adb nc → 127.0.0.1:9090）；`build_season.py` 季加工；`make_message.py` 锁屏图生成。

**电脑**（Kodi 配置根：`%APPDATA%\Kodi\`，程序：`C:\Program Files\Kodi\`）
```bash
# 关键设置核查
grep -o '<setting id="lookandfeel.skin"[^>]*>[^<]*</setting>' "$APPDATA/Kodi/userdata/guisettings.xml"
# 启动计时（从日志算 Starting Kodi → skin loaded）
grep -E "Starting Kodi|load skin from|skin loaded" "$APPDATA/Kodi/kodi.log"
# 配置备份：userdata/backup-20261226、backup-20261228（均含 guisettings/advancedsettings）
```

**电视**（adb 已配对授权）
```bash
adb -s 192.168.1.53:5555 shell "cat /sdcard/Android/data/org.xbmc.kodi/files/.kodi/userdata/guisettings.xml" | grep -E "lookandfeel.skin|updateonstartup|enablerssfeeds|addonupdates"
```

**电视待办（防启动卡死收尾）**：
1. 插件更新改「从不」（GUI：设置→系统→插件→更新；或 adb 改 guisettings，需先关闭电视上的 Kodi）
2. 推送 `advancedsettings.xml`（curlclienttimeout 15）到电视 `.../userdata/`，内容同 PC 端现配置

## 7. 修改守则（给 AI）

1. 改两端任何 `guisettings.xml` 前必须先关闭对应设备上的 Kodi；改完用日志或再核查验证。
2. PC 端改 `advancedsettings.xml` 前先备份；`curllowspeedtime` 保持 ≥120 避免拖慢远程播放缓冲。
3. 涉及电视文件操作走 adb（`adb -s 192.168.1.53:5555`）；Android 12 限定 `/sdcard/Android/data/` 可读写（已实测可用）。
4. 新会话若发现本文档与实测不符，以实测为准并回写更新本文档。
5. **RPC 改设置后必须 `Application.Quit` 优雅退出才落盘**；强杀进程丢失修改。改 guisettings.xml 文件时必须**去掉 `default="true"` 属性**，否则 Kodi 启动时无视该值用默认。
6. **adb 推送插件目录前必须先 `rm -rf` 电视上的同名目录**：对已存在目录执行 push 会把内容嵌套进去（`addons/X/X/…`），插件损坏、依赖检查失败、皮肤回退。
7. 电视 adb 会抖动/掉线（Kodi 退出后电视快速待机）：`disconnect` → `connect` 循环重试即可，待机状态无法远程唤醒。
8. 电视装了第三方桌面 aslauncher，其屏保会全屏占屏（海滩照片）——诊断"屏幕显示什么"时先分辨是屏保还是应用。

## 8. 锁屏提示规则（2026-12-28 新增，长期有效）

**网页遥控（12-29 新增）**：电脑常驻服务 kodi_remote.py（开机自启，端口 8123，防火墙已放行）。浏览器打开 http://192.168.1.4:8123 （手机连同一 WiFi 也可）：
- 大按钮「显示小朋友提示图」= 自动拉起 Kodi 并全屏锁屏图
- 「播放选中集」= 佩奇任意季/集下拉选择直接播放
- 停止 / 回首页 / 退出 Kodi；状态栏每 12 秒自动刷新
- 源码 kodi-tools\kodi_remote.py；开机自启 Startup\kodi-remote.vbs


**用途**：告诉电视机前的小朋友"不能看电视了"。

- 图片源：`C:\Users\zhang\AppData\Local\kodi-tools\tv_message.png`（黑底大字："小朋友 / 不能看电视了哦 / 去休息吧，明天再见！"+时间戳）
- 电视副本：`/sdcard/tv_message.png`（已常驻）
- **展示方法**（图片查看器全屏锁定，小朋友按遥控器无法继续看剧）：

```python
# 电视 Kodi 运行时执行（RPC 通路见 kodi-tools/tv_verify_all.py）
tv_rpc('Player.Open', {'item': {'file': '/sdcard/tv_message.png'}})
```

- 需要更新时间戳：运行 `kodi-tools/make_message.py`（PIL）重新生成 → `adb push` 覆盖电视副本
- 为什么用 Kodi 显示：Android 10+ 拦截 `file://` VIEW 打开图片，且电视桌面（aslauncher）会自动把 Kodi 拉回前台——让 Kodi 自己全屏显示是最稳的方案

## 9. 2026-12-28 会话记录：电视端集列表修复 + Fuse 3 正式切换

**问题**：电视上点进任何剧集看不到每季集列表（"0 项目"），但库数据完好。

**根因链（三个叠加）**：
1. **TMDbHelper.Service**：电视 Fuse 2/3 皮肤设置里 `TMDbHelper.Service=true`（电脑端无此项）。该服务拦截库容器做在线增强，电视无直连外网 → api/image.tmdb.org 全超时 → **大容器（52 集）被替换成空**，小容器（1 集）因完成快而幸存。修复：两端皮肤设置均改 `false`。
2. **Kodi 全局代理错配**：电视被配成 `192.168.1.4:8080`（电脑 Kodi 网页端口，非代理）→ 一切联网超时。修复：改 `192.168.1.4:7897`（电脑 Clash，实测监听 0.0.0.0）。
3. **全局中文语言包缺失**：电视 addons 里没有 `resource.language.zh_cn` → 界面回落英文。修复：从 PC 推送。

**Fuse 3 电视端安装教训**（区别于 §4 的 PC 路径）：
- adb 推送插件目录的嵌套坑（守则 #6）→ script.skinvariables/texturemaker 损坏 → Fuse 3 依赖检查失败
- 依赖损坏期间的失败启动会让 Kodi **自动禁用**皮肤（`enabled=false`，需 `Addons.SetAddonEnabled` 重新启用）
- guisettings 直改时 `default="true"` 属性陷阱（守则 #5）
- 最终状态：`lookandfeel.skin=skin.arctic.fuse.3` + `lookandfeel.font=Default (Unicode)`（inter.unicode 字体含 CJK，中文渲染完美），重启后持久 ✓
- 代价：Fuse 3 首页在线推荐部件（TMDb 内容）在电视上不可用——电视无外网能力，本地库浏览不受影响

**工具沉淀**：`kodi-tools/build_season.py`（新增季通用加工：TMDB 中文标题 → 改名/NFO/缩略图/季海报，`--dry-run`/`--scan`），12-28 已用佩奇 S6 实测。电视端全量核验用 `kodi-tools/tv_verify_all.py`（温和模式：只在用户打开 Kodi 时工作，播放中不碰 UI）。

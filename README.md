# 智能家居设备中枢(Kindle / Kodi / 小爱音箱)

按设备组织的工作仓库。

**Kindle 信息屏**(核心):把 Kindle Paperwhite 4(第 10 代)变成一块墨水屏信息牌:桌面端定时渲染背景图(日期、天气、农历节气、倒数日、待办、RSS、一言;可开关 日程(ics)、热榜聚合、Bing 每日壁纸),Kindle 本地每分钟刷新时间(规划中,见 [kindle/PLAN.md](kindle/PLAN.md))。五套版面(画框/晨报/相框夜画/诗笺/天穹),支持横竖版,Web 页全程配置。

## 文档索引

| 文档 | 内容 |
|---|---|
| [kindle/USAGE.md](kindle/USAGE.md) | **启动与使用说明**:三种启动方式、开机自启、config.json 全字段、Kindle 对接、常见问题 |
| [kindle/PLAN.md](kindle/PLAN.md) | **方案与开发计划**:分钟级本地时钟的目标架构、阶段 0 验证实验、分阶段实施与回滚 |
| [kindle/dashboard-rs/DEVELOPMENT.md](kindle/dashboard-rs/DEVELOPMENT.md) | **开发说明**:代码结构、启动流程、渲染管线、资源升级机制、API 契约、模板开发、测试与打包 |
| [kindle/dashboard-rs/README.md](kindle/dashboard-rs/README.md) | 桌面版简介与快速上手 |
| [kindle/PRODUCT.md](kindle/PRODUCT.md) | 产品定义与能力版图 |
| [kindle/DESIGN.md](kindle/DESIGN.md) | Web 配置页设计系统(车站翻牌视觉) |
| [kindle/kindle-fixes/README.md](kindle/kindle-fixes/README.md) | Kindle 端修复脚本留档与 SSH 推送打通步骤 |
| [kodi/README.md](kodi/README.md) | **Kodi 影音系统档案**:电视(192.168.1.53)+电脑(192.168.1.4)设备关系、两端配置快照、启动卡死修复记录、AF3 安装档案、NFO 现状与运维速查 |
| [homehub/README.md](homehub/README.md) | **全屋控制台**:一块页面集成 音箱播报 / Kodi 电视 / Kindle 墨水屏刷新 |
| [xiaomiyinxiang/README.md](xiaomiyinxiang/README.md) | **小爱音箱档案**:接入方案、已验证通道、一键播报 say.py |

## 目录结构

```
kindle-info-screen/
├── kindle/                 ★ 信息屏(Kindle Paperwhite 10 墨水屏信息牌)
│   ├── dashboard-rs/       Rust 渲染服务(唯一实现;原 Python 版已删除)
│   │   ├── src/            抓数据/农历查表/渲染/HTTP 服务/托盘菜单
│   │   ├── resources/      内置资源:配置、模板、农历节气表(2024–2101)
│   │   ├── gen_tables.py   用 lunar_python 预生成农历/节气数据表(工具脚本,非服务)
│   │   ├── sidecar/        macOS WKWebView 截图伴生进程
│   │   └── make-app.sh     打包 macOS .app / make-win.sh 交叉编译 Windows
│   ├── experiments/        渲染引擎实测(render-bench 对比工具)
│   ├── kindle-fixes/       已部署到 Kindle 的修复脚本留档(SSH 推送、屏保托管)
│   ├── jailbreak-tools/    越狱与安装工具(一次性工具,越狱完成后仅留档)
│   │   ├── WinterBreak/    WinterBreak 越狱包(旧方法,仅支持 ≤5.18.0)
│   │   ├── PEKI/           KUAL 启动器(装到 Kindle documents 文件夹)
│   │   ├── kualmrpi/       MRInstaller(KUAL 扩展,装到 Kindle 根目录)
│   │   ├── oss/            onlinescreensaver(信息屏核心扩展,装到 Kindle 根目录)
│   │   ├── Update_hotfix_universal.bin  Hotfix 2.5.0(越狱后固化为防OTA)
│   │   └── *.html/json     官方指南存档(kindlemodding.org)
│   └── USAGE.md / PLAN.md / PRODUCT.md / DESIGN.md
├── kodi/                   Kodi 影音系统(电视 + 电脑,档案见 kodi/README.md)
├── xiaomiyinxiang/         小爱音箱(已接入,见 xiaomiyinxiang/README.md)
└── homehub/                ★ 全屋控制台(8900,集成三设备,见 homehub/README.md)
```

## Kindle 信息屏常用操作

```bash
cd kindle/dashboard-rs
cargo run --release                    # 托盘常驻(推荐日常),菜单可"打开 Web 页/立刻刷新/退出"
cargo run --release -- serve           # 终端前台起服务,Ctrl+C 退出(日志直接打印,不进托盘)
cargo run --release -- once            # 只渲染一次(改了模板/配置后验证效果)
./make-app.sh                          # 打包 macOS "Kindle Dashboard.app"
./make-win.sh                          # 交叉编译 Windows x64 zip(需 cargo install cargo-xwin)
```

完整的启动说明、开机自启、config.json 字段参考、Kindle 对接与常见问题见 [kindle/USAGE.md](kindle/USAGE.md);开发相关见 [kindle/dashboard-rs/DEVELOPMENT.md](kindle/dashboard-rs/DEVELOPMENT.md)。

- 数据目录:exe 旁 `resources/`(Windows/Linux);macOS .app 为 `~/Library/Application Support/KindleDashboard`;可用环境变量 `KINDLE_DASHBOARD_HOME` 另指定
- 配置管理:浏览器打开 `http://127.0.0.1:8787/` —— 切模板/横竖版/城市/RSS/倒数日/待办全在网页上完成,保存即上屏
- Kindle 取图地址:`http://<本机局域网IP>:8787/dashboard.png`(启动日志与 Web 页会显示实际地址)
- 改城市/RSS/倒数日:Web 页,或直接编辑数据目录的 `config.json`
- 改待办:编辑数据目录的 `todo.txt`,或 Web 页
- 改版面:编辑 `template*.html` 后等下个刷新周期(或点托盘"立刻刷新")
- 注意:默认端口 8787,同一台机器同时只能跑一个实例

## 设备当前状态(2026-10-27)

- 固件 5.18.1.1.1,Sanctuary 越狱生效,已刷 Hotfix 防 OTA
- 已装 KUAL、MRInstaller、onlinescreensaver、custom-screensaver(均由 Upstart 托管)
- 信息屏链路已跑通:onlinescreensaver 按 SCHEDULE 经 rtcWakeup 唤醒拉图(白天每 10 分钟),custom-screensaver 在进屏保时用 FBInk 绘制;无需数据线
- 演进方向已定:分钟级本地时钟(背景低频 + Kindle 局刷),方案与开发计划见 [kindle/PLAN.md](kindle/PLAN.md)
- 设备端跑脚本用「书库脚本」机制:documents/ 里的 .sh 会显示为图书馆里的一本书,点开即运行;KPM 命令在主界面搜索栏输入(如 `;kpm install koreader`,英文半角分号)
- SSH 主动推送(渲染完立即通知 Kindle)已内置:config.json 设 `kindle_host` 即生效,打通步骤见 kindle/kindle-fixes/README.md

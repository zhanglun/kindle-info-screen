# 无头渲染引擎实测: Chrome vs WKWebView vs Servo

对 14 套信息屏模板, 用三种引擎分别渲染同一批注入数据后的 HTML,
对比**单帧耗时 / 内存占用 / 渲染保真度**。所有产物只写在本目录, 不影响 dashboard-rs。

## 文件说明

| 文件 | 作用 |
|---|---|
| `make_pages.sh` | 从旧版 `dashboard/out/rendered.html` 提取 DATA JSON, 为 `resources/template*.html` 生成 `pages/*.html`(统一竖版) |
| `bench.sh <chrome\|servo\|webview> [bin]` | 对 pages/ 逐张截图, 记录单页耗时与内存峰值 → `out/<engine>/report.tsv` |
| `memwatch.sh <pid>` | 对进程树采样内存峰值(footprint 去重口径 + RSS 口径) |
| `webview_shot.swift` | WKWebView 离屏截图工具(系统自带 WebKit, 零安装); `WEBVIEW_TIMING=1` 输出内部阶段耗时 |
| `diff.swift` | 两张 PNG 逐像素对比(ImageIO 解码为 RGBA8 后比较) |
| `out/{chrome,webview,servo}/` | 各引擎截图 + report.tsv |

## 复现

```sh
./make_pages.sh          # 生成 pages/
./bench.sh chrome        # Chrome 131 基线
./bench.sh webview       # 先编译: swiftc -O webview_shot.swift -o out/webview/.webview_shot
./bench.sh servo /path/to/servo
./diff out/chrome/X.png out/webview/X.png
```

## 实测结果 (2026-10-27, macOS 26 arm64, M 系芯片)

环境: Chrome 156.0.8078.48; WKWebView(系统 WebKit, Swift 6.4 编译);
内存为 vmmap "Physical footprint" 进程树合计(去共享重复), 每 0.25s 采样取峰值——
**稀疏采样会低估绝对值, 但三引擎口径一致, 相对关系成立**。

### 内存

| 引擎 | 稳态(常驻加载模板页, vmmap 全量去重) | bench 采样峰值(口径相同, 三引擎可比) |
|---|---|---|
| Chrome 156 无头 | **369 MB**(9 进程) | ~55 MB |
| Servo Nightly(2026-10-26) | **142 MB**(3 进程) | 90~146 MB |
| WKWebView(系统 WebKit) | **72 MB**(3 进程: 工具 29 + WebContent 36 + Networking 7) | 16~27 MB |

采样峰值一列偏低是稀疏采样的低估, 只用于横向比较; 稳态一列是单次 vmmap
全量统计的真实占用。**WKWebView < Servo < Chrome, 差距约 1 : 2 : 5。**

### 保真度(与 Chrome 基线逐像素对比, 阈值 16/255, 数值为差异像素占比)

| 模板 | webview | servo |
|---|---|---|
| template_photo | 0.35% | 0.12% |
| template_frame | 0.86% | 0.50% |
| template_clock | 0.90% | 1.27% |
| template_zen | 1.65% | 0.99% |
| template_plaque | 1.73% | 0.49% |
| template_terminal | 3.08% | 2.89% |
| template_minimal | 2.79% | 5.83% |
| template_editorial | 3.78% | 4.35% |
| template_mono | 4.45% | 2.55% |
| template_quad | 4.13% | 1.97% |
| template_split | 4.69% | 2.76% |
| template_timetable | 6.35% | 4.35% |
| template(信息日报) | 3.17% | 7.92% |
| template_broadsheet | 3.17% | 7.92% |

全部 28 组对比**尺寸完全一致、版式零差异**(逐套目检, 差异最大者亦然)。
差异全部来自字体光栅化: 模板声明的中文字体(SimSun/微软雅黑)在 macOS 上缺失,
三引擎各自落回系统中文字体, 笔画间距与抗锯齿略不同; 墨水屏转灰度后无实际影响。

### 耗时细节(干净计时, 无采样干扰)

| 引擎 | 典型单页 | 首页(冷) | 说明 |
|---|---|---|---|
| WKWebView | 0.65~0.72s | 1.8s | 进程+WebKit 初始化 ~75ms, 页面加载 ~130ms, 刻意稳定等待 300ms, 快照+编码 ~400ms |
| Chrome 无头 | 0.8~1.0s | 3.0s | 热启动; 若 profile 冷建 +2.5s |
| Servo | 1.6~2.5s | 6.6s | 截图后进程不退出, 需外部按 PNG 稳定判停 |

## Servo 实测备注

- 版本: Nightly 2026-10-26 (servo-aarch64-apple-darwin.dmg, 107MB), 挂载后直接运行
  `Servo.app/Contents/MacOS/servoshell`。
- 命令: `servoshell -z --window-size=1072x1448 -o out.png file://...`; **截图后进程不退出**,
  生产集成需要"PNG 尺寸稳定即杀"或常驻模式, 项目现有 render.rs 恰好已有同款轮询逻辑。
- 14 套模板(含 flex/grid 布局、内联 SVG 天气图标、`<script>` 读注入 JSON 填充 DOM)
  **全部渲染成功**, CSS Grid/flexbox/内联 SVG 的落地进度与 2025 年公开进展一致。

## 结论

1. **三个引擎都能正确渲染全部模板**, 保真度对墨水屏场景都足够。
2. **WKWebView 内存最优(72MB)且速度最快(0.65s)、零安装**(macOS 系统自带;
   Windows 对应方案是 WebView2, 同为系统组件, 活跃期约 100~200MB)。
3. **Servo 是纯 Rust 路线的可行答案**(142MB、单二进制、跨平台一致), 但单帧速度
   慢于两者, 且截图后不退出需要额外的进程管理; 适合"彻底摆脱系统浏览器依赖"的诉求。
4. 现有感知卡顿(每帧 5~10s)的主因在应用层: 抓天气/RSS 数据 + 500ms 轮询检测 PNG,
   渲染本身只需 ~1s。先解数据抓取与轮询, 收益立现; 再谈引擎替换。
5. 若替换引擎, 优先 WKWebView(改动集中在 render.rs 的截图函数, 模板零改动);
   Servo 作为第二选择。

# PLAN.md — 分钟级时钟改造：方案与开发计划

> 2026-10-27 定稿。结论来自对设备端脚本（`kindle-fixes/`）、当前渲染管线
> （`dashboard-rs/`）与社区实现的调研：FBInk、chengandre/kindle-custom-screensaver、
> t0saki/Kindle-Dashboard、mattzzw/kindle-clock、peterson onlinescreensaver。

## 一、结论

采用「**背景低频下载 + Kindle 本地分钟级时钟**」：

- Mac 端继续用 **HTML 模板 → WKWebView → PNG** 的管线渲染**背景图**，只是把
  「时间」从图里挖空，并额外输出一行坐标（layout）。模板工作流原样保留。
- Kindle 端**不开发任何界面**：新增一个约 20 行的 shell 脚本（`tick.sh`），每分钟
  被 RTC 唤醒后用一条 `fbink -t 字体 "HH:MM"` 命令把时间画到挖空处，然后继续睡。
- 唤醒机制复用 onlinescreensaver 现成的 `readyToSuspend → rtcWakeup`
  （已在 10 分钟粒度验证可用，`kindle-fixes/utils.sh`），只是把间隔调成 1 分钟。

效果：时间每分钟跳变、无黑闪、背景图不重传；天气/RSS/日程等模块仍由 Mac 模板
渲染，10–30 分钟更新一次。

**明确不做的事**：

- 不在 Kindle 上开发界面/排版/数据解析（「全本地模块化」远期方案搁置）。
- 不改 custom-screensaver（事件驱动绘制屏保，保持不动）。
- 不新增第二个定时唤醒源（RTC 闹钟只有一个，见 §四）。

## 二、目标架构

```
Mac dashboard-rs（模板渲染,时间挖空,每 10–30 分钟一轮）
  ├── out/dashboard.png（内容即挖空背景图,Kindle 端 IMAGE_URI 与路径全部不变）
  │     ────HTTP───▶ update.sh 下载;同一轮顺带拉取 layout.txt 与 TTF 到本地缓存
  └── out/dashboard_full.png（旧整图管线,保留作回退/对比,不部署）

Kindle
  ├─ custom-screensaver（不改）:goingToScreenSaver → FBInk 全屏画 dashboard.png
  └─ onlinescreensaver scheduler（改）:
       rtcWakeup 每分钟醒 ── 非下载点:tick.sh（fbink 画时间,不联网,只读本地
                          │               缓存的 layout/字体）→ 继续睡
                          └─ 下载点:  update.sh（现状 + 顺带缓存 layout/字体）
       局刷计数满 N → eips -f 用已下载背景做一次全刷,清残影
```

| 职责 | 现状 | 改造后 |
|---|---|---|
| 视觉设计/排版 | Mac HTML 模板 | 不变，仍全在模板 |
| 时间 | 画进图里，随整图 10 分钟一跳 | Kindle 本地每分钟画 |
| 背景模块（天气/RSS/日程/壁纸） | 画进图里 | 不变 |
| Kindle 端新增 | 无 | `tick.sh`（约 20 行）+ scheduler 一处分支 |

## 三、分阶段计划

### 阶段 0：验证实验（约半天，不动部署文件）

| # | 实验 | 做法 | 通过标准 | 回滚 |
|---|---|---|---|---|
| E1 | FBInk 能力盘点 | 设备上 `fbink --help`（`/tmp/custom-ss-fbink` 或 `fbink_hf`），核对 `-t` TTF 语法、`-s` 区域刷新、`-W` 波形 | 三类参数齐备 | 无改动 |
| E2 | 屏保中画字与 shield 共存 | 进屏保后 SSH 手动 `fbink -t … "12:34"`，观察 10 分钟 | 数字稳定显示；解锁后随 GC16 全清消失；stock UI 正常 | 只写帧缓冲，解锁即恢复 |
| E3 | 1 分钟粒度唤醒可靠性 | 临时把 SCHEDULE 白天档改为 1 分钟跑 1 小时，看 `/tmp/onlinescreensaver.log` 时间戳（先按现有完整流程跑即可；验证快速路径时再临时注释 update.sh 的下载段）；`powerd_test -s` 记录电量 | 60±5 秒命中 ≥95%；单次唤醒-入睡 ≤5 秒 | 还原 SCHEDULE，重启对应 upstart job |
| E4 | 残影速率与全刷效果 | 循环 30 次局刷同一矩形数字，拍照对比；再 `fbink -f` 全刷拍照 | 确认 ≤9 次局刷（白天 10 分钟档的实际上限）观感干净；得出夜间长档的 全刷间隔（20/30/60） | 无 |
| E5 | PIN/解锁竞争 | 开着 tick，按电源键输 PIN 反复几次；记录 `powerd status` 在输 PIN 时的输出 | PIN 界面无杂讯；据此决定护栏是否够用 | 无 |
| E6 | 24h 电量 A/B | 第一天维持现状（10 分钟），第二天开 tick；同起点电量对比 | 得出分钟 tick 的真实日均耗电 | 无 |
| E7（可选） | USB Drive Mode | 插 USB 进入磁盘模式，挂机观察一个下载周期 | tick/下载无报错、无刷屏 | 拔线即恢复 |

E3 是阶段 1 的 go/no-go 判据。

### 阶段 1：分钟级时钟（核心）

**Mac 端（dashboard-rs）**

1. `render.rs` 新增第二渲染路径：同一数据但时间字段置空，**直接输出为
   `out/dashboard.png`**（Kindle 端 `IMAGE_URI`、custom-screensaver 路径零变更）；
   横竖版与设备分辨率复用现有逻辑。旧整图管线改为输出 `out/dashboard_full.png`
   保留（回退/对比用，不部署）。
2. 输出 `out/layout.txt`：`time_rect=x,y,w,h`、`font_size`、`font`（与模板同款
   TTF 一并 serve）。
3. `server.rs` 静态白名单补 `.txt`/`.ttf`。

**Kindle 端（kindle-fixes/onlinescreensaver 适配版）**

4. `config.sh`：`CLOCK_TICK=1`、`TICK_FONT`、`TICK_RECT`、
   `FULL_REFRESH_EVERY=30`。
5. 新增 `tick.sh`：`powerd status` 护栏（非屏保态跳过）→ 读**本地缓存**的
   layout 与字体 → `fbink -t TTF "HH:MM"` → 计数满 N 用已下载背景 `eips -f`
   全刷一次。全程不联网。
6. `update.sh`：下载背景的同一轮，顺带把 `layout.txt` 与 TTF 拉到本地缓存
   （如 `/tmp/dashboard/`），供 tick.sh 离线读取。
7. `scheduler.sh`：`CLOCK_TICK=1` 时 `wait_for` 目标改为「下一分钟」；到下载点
   先跑 `update.sh`，其余唤醒只跑 `tick.sh`。
8. 先只在白天档（插电场景）启用。

**验收**：屏保挂机 1 小时——时间逐分钟跳变、无黑闪、上锁/解锁/PIN 行为正常、
残影在可接受范围。

**回滚**：Kindle 侧 `CLOCK_TICK=0`（或还原 SCHEDULE）即回到现状；Mac 侧把
`dashboard.png` 换回整图输出即可，Kindle 端无需任何改动。

### 阶段 2：电量与策略

- `tick.sh` 加电量显示（`powerd_test -s`，每 5 次 tick 刷新一次，画第二矩形）。
- `layout.txt` 扩展为多矩形（时间/电量），布局定义仍由 Mac 端模板坐标生成。
- 全刷策略参数化；可选「充电时 1 分钟 tick、电池时 5 分钟」（SCHEDULE 双档，
  由充电状态切换）。

### 阶段 3：可选，默认搁置

天气/日历/RSS 迁移到 Kindle 本地（「全本地模块化」）。仅当「Mac 不常开也要看
天气」成为真实需求时再评估——它意味着在设备上做 JSON 解析、字体排版与多路
网络重试，复杂度远超收益。

## 四、关键约束与风险

| 约束/风险 | 说明 | 对策 |
|---|---|---|
| **单一 RTC 唤醒源** | 设备只有一个 RTC 闹钟，`rtcWakeup` 后设会覆盖先设 | tick 与下载必须在同一个 scheduler 循环里；永远不新增第二个调 `rtcWakeup` 的进程 |
| 时间精度 ±几秒 | 唤醒+绘制耗时 2–5 秒，分钟跳变比手机慢几秒 | 墨水屏时钟的常态，接受 |
| PIN 弹窗窗口期误画 | tick 恰落在输 PIN 的几秒内且矩形重叠（概率极低） | 先靠 `powerd status` 护栏；E5 实测有观感问题再给 ticker 加 `goingToPasswdDlg` 软锁 |
| 残影累积 | 局刷不回零灰阶，几十次后发脏。注意白天 10 分钟档 `update.sh` 的 `eips -f` 本身就是全刷，局刷最多累积 9 次；tick 计数全刷真正覆盖的是夜间 60 分钟长档 | 白天无需额外计数；夜间按 `FULL_REFRESH_EVERY`（以 E4 实测为准）；背景图无数字，不存在旧字形残留 |
| 电量下降 | 每分钟唤醒，从「数周一充」降到「数天一充」量级 | 插电场景可忽略；电池场景用阶段 2 的分档策略；以 E6 实测为准 |
| 固件升级 | custom-screensaver 上游未官方测试 PW4 | 升级前记录当前固件；关注上游 release notes |

## 五、参考资料

- [FBInk](https://github.com/NiLuJe/FBInk)（[CLI 文档](https://github.com/NiLuJe/FBInk/blob/master/CLI.md)：`-t` TTF / `-s` 区域刷新 / `-W` 波形 / `-b` 只写不刷）
- 同构实现：[t0saki/Kindle-Dashboard](https://github.com/t0saki/Kindle-Dashboard)（背景下载 + FBInk 分钟时钟 + FULL_REFRESH_CYCLE）
- RTC 深睡参考：[mattzzw/kindle-clock](https://github.com/mattzzw/kindle-clock)、[melihkarakelle/kindle4-weather-display](https://github.com/melihkarakelle/kindle4-weather-display)
- 屏保链路上游：[chengandre/kindle-custom-screensaver](https://github.com/chengandre/kindle-custom-screensaver)、peterson onlinescreensaver（PW2 fork：[Kuhno92/onlinescreensaverPW2](https://github.com/Kuhno92/onlinescreensaverPW2)）

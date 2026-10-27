// WKWebView 离屏截图工具(系统自带 WebKit, 无需安装任何浏览器)
// 用法: webview_shot <in.html> <out.png> <宽> <高> [超时秒, 默认 15]
// 原理: 建一个不入窗口树的 WKWebView, loadFileURL 后等 didFinish,
//       再等 300ms 让内联 JS/字体稳定, takeSnapshot 并归一化到 1x 尺寸存 PNG。
import WebKit
import AppKit

guard CommandLine.arguments.count >= 5,
      let w = Int(CommandLine.arguments[3]),
      let h = Int(CommandLine.arguments[4]) else {
    print("usage: webview_shot <in.html> <out.png> <w> <h> [timeout_s]")
    exit(2)
}
let inURL  = URL(fileURLWithPath: CommandLine.arguments[1])
let outURL = URL(fileURLWithPath: CommandLine.arguments[2])
let width  = CGFloat(w), height = CGFloat(h)
let timeout: Double = CommandLine.arguments.count > 5 ? Double(CommandLine.arguments[5]) ?? 15 : 15

// 内部耗时分解: 设 WEBVIEW_TIMING=1 时向 stderr 输出各阶段毫秒数,
// 用于评估"常驻 WebView 复用进程"时每帧的纯渲染成本。
let t0 = Date()
func stage(_ name: String) {
    guard ProcessInfo.processInfo.environment["WEBVIEW_TIMING"] == "1" else { return }
    FileHandle.standardError.write(String(format: "[%@] +%dms\n", name,
        Int(Date().timeIntervalSince(t0) * 1000)).data(using: .utf8)!)
}

final class Delegate: NSObject, WKNavigationDelegate {
    weak var wv: WKWebView?
    var done = false

    func webView(_ wv: WKWebView, didFinish nav: WKNavigation!) {
        stage("didFinish")
        guard !done else { return }
        done = true
        // 与 Chrome --virtual-time-budget 的作用对齐: 给内联脚本一点稳定时间
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.snap() }
    }

    func webView(_ wv: WKWebView, didFail nav: WKNavigation!, withError error: Error) {
        print("navigation failed: \(error.localizedDescription)"); exit(1)
    }

    private func snap() {
        guard let wv = self.wv else { exit(1) }
        let cfg = WKSnapshotConfiguration()
        cfg.rect = CGRect(x: 0, y: 0, width: wv.frame.width, height: wv.frame.height)
        wv.takeSnapshot(with: cfg) { img, err in
            guard let nsimg = img else {
                print("snapshot error: \(err?.localizedDescription ?? "?")"); exit(1)
            }
            // 离屏视图默认跟随主屏 Retina(2x), 统一重采样到 1x 目标尺寸
            let cg = nsimg.cgImage(forProposedRect: nil, context: nil, hints: nil)!
            let ctx = CGContext(data: nil, width: Int(width), height: Int(height),
                                bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
            guard let png = rep.representation(using: .png, properties: [:]) else {
                print("png encode error"); exit(1)
            }
            do { try png.write(to: outURL) } catch { print("write error: \(error)"); exit(1) }
            stage("snapshot_done")
            // WEBVIEW_HOLD=<秒>: 存图后保活, 供外部 vmmap 采样稳态内存
            if let hold = ProcessInfo.processInfo.environment["WEBVIEW_HOLD"], let s = Double(hold) {
                Thread.sleep(forTimeInterval: s)
            }
            exit(0)
        }
    }
}

let app = NSApplication.shared
let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: width, height: height))
let del = Delegate(); del.wv = wv
wv.navigationDelegate = del
stage("webview_created")
wv.loadFileURL(inURL, allowingReadAccessTo: inURL.deletingLastPathComponent())
stage("load_started")

// 超时守卫: 没等到 didFinish 就退出, 交给外层判失败
DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
    if !del.done { print("timeout after \(timeout)s"); exit(3) }
}
app.run()

// 两张 PNG 的像素差异对比(纯系统库 ImageIO, 无第三方依赖)
// 用法: diff <a.png> <b.png> [通道差阈值 0-255, 默认 16]
// 输出: 尺寸是否一致 / 平均绝对差(0-255) / 差异像素占比
import Foundation
import CoreGraphics
import ImageIO

guard CommandLine.arguments.count >= 3 else {
    print("usage: diff <a.png> <b.png> [threshold]"); exit(2)
}
let threshold = CommandLine.arguments.count > 3 ? (Int(CommandLine.arguments[3]) ?? 16) : 16

// 统一解码成 RGBA8 缓冲, 消除各引擎 PNG 格式差异(stride/色彩配置)
func loadRGBA(_ path: String) -> (buf: [UInt8], w: Int, h: Int)? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    let w = img.width, h = img.height
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    let ok = buf.withUnsafeMutableBytes { raw -> Bool in
        guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h,
                                  bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    return ok ? (buf, w, h) : nil
}

guard let a = loadRGBA(CommandLine.arguments[1]),
      let b = loadRGBA(CommandLine.arguments[2]) else {
    print("读图失败"); exit(2)
}
if a.w != b.w || a.h != b.h {
    print("SIZE_MISMATCH a=\(a.w)x\(a.h) b=\(b.w)x\(b.h)")
    exit(0)
}

var sumDiff = 0.0
var diffPixels = 0
let total = a.w * a.h
for i in stride(from: 0, to: total * 4, by: 4) {
    let d = max(abs(Int(a.buf[i]) - Int(b.buf[i])),
                abs(Int(a.buf[i+1]) - Int(b.buf[i+1])),
                abs(Int(a.buf[i+2]) - Int(b.buf[i+2])))
    sumDiff += Double(d)
    if d > threshold { diffPixels += 1 }
}
let mean = sumDiff / Double(total)
let pct = Double(diffPixels) / Double(total) * 100
print(String(format: "SAME_SIZE %dx%d  mean_abs_diff=%.2f/255  pixels_gt_%d=%.2f%%",
             a.w, a.h, mean, threshold, pct))

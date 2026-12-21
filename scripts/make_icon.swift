#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: make_icon.swift <output_path.icns>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let outputURL = URL(fileURLWithPath: outputPath)
let fm = FileManager.default
try fm.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data? {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixelSize, height: pixelSize)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(pixelSize)
    let rect = CGRect(x: 0, y: 0, width: s, height: s)
    let inset = s * 0.08
    let cardRect = rect.insetBy(dx: inset, dy: inset)
    let cornerRadius = cardRect.width * 0.225

    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: cornerRadius, yRadius: cornerRadius)

    // 深色高级背景渐变
    let bgGradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.16, alpha: 1.0),
        NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.09, alpha: 1.0)
    ])!
    bgGradient.draw(in: cardPath, angle: -90)

    // 微弱内边框高光
    NSColor(white: 1.0, alpha: 0.12).setStroke()
    cardPath.lineWidth = max(1.0, s * 0.012)
    cardPath.stroke()

    cardPath.addClip()

    // 底部柔和红色光晕
    let glowRect = CGRect(x: s * 0.12, y: s * 0.08, width: s * 0.76, height: s * 0.55)
    let glowPath = NSBezierPath(ovalIn: glowRect)
    let glow = NSGradient(
        starting: NSColor(calibratedRed: 0.90, green: 0.25, blue: 0.22, alpha: 0.26),
        ending: NSColor(calibratedRed: 0.90, green: 0.25, blue: 0.22, alpha: 0.0)
    )!
    glow.draw(in: glowPath, relativeCenterPosition: .zero)

    // 底部柱状成交量条
    let barHeights: [CGFloat] = [0.20, 0.30, 0.24, 0.42, 0.36, 0.52]
    let barCount = barHeights.count
    let plotLeft = s * 0.21
    let plotRight = s * 0.79
    let plotBottom = s * 0.22
    let plotWidth = plotRight - plotLeft
    let barStep = plotWidth / CGFloat(barCount)
    let barWidth = barStep * 0.54

    for (i, h) in barHeights.enumerated() {
        let bx = plotLeft + CGFloat(i) * barStep + (barStep - barWidth) * 0.5
        let bh = s * 0.42 * h
        let bRect = CGRect(x: bx, y: plotBottom, width: barWidth, height: bh)
        let bPath = NSBezierPath(roundedRect: bRect, xRadius: barWidth * 0.28, yRadius: barWidth * 0.28)
        let alpha = 0.28 + 0.55 * (CGFloat(i) / CGFloat(barCount - 1))
        NSColor(calibratedRed: 0.92, green: 0.30, blue: 0.25, alpha: alpha).setFill()
        bPath.fill()
    }

    // 昨日虚线趋势
    let prevLine = NSBezierPath()
    let prevPts: [(CGFloat, CGFloat)] = [
        (0.21, 0.36), (0.34, 0.44), (0.48, 0.49), (0.63, 0.56), (0.78, 0.63)
    ]
    for (idx, pt) in prevPts.enumerated() {
        let p = CGPoint(x: s * pt.0, y: s * pt.1)
        if idx == 0 { prevLine.move(to: p) } else { prevLine.line(to: p) }
    }
    prevLine.lineWidth = max(1.5, s * 0.022)
    prevLine.setLineDash([s * 0.032, s * 0.024], count: 2, phase: 0)
    prevLine.lineCapStyle = .round
    NSColor(white: 1.0, alpha: 0.38).setStroke()
    prevLine.stroke()

    // 今日放量主趋势线
    let todayLine = NSBezierPath()
    let todayPts: [(CGFloat, CGFloat)] = [
        (0.21, 0.40), (0.34, 0.52), (0.48, 0.56), (0.63, 0.68), (0.78, 0.77)
    ]
    for (idx, pt) in todayPts.enumerated() {
        let p = CGPoint(x: s * pt.0, y: s * pt.1)
        if idx == 0 { todayLine.move(to: p) } else { todayLine.line(to: p) }
    }
    todayLine.lineWidth = max(2.0, s * 0.042)
    todayLine.lineCapStyle = .round
    todayLine.lineJoinStyle = .round
    NSColor(calibratedRed: 0.96, green: 0.33, blue: 0.28, alpha: 1.0).setStroke()
    todayLine.stroke()

    // 末端高亮圆点
    let dotCenter = CGPoint(x: s * 0.78, y: s * 0.77)
    let dotRadius = s * 0.048
    let dotPath = NSBezierPath(ovalIn: CGRect(
        x: dotCenter.x - dotRadius,
        y: dotCenter.y - dotRadius,
        width: dotRadius * 2,
        height: dotRadius * 2
    ))
    NSColor.white.setFill()
    dotPath.fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

// Apple ICNS PNG chunk types (supported since macOS 10.7+)
let icnsEntries: [(String, Int)] = [
    ("icp4", 16),    // 16x16
    ("icp5", 32),    // 32x32
    ("ic11", 32),    // 16x16@2x
    ("ic12", 64),    // 32x32@2x
    ("ic07", 128),   // 128x128
    ("ic13", 256),   // 128x128@2x
    ("ic08", 256),   // 256x256
    ("ic14", 512),   // 256x256@2x
    ("ic09", 512),   // 512x512
    ("ic10", 1024)   // 512x512@2x
]

var pngCache: [Int: Data] = [:]
var body = Data()

func appendUInt32BE(_ value: UInt32, to data: inout Data) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

for (fourCC, px) in icnsEntries {
    let png: Data
    if let cached = pngCache[px] {
        png = cached
    } else {
        guard let rendered = renderIcon(pixelSize: px) else {
            fputs("Failed to render \(px)px icon\n", stderr)
            exit(1)
        }
        pngCache[px] = rendered
        png = rendered
    }

    body.append(contentsOf: fourCC.utf8)
    appendUInt32BE(UInt32(8 + png.count), to: &body)
    body.append(png)
}

var icnsData = Data()
icnsData.append(contentsOf: "icns".utf8)
appendUInt32BE(UInt32(8 + body.count), to: &icnsData)
icnsData.append(body)

try icnsData.write(to: outputURL)


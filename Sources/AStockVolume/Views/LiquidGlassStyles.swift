import AppKit
import SwiftUI

/// 让 MenuBarExtra 弹窗真正呈现 behind-window 毛玻璃透底效果，并应用符合 macOS 规范的大连续圆角
struct BehindWindowVibrancyView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var cornerRadius: CGFloat = 26

    func makeNSView(context: Context) -> TransparentWindowVisualEffectView {
        let view = TransparentWindowVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = true
        view.windowCornerRadius = cornerRadius
        return view
    }

    func updateNSView(_ nsView: TransparentWindowVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        nsView.windowCornerRadius = cornerRadius
        nsView.applyWindowStyling()
    }
}

final class TransparentWindowVisualEffectView: NSVisualEffectView {
    var windowCornerRadius: CGFloat = 26

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyWindowStyling()
        // 延迟一帧再次同步，确保 NSPanel / Popover 布局完成后圆角与阴影生效
        DispatchQueue.main.async { [weak self] in
            self?.applyWindowStyling()
        }
    }

    override func layout() {
        super.layout()
        applyCornerMask(to: self, radius: windowCornerRadius)
    }

    func applyWindowStyling() {
        applyCornerMask(to: self, radius: windowCornerRadius)

        guard let window else { return }
        window.isOpaque = false
        window.backgroundColor = .clear

        if let contentView = window.contentView {
            applyCornerMask(to: contentView, radius: windowCornerRadius)
            if let frameView = contentView.superview {
                applyCornerMask(to: frameView, radius: windowCornerRadius)
                for subview in frameView.subviews where subview is NSVisualEffectView {
                    applyCornerMask(to: subview, radius: windowCornerRadius)
                }
            }
        }
        window.invalidateShadow()
    }

    private func applyCornerMask(to view: NSView, radius: CGFloat) {
        view.wantsLayer = true
        view.layer?.cornerRadius = radius
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
    }
}

/// 在 macOS 26+ 上启用 GlassEffectContainer 统一管理液态玻璃光影合并；低版本平稳降级
struct LiquidGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

/// 液态玻璃卡片：macOS 26+ 原生 .glassEffect，低版本使用 ultraThinMaterial + 镜面高光描边
struct LiquidGlassCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(
                    tint.map { Glass.regular.tint($0) } ?? Glass.regular,
                    in: shape
                )
        } else {
            fallbackCard(content, shape: shape)
        }
        #else
        fallbackCard(content, shape: shape)
        #endif
    }

    private func fallbackCard(_ content: Content, shape: RoundedRectangle) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint {
                        shape.fill(tint.opacity(0.14))
                    }
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.24),
                                Color.white.opacity(0.05),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.55),
                            Color.white.opacity(0.14),
                            Color.white.opacity(0.26)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
            )
            .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 4)
    }
}

/// 液态玻璃胶囊（徽章 / 按钮）
struct LiquidGlassPillModifier: ViewModifier {
    let tint: Color?
    let interactive: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let base: Glass = tint.map { Glass.regular.tint($0) } ?? Glass.regular
            content
                .glassEffect(interactive ? base.interactive() : base, in: Capsule())
        } else {
            fallbackPill(content)
        }
        #else
        fallbackPill(content)
        #endif
    }

    private func fallbackPill(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    if let tint {
                        Capsule().fill(tint.opacity(0.22))
                    }
                }
            }
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.55), Color.white.opacity(0.16)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
            )
    }
}

/// 液态玻璃圆形交互按钮
struct LiquidGlassCircleModifier: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: Circle())
        } else {
            fallbackCircle(content)
        }
        #else
        fallbackCircle(content)
        #endif
    }

    private func fallbackCircle(_ content: Content) -> some View {
        content
            .background(Circle().fill(.ultraThinMaterial))
            .overlay(
                Circle()
                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.8)
            )
    }
}

extension View {
    func liquidGlassCard(cornerRadius: CGFloat = 16, tint: Color? = nil) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, tint: tint))
    }

    func liquidGlassPill(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlassPillModifier(tint: tint, interactive: interactive))
    }

    func liquidGlassCircle() -> some View {
        modifier(LiquidGlassCircleModifier())
    }
}

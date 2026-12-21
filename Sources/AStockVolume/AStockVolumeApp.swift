import AppKit
import SwiftUI

@main
@MainActor
enum AStockVolumeApp {
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var panel: FloatingMenuBarPanel?
    private var hostingView: NSHostingView<AnyView>?
    private var viewModel: MarketViewModel?

    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?

    private let panelWidth: CGFloat = 376

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let vm = MarketViewModel()
        self.viewModel = vm

        setupStatusItem()
        setupPanel(viewModel: vm)
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopEventMonitors()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(
                systemSymbolName: "chart.line.uptrend.xyaxis",
                accessibilityDescription: "A股量能"
            )
            image?.isTemplate = true
            button.image = image
            button.toolTip = "A股量能"
            button.target = self
            button.action = #selector(togglePanel(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        self.statusItem = item
    }

    private func setupPanel(viewModel: MarketViewModel) {
        let panel = FloatingMenuBarPanel(
            contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: 420),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none

        let root = PopoverContentView(viewModel: viewModel)
            .frame(width: panelWidth)
            .fixedSize(horizontal: false, vertical: true)

        let host = SizingHostingView(rootView: AnyView(root))
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        host.onIntrinsicSizeChange = { [weak self] _ in
            self?.updatePanelSizeKeepingTopEdge()
        }

        panel.contentView = host
        self.hostingView = host
        self.panel = panel
    }

    @objc private func togglePanel(_ sender: AnyObject?) {
        guard let panel else { return }
        if panel.isVisible {
            hidePanel()
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        guard let panel, let host = hostingView, let button = statusItem?.button,
              let buttonWindow = button.window else { return }

        viewModel?.refreshIfStale()

        host.layoutSubtreeIfNeeded()
        let contentSize = NSSize(width: panelWidth, height: ceil(host.fittingSize.height))
        panel.setContentSize(contentSize)

        let origin = computePanelOrigin(panelSize: contentSize, button: button, buttonWindow: buttonWindow)
        panel.setFrameOrigin(origin)

        button.highlight(true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.invalidateShadow()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        startEventMonitors()
    }

    private func hidePanel() {
        guard let panel, panel.isVisible else { return }
        stopEventMonitors()
        statusItem?.button?.highlight(false)

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.11
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.panel?.orderOut(nil)
                self?.panel?.alphaValue = 1
            }
        })
    }

    private func updatePanelSizeKeepingTopEdge() {
        guard let panel, let host = hostingView else { return }
        let targetHeight = ceil(host.fittingSize.height)
        guard targetHeight > 0 else { return }

        let oldFrame = panel.frame
        if abs(oldFrame.height - targetHeight) < 1 && abs(oldFrame.width - panelWidth) < 1 {
            return
        }

        var newFrame = oldFrame
        newFrame.size = NSSize(width: panelWidth, height: targetHeight)
        newFrame.origin.y = oldFrame.maxY - targetHeight

        if let button = statusItem?.button, let buttonWindow = button.window {
            let anchorOrigin = computePanelOrigin(panelSize: newFrame.size, button: button, buttonWindow: buttonWindow)
            newFrame.origin.x = anchorOrigin.x
            newFrame.origin.y = anchorOrigin.y
        }

        panel.setFrame(newFrame, display: true)
        panel.invalidateShadow()
    }

    private func computePanelOrigin(panelSize: NSSize, button: NSStatusBarButton, buttonWindow: NSWindow) -> NSPoint {
        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        let buttonRectOnScreen = buttonWindow.convertToScreen(buttonRectInWindow)

        var x = round(buttonRectOnScreen.midX - panelSize.width / 2)
        let y = round(buttonRectOnScreen.minY - panelSize.height - 6)

        if let screen = buttonWindow.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            let margin: CGFloat = 8
            if x + panelSize.width > visible.maxX - margin {
                x = visible.maxX - margin - panelSize.width
            }
            if x < visible.minX + margin {
                x = visible.minX + margin
            }
        }
        return NSPoint(x: x, y: y)
    }

    private func startEventMonitors() {
        stopEventMonitors()

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                let mouseLoc = NSEvent.mouseLocation
                // 如果点击在状态栏按钮自身上，交由 togglePanel 处理，避免先收起再立刻打开
                if let button = self.statusItem?.button, let buttonWindow = button.window {
                    let btnScreen = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
                    if btnScreen.contains(mouseLoc) {
                        return
                    }
                }
                if !panel.frame.contains(mouseLoc) {
                    self.hidePanel()
                }
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.hidePanel()
                return nil
            }
            return event
        }
    }

    private func stopEventMonitors() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
    }
}

private final class FloatingMenuBarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class SizingHostingView<Content: View>: NSHostingView<Content> {
    var onIntrinsicSizeChange: ((NSSize) -> Void)?
    private var lastReportedSize: NSSize = .zero

    override func layout() {
        super.layout()
        let size = fittingSize
        if abs(size.height - lastReportedSize.height) >= 1 || abs(size.width - lastReportedSize.width) >= 1 {
            lastReportedSize = size
            DispatchQueue.main.async { [weak self] in
                self?.onIntrinsicSizeChange?(size)
            }
        }
    }
}

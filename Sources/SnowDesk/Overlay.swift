import AppKit
import SpriteKit

/// Прозрачное окно на весь экран поверх остальных окон.
final class OverlayWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class OverlayView: SKView {
    var onEscape: (() -> Void)?
    private var snow: SnowScene? { scene as? SnowScene }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) { snow?.handleMouseDown(event) }
    override func mouseDragged(with event: NSEvent) { snow?.handleMouseDragged(event) }
    override func mouseUp(with event: NSEvent) { snow?.handleMouseUp(event) }
    override func rightMouseDown(with event: NSEvent) { snow?.handleRightMouseDown(event) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape?() } // Esc
    }
}

final class Overlay {
    let window: OverlayWindow
    let view: OverlayView
    let scene: SnowScene

    init(screen: NSScreen, onEscape: @escaping () -> Void) {
        window = OverlayWindow(screen: screen)
        view = OverlayView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.allowsTransparency = true
        view.preferredFramesPerSecond = 60
        view.ignoresSiblingOrder = false
        view.onEscape = onEscape
        scene = SnowScene(screen: screen)
        window.contentView = view
        view.presentScene(scene)
        window.orderFrontRegardless()
    }

    func setPlayMode(_ on: Bool) {
        window.ignoresMouseEvents = !on
        scene.playMode = on
        if on {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(view)
        } else {
            window.orderFrontRegardless()
        }
    }

    func close() {
        view.presentScene(nil)
        window.orderOut(nil)
        window.close()
    }
}

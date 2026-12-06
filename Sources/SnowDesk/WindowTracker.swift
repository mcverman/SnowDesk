import AppKit
import CoreGraphics

struct TrackedWindow {
    let id: Int
    /// Рамка в глобальных координатах Cocoa (начало — левый нижний угол основного экрана, y вверх).
    let frame: CGRect
}

/// Раз в ~1/30 секунды читает список окон (передний план → задний).
/// Нужны только рамки окон — разрешение на запись экрана не требуется.
final class WindowTracker {
    static let shared = WindowTracker()
    private(set) var windows: [TrackedWindow] = []
    private(set) var version = 0
    private(set) var fetchTime: CFTimeInterval = 0

    func refreshIfNeeded(now: CFTimeInterval) {
        guard now - fetchTime >= 1.0 / 30.0 else { return }
        fetchTime = now
        windows = WindowTracker.fetch()
        version += 1
    }

    private static func fetch() -> [TrackedWindow] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return [] }
        let myPID = Int(ProcessInfo.processInfo.processIdentifier)
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var result: [TrackedWindow] = []
        for info in list {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            if let pid = info[kCGWindowOwnerPID as String] as? Int, pid == myPID { continue }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha < 0.1 { continue }
            guard let id = info[kCGWindowNumber as String] as? Int,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }
            if r.width < 80 || r.height < 40 { continue }
            let cocoa = CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
            result.append(TrackedWindow(id: id, frame: cocoa))
        }
        return result
    }
}

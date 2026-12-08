import AppKit
import CoreGraphics

struct TrackedWindow {
    let id: Int
    /// Рамка в глобальных координатах Cocoa (начало — левый нижний угол основного экрана, y вверх).
    let frame: CGRect
    /// Окно свёрнуто в боковую полосу Stage Manager: на экране только его наклонённая миниатюра.
    let inStrip: Bool
}

/// Раз в ~1/30 секунды читает список окон (передний план → задний).
/// Нужны только рамки окон — разрешение на запись экрана не требуется.
final class WindowTracker {
    static let shared = WindowTracker()
    private(set) var windows: [TrackedWindow] = []
    private(set) var version = 0
    private(set) var fetchTime: CFTimeInterval = 0

    /// Включён ли Stage Manager (`defaults read com.apple.WindowManager GloballyEnabled`).
    private(set) var stageManager = false
    /// Включено ли автоскрытие Dock.
    private(set) var dockAutohide = false
    private var prefsTime: CFTimeInterval = -100

    func refreshIfNeeded(now: CFTimeInterval) {
        if now - prefsTime >= 2 {
            prefsTime = now
            stageManager = WindowTracker.pref("GloballyEnabled", "com.apple.WindowManager")
            dockAutohide = WindowTracker.pref("autohide", "com.apple.dock")
        }
        guard now - fetchTime >= 1.0 / 30.0 else { return }
        fetchTime = now
        windows = fetch()
        version += 1
    }

    private static func pref(_ key: String, _ domain: String) -> Bool {
        CFPreferencesAppSynchronize(domain as CFString)
        guard let v = CFPreferencesCopyAppValue(key as CFString, domain as CFString) else { return false }
        return (v as? Bool) ?? ((v as? Int).map { $0 != 0 } ?? false)
    }

    private func fetch() -> [TrackedWindow] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return [] }
        let myPID = Int(ProcessInfo.processInfo.processIdentifier)
        let screens = NSScreen.screens
        let primaryHeight = screens.first?.frame.height ?? 0

        // Stage Manager кладёт поверх каждой миниатюры в полосе своё прозрачное окно
        // («Gesture Blocking Overlay») с той же рамкой. Сами эти окна снег не держат.
        var stripRects: [CGRect] = []
        if stageManager {
            for info in list where (info[kCGWindowOwnerName as String] as? String) == "WindowManager" {
                if let b = info[kCGWindowBounds as String] as? NSDictionary,
                   let r = CGRect(dictionaryRepresentation: b as CFDictionary) { stripRects.append(r) }
            }
        }

        var result: [TrackedWindow] = []
        for info in list {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            if let pid = info[kCGWindowOwnerPID as String] as? Int, pid == myPID { continue }
            if (info[kCGWindowOwnerName as String] as? String) == "WindowManager" { continue }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha < 0.1 { continue }
            guard let id = info[kCGWindowNumber as String] as? Int,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }
            if r.width < 80 || r.height < 40 { continue }
            let cocoa = CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
            let strip = stageManager && WindowTracker.isStripThumbnail(r, cocoa: cocoa, stripRects: stripRects, screens: screens)
            result.append(TrackedWindow(id: id, frame: cocoa, inStrip: strip))
        }
        return result
    }

    /// Миниатюра в полосе Stage Manager: её рамка совпадает с оверлеем WindowManager,
    /// или это маленькое окно, прижатое к левому/правому краю экрана.
    private static func isStripThumbnail(_ r: CGRect, cocoa: CGRect, stripRects: [CGRect], screens: [NSScreen]) -> Bool {
        if stripRects.contains(where: {
            abs($0.minX - r.minX) < 3 && abs($0.minY - r.minY) < 3 &&
            abs($0.width - r.width) < 3 && abs($0.height - r.height) < 3
        }) { return true }
        // Запасной признак — только если оверлеев не нашлось (иначе не трогаем обычные маленькие окна).
        guard stripRects.isEmpty, r.width < 260 && r.height < 320 else { return false }
        for s in screens where s.frame.intersects(cocoa) {
            if cocoa.minX - s.frame.minX < 40 || s.frame.maxX - cocoa.maxX < 40 { return true }
        }
        return false
    }
}

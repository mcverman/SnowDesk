import AppKit
import Carbon
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var overlays: [Overlay] = []
    private var hotKey: HotKey?
    private var playMode = false
    private let settings = Settings.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            if let img = NSImage(systemSymbolName: "snowflake", accessibilityDescription: "Снег") {
                img.isTemplate = true
                button.image = img
            } else {
                button.title = "❄︎"
            }
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        buildOverlays()
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        // ⌃⌥S — включить/выключить режим игры
        hotKey = HotKey(keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(controlKey | optionKey)) { [weak self] in
            self?.togglePlay()
        }
    }

    private func buildOverlays() {
        overlays.forEach { $0.close() }
        overlays = NSScreen.screens.map { Overlay(screen: $0) { [weak self] in self?.setPlay(false) } }
        if playMode { overlays.forEach { $0.setPlayMode(true) } }
    }

    @objc private func screensChanged() { buildOverlays() }

    private func overlayUnderMouse() -> Overlay? {
        let m = NSEvent.mouseLocation
        return overlays.first { $0.window.frame.contains(m) } ?? overlays.first
    }

    // MARK: - Меню

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(item(settings.snowing ? "Остановить снегопад" : "Пусть идёт снег", #selector(toggleSnow)))

        let intensity = NSMenuItem(title: "Сила снегопада", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (i, name) in Settings.intensityNames.enumerated() {
            let it = item(name, #selector(setIntensity(_:)))
            it.tag = i
            it.state = settings.intensity == i ? .on : .off
            sub.addItem(it)
        }
        intensity.submenu = sub
        menu.addItem(intensity)

        let wind = NSMenuItem(title: "Ветер", action: nil, keyEquivalent: "")
        let wsub = NSMenu()
        for (i, name) in Settings.windNames.enumerated() {
            let it = item(name, #selector(setWind(_:)))
            it.tag = i
            it.state = settings.wind == i ? .on : .off
            wsub.addItem(it)
        }
        wind.submenu = wsub
        menu.addItem(wind)

        menu.addItem(toggle("Сугробы на окнах", settings.drifts, #selector(toggleDrifts)))
        menu.addItem(toggle("Гирлянда", settings.garland, #selector(toggleGarland)))
        menu.addItem(toggle("Снег разлетается от курсора", settings.cursorWind, #selector(toggleCursor)))

        menu.addItem(.separator())
        menu.addItem(toggle("Режим игры  (⌃⌥S)", playMode, #selector(togglePlayAction)))
        menu.addItem(item("Слепить снеговика", #selector(makeSnowman)))
        menu.addItem(item("Стряхнуть снег с окон", #selector(shake)))
        menu.addItem(item("Растопить всё", #selector(melt)))

        menu.addItem(.separator())
        if #available(macOS 13.0, *) {
            menu.addItem(toggle("Запускать при входе", SMAppService.mainApp.status == .enabled, #selector(toggleLogin)))
        }
        menu.addItem(NSMenuItem(title: "Выйти", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: "")
        it.target = self
        return it
    }

    private func toggle(_ title: String, _ on: Bool, _ action: Selector) -> NSMenuItem {
        let it = item(title, action)
        it.state = on ? .on : .off
        return it
    }

    private func apply() { overlays.forEach { $0.scene.applySettings() } }

    @objc private func toggleSnow() { settings.snowing.toggle(); apply() }
    @objc private func setIntensity(_ sender: NSMenuItem) { settings.intensity = sender.tag; apply() }
    @objc private func setWind(_ sender: NSMenuItem) { settings.wind = sender.tag; apply() }
    @objc private func toggleDrifts() { settings.drifts.toggle(); apply() }
    @objc private func toggleGarland() { settings.garland.toggle(); apply() }
    @objc private func toggleCursor() { settings.cursorWind.toggle(); apply() }
    @objc private func togglePlayAction() { togglePlay() }
    @objc private func makeSnowman() { overlayUnderMouse()?.scene.spawnSnowman() }
    @objc private func shake() { overlays.forEach { $0.scene.shakeAll() } }
    @objc private func melt() { overlays.forEach { $0.scene.meltAll() } }

    @objc private func toggleLogin() {
        if #available(macOS 13.0, *) {
            do {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                } else {
                    try SMAppService.mainApp.register()
                }
            } catch {
                NSSound.beep()
            }
        }
    }

    // MARK: - Режим игры

    private func togglePlay() { setPlay(!playMode) }

    private func setPlay(_ on: Bool) {
        playMode = on
        if on { NSApp.activate(ignoringOtherApps: true) }
        overlays.forEach { $0.setPlayMode(on) }
        if !on { NSApp.deactivate() }
    }
}

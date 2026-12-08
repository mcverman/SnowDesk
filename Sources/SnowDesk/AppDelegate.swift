import AppKit
import Carbon
import ServiceManagement

/// Пункт меню, который сам вызывает замыкание.
final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, state on: Bool? = nil, key: String = "", _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
        if let on = on { state = on ? .on : .off }
    }

    required init(coder: NSCoder) { fatalError("not supported") }

    @objc private func fire() { handler() }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var overlays: [Overlay] = []
    private var hotKey: HotKey?
    private var clickMonitor: Any?
    private var visitTimer: Timer?
    private var nextVisit = Date().addingTimeInterval(.random(in: 60...150))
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
        // Клик по сугробу в любом приложении выбивает горсть снежинок.
        // Глобальный монитор кликов мыши не требует особых разрешений и ничего не перехватывает.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            guard let self = self else { return }
            let m = NSEvent.mouseLocation
            self.overlays.first { $0.window.frame.contains(m) }?.scene.knockSnow(atGlobal: m)
        }
        visitTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.visitTick()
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

    // MARK: - Пингвин

    private func visitTick() {
        guard settings.visitors, Date() >= nextVisit else { return }
        nextVisit = Date().addingTimeInterval(.random(in: 150...330))
        summonVisitor()
    }

    @discardableResult
    private func summonVisitor() -> Bool {
        guard !overlays.contains(where: { $0.scene.hasVisitor }) else { return false }
        let withSnowmen = overlays.filter { $0.scene.hasSnowmen }
        let pool = (withSnowmen.isEmpty ? overlays : withSnowmen).shuffled()
        return pool.contains { $0.scene.summonVisitor() }
    }

    // MARK: - Меню

    private func radio(_ title: String, _ names: [String], _ current: Int, _ set: @escaping (Int) -> Void) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (i, name) in names.enumerated() {
            sub.addItem(ActionItem(name, state: current == i) { [weak self] in set(i); self?.apply() })
        }
        parent.submenu = sub
        return parent
    }

    private func check(_ title: String, _ on: Bool, _ set: @escaping (Bool) -> Void) -> NSMenuItem {
        ActionItem(title, state: on) { [weak self] in set(!on); self?.apply() }
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        items.forEach { sub.addItem($0) }
        parent.submenu = sub
        return parent
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let st = settings
        menu.removeAllItems()
        menu.addItem(check(st.snowing ? "Остановить снегопад" : "Пусть идёт снег", st.snowing) { st.snowing = $0 })
        menu.items.last?.state = .off

        menu.addItem(submenu("Снег", [
            radio("Интенсивность", Settings.intensityNames, st.intensity) { st.intensity = $0 },
            radio("Размер снежинок", Settings.flakeSizeNames, st.flakeSize) { st.flakeSize = $0 },
            radio("Скорость падения", Settings.fallSpeedNames, st.fallSpeed) { st.fallSpeed = $0 },
            radio("Ветер", Settings.windNames, st.wind) { st.wind = $0 },
            radio("Сила ветра", Settings.windStrengthNames, st.windStrength) { st.windStrength = $0 },
            radio("Высота сугробов", Settings.driftHeightNames, st.driftHeight) { st.driftHeight = $0 },
            .separator(),
            check("Сугробы на окнах", st.drifts) { st.drifts = $0 },
            check("Снег разлетается от курсора", st.cursorWind) { st.cursorWind = $0 },
            check("Курсор оставляет следы в сугробах", st.cursorDrifts) { st.cursorDrifts = $0 },
            .separator(),
            ActionItem("Очистить снег") { [weak self] in self?.overlays.forEach { $0.scene.clearSnow() } },
        ]))

        menu.addItem(submenu("Гирлянда", [
            check("Включена", st.garland) { st.garland = $0 },
            .separator(),
            radio("Цвета", Settings.garlandSchemeNames, st.garlandScheme) { st.garlandScheme = $0 },
            radio("Мигание", Settings.garlandModeNames, st.garlandMode) { st.garlandMode = $0 },
            radio("Скорость", Settings.garlandSpeedNames, st.garlandSpeed) { st.garlandSpeed = $0 },
            radio("Яркость", Settings.garlandBrightnessNames, st.garlandBrightness) { st.garlandBrightness = $0 },
        ]))

        menu.addItem(submenu("Пингвин", [
            ActionItem("Пингвин в гостях", state: st.visitors) { [weak self] in
                st.visitors.toggle()
                if !st.visitors { self?.overlays.forEach { $0.scene.dismissVisitor() } }
            },
            ActionItem("Позвать сейчас") { [weak self] in
                if self?.summonVisitor() == false { NSSound.beep() }
            },
        ]))

        menu.addItem(.separator())
        menu.addItem(ActionItem("Режим игры  (⌃⌥S)", state: playMode) { [weak self] in self?.togglePlay() })
        menu.addItem(ActionItem("Слепить снеговика") { [weak self] in self?.overlayUnderMouse()?.scene.spawnSnowman() })
        menu.addItem(ActionItem("Стряхнуть снег с окон") { [weak self] in self?.overlays.forEach { $0.scene.shakeAll() } })
        menu.addItem(ActionItem("Растопить всё") { [weak self] in self?.overlays.forEach { $0.scene.meltAll() } })

        menu.addItem(.separator())
        if #available(macOS 13.0, *) {
            menu.addItem(ActionItem("Запускать при входе", state: SMAppService.mainApp.status == .enabled) {
                do {
                    if SMAppService.mainApp.status == .enabled {
                        try SMAppService.mainApp.unregister()
                    } else {
                        try SMAppService.mainApp.register()
                    }
                } catch {
                    NSSound.beep()
                }
            })
        }
        menu.addItem(NSMenuItem(title: "Выйти", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func apply() { overlays.forEach { $0.scene.applySettings() } }

    // MARK: - Режим игры

    private func togglePlay() { setPlay(!playMode) }

    private func setPlay(_ on: Bool) {
        playMode = on
        if on { NSApp.activate(ignoringOtherApps: true) }
        overlays.forEach { $0.setPlayMode(on) }
        if !on { NSApp.deactivate() }
    }
}

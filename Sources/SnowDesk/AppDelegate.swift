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
        // Клик в любом месте экрана: туда летит снежок и разбивается облачком снега.
        // Глобальный монитор кликов мыши не требует особых разрешений и ничего не перехватывает:
        // клик, как обычно, достаётся приложению под курсором.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            guard let self = self else { return }
            let m = NSEvent.mouseLocation
            self.overlays.first { $0.window.frame.contains(m) }?.scene.handleGlobalClick(m)
        }
        scheduleNextVisit(first: true)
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

    // MARK: - Гномики

    private func scheduleNextVisit(first: Bool = false) {
        let range = Settings.gnomeIntervals[settings.gnomeFrequency]
        let k = first ? Double.random(in: 0.3...0.6) : 1
        nextVisit = Date().addingTimeInterval(Double.random(in: range) * k)
    }

    private func visitTick() {
        guard settings.gnomes, Date() >= nextVisit else { return }
        scheduleNextVisit()
        summonGnomes()
    }

    @discardableResult
    private func summonGnomes() -> Bool {
        guard !overlays.contains(where: { $0.scene.hasCrew }) else { return false }
        let withSnowmen = overlays.filter { $0.scene.hasSnowmen }
        let pool = (withSnowmen.isEmpty || Bool.random() ? overlays : withSnowmen).shuffled()
        return pool.contains { $0.scene.summonGnomes() }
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
            radio("Сугробы на окнах", Settings.driftHeightNames, st.driftHeight) { st.driftHeight = $0 },
            .separator(),
            check("Снег на окнах", st.drifts) { st.drifts = $0 },
            check("Снег разлетается от курсора", st.cursorWind) { st.cursorWind = $0 },
            radio("Сугробы внизу (над Dock)", Settings.groundHeightNames, st.groundHeight) { st.groundHeight = $0 },
            check("Курсор оставляет следы в сугробах", st.cursorDrifts) { st.cursorDrifts = $0 },
            check("Снежки по клику", st.clickSnowballs) { st.clickSnowballs = $0 },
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

        menu.addItem(submenu("Снежные гномики", [
            ActionItem("Прибегают в гости", state: st.gnomes) { [weak self] in
                st.gnomes.toggle()
                if st.gnomes { self?.scheduleNextVisit(first: true) } else { self?.overlays.forEach { $0.scene.dismissGnomes() } }
            },
            radio("Частота", Settings.gnomeFrequencyNames, st.gnomeFrequency) { [weak self] in
                st.gnomeFrequency = $0
                self?.scheduleNextVisit(first: true)
            },
            .separator(),
            ActionItem("Позвать сейчас") { [weak self] in
                if self?.summonGnomes() == false { NSSound.beep() }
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

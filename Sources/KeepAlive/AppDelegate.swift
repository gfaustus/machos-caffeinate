import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = PowerController()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    private var loginItemError: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        statusItem.button?.toolTip = "KeepAlive"
        controller.onStateChange = { [weak self] in
            self?.rebuildMenu()
        }
        rebuildMenu()
        controller.startMonitoring()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutDown()
    }

    func menuWillOpen(_ menu: NSMenu) {
        controller.refresh()
    }

    private func rebuildMenu() {
        menu.removeAllItems()
        updateStatusIcon()

        menu.addItem(statusItem(
            title: chargerStatusTitle,
            symbol: controller.state.chargerSleepDisabled == true ? "bolt.circle.fill" : "bolt.circle"
        ))
        menu.addItem(statusItem(title: caffeinateStatusTitle, symbol: "cup.and.saucer"))
        menu.addItem(statusItem(
            title: "System idle sleep prevented: \(yesNo(controller.state.systemIdleSleepPrevented))",
            symbol: "desktopcomputer"
        ))
        menu.addItem(statusItem(
            title: "Display sleep prevented: \(yesNo(controller.state.displayIdleSleepPrevented))",
            symbol: "display"
        ))

        menu.addItem(.separator())
        menu.addItem(sectionHeader("Keep Awake"))
        menu.addItem(startMenuItem())

        let stopItem = item(title: "Stop This App's Caffeinate", symbol: "stop.fill", action: #selector(stopCaffeinate))
        stopItem.isEnabled = controller.caffeinateProcess != nil
        menu.addItem(stopItem)
        menu.addItem(flagsMenuItem())

        menu.addItem(.separator())
        menu.addItem(sectionHeader("Display"))
        menu.addItem(allowDisplaySleepItem())
        menu.addItem(item(title: "Sleep Display Now", symbol: "moon.fill", action: #selector(sleepDisplayNow)))

        menu.addItem(.separator())
        menu.addItem(sectionHeader("System Sleep (Admin)"))
        menu.addItem(chargerSleepActionItem())
        menu.addItem(closedLidActionItem())

        if let lastError = controller.sleepSettingError ?? controller.lastError {
            menu.addItem(.separator())
            let errorItem = statusItem(title: "Error: \(lastError)", symbol: "exclamationmark.triangle.fill")
            errorItem.toolTip = lastError
            menu.addItem(errorItem)
        }

        if let loginItemError {
            menu.addItem(.separator())
            let errorItem = statusItem(title: "Error: \(loginItemError)", symbol: "exclamationmark.triangle.fill")
            errorItem.toolTip = loginItemError
            menu.addItem(errorItem)
        }

        menu.addItem(.separator())
        menu.addItem(loginItemMenuItem())
        menu.addItem(item(title: "Refresh Status", symbol: "arrow.clockwise", action: #selector(refresh)))
        menu.addItem(item(title: "Quit KeepAlive", symbol: "power", action: #selector(quit)))
    }

    private var chargerStatusTitle: String {
        switch controller.state.chargerSleepDisabled {
        case true: "Charger sleep: Disabled (pmset sleep 0)"
        case false: "Charger sleep: Enabled (pmset sleep \(controller.state.chargerSleepMinutes ?? 1))"
        case nil: "Charger sleep: Unknown"
        }
    }

    private var caffeinateStatusTitle: String {
        let count = controller.state.activeCaffeinateProcessCount
        guard count > 0 else { return "Caffeinate: Inactive" }
        let ownership = controller.appCaffeinateIsActive ? ", this app active" : ""
        return "Caffeinate: Active (\(count) process\(count == 1 ? "" : "es")\(ownership))"
    }

    private func startMenuItem() -> NSMenuItem {
        let isActive = controller.appCaffeinateIsActive
        let parent = item(
            title: isActive ? "Restart Caffeinate" : "Start Caffeinate",
            symbol: isActive ? "arrow.clockwise.circle.fill" : "play.fill"
        )
        parent.state = isActive ? .on : .off
        let submenu = NSMenu()
        let durations: [(String, Int)] = [
            ("Indefinitely", -1),
            ("5 minutes", 5 * 60),
            ("15 minutes", 15 * 60),
            ("30 minutes", 30 * 60),
            ("1 hour", 60 * 60),
            ("2 hours", 2 * 60 * 60),
            ("4 hours", 4 * 60 * 60),
            ("8 hours", 8 * 60 * 60)
        ]
        for (title, seconds) in durations {
            let durationItem = NSMenuItem(title: title, action: #selector(startCaffeinate(_:)), keyEquivalent: "")
            durationItem.target = self
            durationItem.tag = seconds
            submenu.addItem(durationItem)
        }
        parent.submenu = submenu
        return parent
    }

    private func flagsMenuItem() -> NSMenuItem {
        let parent = item(title: "Caffeinate Assertions", symbol: "checklist")
        let submenu = NSMenu()
        for (index, flag) in CaffeinateFlag.allCases.enumerated() {
            let flagItem = NSMenuItem(title: flag.title, action: #selector(toggleFlag(_:)), keyEquivalent: "")
            flagItem.target = self
            flagItem.tag = index
            flagItem.state = controller.flagSelection.contains(flag) ? .on : .off
            submenu.addItem(flagItem)
        }
        parent.submenu = submenu
        return parent
    }

    private func allowDisplaySleepItem() -> NSMenuItem {
        let allowed = controller.flagSelection.allowsDisplaySleep
        let menuItem = item(title: "Allow Display Sleep", symbol: "display", action: #selector(toggleAllowDisplaySleep))
        menuItem.state = allowed ? .on : .off
        menuItem.toolTip = "Lets the screen sleep on its normal timer while Caffeinate keeps the Mac awake."
        return menuItem
    }

    private func sectionHeader(_ title: String) -> NSMenuItem {
        if #available(macOS 14.0, *) {
            return NSMenuItem.sectionHeader(title: title)
        }
        let header = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        header.isEnabled = false
        return header
    }

    private func chargerSleepActionItem() -> NSMenuItem {
        let isDisabled = controller.state.chargerSleepDisabled == true
        let title = isDisabled ? "Re-enable Charger Sleep (Admin)" : "Disable Charger Sleep (Admin)"
        let actionItem = item(title: title, symbol: isDisabled ? "lock.open.fill" : "lock.fill", action: #selector(toggleChargerSleep))
        actionItem.isEnabled = !controller.isChangingSleepSetting && controller.state.chargerSleepDisabled != nil
        return actionItem
    }

    private func closedLidActionItem() -> NSMenuItem {
        let isDisabled = controller.state.systemSleepDisabled
        let title = isDisabled == nil ? "Keep Awake With Lid Closed (Status Unknown)" : "Keep Awake With Lid Closed (Admin)"
        let actionItem = item(title: title, symbol: "wifi", action: #selector(toggleClosedLidAwake))
        actionItem.state = isDisabled == true ? .on : .off
        actionItem.isEnabled = !controller.isChangingSleepSetting && isDisabled != nil
        actionItem.toolTip = "Keeps the Mac awake on battery and charger. Turn off to restore normal system sleep."
        return actionItem
    }

    private func loginItemMenuItem() -> NSMenuItem {
        let service = SMAppService.mainApp
        let title: String
        let symbol: String

        switch service.status {
        case .enabled:
            title = "Launch at Login"
            symbol = "checkmark.circle.fill"
        case .requiresApproval:
            title = "Launch at Login (Approval Required)"
            symbol = "exclamationmark.circle"
        case .notFound:
            title = "Register Launch at Login"
            symbol = "circle"
        case .notRegistered:
            title = "Launch at Login"
            symbol = "circle"
        @unknown default:
            title = "Launch at Login (Unknown)"
            symbol = "questionmark.circle"
        }

        let menuItem = item(title: title, symbol: symbol, action: #selector(toggleLaunchAtLogin))
        menuItem.state = service.status == .enabled ? .on : .off
        menuItem.toolTip = loginItemError
        return menuItem
    }

    private func updateStatusIcon() {
        let active = controller.appCaffeinateIsActive
            || controller.state.chargerSleepDisabled == true
            || controller.state.systemSleepDisabled == true
        let symbol = active ? "cup.and.saucer.fill" : "cup.and.saucer"
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "KeepAlive")
        statusItem.button?.image?.isTemplate = true
    }

    private func statusItem(title: String, symbol: String) -> NSMenuItem {
        let menuItem = item(title: title, symbol: symbol)
        menuItem.isEnabled = false
        return menuItem
    }

    private func item(title: String, symbol: String, action: Selector? = nil) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: "")
        menuItem.target = action == nil ? nil : self
        menuItem.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return menuItem
    }

    private func yesNo(_ value: Bool) -> String {
        value ? "Yes" : "No"
    }

    @objc private func startCaffeinate(_ sender: NSMenuItem) {
        let duration: KeepAliveDuration = sender.tag < 0 ? .indefinite : .seconds(sender.tag)
        controller.startCaffeinate(for: duration)
    }

    @objc private func stopCaffeinate() {
        controller.stopCaffeinate()
    }

    @objc private func toggleFlag(_ sender: NSMenuItem) {
        guard CaffeinateFlag.allCases.indices.contains(sender.tag) else { return }
        controller.toggleFlag(CaffeinateFlag.allCases[sender.tag])
    }

    @objc private func toggleAllowDisplaySleep() {
        controller.setAllowsDisplaySleep(!controller.flagSelection.allowsDisplaySleep)
    }

    @objc private func sleepDisplayNow() {
        controller.sleepDisplayNow()
    }

    @objc private func toggleChargerSleep() {
        guard let isDisabled = controller.state.chargerSleepDisabled else { return }
        controller.setSleepDisabled(!isDisabled, for: .chargerIdle)
    }

    @objc private func toggleClosedLidAwake() {
        guard let isDisabled = controller.state.systemSleepDisabled else { return }
        controller.setSleepDisabled(!isDisabled, for: .system)
    }

    @objc private func refresh() {
        controller.refresh()
        rebuildMenu()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp

        do {
            switch service.status {
            case .enabled:
                try service.unregister()
            case .notRegistered, .notFound:
                try service.register()
            case .requiresApproval:
                SMAppService.openSystemSettingsLoginItems()
            @unknown default:
                loginItemError = "macOS returned an unknown login item state."
            }
            loginItemError = nil
        } catch {
            loginItemError = "Unable to update Launch at Login: \(error.localizedDescription)"
        }

        rebuildMenu()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
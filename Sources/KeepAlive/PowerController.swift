import Foundation

enum CaffeinateFlag: String, CaseIterable {
    case display = "-d"
    case idleSystem = "-i"
    case disk = "-m"
    case system = "-s"
    case userActive = "-u"

    var title: String {
        switch self {
        case .display: "Prevent display sleep (-d)"
        case .idleSystem: "Prevent idle system sleep (-i)"
        case .disk: "Prevent disk idle (-m)"
        case .system: "Prevent system sleep on charger (-s)"
        case .userActive: "Declare user active (-u)"
        }
    }
}

struct CaffeinateFlagSelection: Equatable {
    static let defaultsKey = "caffeinateFlags"
    static let defaultFlags: Set<CaffeinateFlag> = [.idleSystem]

    private(set) var flags: Set<CaffeinateFlag>

    init(flags: Set<CaffeinateFlag> = Self.defaultFlags) {
        self.flags = flags
    }

    static func load(from defaults: UserDefaults) -> CaffeinateFlagSelection {
        guard let stored = defaults.stringArray(forKey: defaultsKey) else {
            return CaffeinateFlagSelection()
        }
        return CaffeinateFlagSelection(flags: Set(stored.compactMap(CaffeinateFlag.init(rawValue:))))
    }

    func save(to defaults: UserDefaults) {
        defaults.set(flags.map(\.rawValue).sorted(), forKey: Self.defaultsKey)
    }

    func contains(_ flag: CaffeinateFlag) -> Bool {
        flags.contains(flag)
    }

    mutating func toggle(_ flag: CaffeinateFlag) {
        if flags.contains(flag) {
            flags.remove(flag)
        } else {
            flags.insert(flag)
        }
    }

    // Both -d and -u keep the screen on, so display sleep needs both cleared.
    var allowsDisplaySleep: Bool {
        !flags.contains(.display) && !flags.contains(.userActive)
    }

    mutating func setAllowsDisplaySleep(_ allowed: Bool) {
        if allowed {
            flags.subtract([.display, .userActive])
        } else {
            flags.insert(.display)
        }
    }

    func caffeinateArguments(for duration: KeepAliveDuration, waitingFor processID: Int32) -> [String] {
        var arguments = flags.isEmpty
            ? [CaffeinateFlag.idleSystem.rawValue]
            : flags.map(\.rawValue).sorted()
        if case .seconds(let seconds) = duration {
            arguments += ["-t", String(seconds)]
        }
        return arguments + ["-w", String(processID)]
    }
}

enum KeepAliveDuration: Equatable {
    case indefinite
    case seconds(Int)

    /// The duration still left of a run that began at `start`, or nil once it has elapsed.
    func remaining(since start: Date, now: Date = Date()) -> KeepAliveDuration? {
        guard case .seconds(let seconds) = self else { return .indefinite }
        let left = seconds - Int(now.timeIntervalSince(start).rounded(.down))
        return left > 0 ? .seconds(left) : nil
    }

    var title: String {
        switch self {
        case .indefinite: "Indefinitely"
        case .seconds(let seconds) where seconds < 3600: "\(seconds / 60) minutes"
        case .seconds(let seconds): "\(seconds / 3600) hour\(seconds == 3600 ? "" : "s")"
        }
    }
}

enum SleepSetting {
    case chargerIdle
    case system

    func pmsetArguments(disabled: Bool) -> [String] {
        switch self {
        case .chargerIdle: ["-c", "sleep", disabled ? "0" : "1"]
        case .system: ["-a", "disablesleep", disabled ? "1" : "0"]
        }
    }
}

@MainActor
final class PowerController {
    var onStateChange: (() -> Void)?

    private(set) var state = PowerState(
        chargerSleepMinutes: nil,
        assertions: [:],
        caffeinateProcessIDs: []
    )
    private(set) var caffeinateProcess: Process?
    private(set) var lastError: String?
    private(set) var sleepSettingError: String?
    private(set) var isChangingSleepSetting = false
    private(set) var flagSelection: CaffeinateFlagSelection

    private let defaults: UserDefaults
    private var refreshTimer: Timer?
    private var refreshInProgress = false
    private var activeRun: (duration: KeepAliveDuration, start: Date)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        flagSelection = CaffeinateFlagSelection.load(from: defaults)
    }

    var appCaffeinateIsActive: Bool {
        guard let processIdentifier = caffeinateProcess?.processIdentifier else { return false }
        return state.caffeinateProcessIDs.contains(processIdentifier)
    }

    func startMonitoring() {
        refresh()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    func refresh() {
        guard !refreshInProgress else { return }
        refreshInProgress = true

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let customResult = Self.run("/usr/bin/pmset", arguments: ["-g", "custom"])
            let liveResult = Self.run("/usr/bin/pmset", arguments: ["-g", "live"])
            let assertionResult = Self.run("/usr/bin/pmset", arguments: ["-g", "assertions"])

            Task { @MainActor in
                guard let self else { return }
                self.refreshInProgress = false
                let systemSleepDisabled = liveResult.status == 0
                    ? PowerStateParser.systemSleepDisabled(from: liveResult.output)
                    : nil

                if customResult.status == 0, assertionResult.status == 0 {
                    self.state = PowerState(
                        chargerSleepMinutes: PowerStateParser.chargerSleepMinutes(from: customResult.output),
                        systemSleepDisabled: systemSleepDisabled,
                        assertions: PowerStateParser.assertions(from: assertionResult.output),
                        caffeinateProcessIDs: PowerStateParser.caffeinateProcessIDs(from: assertionResult.output)
                    )
                    self.lastError = nil
                } else {
                    self.state.systemSleepDisabled = systemSleepDisabled
                    let detail = customResult.status != 0 ? customResult.output : assertionResult.output
                    self.lastError = detail.isEmpty ? "Unable to read power state." : detail
                }

                self.onStateChange?()
            }
        }
    }

    func toggleFlag(_ flag: CaffeinateFlag) {
        updateFlags { $0.toggle(flag) }
    }

    func setAllowsDisplaySleep(_ allowed: Bool) {
        updateFlags { $0.setAllowsDisplaySleep(allowed) }
    }

    func sleepDisplayNow() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Self.run("/usr/bin/pmset", arguments: ["displaysleepnow"])
            Task { @MainActor in
                guard let self else { return }
                if result.status != 0 {
                    let detail = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.lastError = detail.isEmpty ? "Unable to sleep the display." : detail
                    self.onStateChange?()
                }
            }
        }
    }

    func startCaffeinate(for duration: KeepAliveDuration) {
        stopCaffeinate(refreshAfterStopping: false)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        process.arguments = flagSelection.caffeinateArguments(
            for: duration,
            waitingFor: ProcessInfo.processInfo.processIdentifier
        )
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.caffeinateProcess === process {
                    self.caffeinateProcess = nil
                    self.activeRun = nil
                }
                self.refresh()
            }
        }

        do {
            try process.run()
            caffeinateProcess = process
            activeRun = (duration, Date())
            lastError = nil
            refreshSoon()
        } catch {
            caffeinateProcess = nil
            activeRun = nil
            lastError = "Unable to start caffeinate: \(error.localizedDescription)"
            onStateChange?()
        }
    }

    func stopCaffeinate(refreshAfterStopping: Bool = true) {
        guard let process = caffeinateProcess else { return }
        process.terminationHandler = nil
        if process.isRunning {
            process.terminate()
        }
        caffeinateProcess = nil
        activeRun = nil
        if refreshAfterStopping {
            refreshSoon()
        }
    }

    private func updateFlags(_ change: (inout CaffeinateFlagSelection) -> Void) {
        change(&flagSelection)
        flagSelection.save(to: defaults)

        // Apply the new flags to a running session, keeping its remaining time.
        if caffeinateProcess?.isRunning == true,
           let run = activeRun,
           let remaining = run.duration.remaining(since: run.start) {
            startCaffeinate(for: remaining)
        } else {
            onStateChange?()
        }
    }

    func setSleepDisabled(_ disabled: Bool, for setting: SleepSetting) {
        guard !isChangingSleepSetting else { return }
        isChangingSleepSetting = true
        sleepSettingError = nil
        onStateChange?()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let arguments = setting.pmsetArguments(disabled: disabled).joined(separator: " ")
            let source = "do shell script \"/usr/bin/pmset \(arguments)\" with administrator privileges"
            let result = Self.run("/usr/bin/osascript", arguments: ["-e", source])

            Task { @MainActor in
                guard let self else { return }
                self.isChangingSleepSetting = false
                if result.status != 0, !result.output.contains("(-128)") {
                    self.sleepSettingError = result.output.isEmpty
                        ? "Unable to change the sleep setting."
                        : result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                self.refresh()
                self.onStateChange?()
            }
        }
    }

    func shutDown() {
        refreshTimer?.invalidate()
        stopCaffeinate(refreshAfterStopping: false)
    }

    private func refreshSoon() {
        onStateChange?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.refresh()
        }
    }

    nonisolated private static func run(_ path: String, arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        let outputPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = outputPipe
        process.standardError = outputPipe

        do {
            try process.run()
            process.waitUntilExit()
            let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
            return (process.terminationStatus, String(decoding: data, as: UTF8.self))
        } catch {
            return (-1, error.localizedDescription)
        }
    }
}
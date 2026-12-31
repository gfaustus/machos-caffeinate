import Foundation

struct PowerState: Equatable {
    var chargerSleepMinutes: Int?
    var systemSleepDisabled: Bool?
    var assertions: [String: Int]
    var caffeinateProcessIDs: Set<Int32>

    var chargerSleepDisabled: Bool? {
        chargerSleepMinutes.map { $0 == 0 }
    }

    var systemIdleSleepPrevented: Bool {
        assertionIsActive("PreventUserIdleSystemSleep") || assertionIsActive("PreventSystemSleep")
    }

    var displayIdleSleepPrevented: Bool {
        assertionIsActive("PreventUserIdleDisplaySleep")
    }

    var diskIdleSleepPrevented: Bool {
        assertionIsActive("PreventDiskIdle")
    }

    var activeCaffeinateProcessCount: Int {
        caffeinateProcessIDs.count
    }

    private func assertionIsActive(_ name: String) -> Bool {
        assertions[name, default: 0] > 0
    }
}

enum PowerStateParser {
    static func systemSleepDisabled(from output: String) -> Bool? {
        var isInSystemWideSection = false

        for line in output.split(whereSeparator: \Character.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasSuffix(":") {
                isInSystemWideSection = trimmed == "System-wide power settings:"
                continue
            }

            guard isInSystemWideSection else { continue }
            let fields = trimmed.split(whereSeparator: \Character.isWhitespace)
            guard fields.count == 2, fields[0] == "SleepDisabled" else { continue }
            switch fields[1] {
            case "0": return false
            case "1": return true
            default: return nil
            }
        }

        return nil
    }

    static func chargerSleepMinutes(from output: String) -> Int? {
        var isInACPowerSection = false

        for line in output.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasSuffix("Power:") {
                isInACPowerSection = trimmed == "AC Power:"
                continue
            }

            guard isInACPowerSection else { continue }

            let fields = trimmed.split(whereSeparator: \Character.isWhitespace)
            if fields.count == 2, fields[0] == "sleep" {
                return Int(fields[1])
            }
        }

        return nil
    }

    static func assertions(from output: String) -> [String: Int] {
        var result: [String: Int] = [:]
        var isInStatusSection = false

        for line in output.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed == "Assertion status system-wide:" {
                isInStatusSection = true
                continue
            }

            if trimmed == "Listed by owning process:" {
                break
            }

            guard isInStatusSection else { continue }
            let fields = trimmed.split(whereSeparator: \Character.isWhitespace)
            guard fields.count == 2, let value = Int(fields[1]) else { continue }
            result[String(fields[0])] = value
        }

        return result
    }

    static func caffeinateProcessIDs(from output: String) -> Set<Int32> {
        let pattern = #"pid\s+(\d+)\(caffeinate\):"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(output.startIndex..<output.endIndex, in: output)

        return Set(regex.matches(in: output, range: range).compactMap { match in
            guard let captureRange = Range(match.range(at: 1), in: output) else { return nil }
            return Int32(output[captureRange])
        })
    }
}
import XCTest
@testable import KeepAlive

final class PowerStateParserTests: XCTestCase {
    func testParsesChargerSleepSettingOnlyFromACSection() {
        let output = """
        Battery Power:
         sleep                1
         disksleep            10
        AC Power:
         displaysleep         5
         sleep                0
         disksleep            0
        """

        XCTAssertEqual(PowerStateParser.chargerSleepMinutes(from: output), 0)
    }

    func testMissingACSleepSettingIsUnknown() {
        let output = """
        Battery Power:
         sleep                1
        AC Power:
         displaysleep         5
        """

        XCTAssertNil(PowerStateParser.chargerSleepMinutes(from: output))
    }

    func testReadsSystemSleepOverrideIndependentlyOfIdleTimerAndNetworkSettings() {
        let output = """
        System-wide power settings:
         SleepDisabled        0
        Currently in use:
         networkoversleep     0
         sleep                0 (sleep prevented by caffeinate)
         tcpkeepalive         1
        """

        XCTAssertEqual(PowerStateParser.systemSleepDisabled(from: output), false)
        XCTAssertEqual(
            PowerStateParser.systemSleepDisabled(from: output.replacingOccurrences(of: "SleepDisabled        0", with: "SleepDisabled\t1")),
            true
        )
    }

    func testReportsMissingOrInvalidSystemSleepOverrideAsUnknown() {
        XCTAssertNil(PowerStateParser.systemSleepDisabled(from: """
        System-wide power settings:
        Currently in use:
         SleepDisabled 1
        """))
        XCTAssertNil(PowerStateParser.systemSleepDisabled(from: """
        System-wide power settings:
         SleepDisabled 2
        """))
    }

    func testClosedLidToggleUsesSystemOverrideWithoutChangingChargerIdleTimer() {
        XCTAssertEqual(SleepSetting.system.pmsetArguments(disabled: true), ["-a", "disablesleep", "1"])
        XCTAssertEqual(SleepSetting.system.pmsetArguments(disabled: false), ["-a", "disablesleep", "0"])
        XCTAssertEqual(SleepSetting.chargerIdle.pmsetArguments(disabled: true), ["-c", "sleep", "0"])
        XCTAssertEqual(SleepSetting.chargerIdle.pmsetArguments(disabled: false), ["-c", "sleep", "1"])
    }

    func testParsesSystemWideAssertionsAndCaffeinateOwners() {
        let output = """
        2026-07-17 16:53:53 -0700
        Assertion status system-wide:
           BackgroundTask                 0
           PreventUserIdleDisplaySleep    1
           PreventSystemSleep             0
           PreventUserIdleSystemSleep     1
        Listed by owning process:
           pid 20774(caffeinate): [0x1] 00:16:16 PreventUserIdleSystemSleep named: "caffeinate command-line tool"
           pid 20774(caffeinate): [0x2] 00:16:16 PreventUserIdleDisplaySleep named: "caffeinate command-line tool"
           pid 24100(caffeinate): [0x3] 00:01:00 NoIdleSleepAssertion named: "caffeinate command-line tool"
        Kernel Assertions: 0x200=
        """

        let assertions = PowerStateParser.assertions(from: output)

        XCTAssertEqual(assertions["PreventUserIdleDisplaySleep"], 1)
        XCTAssertEqual(assertions["PreventSystemSleep"], 0)
        XCTAssertEqual(assertions["PreventUserIdleSystemSleep"], 1)
        XCTAssertEqual(PowerStateParser.caffeinateProcessIDs(from: output), [20774, 24100])
    }

    func testComputedStatusUsesSystemAssertionsAndSettings() {
        let state = PowerState(
            chargerSleepMinutes: 0,
            assertions: [
                "PreventUserIdleSystemSleep": 1,
                "PreventUserIdleDisplaySleep": 0
            ],
            caffeinateProcessIDs: [100, 200]
        )

        XCTAssertEqual(state.chargerSleepDisabled, true)
        XCTAssertTrue(state.systemIdleSleepPrevented)
        XCTAssertFalse(state.displayIdleSleepPrevented)
        XCTAssertEqual(state.activeCaffeinateProcessCount, 2)
    }
}
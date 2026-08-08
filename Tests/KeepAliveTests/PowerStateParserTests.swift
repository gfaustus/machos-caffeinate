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
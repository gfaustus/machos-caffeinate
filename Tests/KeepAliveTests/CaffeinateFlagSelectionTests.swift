import XCTest
@testable import KeepAlive

final class CaffeinateFlagSelectionTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "KeepAliveTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testFreshInstallKeepsSystemAwakeAndLetsDisplaySleep() {
        let selection = CaffeinateFlagSelection.load(from: defaults)

        XCTAssertTrue(selection.contains(.idleSystem))
        XCTAssertTrue(selection.allowsDisplaySleep)
        XCTAssertEqual(selection.caffeinateArguments(for: .indefinite, waitingFor: 42), ["-i", "-w", "42"])
    }

    func testSelectionSurvivesRelaunch() {
        var selection = CaffeinateFlagSelection.load(from: defaults)
        selection.toggle(.disk)
        selection.toggle(.idleSystem)
        selection.save(to: defaults)

        XCTAssertEqual(CaffeinateFlagSelection.load(from: defaults).flags, [.disk])
    }

    func testEmptySelectionIsRememberedRatherThanReset() {
        CaffeinateFlagSelection(flags: []).save(to: defaults)

        XCTAssertEqual(CaffeinateFlagSelection.load(from: defaults).flags, [])
    }

    func testAllowingDisplaySleepClearsBothDisplayAndUserActive() {
        var selection = CaffeinateFlagSelection(flags: [.display, .idleSystem, .userActive])
        XCTAssertFalse(selection.allowsDisplaySleep)

        selection.setAllowsDisplaySleep(true)

        XCTAssertEqual(selection.flags, [.idleSystem])
        XCTAssertTrue(selection.allowsDisplaySleep)
    }

    func testUserActiveAloneKeepsDisplayAwake() {
        XCTAssertFalse(CaffeinateFlagSelection(flags: [.userActive]).allowsDisplaySleep)
    }

    func testPreventingDisplaySleepAddsDisplayFlag() {
        var selection = CaffeinateFlagSelection(flags: [.idleSystem])
        selection.setAllowsDisplaySleep(false)

        XCTAssertEqual(selection.caffeinateArguments(for: .seconds(600), waitingFor: 7), ["-d", "-i", "-t", "600", "-w", "7"])
    }

    func testRemainingDurationForRestartAfterFlagChange() {
        let start = Date(timeIntervalSince1970: 1_000)

        XCTAssertEqual(KeepAliveDuration.indefinite.remaining(since: start, now: start + 9_999), .indefinite)
        XCTAssertEqual(KeepAliveDuration.seconds(600).remaining(since: start, now: start + 100.5), .seconds(500))
        XCTAssertNil(KeepAliveDuration.seconds(600).remaining(since: start, now: start + 600))
    }
}

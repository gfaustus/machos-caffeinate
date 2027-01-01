import AppKit
import XCTest
@testable import KeepAlive

@MainActor
final class MenuLayoutTests: XCTestCase {
    func testControlsAreGroupedIntoLabelledSections() {
        _ = NSApplication.shared
        let delegate = AppDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }

        let sections = delegate.menu.items
            .split(whereSeparator: \.isSeparatorItem)
            .map { $0.map(\.title) }

        let display = sections.first { $0.first == "Display" }
        XCTAssertEqual(display, ["Display", "Allow Display Sleep", "Sleep Display Now"])

        let keepAwake = sections.first { $0.first == "Keep Awake" }
        XCTAssertEqual(keepAwake?.last, "Caffeinate Assertions")

        let systemSleep = sections.first { $0.first == "System Sleep (Admin)" }
        XCTAssertEqual(systemSleep?.count, 3)

        let headers = sections.compactMap(\.first)
        let keepAwakeIndex = headers.firstIndex(of: "Keep Awake")
        let displayIndex = headers.firstIndex(of: "Display")
        let systemIndex = headers.firstIndex(of: "System Sleep (Admin)")
        XCTAssertNotNil(keepAwakeIndex)
        XCTAssertLessThan(keepAwakeIndex ?? .max, displayIndex ?? .min)
        XCTAssertLessThan(displayIndex ?? .max, systemIndex ?? .min)
    }
}

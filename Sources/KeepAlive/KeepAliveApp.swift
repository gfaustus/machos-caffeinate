import AppKit
import ServiceManagement

@main
enum KeepAliveApp {
    @MainActor
    static func main() {
        if CommandLine.arguments.contains("--login-item-status") {
            print(loginItemStatusDescription(SMAppService.mainApp.status))
            return
        }

        if CommandLine.arguments.contains("--register-login-item") {
            do {
                try SMAppService.mainApp.register()
                print(loginItemStatusDescription(SMAppService.mainApp.status))
            } catch {
                let nsError = error as NSError
                print("error domain=\(nsError.domain) code=\(nsError.code): \(nsError.localizedDescription)")
            }
            return
        }

        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.run()
    }

    private static func loginItemStatusDescription(_ status: SMAppService.Status) -> String {
        switch status {
        case .notRegistered: "notRegistered"
        case .enabled: "enabled"
        case .requiresApproval: "requiresApproval"
        case .notFound: "notFound"
        @unknown default: "unknown(\(status.rawValue))"
        }
    }
}
import ServiceManagement

/// Opening at login through the system's own login items.
enum LoginItem {
    static var isEnabled: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do { if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
            catch { log.error("Login item: \(error.localizedDescription, privacy: .public)") }
        }
    }
}

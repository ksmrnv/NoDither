// Combined with nodither.swift by build-app.sh. Uses the same scanner as the CLI.
import SwiftUI
import ServiceManagement

private func tr(_ en: String, _ ru: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("ru") == true ? ru : en
}

final class Controller: NSObject, NSApplicationDelegate, ObservableObject {
    static let shared = Controller()
    private var item: NSStatusItem?
    private let popover = NSPopover()
    private let agentPath = NSHomeDirectory() + "/Library/LaunchAgents/local.nodither.plist"
    @Published private(set) var oldAgent = false
    @Published private(set) var paused = UserDefaults.standard.bool(forKey: "paused")
    @Published private(set) var result: Int32 = 2
    @Published private(set) var checked = Date()
    @Published private(set) var login: SMAppService.Status = .notRegistered
    @Published private(set) var loginError = false

    var status: String {
        switch result {
        case 0: return tr("Dithering is off", "Дизеринг отключён")
        case 1 where oldAgent || paused: return tr("Dithering is on", "Дизеринг включён")
        case 1: return tr("Couldn’t disable dithering", "Не удалось отключить дизеринг")
        default: return tr("Status unavailable", "Статус недоступен")
        }
    }

    var detail: String {
        if oldAgent {
            return tr("Found the local.nodither agent. This app only checks the current status.",
                      "Обнаружен агент local.nodither. Приложение только проверяет состояние.")
        }
        if result == 2 {
            return tr("Connect an external display. Some drivers do not expose the dithering setting.",
                      "Подключите внешний дисплей. Некоторые драйверы не поддерживают эту настройку.")
        }
        if paused {
            return tr("Automatic checks are paused. The previous setting is not restored.",
                      "Автопроверка приостановлена. Прежняя настройка не восстанавливается.")
        }
        if result == 1 {
            return tr("At least one driver did not confirm the change. NoDither will retry.",
                      "Один из драйверов не подтвердил изменение. NoDither повторит попытку.")
        }
        return tr("Checks external displays on wake, on display changes and every minute.",
                  "Проверка внешних дисплеев при пробуждении, смене конфигурации и каждую минуту.")
    }

    // Only inspect the legacy service. Never unload it or replace its files.
    private func agentLoaded() -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = ["print", "gui/\(getuid())/local.nodither"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run(); p.waitUntilExit(); return p.terminationStatus == 0 }
        catch { return false }
    }

    func refresh(_ reason: String) {
        if !oldAgent { oldAgent = FileManager.default.fileExists(atPath: agentPath) }
        let readOnly = oldAgent || paused || reason == "inspect"
        result = scan(readOnly ? .status : .agent, reason: reason, quiet: true)
        checked = Date()
        item?.button?.toolTip = "NoDither · " + status
    }

    func enforce(_ on: Bool) {
        guard !oldAgent else { return }
        paused = !on
        UserDefaults.standard.set(paused, forKey: "paused")
        refresh("toggle")
    }

    func changeLogin(_ on: Bool) {
        loginError = false
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { loginError = true }
        login = SMAppService.mainApp.status
        if login == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let entry = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item = entry
        if let button = entry.button {
            button.image = NSImage(systemSymbolName: "display", accessibilityDescription: "NoDither")
            if button.image == nil { button.title = "ND" }
            button.target = self
            button.action = #selector(togglePanel)
        }
        popover.behavior = .transient
        let panel = NSHostingController(rootView: Panel(model: self))
        popover.contentViewController = panel
        popover.contentSize = panel.view.fittingSize
        login = SMAppService.mainApp.status
        oldAgent = FileManager.default.fileExists(atPath: agentPath) || agentLoaded()
        observeDisplays()
        refresh("start")
        if login != .enabled || !UserDefaults.standard.bool(forKey: "seenPanel") {
            DispatchQueue.main.async { self.showPanel() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    @objc private func togglePanel() {
        if popover.isShown { popover.performClose(nil) } else { showPanel() }
    }

    private func showPanel() {
        guard let button = item?.button, !popover.isShown else { return }
        login = SMAppService.mainApp.status
        refresh("inspect")
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        UserDefaults.standard.set(true, forKey: "seenPanel")
    }
}

struct Panel: View {
    @ObservedObject var model: Controller

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 8) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().frame(width: 34, height: 34)
                Text("NoDither").font(.system(size: 17, weight: .semibold))
                Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { model.refresh("manual") } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 24, height: 24)
                }
                .buttonStyle(.borderless)
                .help(tr("Check now", "Проверить сейчас"))
                .accessibilityLabel(tr("Check now", "Проверить сейчас"))
            }
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Image(systemName: model.result == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundColor(model.result == 0 ? .green : .orange)
                    Text(model.status).font(.headline)
                }
                Text(model.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text(tr("Checked ", "Проверено ") + model.checked.formatted(date: .omitted, time: .standard))
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13).background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
            Toggle(isOn: Binding(get: { !model.paused && !model.oldAgent }, set: model.enforce)) {
                Text(tr("Keep dithering off", "Отключать дизеринг")).frame(maxWidth: .infinity, alignment: .leading)
            }
            .disabled(model.oldAgent)
            if model.login == .requiresApproval {
                Button(tr("Review Login Items…", "Открыть объекты входа…")) {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } else {
                Toggle(isOn: Binding(get: { model.login == .enabled }, set: model.changeLogin)) {
                    Text(tr("Open at login", "Запускать при входе")).frame(maxWidth: .infinity, alignment: .leading)
                }
                .disabled(model.oldAgent && model.login != .enabled)
            }
            if model.loginError && model.login != .requiresApproval {
                Text(tr("Couldn’t change login settings. Move NoDither to Applications and check Login Items.",
                        "Не удалось изменить автозапуск. Переместите NoDither в «Программы» и проверьте объекты входа."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Link(tr("Help ↗", "Справка ↗"),
                     destination: URL(string: tr("https://github.com/ksmrnv/NoDither#readme",
                                                "https://github.com/ksmrnv/NoDither/blob/main/NoDither.md"))!)
                Spacer()
                Button(tr("Quit NoDither", "Завершить NoDither")) { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
            }
        }
        .toggleStyle(.switch).controlSize(.small).padding(18).frame(width: 352).fixedSize()
    }
}

#if !UI_TEST
// Finder can add launch arguments. Only the explicit CLI options take precedence.
switch CommandLine.arguments.dropFirst().first {
case "--status": exit(scan(.status, reason: "status"))
case "--once": exit(scan(.once, reason: "once"))
case "--version": print(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "NoDither")
case "--help", "-h": print("NoDither [--status | --once | --version]   No option opens the menu bar app.")
default:
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.delegate = Controller.shared
    app.run()
}
#endif

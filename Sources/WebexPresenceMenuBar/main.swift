import AppKit
import Combine
import SwiftUI
import UserNotifications

private let monitoredStatuses = [
    "active",
    "call",
    "DoNotDisturb",
    "inactive",
    "meeting",
    "OutOfOffice",
    "pending",
    "presenting",
    "unknown"
]

@main
struct WebexPresenceMenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var monitor = PresenceMonitor()

    var body: some Scene {
        MenuBarExtra {
            PresenceMonitorView(monitor: monitor)
        } label: {
            MenuBarIcon(isMonitoring: monitor.isMonitoring)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarIcon: View {
    let isMonitoring: Bool

    var body: some View {
        if let image = NSImage(named: "MenuBarIcon") {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
        } else {
            Image(systemName: isMonitoring ? "bell.badge.fill" : "person.crop.circle.badge.clock")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        if Bundle.main.bundleURL.pathExtension == "app" {
            UNUserNotificationCenter.current().delegate = self
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

struct PresenceMonitorView: View {
    @ObservedObject var monitor: PresenceMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "video.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Webex Presence Monitor")
                        .font(.headline)
                    Text(monitor.isMonitoring ? "Monitoring is running" : "Configure a target and start monitoring")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Link("Personal Access Token", destination: URL(string: "https://developer.webex.com/docs/getting-your-personal-access-token")!)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Text("<-- click here to open a link for your token")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                SecureField("Paste Personal Access Token", text: $monitor.accessTokenText)
                    .textFieldStyle(.roundedBorder)
                    .disabled(monitor.isMonitoring)
                Text("The token is kept in memory while the app is running and is not written to disk.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Target Email")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                TextField("person@example.com", text: $monitor.targetEmail)
                    .textFieldStyle(.roundedBorder)
                    .disabled(monitor.isMonitoring)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Alert When Status Is")
                    .font(.subheadline)
                    .fontWeight(.semibold)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                    ForEach(monitoredStatuses, id: \.self) { status in
                        Toggle(status, isOn: Binding(
                            get: { monitor.selectedStatuses.contains(status) },
                            set: { isSelected in
                                monitor.setStatus(status, selected: isSelected)
                            }
                        ))
                        .disabled(monitor.isMonitoring)
                    }
                }
            }

            HStack(alignment: .firstTextBaseline) {
                Text("Check every")
                TextField("30", text: $monitor.frequencySecondsText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 70)
                    .disabled(monitor.isMonitoring)
                Text("seconds")
            }

            if !monitor.message.isEmpty {
                Text(monitor.message)
                    .font(.caption)
                    .foregroundStyle(monitor.messageIsError ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button(monitor.isMonitoring ? "Stop Monitoring" : "Start Monitoring") {
                    if monitor.isMonitoring {
                        monitor.stopMonitoring()
                    } else {
                        monitor.startMonitoring()
                    }
                }
                .keyboardShortcut(.defaultAction)

                Spacer()

                Button("Check Now") {
                    monitor.checkNow()
                }
                .disabled(monitor.isChecking || monitor.targetEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || monitor.accessTokenText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding(18)
        .frame(width: 390)
    }
}

@MainActor
final class PresenceMonitor: ObservableObject {
    @Published var accessTokenText: String
    @Published var targetEmail = ""
    @Published var frequencySecondsText = "30"
    @Published var selectedStatuses = Set(monitoredStatuses)
    @Published var isMonitoring = false
    @Published var isChecking = false
    @Published var message: String
    @Published var messageIsError = false

    private var timer: Timer?
    private var lastObservedStatus: String?

    init() {
        let environmentToken = ProcessInfo.processInfo.environment["WEBEX_ACCESS_TOKEN"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        accessTokenText = environmentToken
        message = environmentToken.isEmpty
            ? "Enter a Personal Access Token, target email, and monitoring options."
            : "Loaded token from WEBEX_ACCESS_TOKEN. You can replace it here."
    }

    func setStatus(_ status: String, selected: Bool) {
        if selected {
            selectedStatuses.insert(status)
        } else {
            selectedStatuses.remove(status)
        }
    }

    func startMonitoring() {
        let email = normalizedEmail
        guard !email.isEmpty else {
            setMessage("Enter a target email address.", isError: true)
            return
        }

        guard !selectedStatuses.isEmpty else {
            setMessage("Select at least one status to alert on.", isError: true)
            return
        }

        guard let frequency = pollingFrequency else {
            setMessage("Enter a check frequency of at least 1 second.", isError: true)
            return
        }

        guard accessToken != nil else {
            setMessage("Enter a Personal Access Token.", isError: true)
            return
        }

        lastObservedStatus = nil
        isMonitoring = true
        setMessage("Monitoring \(email) every \(Int(frequency)) seconds.", isError: false)
        scheduleTimer(interval: frequency)
        checkNow()
    }

    func stopMonitoring() {
        timer?.invalidate()
        timer = nil
        isMonitoring = false
        setMessage("Monitoring stopped.", isError: false)
    }

    func checkNow() {
        guard !isChecking else { return }

        Task {
            await checkPresence()
        }
    }

    private func scheduleTimer(interval: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkNow()
            }
        }
    }

    private func checkPresence() async {
        let email = normalizedEmail
        guard !email.isEmpty else { return }
        guard let token = accessToken else {
            setMessage("Enter a Personal Access Token.", isError: true)
            return
        }

        isChecking = true
        defer { isChecking = false }

        do {
            let person = try await WebexPeopleClient(accessToken: token).person(email: email)
            let status = person.status ?? "unknown"
            setMessage("Last check: \(person.displayName) is \(status).", isError: false)

            let statusChanged = status != lastObservedStatus
            lastObservedStatus = status

            if statusChanged && selectedStatuses.contains(status) {
                alert(person: person, status: status)
            }
        } catch {
            setMessage(error.localizedDescription, isError: true)
        }
    }

    private func alert(person: WebexPerson, status: String) {
        let title = "Webex Presence Alert"
        let body = "\(person.displayName) (\(person.primaryEmail)) status changed to \(status)."
        showBannerNotification(title: title, body: body)
    }

    private func showBannerNotification(title: String, body: String) {
        NSSound(named: NSSound.Name("Glass"))?.play()

        guard Bundle.main.bundleURL.pathExtension == "app" else {
            Self.showAppleScriptBanner(title: title, body: body)
            return
        }

        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                Self.showAppleScriptBanner(title: title, body: body)
                return
            }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default

            if let iconURL = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"),
               let attachment = try? UNNotificationAttachment(identifier: "MenuBarIcon", url: iconURL) {
                content.attachments = [attachment]
            }

            UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: nil
            )) { error in
                guard error != nil else { return }
                Self.showAppleScriptBanner(title: title, body: body)
            }
        }
    }

    private nonisolated static func showAppleScriptBanner(title: String, body: String) {
        let script = "display notification \(Self.appleScriptString(body)) with title \(Self.appleScriptString(title)) sound name \"Glass\""
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]

        do {
            try process.run()
        } catch {
            NSSound(named: NSSound.Name("Glass"))?.play()
        }
    }

    private nonisolated static func appleScriptString(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private func setMessage(_ message: String, isError: Bool) {
        self.message = message
        self.messageIsError = isError
    }

    private var normalizedEmail: String {
        targetEmail.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var pollingFrequency: TimeInterval? {
        guard let value = TimeInterval(frequencySecondsText.trimmingCharacters(in: .whitespacesAndNewlines)), value >= 1 else {
            return nil
        }
        return value
    }

    private var accessToken: String? {
        let token = accessTokenText.trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
    }
}

struct WebexPeopleClient {
    let accessToken: String

    func person(email: String) async throws -> WebexPerson {
        var components = URLComponents(string: "https://webexapis.com/v1/people")
        components?.queryItems = [URLQueryItem(name: "email", value: email)]

        guard let url = components?.url else {
            throw WebexError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw WebexError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "No response body"
            throw WebexError.api(statusCode: httpResponse.statusCode, message: message)
        }

        let peopleResponse = try JSONDecoder().decode(WebexPeopleResponse.self, from: data)
        guard let person = peopleResponse.items.first else {
            throw WebexError.notFound(email: email)
        }

        return person
    }
}

struct WebexPeopleResponse: Decodable {
    let items: [WebexPerson]
}

struct WebexPerson: Decodable {
    let id: String
    let displayName: String
    let emails: [String]
    let status: String?

    var primaryEmail: String {
        emails.first ?? "unknown email"
    }
}

enum WebexError: LocalizedError {
    case invalidURL
    case invalidResponse
    case notFound(email: String)
    case api(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Could not build the Webex People API URL."
        case .invalidResponse:
            return "Webex returned an invalid response."
        case .notFound(let email):
            return "No Webex person was found for \(email)."
        case .api(let statusCode, let message):
            return "Webex API error \(statusCode): \(message)"
        }
    }
}

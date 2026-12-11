import SwiftUI

struct ContentView: View {
    @StateObject private var settings = SettingsStore()
    @State private var snapshot = MemoryMonitor.read()
    @State private var draft: EmailComposer.Draft?
    @State private var showSettings = false
    @State private var statusMessage = ""
    @State private var showMailHint = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ramPanel
            Divider()
            actions
            if let draft {
                emailPreview(draft)
            }
            if !statusMessage.isEmpty {
                Text(statusMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 12)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear(perform: refresh)
        .sheet(isPresented: $showSettings) {
            SettingsView(settings: settings)
        }
        .alert("Sending real email", isPresented: $showMailHint) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This simple app previews emails. To actually send them daily, use the CLI version with msmtp, or configure macOS Mail / a sendmail-compatible tool. Preview is always safe.")
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("Ram-Altman")
                .font(.system(size: 28, weight: .bold, design: .rounded))
            Text("Tell Sam about the RAM he missed")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
    }

    private var ramPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Your Mac right now", systemImage: "memorychip")
                .font(.headline)

            gridRow("Total", snapshot.gib(snapshot.totalBytes))
            gridRow("Used", snapshot.gib(snapshot.usedBytes))
            gridRow("Available", "\(snapshot.gib(snapshot.availableBytes))  (\(String(format: "%.1f", snapshot.availablePercent))%)")

            ProgressView(value: min(snapshot.availablePercent, 100), total: 100) {
                Text("Available")
            }
            .tint(snapshot.availablePercent > Double(settings.threshold) ? .orange : .green)

            Text(snapshot.availablePercent > Double(settings.threshold)
                 ? "Above \(settings.threshold)% available — Sam would get a note."
                 : "Under the \(settings.threshold)% threshold — no email today.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func gridRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.body.monospacedDigit().weight(.medium))
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            Button {
                refresh()
            } label: {
                Label("Refresh RAM", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            Button {
                draft = EmailComposer.compose(snapshot: snapshot, fromName: settings.fromName)
                statusMessage = "Preview only — nothing was sent."
            } label: {
                Label("Preview joke email", systemImage: "envelope")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.orange)

            HStack(spacing: 10) {
                Button {
                    showSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    toggleDaily()
                } label: {
                    Label(settings.dailyEnabled ? "Daily: On" : "Daily: Off",
                          systemImage: settings.dailyEnabled ? "checkmark.circle.fill" : "circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(20)
    }

    private func emailPreview(_ draft: EmailComposer.Draft) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Sample email")
                .font(.headline)
            Text("Subject: \(draft.subject)")
                .font(.subheadline.weight(.semibold))
            ScrollView {
                Text(draft.body)
                    .font(.system(.body, design: .default))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 180)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private func refresh() {
        snapshot = MemoryMonitor.read()
        statusMessage = "Updated \(Date().formatted(date: .omitted, time: .shortened))"
    }

    private func toggleDaily() {
        if settings.dailyEnabled {
            LaunchAgent.uninstall()
            settings.dailyEnabled = false
            statusMessage = "Daily background check turned off."
        } else {
            do {
                try LaunchAgent.install(threshold: settings.threshold)
                settings.dailyEnabled = true
                statusMessage = "Daily check on (logs when RAM is above threshold)."
                showMailHint = true
            } catch {
                statusMessage = "Could not install background job: \(error.localizedDescription)"
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Settings")
                .font(.title2.bold())

            Text("Only needed if you care about real daily emails. Preview works with empty fields.")
                .font(.callout)
                .foregroundStyle(.secondary)

            Group {
                labeledField("To (recipient)", text: $settings.recipient)
                labeledField("From (your email)", text: $settings.sender)
                labeledField("Your name (optional)", text: $settings.fromName)
            }

            Stepper("Email when available is above \(settings.threshold)%", value: $settings.threshold, in: 1...90)

            Spacer()

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 420, height: 360)
    }

    private func labeledField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(title, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }
}

#Preview {
    ContentView()
        .frame(width: 440, height: 560)
}

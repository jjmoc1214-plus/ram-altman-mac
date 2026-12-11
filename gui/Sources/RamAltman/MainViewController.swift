import AppKit

final class MainViewController: NSViewController {
    private var snapshot = MemoryMonitor.read()
    private let defaults = UserDefaults.standard

    private let totalLabel = NSTextField(labelWithString: "")
    private let usedLabel = NSTextField(labelWithString: "")
    private let availableLabel = NSTextField(labelWithString: "")
    private let hintLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let emailView = NSTextView()
    private let subjectLabel = NSTextField(labelWithString: "")

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 460, height: 560))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        refresh()
    }

    private func buildUI() {
        let title = NSTextField(labelWithString: "Ram-Altman")
        title.font = NSFont.systemFont(ofSize: 26, weight: .bold)
        title.alignment = .center

        let subtitle = NSTextField(labelWithString: "Tell Sam about the RAM he missed")
        subtitle.font = NSFont.systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor
        subtitle.alignment = .center

        for label in [totalLabel, usedLabel, availableLabel, hintLabel, statusLabel, subjectLabel] {
            label.lineBreakMode = .byWordWrapping
            label.maximumNumberOfLines = 4
        }
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.font = NSFont.systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.font = NSFont.systemFont(ofSize: 12)

        let refreshBtn = NSButton(title: "Refresh RAM", target: self, action: #selector(refresh))
        let previewBtn = NSButton(title: "Preview joke email", target: self, action: #selector(previewEmail))
        previewBtn.bezelStyle = .rounded
        if #available(macOS 11.0, *) {
            previewBtn.hasDestructiveAction = false
        }
        let settingsBtn = NSButton(title: "Settings…", target: self, action: #selector(openSettings))
        let dailyBtn = NSButton(title: "Toggle daily check", target: self, action: #selector(toggleDaily))

        emailView.isEditable = false
        emailView.isRichText = false
        emailView.font = NSFont.systemFont(ofSize: 12)
        emailView.textContainerInset = NSSize(width: 8, height: 8)
        let scroll = NSScrollView(frame: .zero)
        scroll.hasVerticalScroller = true
        scroll.documentView = emailView
        scroll.borderType = .bezelBorder

        let stack = NSStackView(views: [
            title, subtitle,
            totalLabel, usedLabel, availableLabel, hintLabel,
            refreshBtn, previewBtn,
            settingsBtn, dailyBtn,
            subjectLabel, scroll,
            statusLabel
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16),
            scroll.heightAnchor.constraint(equalToConstant: 160),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            refreshBtn.widthAnchor.constraint(equalTo: stack.widthAnchor),
            previewBtn.widthAnchor.constraint(equalTo: stack.widthAnchor),
            settingsBtn.widthAnchor.constraint(equalTo: stack.widthAnchor),
            dailyBtn.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])

        title.alignment = .center
        subtitle.alignment = .center
    }

    @objc private func refresh() {
        snapshot = MemoryMonitor.read()
        let t = snapshot.gib(snapshot.totalBytes)
        let u = snapshot.gib(snapshot.usedBytes)
        let a = snapshot.gib(snapshot.availableBytes)
        let p = String(format: "%.1f", snapshot.availablePercent)
        totalLabel.stringValue = "Total:  \(t)"
        usedLabel.stringValue = "Used:  \(u)"
        availableLabel.stringValue = "Available:  \(a)  (\(p)%)"
        let threshold = defaults.object(forKey: "threshold") as? Int ?? 10
        if snapshot.availablePercent > Double(threshold) {
            hintLabel.stringValue = "Above \(threshold)% available — Sam would get a note."
        } else {
            hintLabel.stringValue = "Under the \(threshold)% threshold — no email today."
        }
        statusLabel.stringValue = "Updated."
    }

    @objc private func previewEmail() {
        let name = defaults.string(forKey: "fromName") ?? ""
        let draft = EmailComposer.compose(snapshot: snapshot, fromName: name)
        subjectLabel.stringValue = "Subject: \(draft.subject)"
        emailView.string = draft.body
        statusLabel.stringValue = "Preview only — nothing was sent."
    }

    @objc private func openSettings() {
        let alert = NSAlert()
        alert.messageText = "Settings"
        alert.informativeText = "Used for real daily mail if you configure a send path later. Preview works with empty fields."

        let toField = NSTextField(string: defaults.string(forKey: "recipient") ?? "")
        toField.placeholderString = "To (recipient)"
        let fromField = NSTextField(string: defaults.string(forKey: "sender") ?? "")
        fromField.placeholderString = "From (your email)"
        let nameField = NSTextField(string: defaults.string(forKey: "fromName") ?? "")
        nameField.placeholderString = "Your name (optional)"
        let threshField = NSTextField(string: "\(defaults.object(forKey: "threshold") as? Int ?? 10)")
        threshField.placeholderString = "Threshold %"

        let stack = NSStackView(views: [toField, fromField, nameField, threshField])
        stack.orientation = .vertical
        stack.spacing = 6
        stack.frame = NSRect(x: 0, y: 0, width: 280, height: 110)
        toField.frame.size.width = 280
        fromField.frame.size.width = 280
        nameField.frame.size.width = 280
        threshField.frame.size.width = 280
        alert.accessoryView = stack
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            defaults.set(toField.stringValue, forKey: "recipient")
            defaults.set(fromField.stringValue, forKey: "sender")
            defaults.set(nameField.stringValue, forKey: "fromName")
            defaults.set(Int(threshField.stringValue) ?? 10, forKey: "threshold")
            refresh()
            statusLabel.stringValue = "Settings saved."
        }
    }

    @objc private func toggleDaily() {
        let enabled = defaults.bool(forKey: "dailyEnabled")
        if enabled {
            LaunchAgent.uninstall()
            defaults.set(false, forKey: "dailyEnabled")
            statusLabel.stringValue = "Daily background check off."
        } else {
            let threshold = defaults.object(forKey: "threshold") as? Int ?? 10
            do {
                try LaunchAgent.install(threshold: threshold)
                defaults.set(true, forKey: "dailyEnabled")
                statusLabel.stringValue = "Daily check on (logs when over threshold)."
            } catch {
                statusLabel.stringValue = "Could not install job."
            }
        }
    }
}

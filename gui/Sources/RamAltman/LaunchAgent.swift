import Foundation

enum LaunchAgent {
    static let label = "com.ram-altman.gui"

    private static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    private static var stateDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/state/ram-altman-gui")
    }

    /// Writes a tiny helper script + launchd plist.
    /// The helper only logs a marker file when threshold is exceeded;
    /// real SMTP is left to the user / CLI if they want outbound mail.
    static func install(threshold: Int) throws {
        try FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)

        let helper = stateDir.appendingPathComponent("check.sh")
        let helperScript = """
        #!/bin/bash
        # Minimal helper installed by Ram-Altman GUI
        set -euo pipefail
        TOTAL=$(sysctl -n hw.memsize)
        PAGE=$(pagesize)
        # shellcheck disable=SC2034
        read -r FREE INACTIVE SPEC PURGE < <(vm_stat | awk '
          /Pages free:/ {gsub(/\\./,"",$3); f=$3}
          /Pages inactive:/ {gsub(/\\./,"",$3); i=$3}
          /Pages speculative:/ {gsub(/\\./,"",$3); s=$3}
          /Pages purgeable:/ {gsub(/\\./,"",$3); p=$3}
          END {print f+0,i+0,s+0,p+0}')
        AVAIL=$(( (FREE + INACTIVE + SPEC + PURGE) * PAGE ))
        PCT=$(awk -v a="$AVAIL" -v t="$TOTAL" 'BEGIN{printf "%d", a*100/t}')
        if (( PCT > \(threshold) )); then
          date '+%Y-%m-%dT%H:%M:%S over-threshold available='"$PCT"'%' >> "\(stateDir.path)/hits.log"
        fi
        """
        try helperScript.write(to: helper, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)

        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(label)</string>
            <key>ProgramArguments</key>
            <array>
                <string>/bin/bash</string>
                <string>\(helper.path)</string>
            </array>
            <key>StartInterval</key>
            <integer>300</integer>
            <key>RunAtLoad</key>
            <true/>
        </dict>
        </plist>
        """
        try plist.write(to: plistURL, atomically: true, encoding: .utf8)

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        task.arguments = ["bootstrap", "gui/\(getuid())", plistURL.path]
        try? task.run()
        task.waitUntilExit()
        if task.terminationStatus != 0 {
            // Fallback for older systems
            let load = Process()
            load.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            load.arguments = ["load", plistURL.path]
            try load.run()
            load.waitUntilExit()
        }
    }

    static func uninstall() {
        let bootout = Process()
        bootout.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        bootout.arguments = ["bootout", "gui/\(getuid())/\(label)"]
        try? bootout.run()
        bootout.waitUntilExit()

        let unload = Process()
        unload.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        unload.arguments = ["unload", plistURL.path]
        try? unload.run()
        unload.waitUntilExit()

        try? FileManager.default.removeItem(at: plistURL)
    }

    static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }
}

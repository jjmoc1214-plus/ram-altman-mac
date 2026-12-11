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

    static func install(threshold: Int) throws {
        try FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)

        let helper = stateDir.appendingPathComponent("check.sh")
        let script = """
        #!/bin/bash
        set -e
        TOTAL=$(sysctl -n hw.memsize)
        PAGE=$(pagesize 2>/dev/null || sysctl -n hw.pagesize)
        vm_stat > /tmp/ram-altman-vmstat.$$
        FREE=$(awk '/Pages free:/ {gsub(/\\./,"",$3); print $3+0}' /tmp/ram-altman-vmstat.$$)
        INACT=$(awk '/Pages inactive:/ {gsub(/\\./,"",$3); print $3+0}' /tmp/ram-altman-vmstat.$$)
        SPEC=$(awk '/Pages speculative:/ {gsub(/\\./,"",$3); print $3+0}' /tmp/ram-altman-vmstat.$$)
        PURGE=$(awk '/Pages purgeable:/ {gsub(/\\./,"",$3); print $3+0}' /tmp/ram-altman-vmstat.$$)
        rm -f /tmp/ram-altman-vmstat.$$
        AVAIL=$(( (FREE + INACT + SPEC + PURGE) * PAGE ))
        PCT=$(awk -v a="$AVAIL" -v t="$TOTAL" 'BEGIN{printf "%d", (t>0)?a*100/t:0}')
        if [ "$PCT" -gt \(threshold) ]; then
          date '+%Y-%m-%dT%H:%M:%S over-threshold available='"$PCT"'%' >> "\(stateDir.path)/hits.log"
        fi
        """
        try script.write(to: helper, atomically: true, encoding: .utf8)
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

        // Prefer classic load for 10.13 compatibility
        let task = Process()
        task.launchPath = "/bin/launchctl"
        task.arguments = ["load", plistURL.path]
        task.launch()
        task.waitUntilExit()
    }

    static func uninstall() {
        let unload = Process()
        unload.launchPath = "/bin/launchctl"
        unload.arguments = ["unload", plistURL.path]
        unload.launch()
        unload.waitUntilExit()
        try? FileManager.default.removeItem(at: plistURL)
    }
}

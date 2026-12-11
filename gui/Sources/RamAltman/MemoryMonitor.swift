import Foundation

struct MemorySnapshot: Equatable {
    var totalBytes: UInt64
    var availableBytes: UInt64
    var freeBytes: UInt64
    var reclaimableBytes: UInt64

    var usedBytes: UInt64 { totalBytes &- availableBytes }

    var availablePercent: Double {
        guard totalBytes > 0 else { return 0 }
        return Double(availableBytes) * 100.0 / Double(totalBytes)
    }

    func gib(_ bytes: UInt64) -> String {
        String(format: "%.1f GiB", Double(bytes) / 1_073_741_824.0)
    }
}

enum MemoryMonitor {
    static func read() -> MemorySnapshot {
        let total = sysctlTotalMemory()
        let pageSize = UInt64(vmPageSize())

        var free: UInt64 = 0
        var inactive: UInt64 = 0
        var speculative: UInt64 = 0
        var purgeable: UInt64 = 0

        // Prefer parsing vm_stat — reliable and matches the CLI port.
        if let output = run("/usr/bin/vm_stat") {
            for line in output.split(separator: "\n") {
                let s = String(line)
                if s.hasPrefix("Pages free:") {
                    free = pages(from: s)
                } else if s.hasPrefix("Pages inactive:") {
                    inactive = pages(from: s)
                } else if s.hasPrefix("Pages speculative:") {
                    speculative = pages(from: s)
                } else if s.hasPrefix("Pages purgeable:") {
                    purgeable = pages(from: s)
                }
            }
        }

        let availablePages = free + inactive + speculative + purgeable
        var available = availablePages * pageSize
        if available > total { available = total }

        let reclaimable = (inactive + speculative + purgeable) * pageSize
        let freeBytes = free * pageSize

        return MemorySnapshot(
            totalBytes: total,
            availableBytes: available,
            freeBytes: freeBytes,
            reclaimableBytes: reclaimable
        )
    }

    private static func sysctlTotalMemory() -> UInt64 {
        var size: UInt64 = 0
        var len = MemoryLayout<UInt64>.size
        sysctlbyname("hw.memsize", &size, &len, nil, 0)
        return size
    }

    private static func vmPageSize() -> Int {
        var size: Int = 0
        var len = MemoryLayout<Int>.size
        sysctlbyname("hw.pagesize", &size, &len, nil, 0)
        return size > 0 ? size : 4096
    }

    private static func pages(from line: String) -> UInt64 {
        let parts = line.split(separator: ":")
        guard parts.count >= 2 else { return 0 }
        let number = parts[1]
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ".", with: "")
        return UInt64(number) ?? 0
    }

    private static func run(_ launchPath: String) -> String? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: launchPath)
        task.arguments = []
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }
}

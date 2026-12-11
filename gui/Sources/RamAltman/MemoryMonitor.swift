import Foundation

struct MemorySnapshot {
    var totalBytes: UInt64
    var availableBytes: UInt64
    var freeBytes: UInt64
    var reclaimableBytes: UInt64

    var usedBytes: UInt64 { totalBytes &- min(availableBytes, totalBytes) }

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
        let total = sysctlUInt64("hw.memsize")
        let pageSize = max(sysctlInt("hw.pagesize"), 4096)

        var free: UInt64 = 0
        var inactive: UInt64 = 0
        var speculative: UInt64 = 0
        var purgeable: UInt64 = 0

        if let output = run("/usr/bin/vm_stat") {
            for line in output.components(separatedBy: "\n") {
                if line.hasPrefix("Pages free:") {
                    free = pages(from: line)
                } else if line.hasPrefix("Pages inactive:") {
                    inactive = pages(from: line)
                } else if line.hasPrefix("Pages speculative:") {
                    speculative = pages(from: line)
                } else if line.hasPrefix("Pages purgeable:") {
                    purgeable = pages(from: line)
                }
            }
        }

        let availablePages = free + inactive + speculative + purgeable
        var available = availablePages * UInt64(pageSize)
        if available > total { available = total }

        return MemorySnapshot(
            totalBytes: total,
            availableBytes: available,
            freeBytes: free * UInt64(pageSize),
            reclaimableBytes: (inactive + speculative + purgeable) * UInt64(pageSize)
        )
    }

    private static func sysctlUInt64(_ name: String) -> UInt64 {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        sysctlbyname(name, &value, &size, nil, 0)
        return value
    }

    private static func sysctlInt(_ name: String) -> Int {
        var value: Int = 0
        var size = MemoryLayout<Int>.size
        sysctlbyname(name, &value, &size, nil, 0)
        return value
    }

    private static func pages(from line: String) -> UInt64 {
        let parts = line.components(separatedBy: ":")
        guard parts.count >= 2 else { return 0 }
        let number = parts[1]
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ".", with: "")
        return UInt64(number) ?? 0
    }

    private static func run(_ path: String) -> String? {
        let task = Process()
        task.launchPath = path
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        task.launch()
        task.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)
    }
}

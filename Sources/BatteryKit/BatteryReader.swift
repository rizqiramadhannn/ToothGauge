import Darwin
import Foundation
import IOKit

public enum BatteryReader {
    /// Reads synchronously. Call from a background queue.
    public static func read() throws -> BatterySnapshot {
        let data = try bluetoothReport()
        return try BatterySnapshot(data: data, hidPercentagesByAddress: hidPercentages())
    }

    private enum ReadError: Error {
        case timedOut, reportFailed, pipeReadFailed
    }

    private static func bluetoothReport() throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["-json", "-detailLevel", "full", "-timeout", "10", "SPBluetoothDataType"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }

        try process.run()
        try? output.fileHandleForWriting.close()
        defer {
            if process.isRunning { Darwin.kill(process.processIdentifier, SIGKILL) }
            try? output.fileHandleForReading.close()
        }

        // Drain stdout while the child runs: a large report can fill the pipe.
        // The outer deadline also covers a reporter that never closes stdout.
        let deadline = DispatchTime.now() + .seconds(15)
        var descriptor = pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while true {
            let now = DispatchTime.now().uptimeNanoseconds
            guard now < deadline.uptimeNanoseconds else { throw ReadError.timedOut }
            let remaining = (deadline.uptimeNanoseconds - now) / 1_000_000
            let ready = Darwin.poll(&descriptor, 1, Int32(max(1, remaining)))
            if ready == 0 { throw ReadError.timedOut }
            if ready < 0 {
                if errno == EINTR { continue }
                throw ReadError.pipeReadFailed
            }
            let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor.fd, $0.baseAddress, $0.count) }
            if count == 0 { break }
            if count < 0 {
                if errno == EINTR { continue }
                throw ReadError.pipeReadFailed
            }
            data.append(contentsOf: buffer.prefix(count))
        }
        guard finished.wait(timeout: deadline) == .success else { throw ReadError.timedOut }
        guard process.terminationStatus == 0 else { throw ReadError.reportFailed }
        return data
    }

    private static func hidPercentages() -> [String: Int] {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("AppleDeviceManagementHIDEventService"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return [:]
        }
        defer { IOObjectRelease(iterator) }
        var results = [String: Int]()
        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            var properties: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(entry, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let values = properties?.takeRetainedValue() as? [String: Any],
               let (address, percent) = hidReading(values) {
                results[address] = percent
            }
            IOObjectRelease(entry)
            entry = IOIteratorNext(iterator)
        }
        return results
    }

    static func hidReading(_ properties: [String: Any]) -> (String, Int)? {
        guard let transport = properties["Transport"] as? String,
              ["bluetooth", "bluetoothlowenergy"].contains(transport.lowercased().replacingOccurrences(of: " ", with: "")),
              let percent = BatterySnapshot.parsePercent(properties["BatteryPercent"]) else { return nil }
        for key in ["DeviceAddress", "SerialNumber"] {
            if let bytes = properties[key] as? Data, bytes.count == 6 {
                return (bytes.map { String(format: "%02x", $0) }.joined(), percent)
            }
            if let address = BatterySnapshot.normalizedAddress(properties[key] as? String) {
                return (address, percent)
            }
        }
        return nil
    }
}

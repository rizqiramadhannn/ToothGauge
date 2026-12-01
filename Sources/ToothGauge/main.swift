import AppKit
import BatteryKit

// The diagnostic path uses the same reader as the menu bar and never opens the GUI.
if CommandLine.arguments.dropFirst().first == "--snapshot" {
    do {
        let report = try BatteryReader.read()
        let rows = report.devices.map { device -> [String: Any] in
            let levels = Dictionary(uniqueKeysWithValues: device.levels.map {
                ($0.component.rawValue, $0.percent)
            })
            return ["name": device.name, "levels": levels]
        }
        let json = try JSONSerialization.data(withJSONObject: [
            "bluetoothOff": report.bluetoothOff, "connectedDevices": rows
        ], options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(json)
        print()
    } catch {
        FileHandle.standardError.write(Data("ToothGauge: \(error.localizedDescription)\n".utf8))
        exit(EXIT_FAILURE)
    }
} else {
    let app = NSApplication.shared
    let delegate = MenuController()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}

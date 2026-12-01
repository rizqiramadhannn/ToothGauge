import CoreFoundation
import Foundation

public struct BatteryLevel: Equatable, Sendable {
    public enum Component: String, CaseIterable, Sendable {
        case main = "device_batteryLevelMain"
        case left = "device_batteryLevelLeft"
        case right = "device_batteryLevelRight"
        case caseBattery = "device_batteryLevelCase"
    }

    public let component: Component
    public let percent: Int
}

public struct BatteryDevice: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let levels: [BatteryLevel]

    public var percentage: Int? {
        if let main = levels.first(where: { $0.component == .main }) {
            return main.percent
        }
        let earbuds = levels.filter { $0.component == .left || $0.component == .right }
        return earbuds.map(\.percent).min() ?? levels.first(where: { $0.component == .caseBattery })?.percent
    }
}

public struct BatterySnapshot: Equatable, Sendable {
    public let devices: [BatteryDevice]
    public let bluetoothOff: Bool

    public func menuBarDevice(preferredID: String?) -> BatteryDevice? {
        let readings = devices.compactMap { device in
            device.percentage.map { (device: device, percent: $0) }
        }
        if let preferredID, let preferred = readings.first(where: { $0.device.id == preferredID }) {
            return preferred.device
        }
        return readings.min { $0.percent < $1.percent }?.device
    }

    public init(data: Data, hidPercentagesByAddress: [String: Int] = [:]) throws {
        let report = try JSONSerialization.jsonObject(with: data)
        guard let root = report as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]],
              !controllers.isEmpty else {
            throw CocoaError(.propertyListReadCorrupt)
        }

        var connected = [String: BatteryDevice]()
        var addresslessCounts = [String: Int]()
        var allControllersOff = true
        for controller in controllers {
            let properties = controller["controller_properties"] as? [String: Any]
            let rows = controller["device_connected"] as? [[String: [String: Any]]]
            guard properties != nil || rows != nil || controller["device_not_connected"] is [[String: Any]],
                  controller["device_connected"] == nil || rows != nil else {
                throw CocoaError(.propertyListReadCorrupt)
            }
            if properties?["controller_state"] as? String == "attrib_off" { continue }
            allControllersOff = false

            for row in rows ?? [] {
                for (name, info) in row {
                    let id: String
                    let address = Self.normalizedAddress(info["device_address"] as? String)
                    if let address {
                        id = address
                    } else {
                        // Some devices omit their address. Keep same-name entries visible.
                        let count = addresslessCounts[name, default: 0]
                        addresslessCounts[name] = count + 1
                        id = "name:\(count):\(name)"
                    }
                    var levels = BatteryLevel.Component.allCases.compactMap { component -> BatteryLevel? in
                        guard let percent = Self.parsePercent(info[component.rawValue]) else { return nil }
                        return BatteryLevel(component: component, percent: percent)
                    }
                    if levels.isEmpty, let address, let percent = hidPercentagesByAddress[address],
                       (0...100).contains(percent) {
                        levels = [BatteryLevel(component: .main, percent: percent)]
                    }
                    let device = BatteryDevice(id: id, name: name, levels: levels)
                    if let previous = connected[id], previous.levels.count >= levels.count { continue }
                    connected[id] = device
                }
            }
        }
        bluetoothOff = allControllersOff
        devices = connected.values.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    static func normalizedAddress(_ value: String?) -> String? {
        guard let value else { return nil }
        let hex = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .filter { $0 != "-" && $0 != ":" }
        guard hex.utf8.count == 12,
              hex.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else {
            return nil
        }
        return hex
    }

    static func parsePercent(_ value: Any?) -> Int? {
        let number: Int?
        if let text = value as? String {
            var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.last == "%" { value.removeLast() }
            number = Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
        } else if let value = value as? NSNumber,
                  CFGetTypeID(value) != CFBooleanGetTypeID() {
            number = Int(exactly: value.doubleValue)
        } else {
            return nil
        }
        guard let number, (0...100).contains(number) else { return nil }
        return number
    }
}

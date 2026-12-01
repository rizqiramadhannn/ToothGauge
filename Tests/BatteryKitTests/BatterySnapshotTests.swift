import Foundation
import XCTest
import BatteryKit

final class BatterySnapshotTests: XCTestCase {
    private func snapshot(
        connected: [[String: [String: Any]]] = [],
        disconnected: [[String: [String: Any]]] = [],
        state: String = "attrib_on",
        hid: [String: Int] = [:]
    ) throws -> BatterySnapshot {
        let report: [String: Any] = [
            "SPBluetoothDataType": [[
                "controller_properties": ["controller_state": state],
                "device_connected": connected,
                "device_not_connected": disconnected,
            ]],
        ]
        return try BatterySnapshot(
            data: JSONSerialization.data(withJSONObject: report),
            hidPercentagesByAddress: hid
        )
    }

    func testConnectedDevicesAndZeroBattery() throws {
        let report = try snapshot(
            connected: [
                ["Mouse": ["device_batteryLevelMain": " 0 % "]],
                ["Headset": [:]],
            ],
            disconnected: [["Keyboard": ["device_batteryLevelMain": "100%"]]]
        )

        XCTAssertFalse(report.bluetoothOff)
        XCTAssertEqual(report.devices.map(\.name), ["Headset", "Mouse"])
        XCTAssertNil(report.devices[0].percentage)
        XCTAssertEqual(report.devices[1].percentage, 0)
    }

    func testEarbudsKeepTheirComponentsAndPreferLowestBud() throws {
        let report = try snapshot(connected: [
            ["Buds": ["device_batteryLevelLeft": 80, "device_batteryLevelRight": "45%",
                      "device_batteryLevelCase": 10]],
            ["Case": ["device_batteryLevelCase": "10%"]],
            ["Main": ["device_batteryLevelMain": 100, "device_batteryLevelLeft": 20]],
        ])

        XCTAssertEqual(report.devices[0].levels.map(\.component), [.left, .right, .caseBattery])
        XCTAssertEqual(report.devices[0].levels.map(\.percent), [80, 45, 10])
        XCTAssertEqual(report.devices.map(\.percentage), [45, 10, 100])
    }

    func testInvalidPercentagesDoNotBecomeZero() throws {
        for invalid in [-1, 101, 27.5, NSNull(), false, true, "unknown", "100%%", ""] as [Any] {
            let report = try snapshot(connected: [["Mouse": ["device_batteryLevelMain": invalid]]])
            XCTAssertNil(report.devices.first?.percentage, "Accepted invalid battery reading: \(invalid)")
        }
    }

    func testOffSkipsStaleRowsAndOnMayHaveNoDevices() throws {
        let off = try snapshot(connected: [["Mouse": ["device_batteryLevelMain": 45]]], state: "attrib_off")
        XCTAssertTrue(off.bluetoothOff)
        XCTAssertTrue(off.devices.isEmpty)
        let on = try snapshot()
        XCTAssertFalse(on.bluetoothOff)
        XCTAssertTrue(on.devices.isEmpty)
    }

    func testHIDMatchesConnectedAddressAndOnlyFillsMissingLevels() throws {
        let report = try snapshot(
            connected: [
                ["Buds": ["device_address": "02:AA:BB:00:00:01", "device_batteryLevelLeft": 75]],
                ["Keyboard": ["device_address": "02-AA-BB-00-00-02"]],
                ["Mouse": ["device_address": "02:AA:BB:00:00:03"]],
                ["Remote": ["device_address": "invalid"]],
                ["Speaker": ["device_address": "02:AA:BB:00:00:05"]],
            ],
            disconnected: [["Trackpad": ["device_address": "02:AA:BB:00:00:04"]]],
            hid: ["02aabb000001": 5, "02aabb000002": 0, "02aabb000004": 50,
                  "invalid": 90, "02aabb000005": 101]
        )

        XCTAssertEqual(report.devices.map(\.name), ["Buds", "Keyboard", "Mouse", "Remote", "Speaker"])
        XCTAssertEqual(report.devices.map(\.percentage), [75, 0, nil, nil, nil])
        XCTAssertEqual(report.devices[0].levels.map(\.component), [.left])
        XCTAssertEqual(report.devices[1].levels.map(\.component), [.main])
    }

    func testStableDeviceIdentityAcrossRenamesAndAddressFormats() throws {
        let earlier = try snapshot(connected: [["Old name": ["device_address": "02-AA-BB-00-00-03"]]])
        let later = try snapshot(connected: [["New name": ["device_address": "02:aa:bb:00:00:03"]]])
        XCTAssertEqual(earlier.devices.first?.id, later.devices.first?.id)
        let twins = try snapshot(connected: [["Buds": [:]], ["Buds": [:]]])
        XCTAssertEqual(Set(twins.devices.map(\.id)).count, 2)
    }

    func testMenuBarChoosesLowestOrPreferredAndFallsBackWhenDisconnected() throws {
        let report = try snapshot(connected: [
            ["Silent": [:]],
            ["Keyboard": ["device_batteryLevelMain": 81]],
            ["Mouse": ["device_batteryLevelMain": 0]]
        ])
        let keyboard = try XCTUnwrap(report.devices.first { $0.name == "Keyboard" })
        XCTAssertEqual(report.menuBarDevice(preferredID: nil)?.name, "Mouse")
        XCTAssertEqual(report.menuBarDevice(preferredID: keyboard.id)?.name, "Keyboard")
        XCTAssertEqual(report.menuBarDevice(preferredID: "missing")?.percentage, 0)
        XCTAssertNil(try snapshot(connected: [["Silent": [:]]]).menuBarDevice(preferredID: nil))
    }

    func testRejectedReportsAreDistinctFromEmptyConnectedList() {
        for invalid in [
            "", "{}", "[]", #"{"SPBluetoothDataType":[]}"#,
            #"{"SPBluetoothDataType":[{}]}"#,
            #"{"SPBluetoothDataType":[{"controller_properties":{},"device_connected":"unavailable"}]}"#,
        ] {
            XCTAssertThrowsError(try BatterySnapshot(data: Data(invalid.utf8)))
        }
    }
}

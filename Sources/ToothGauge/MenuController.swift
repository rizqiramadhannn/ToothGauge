import AppKit
import BatteryKit

private func localized(_ english: String, _ indonesian: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("id") == true ? indonesian : english
}

private func displayLevel(_ level: BatteryLevel) -> String {
    let label: String
    switch level.component {
    case .main: return "\(level.percent)%"
    case .left: label = localized("Left", "Kiri")
    case .right: label = localized("Right", "Kanan")
    case .caseBattery: label = localized("Case", "Casing")
    }
    return "\(label) \(level.percent)%"
}

final class MenuController: NSObject, NSApplicationDelegate {
    private let menu = NSMenu()
    private let readerQueue = DispatchQueue(label: "dev.rizqiramadhan.ToothGauge.reader", qos: .utility)
    private let preferenceKey = "preferredBluetoothDevice"
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var reading = false
    private var report: BatterySnapshot?
    private var message = localized("Reading Bluetooth…", "Membaca Bluetooth…")

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu.autoenablesItems = false
        statusItem.menu = menu
        redraw()
        refresh()

        let timer = Timer(timeInterval: 60, target: self, selector: #selector(refresh),
                          userInfo: nil, repeats: true)
        timer.tolerance = 8
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refresh),
            name: NSWorkspace.didWakeNotification, object: nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func refresh() {
        guard !reading else { return }
        reading = true
        readerQueue.async { [weak self] in
            let result = Result { try BatteryReader.read() }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.reading = false
                switch result {
                case .success(let snapshot):
                    guard self.report != snapshot else { return }
                    self.report = snapshot
                    if snapshot.bluetoothOff {
                        self.message = localized("Bluetooth is off", "Bluetooth mati")
                    } else if snapshot.devices.isEmpty {
                        self.message = localized("No devices connected", "Tidak ada perangkat terhubung")
                    } else {
                        self.message = localized("Battery level unavailable", "Persentase baterai tidak tersedia")
                    }
                case .failure:
                    self.report = nil
                    self.message = localized("Couldn’t read Bluetooth. Try refreshing.",
                                             "Bluetooth gagal dibaca. Coba perbarui.")
                }
                self.redraw()
            }
        }
    }

    private func redraw() {
        let devices = report?.devices ?? []
        let preferredID = UserDefaults.standard.string(forKey: preferenceKey)
        let selected = report?.menuBarDevice(preferredID: preferredID)
        let percent = selected?.percentage
        if let button = statusItem.button {
            button.image = batteryIcon(percent)
            button.imagePosition = percent == nil ? .imageOnly : .imageLeading
            button.title = percent.map { " \($0)%" } ?? ""
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            let summary = selected.map { "\($0.name) · \($0.levels.map(displayLevel).joined(separator: " · "))" } ?? message
            button.toolTip = summary
            button.setAccessibilityLabel("ToothGauge · \(summary)")
        }

        menu.removeAllItems()
        addLabel("ToothGauge")
        if devices.isEmpty {
            addLabel(message)
        } else {
            for device in devices {
                let detail = device.levels.isEmpty
                    ? localized("Battery unavailable", "Baterai tidak tersedia")
                    : device.levels.map(displayLevel).joined(separator: " · ")
                let row = action("\(device.name)   ·   \(detail)", #selector(pin(_:)))
                row.isEnabled = device.percentage != nil
                row.representedObject = device.id
                row.state = device.id == preferredID ? .on : .off
                row.toolTip = localized("Show this device in the menu bar", "Tampilkan perangkat ini di menu bar")
            }
        }
        if selected != nil || preferredID != nil {
            menu.addItem(.separator())
            let automatic = action(localized("Automatic (lowest battery)", "Otomatis (baterai terendah)"),
                                   #selector(unpin))
            automatic.state = preferredID == nil ? .on : .off
        }
        menu.addItem(.separator())
        action(localized("Refresh", "Perbarui"), #selector(refresh), key: "r")
        action(localized("Quit ToothGauge", "Keluar dari ToothGauge"), #selector(quit), key: "q")
    }

    private func addLabel(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    @discardableResult private func action(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func pin(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        UserDefaults.standard.set(id, forKey: preferenceKey)
        redraw()
    }

    @objc private func unpin() {
        UserDefaults.standard.removeObject(forKey: preferenceKey)
        redraw()
    }

    @objc private func quit() { NSApplication.shared.terminate(nil) }

    private func batteryIcon(_ percent: Int?) -> NSImage {
        let image = NSImage(size: NSSize(width: 21, height: 14), flipped: false) { _ in
            NSColor.black.set()
            let frame = NSBezierPath(roundedRect: NSRect(x: 1, y: 2, width: 16.5, height: 10),
                                     xRadius: 2.5, yRadius: 2.5)
            frame.lineWidth = 1.4
            frame.stroke()
            NSBezierPath(roundedRect: NSRect(x: 18.5, y: 5, width: 1.8, height: 4),
                         xRadius: 0.8, yRadius: 0.8).fill()
            if let percent, percent > 0 {
                let width = max(1, 13 * CGFloat(percent) / 100)
                NSBezierPath(roundedRect: NSRect(x: 2.75, y: 3.75, width: width, height: 6.5),
                             xRadius: min(1.2, width / 2), yRadius: 1.2).fill()
            } else if percent == nil {
                NSBezierPath(rect: NSRect(x: 6.5, y: 6.25, width: 5.5, height: 1.5)).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

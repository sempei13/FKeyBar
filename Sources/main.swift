// FKeyBar — a Touch Bar that behaves like a physical Mac function row.
//   Tap a key        -> its media/system action (F11 = volume down, F12 = volume up, ...)
//   Hold fn + tap    -> the real F1–F12 key is sent to the frontmost app
// Runs as a menu bar app (no Dock icon). Universal: Intel + Apple Silicon.

import AppKit
import ApplicationServices
import ServiceManagement

// MARK: - Low-level key posting

/// NX_KEYTYPE_* values from IOKit/hidsystem/ev_keymap.h
enum AuxKey: Int32 {
    case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3
    case mute = 7, play = 16, next = 17, previous = 18
    case illuminationUp = 21, illuminationDown = 22
}

func postAuxKey(_ key: AuxKey) {
    func send(_ down: Bool) {
        let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
        let data1 = Int((key.rawValue << 16) | ((down ? 0xa : 0xb) << 8))
        let ev = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags,
                                    timestamp: 0, windowNumber: 0, context: nil,
                                    subtype: 8, data1: data1, data2: -1)
        ev?.cgEvent?.post(tap: .cghidEventTap)
    }
    send(true); send(false)
}

func postFunctionKey(_ code: CGKeyCode) {
    let src = CGEventSource(stateID: .hidSystemState)
    for down in [true, false] {
        guard let ev = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down) else { continue }
        ev.flags.insert(.maskSecondaryFn)   // real F-keys carry the fn flag
        ev.post(tap: .cghidEventTap)
    }
}

func openSystemApp(_ names: [String]) {
    for name in names {
        let url = URL(fileURLWithPath: "/System/Applications/\(name).app")
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
            return
        }
    }
}

// MARK: - Key layout (classic Mac keyboard function row)

struct FKey {
    let label: String          // "F1"
    let symbol: String         // SF Symbol for the default action
    let keyCode: CGKeyCode     // virtual key code of the real F-key
    let repeats: Bool          // auto-repeat while held (volume/brightness)
    let action: () -> Void
}

let keys: [FKey] = [
    FKey(label: "F1",  symbol: "sun.min",             keyCode: 122, repeats: true)  { postAuxKey(.brightnessDown) },
    FKey(label: "F2",  symbol: "sun.max",             keyCode: 120, repeats: true)  { postAuxKey(.brightnessUp) },
    FKey(label: "F3",  symbol: "rectangle.3.group",   keyCode: 99,  repeats: false) { openSystemApp(["Mission Control"]) },
    FKey(label: "F4",  symbol: "square.grid.3x3",     keyCode: 118, repeats: false) { openSystemApp(["Apps", "Launchpad"]) },
    FKey(label: "F5",  symbol: "light.min",           keyCode: 96,  repeats: true)  { postAuxKey(.illuminationDown) },
    FKey(label: "F6",  symbol: "light.max",           keyCode: 97,  repeats: true)  { postAuxKey(.illuminationUp) },
    FKey(label: "F7",  symbol: "backward.fill",       keyCode: 98,  repeats: false) { postAuxKey(.previous) },
    FKey(label: "F8",  symbol: "playpause.fill",      keyCode: 100, repeats: false) { postAuxKey(.play) },
    FKey(label: "F9",  symbol: "forward.fill",        keyCode: 101, repeats: false) { postAuxKey(.next) },
    FKey(label: "F10", symbol: "speaker.slash.fill",  keyCode: 109, repeats: false) { postAuxKey(.mute) },
    FKey(label: "F11", symbol: "speaker.wave.1.fill", keyCode: 103, repeats: true)  { postAuxKey(.soundDown) },
    FKey(label: "F12", symbol: "speaker.wave.3.fill", keyCode: 111, repeats: true)  { postAuxKey(.soundUp) },
]

/// ProPresenter's F-key actions, as read from ProPresenter 22.0.1 → Key Mappings.
/// F8–F12 are unassigned there, so they keep their plain F-number labels.
let proPresenterBundlePrefix = "com.renewedvision.propresenter"
let proPresenterActions: [String: String] = [
    "F1": "Clear\nAll",
    "F2": "Clear\nSlide",
    "F3": "Clear\nMedia",
    "F4": "Clear\nProps",
    "F5": "Clear\nAudio",
    "F6": "Clear\nMessages",
    "F7": "Clear\nAnnounce.",
]

// MARK: - Touch Bar

final class FKeyBarController: NSObject, NSTouchBarDelegate {
    static let rowID = NSTouchBarItem.Identifier("com.trinitydigitalmedia.FKeyBar.row")
    static let trayID = NSTouchBarItem.Identifier("com.trinitydigitalmedia.FKeyBar.tray")

    private(set) var fnMode = false
    /// True while ProPresenter is the frontmost app; gray labels then show its F-key actions.
    private(set) var proPresenterMode = false
    private var buttons: [NSButton] = []
    private var lastFireTime: [Int: TimeInterval] = [:]
    let touchBar = NSTouchBar()
    var isShown = false

    override init() {
        super.init()
        touchBar.delegate = self
        touchBar.defaultItemIdentifiers = [Self.rowID]
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier id: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard id == Self.rowID else { return nil }
        let item = NSCustomTouchBarItem(identifier: id)
        buttons = keys.enumerated().map { i, key in
            let b = NSButton(title: "", target: self, action: #selector(tapped(_:)))
            b.tag = i
            b.bezelStyle = .rounded
            if key.repeats {
                b.isContinuous = true                // fire repeatedly while held, like a real key
                b.setPeriodicDelay(0.4, interval: 0.08)
            }
            b.translatesAutoresizingMaskIntoConstraints = false
            b.widthAnchor.constraint(equalToConstant: 78).isActive = true
            return b
        }
        let stack = NSStackView(views: buttons)
        stack.orientation = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 5
        item.view = stack
        refreshLabels()
        return item
    }

    func setProPresenterMode(_ on: Bool) {
        guard on != proPresenterMode else { return }
        proPresenterMode = on
        refreshLabels()
    }

    func setFnMode(_ on: Bool) {
        guard on != fnMode else { return }
        fnMode = on
        refreshLabels()
    }

    private func refreshLabels() {
        for (i, b) in buttons.enumerated() {
            let key = keys[i]
            if fnMode {
                b.image = nil
                b.imagePosition = .noImage
                b.bezelColor = NSColor.systemBlue.withAlphaComponent(0.55)
                if proPresenterMode, let action = proPresenterActions[key.label] {
                    // fn held in ProPresenter: the action itself, big and white, on two lines.
                    let para = NSMutableParagraphStyle()
                    para.alignment = .center
                    para.lineBreakMode = .byClipping
                    para.minimumLineHeight = 12
                    para.maximumLineHeight = 12
                    let longest = action.split(separator: "\n").map(\.count).max() ?? 0
                    b.attributedTitle = NSAttributedString(string: action, attributes: [
                        .font: NSFont.systemFont(ofSize: longest > 7 ? 10 : 12, weight: .semibold),
                        .foregroundColor: NSColor.white,
                        .paragraphStyle: para,
                        .baselineOffset: 6,
                    ])
                } else {
                    b.title = key.label
                }
            } else {
                b.image = NSImage(systemSymbolName: key.symbol, accessibilityDescription: key.label)
                if proPresenterMode, let action = proPresenterActions[key.label] {
                    // Two small gray lines, e.g. "Clear" / "All", next to the icon.
                    let para = NSMutableParagraphStyle()
                    para.alignment = .left
                    para.lineBreakMode = .byClipping
                    para.minimumLineHeight = 9
                    para.maximumLineHeight = 9
                    b.attributedTitle = NSAttributedString(string: action, attributes: [
                        // Long words ("Messages", "Announce.") get a touch smaller so they fit the key.
                        .font: NSFont.systemFont(ofSize: action.split(separator: "\n").contains { $0.count > 7 } ? 7.5 : 8.5, weight: .medium),
                        .baselineOffset: 4.5,
                        .foregroundColor: NSColor.secondaryLabelColor,
                        .paragraphStyle: para,
                    ])
                } else {
                    b.attributedTitle = NSAttributedString(string: " " + key.label, attributes: [
                        .font: NSFont.systemFont(ofSize: 10, weight: .medium),
                        .foregroundColor: NSColor.secondaryLabelColor,
                    ])
                }
                b.imagePosition = .imageLeading
                b.bezelColor = nil
            }
        }
    }

    @objc private func tapped(_ sender: NSButton) {
        let key = keys[sender.tag]
        // Live check of fn at tap time (the poller may lag by a few ms).
        let fnDown = NSEvent.modifierFlags.contains(.function) || fnMode
        if fnDown {
            // Continuous buttons fire repeatedly; for real F-keys only send one press per touch.
            let now = ProcessInfo.processInfo.systemUptime
            if key.repeats, let last = lastFireTime[sender.tag], now - last < 0.35 { lastFireTime[sender.tag] = now; return }
            lastFireTime[sender.tag] = now
            postFunctionKey(key.keyCode)
        } else {
            key.action()
        }
    }

    func show() {
        DFR.setCloseBoxHidden()
        NSTouchBar.presentSystemModalTouchBar(touchBar, placement: 1, systemTrayItemIdentifier: Self.trayID)
        DFR.setControlStripPresence(Self.trayID, true)
        isShown = true
    }

    func hide() {
        NSTouchBar.dismissSystemModalTouchBar(touchBar)
        DFR.setControlStripPresence(Self.trayID, false)
        isShown = false
    }
}

/// DFRFoundation (private framework behind the Touch Bar), loaded at runtime so
/// the binary doesn't need to link against it.
enum DFR {
    private static let handle = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY)

    static func setCloseBoxHidden() {
        typealias Fn = @convention(c) (Bool) -> Void
        guard let h = handle, let sym = dlsym(h, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        unsafeBitCast(sym, to: Fn.self)(false)
    }

    static func setControlStripPresence(_ id: NSTouchBarItem.Identifier, _ present: Bool) {
        typealias Fn = @convention(c) (CFString, Bool) -> Void
        guard let h = handle, let sym = dlsym(h, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        unsafeBitCast(sym, to: Fn.self)(id.rawValue as CFString, present)
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let bar = FKeyBarController()
    var statusItem: NSStatusItem!
    var pollTimer: Timer?

    func applicationDidFinishLaunching(_ note: Notification) {
        // Posting key events requires Accessibility permission; prompt once if missing.
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "Fn"
        statusItem.button?.font = .systemFont(ofSize: 12, weight: .semibold)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        bar.show()

        // Watch the fn key. Polling the hardware modifier state needs no extra permission.
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self] _ in
            self?.bar.setFnMode(NSEvent.modifierFlags.contains(.function))
        }
        RunLoop.main.add(pollTimer!, forMode: .common)

        // Show ProPresenter's F-key actions whenever it's the front app.
        let ws = NSWorkspace.shared.notificationCenter
        updateFrontApp(NSWorkspace.shared.frontmostApplication)
        ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            self?.updateFrontApp(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
        }

        // The system drops our bar after sleep / display changes; put it back.
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.bar.isShown else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.bar.show() }
            }
        }
    }

    func updateFrontApp(_ app: NSRunningApplication?) {
        let id = app?.bundleIdentifier?.lowercased() ?? ""
        bar.setProPresenterMode(id.hasPrefix(proPresenterBundlePrefix))
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let toggle = NSMenuItem(title: bar.isShown ? "Restore Standard Touch Bar" : "Show Function Row",
                                action: #selector(toggleBar), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)

        if fnHoldShowsSystemFKeys() {
            let fix = NSMenuItem(title: "⚠︎ Holding fn shows macOS's F-keys — Fix in Keyboard Settings…",
                                 action: #selector(openKeyboardSettings), keyEquivalent: "")
            fix.target = self
            menu.addItem(fix)
        }

        if !AXIsProcessTrusted() {
            let ax = NSMenuItem(title: "⚠︎ Grant Accessibility Permission…", action: #selector(openAccessibility), keyEquivalent: "")
            ax.target = self
            menu.addItem(ax)
        }

        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        let info = NSMenuItem(title: "Tap = media action · Hold fn + tap = F1–F12", action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit FKeyBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    /// macOS's "Press and hold fn key to" Touch Bar setting. Unless it's "Show App Controls",
    /// macOS draws its own F-keys over FKeyBar while fn is held. A missing key means the
    /// default, which is "Show F1, F2, etc. Keys".
    func fnHoldShowsSystemFKeys() -> Bool {
        let modes = UserDefaults(suiteName: "com.apple.touchbar.agent")?.dictionary(forKey: "PresentationModeFnModes")
        return (modes?["appWithControlStrip"] as? String) != "app"
    }

    @objc func openKeyboardSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
    }

    @objc func toggleBar() { bar.isShown ? bar.hide() : bar.show() }

    @objc func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nYou can add FKeyBar manually in System Settings → General → Login Items."
            alert.runModal()
        }
    }

    func applicationWillTerminate(_ note: Notification) { bar.hide() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

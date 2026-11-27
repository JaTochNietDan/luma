import AppKit
import SwiftUI
import Carbon
import ServiceManagement
import Sparkle
import LumaCore

final class PalettePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = PaletteModel()
    var panel: PalettePanel!
    var status: NSStatusItem!
    var hotKey: EventHotKeyRef?
    var handler: EventHandlerRef?
    var monitor: Any?
    var previousApp: NSRunningApplication?
    var activationObserver: NSObjectProtocol?
    var updater: SPUStandardUpdaterController?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        model.demo = CommandLine.arguments.contains("--demo")
        if !model.demo {
            updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        }
        previousApp = NSWorkspace.shared.frontmostApplication
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
            self?.previousApp = app
        }
        panel = PalettePanel(contentRect: NSRect(x: 0, y: 0, width: 680, height: 540), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.level = .floating; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true; panel.delegate = self
        panel.contentView = NSHostingView(rootView: PaletteView(model: model))
        model.dismiss = { [weak self] in self?.panel.orderOut(nil) }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "sparkle.magnifyingglass", accessibilityDescription: "Luma")
        rebuildMenu()
        registerHotkey()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isKeyWindow else { return event }
            switch event.keyCode {
            case 53: self.panel.orderOut(nil); return nil
            case 125: self.model.move(1); return nil
            case 126: self.model.move(-1); return nil
            default: return event
            }
        }
        if model.demo || !UserDefaults.standard.bool(forKey: "onboarded") {
            showPalette(); UserDefaults.standard.set(true, forKey: "onboarded")
        }
    }
    func rebuildMenu() {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: ""); item.target = self; menu.addItem(item); return item
        }
        _ = add("Open Luma     ⌃⌥Space", #selector(showPalette))
        menu.addItem(.separator())
        let alternate = UserDefaults.standard.bool(forKey: "alternateShortcut")
        _ = add(alternate ? "Use shortcut ⌃⌥Space" : "Use shortcut ⇧⌘P", #selector(toggleShortcut))
        let login = add("Launch at Login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        _ = add("Accessibility Settings…", #selector(accessibility))
        _ = add("Check for Updates…", #selector(checkForUpdates))
        menu.addItem(.separator())
        _ = add("Quit Luma", #selector(quit))
        status.menu = menu
        menu.items.first?.title = "Open Luma     " + (alternate ? "⇧⌘P" : "⌃⌥Space")
    }
    func registerHotkey() {
        if let hotKey { UnregisterEventHotKey(hotKey) }; hotKey = nil
        if handler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let delegate = Unmanaged<AppDelegate>.fromOpaque(context).takeUnretainedValue()
                DispatchQueue.main.async { delegate.togglePalette() }
                return noErr
            }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        let alternate = UserDefaults.standard.bool(forKey: "alternateShortcut")
        let result = RegisterEventHotKey(UInt32(alternate ? kVK_ANSI_P : kVK_Space), UInt32(alternate ? cmdKey | shiftKey : controlKey | optionKey), EventHotKeyID(signature: 0x4C554D41, id: 1), GetApplicationEventTarget(), 0, &hotKey)
        if result != noErr {
            let alert = NSAlert(); alert.messageText = "Luma’s shortcut is already in use"
            alert.informativeText = "Open Luma from the menu bar and choose the other shortcut."; alert.runModal()
        }
    }
    func togglePalette() { if panel.isVisible { panel.orderOut(nil) } else { showPalette() } }
    @objc func showPalette() {
        let front = NSWorkspace.shared.frontmostApplication
        let target = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? previousApp : front
        model.load(target ?? previousApp)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - 340, y: frame.midY - 200))
        }
        panel.makeKeyAndOrderFront(nil)
    }
    func windowDidResignKey(_ notification: Notification) { panel.orderOut(nil) }
    @objc func toggleShortcut() {
        UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: "alternateShortcut"), forKey: "alternateShortcut")
        registerHotkey(); rebuildMenu()
    }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert(); alert.messageText = "Couldn’t change Launch at Login"; alert.informativeText = error.localizedDescription; alert.runModal()
        }
        rebuildMenu()
    }
    @objc func accessibility() { model.requestAccess() }
    @objc func checkForUpdates() { updater?.checkForUpdates(nil) }
    @objc func quit() { NSApp.terminate(nil) }
}

@main
enum LumaApp {
    @MainActor
    static func main() {
        if let index = CommandLine.arguments.firstIndex(of: "--render-preview"), CommandLine.arguments.indices.contains(index + 1) {
            _ = NSApplication.shared
            let model = PaletteModel(); model.demo = true; model.appName = "Preview workspace"
            let engine = SearchEngine(); engine.index(PaletteModel.samples)
            model.results = engine.search("", commands: PaletteModel.samples)
            model.semanticAvailable = engine.semanticAvailable
            let content = PaletteView(model: model).environment(\.colorScheme, .dark).background(Color(red: 0.09, green: 0.09, blue: 0.12))
            let host = NSHostingView(rootView: content)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 680, height: 540), styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            host.frame = NSRect(x: 0, y: 0, width: 680, height: 540)
            host.layoutSubtreeIfNeeded()
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                if let data = bitmap.representation(using: .png, properties: [:]) { try? data.write(to: URL(fileURLWithPath: CommandLine.arguments[index + 1])) }
            }
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

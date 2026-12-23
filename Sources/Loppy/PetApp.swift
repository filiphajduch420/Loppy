import AppKit
import SwiftUI

enum WindowID { static let add = "add", edit = "edit", update = "update" }

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) { 
        AppModel.shared.start()
        Updater.shared.start(AppModel.shared)
        // The Add Pet window opens by itself then; without this it can end up behind the other apps.
        if AppModel.shared.greets, !Updater.hasJustUpdated { NSApp.activate() }
    }
    /// A pet's file was double-clicked.
    func application(_ a: NSApplication, open urls: [URL]) {
        for u in urls.prefix(AppModel.limit) where u.isFileURL {
            guard let text = PetFile.bringIn(u, AppModel.shared) else { continue }
            let n = NSAlert()
            n.messageText = u.lastPathComponent; n.informativeText = text
            NSApp.activate()
            n.runModal()
            return
        }
    }
    func applicationWillTerminate(_ n: Notification) { AppModel.shared.settle() }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }
}

struct PetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private let model = AppModel.shared

    var body: some Scene {
        MenuBarExtra { MenuView(model: model) } label: { BarLabel(model: model) }
            .menuBarExtraStyle(.window)
        Window("Add Pet", id: WindowID.add) { AddPetView(model: model) }
            .windowResizability(.contentSize)
            .defaultLaunchBehavior(model.greets && !Updater.hasJustUpdated ? .presented : .suppressed)
            .restorationBehavior(.disabled)
        Window("Edit Pet", id: WindowID.edit) { EditPetView(model: model) }
            .windowResizability(.contentSize)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
        Window("Software Update", id: WindowID.update) { UpdateView(updater: .shared, model: model) }
            .windowResizability(.contentSize)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
        Settings { SettingsView(model: model) }
    }
}

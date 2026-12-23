import AppKit
import PetCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    enum Tab: String, CaseIterable { case pet, behavior, general, about }
    let model: AppModel
    var updater = Updater.shared
    @State var tab = Tab.pet

    var body: some View {
        TabView(selection: $tab) {
            PetTab(model: model).id(model.pet?.id).tabItem { Label("Pet", systemImage: "pawprint") }.tag(Tab.pet)
            BehaviorTab(model: model).tabItem { Label("Behavior", systemImage: "figure.run") }.tag(Tab.behavior)
            GeneralTab(model: model).tabItem { Label("General", systemImage: "gearshape") }.tag(Tab.general)
            AboutTab(updater: updater, model: model).tabItem { Label("About", systemImage: "info.circle") }.tag(Tab.about)
        }
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private extension View {
    func settingsForm() -> some View { formStyle(.grouped).scrollDisabled(true).fixedSize(horizontal: false, vertical: true) }
    func note() -> some View { font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
}

struct NoPet: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ContentUnavailableView {
            Label("No Pet Yet", systemImage: "pawprint")
        } description: {
            Text("Make a little companion from photos of your own animal.")
        } actions: {
            Button("Add Pet…") { openWindow(id: WindowID.add); NSApp.activate() }.buttonStyle(.borderedProminent)
        }
        .frame(height: 260)
    }
}

/// Which animal the tab is about, when there are more.
private struct WhichPet: View {
    let model: AppModel

    var body: some View {
        if model.pets.count > 1 {
            Section {
                Picker("Pet", selection: Binding(get: { model.pet?.id }, set: { if let p = model.pet($0) { model.select(p) } })) {
                    ForEach(model.pets) { Text($0.saved.name).tag(Optional($0.id)) }
                }
            }
        }
    }
}

/// Another animal gets a new tab (`id`), so that the fields never belong to the previous one.
private struct PetTab: View {
    let model: AppModel
    @State private var name = ""
    @State private var deleting = false
    @State private var problem: String?
    @FocusState private var focused: Bool
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let pet = model.pet {
            Form {
                WhichPet(model: model)
                Section {
                    HStack(spacing: 16) {
                        Portrait(look: pet.look, height: 72).frame(width: 84)
                        TextField("Name", text: $name).focused($focused)
                    }
                    .onAppear { name = pet.saved.name }
                    .onChange(of: name) {
                        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !t.isEmpty { pet.change { $0.name = t } }
                    }
                    // An empty name is not kept.
                    .onChange(of: focused) { if !focused { name = pet.saved.name } }
                    Toggle("Show the name above your pet", isOn: Binding(get: { pet.saved.showsName }, set: { on in pet.change { $0.showsName = on } }))
                    Slider(value: Binding(get: { pet.saved.height }, set: { pet.setHeight($0) }), in: SavedPet.heights) { Text("Size") }
                        minimumValueLabel: { Image(systemName: "pawprint.fill").font(.system(size: 9)).foregroundStyle(.secondary) }
                        maximumValueLabel: { Image(systemName: "pawprint.fill").font(.system(size: 16)).foregroundStyle(.secondary) }
                }
                Section {
                    LabeledContent("Look") { Button("Edit…") { model.editing = pet.id; openWindow(id: WindowID.edit); NSApp.activate() } }
                    LabeledContent("Another pet") {
                        Button("From a File…") { ask { await PetFile.bringIn(model) } }.disabled(!model.canAdd)
                        Button("Add…") { openWindow(id: WindowID.add); NSApp.activate() }.disabled(!model.canAdd)
                    }
                    if !model.canAdd { Text("Up to \(AppModel.limit) pets can live here at once.").note() }
                    LabeledContent("Save as") {
                        Button("Picture…") { ask { await PetFile.savePicture(pet) } }
                        Button("File…") { ask { await PetFile.export(pet) } }
                    }
                    Text("The picture has no background. The file takes your pet to another Mac; there are no photos in it.").note()
                    HStack {
                        if let problem { Text(problem).note() } else if let s = pet.saved.since {
                            Text("With you since \(s.formatted(date: .long, time: .omitted))").note()
                        }
                        Spacer()
                        Button("Delete Pet…", role: .destructive) { deleting = true }
                    }
                }
            }
            .settingsForm()
            .confirmationDialog("Delete \(pet.saved.name)?", isPresented: $deleting) {
                Button("Delete", role: .destructive) {
                    do { try model.delete(pet) } catch { problem = model.explain(error) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { Text("The name, the look and all values will be deleted. This can't be undone.") }
        } else if model.canAdopt { NoPet(model: model) } else {
            Text(model.trouble == .unreadable ? "Your pet's file can't be read right now" : "Your pet comes from a newer version").foregroundStyle(.secondary).frame(maxWidth: .infinity).frame(height: 260)
        }
    }

    private func ask(_ what: @escaping @MainActor () async -> String?) { Task { problem = await what() } }
}

private struct BehaviorTab: View {
    let model: AppModel
    @State private var notified: Bool?

    var body: some View {
        if let pet = model.pet {
            Form {
                WhichPet(model: model)
                Section {
                    Picker("Activity", selection: Binding(get: { pet.saved.activity }, set: { a in pet.change { $0.activity = a } })) {
                        ForEach(Activity.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Picker("Mode", selection: Binding(get: { pet.life.mode }, set: { model.setMode($0, of: pet) })) {
                        ForEach(LifeMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(pet.life.mode.explanation).note()
                        if pet.life.mode == .survival {
                            Text("Full bowls last 8 hours for food and 6 hours for water. Time counts only while your Mac is awake and unlocked. Pause stops it too.").note()
                        } else {
                            Text("Survival starts with full bowls and full health.").note()
                        }
                    }
                    if pet.life.mode == .survival, notified == false {
                        HStack {
                            Text("Notifications are off. The paw in the menu bar will still tell you when something is needed.").note()
                            Spacer(minLength: 12)
                            Button("Open Settings…") {
                                if let u = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(AppInfo.bundleID)") {
                                    NSWorkspace.shared.open(u)
                                }
                            }
                        }
                    }
                }
                Section {
                    Toggle("Show in front of windows", isOn: Binding(get: { model.staysInFront }, set: { model.setStaysInFront($0) }))
                }
            }
            .settingsForm()
            .task(id: pet.life.mode) {
                while !Task.isCancelled { notified = await model.notices.allowed(); try? await Task.sleep(for: .seconds(2)) }
            }
        } else { NoPet(model: model) }
    }
}

private struct GeneralTab: View {
    let model: AppModel
    @State private var login = SMAppService.mainApp.status
    @State private var loginProblem: String?
    @State private var language = AppLanguage.current
    /// The language this copy of the app runs in.
    @State private var started = AppLanguage.current

    var body: some View {
        Form {
            Section {
                // Not `set: setLogin`: the compiler of Xcode 26 crashes on it.
                Toggle("Open at login", isOn: Binding(get: { login == .enabled || login == .requiresApproval }, set: { setLogin($0) }))
                    .disabled(!AppInfo.isBundled)
                if login == .requiresApproval {
                    HStack {
                        Text("Waiting for your approval in System Settings.").note()
                        Spacer(minLength: 12)
                        Button("Open Settings…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if let loginProblem { Text(loginProblem).note() }
            }
            Section {
                Picker("Language", selection: $language) {
                    Text("System").tag(AppLanguage.system)
                    Text(verbatim: "English").tag(AppLanguage.en)
                    Text(verbatim: "Čeština").tag(AppLanguage.cs)
                }
                .onChange(of: language) { language.use() }
                if language != started {
                    HStack {
                        Text("The language changes after a relaunch.").note()
                        Spacer(minLength: 12)
                        Button("Relaunch Now") { model.relaunch() }.disabled(!AppInfo.isBundled)
                    }
                }
            }
            Section {
                LabeledContent("Dock") { AccessStatus(model: model) }
                Text("With Accessibility access, your pet knows exactly where the Dock is and can land right on it.").note()
            }
        }
        .settingsForm()
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login = SMAppService.mainApp.status             // it can be changed in System Settings
        }
    }

    private func setLogin(_ on: Bool) {
        loginProblem = nil
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { loginProblem = error.localizedDescription }
        login = SMAppService.mainApp.status
    }
}

private struct AboutTab: View {
    let updater: Updater, model: AppModel
    @State private var showsLegal = false

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96).accessibilityHidden(true)
            Text(verbatim: AppInfo.name).font(.title.weight(.semibold))
            Text("Version \(AppInfo.version)").foregroundStyle(.secondary).textSelection(.enabled)
            Text("Photos are read on this Mac only. They never leave it and are never saved.")
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            VStack(spacing: 4) {
                Text("Made by \(AppInfo.author)")
                HStack(spacing: 14) {
                    Link("Website", destination: AppInfo.authorsPage)
                    Link("GitHub", destination: AppInfo.authorsGitHub)
                }
            }
            .padding(.top, 10)
            Button("Privacy and Licenses…") { showsLegal = true }.padding(.top, 8)
            Form { UpdateSettings(updater: updater, model: model) }.settingsForm().scrollContentBackground(.hidden)
        }
        .padding(.top, 28).frame(maxWidth: .infinity)
        .sheet(isPresented: $showsLegal) { LegalView() }
    }
}

import AppKit
import PetArt
import PetCore
import PetDesktop
import SwiftUI

/// The Add Pet window: what is being entered on the left, the animal it makes on the right.
struct AddPetView: View {
    enum Step: Int, CaseIterable { case species, photos, look, name, dock }

    let model: AppModel
    @State var draft = PetDraft()
    @State var step = Step.species
    @State private var asksForDock = false
    @State private var choosing = false
    @State private var targeted = false
    @State private var problem: String?
    @FocusState private var nameFocused: Bool
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let size = CGSize(width: 800, height: 560)

    var body: some View {
        Group {
            if model.canAdopt { wizard } else if model.trouble == .unreadable { unreadable } else { newer }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .onAppear {
            model.checkTrust()
            asksForDock = !model.trusted
        }
        .onDisappear { draft.photos.clear(); draft = PetDraft(); step = .species; problem = nil }     // photos are never kept
    }

    private var wizard: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        Text(subtitle).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 24).padding(.top, 20)
                    content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                VStack(spacing: 14) {
                    PetStage(look: draft.shown, height: draft.height, tag: draft.showsName && step.rawValue >= Step.name.rawValue ? draft.trimmedName : nil,
                             showsDock: step == .dock)
                    if step == .look { SizeAndBuild(draft: draft); PhotoStrip(tray: draft.photos) }
                }
                .frame(width: 330).padding(.top, 20).padding(.trailing, 24)
            }
            footer
        }
        .opensPhotos(of: draft)
    }

    private var title: LocalizedStringKey {
        switch step {
        case .species: "Who is your pet?"
        case .photos: "Add photos"
        case .look: "Fine-tune the look"
        case .name: "Name and mode"
        case .dock: "Hop onto the Dock"
        }
    }

    private var subtitle: LocalizedStringKey {
        switch step {
        case .species: "It will live at the bottom of your screen."
        case .photos: "Two to four are best: in good light, from the side and from the front."
        case .look: "Make it the one you know."
        case .name: "You can change both later in Settings."
        case .dock: "With Accessibility access, your pet knows exactly where the Dock is and can land right on it."
        }
    }

    // MARK: Steps

    @ViewBuilder private var content: some View {
        switch step {
        case .species: speciesStep
        case .photos: photosStep
        case .look:
            LookEditor(look: $draft.look, samples: draft.photos.readings.isEmpty ? Samples.all(draft.species) : [], choose: { draft.start(with: $0) },
                       breed: draft.breed, celebrates: $draft.celebrates, feast: draft.feast,
                       chooseKind: { draft.choose($0) }, changedBody: { draft.keepBody() })
                .padding(.horizontal, 4)
        case .name: nameStep
        case .dock: dockStep
        }
    }

    private var speciesStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            if case .broken(let url) = model.trouble {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Your pet's file couldn't be read", systemImage: "exclamationmark.triangle.fill").font(.headline)
                    Text("Nothing was deleted. The old file is kept as “\(url.lastPathComponent)”.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
            }
            TilePicker(label: "Species", values: Species.allCases,
                       selection: Binding(get: { draft.species }, set: { if let s = $0 { draft.species = s } }), minWidth: 110, spacing: 12) { s in
                VStack(spacing: 8) {
                    Portrait(look: Samples.standard(s), height: 92)
                    Text(s.title).font(.headline)
                }
                .padding(.vertical, 14).padding(.horizontal, 6)
            }
        }
        .padding(.horizontal, 24).padding(.top, 20)
    }

    private var photosStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(.quaternary.opacity(targeted ? 0.9 : 0.4))
                RoundedRectangle(cornerRadius: 16).strokeBorder(targeted ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator),
                                                                style: StrokeStyle(lineWidth: targeted ? 2 : 1, dash: draft.photos.photos.isEmpty ? [6, 5] : []))
                if draft.photos.photos.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.badge.plus").font(.system(size: 40, weight: .light)).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text("Drop photos here").font(.headline)
                        chooseButton
                    }
                } else {
                    VStack(spacing: 14) {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(112), spacing: 10), count: 3), spacing: 10) {
                            ForEach(draft.photos.photos) { PhotoTile(tray: draft.photos, photo: $0, size: 112) }
                        }
                        if !draft.photos.isFull { chooseButton }
                    }
                    .padding(12)
                }
            }
            .choosesPhotos(draft.photos, isPresented: $choosing) { targeted = $0 }
            if let other = draft.otherSpecies {
                HStack(spacing: 10) {
                    Label { Text(other.looksLike).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "questionmark.circle") }
                    Spacer(minLength: 0)
                    Button(other.switchTo) { draft.species = other }
                }
                .font(.callout)
            } else if let help {
                Label { Text(help).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "lightbulb") }
                    .font(.callout)
            }
            Label("Photos never leave your Mac and are not saved.", systemImage: "lock").font(.callout).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 4)
    }

    private var chooseButton: some View {
        Button("Choose Photos…") { choosing = true }.keyboardShortcut("o")
    }

    private var help: LocalizedStringKey? {
        draft.photos.help ?? (draft.photos.readings.isEmpty ? nil : "Click a photo to check what was found in it.")
    }

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Name", text: $draft.name, prompt: Text("Name")).textFieldStyle(.roundedBorder).controlSize(.large)
                    .labelsHidden().focused($nameFocused)
                Toggle("Show the name above your pet", isOn: $draft.showsName)
            }
            VStack(alignment: .leading, spacing: 8) {
                TilePicker(label: "Mode", values: LifeMode.allCases, selection: Binding(get: { draft.mode }, set: { if let m = $0 { draft.mode = m } }),
                           minWidth: 300) { m in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: m == .immortal ? "infinity" : "heart.fill").font(.title3)
                            .foregroundStyle(m == .immortal ? AnyShapeStyle(.secondary) : AnyShapeStyle(.pink)).frame(width: 26)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(m.title).font(.headline)
                            Text(m.explanation).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                }
                if draft.mode == .survival {
                    Text("Time counts only while your Mac is awake and unlocked. \(AppInfo.name) will ask to send notifications.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let problem { Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.horizontal, 24).padding(.top, 20)
        .onAppear { nameFocused = true }
    }

    private var dockStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            AccessStatus(model: model)
            Text("This is optional. Without it, the place of the Dock is only estimated.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let problem { Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.horizontal, 24).padding(.top, 20)
    }

    /// Another version of the app wrote the file; making a new pet would overwrite it.
    private var newer: some View {
        ContentUnavailableView {
            Label("Your pet comes from a newer version", systemImage: "arrow.up.circle")
        } description: {
            Text("This version of \(AppInfo.name) can't read it and has left it untouched. Install the latest version to see your pet again.")
        }
    }

    /// The file may be readable again at the next start.
    private var unreadable: some View {
        ContentUnavailableView {
            Label("Your pet's file can't be read right now", systemImage: "exclamationmark.triangle")
        } description: {
            Text("Nothing was changed. Quit \(AppInfo.name) and open it again to try once more.")
        }
    }

    // MARK: Moving on

    private var steps: [Step] { Step.allCases.filter { $0 != .dock || asksForDock } }
    private var isLast: Bool { step == steps.last }

    private var footer: some View {
        ZStack {
            HStack(spacing: 7) {
                ForEach(steps, id: \.self) { s in
                    Circle().fill(s == step ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary)).frame(width: 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(step.rawValue + 1) of \(steps.count)")
            HStack {
                if step != .species { Button("Back") { move(-1) }.keyboardShortcut("[", modifiers: .command) }
                Spacer()
                Button(next) { isLast ? finish() : move(1) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(step == .photos && draft.photos.isBusy || step == .name && draft.trimmedName.isEmpty)
            }
        }
        .controlSize(.large).padding(.horizontal, 24).padding(.vertical, 18)
    }

    private var next: LocalizedStringKey {
        if isLast { return "Add to Desktop" }
        return step == .photos && draft.photos.photos.isEmpty ? "Continue Without Photos" : "Continue"
    }

    private func move(_ by: Int) {
        guard let i = steps.firstIndex(of: step), steps.indices.contains(i + by) else { return }
        problem = nil
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { step = steps[i + by] }
    }

    private func finish() {
        do {
            try model.adopt(name: draft.trimmedName, look: draft.look.look, height: draft.height, showsName: draft.showsName, mode: draft.mode,
                            celebrates: draft.celebrates)
            dismissWindow(id: WindowID.add)
        } catch { problem = model.explain(error) }
    }
}

/// Whether Accessibility is allowed; turns green by itself when it is granted in System Settings.
struct AccessStatus: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            if model.trusted {
                Label { Text("Accessibility access is allowed") } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
            } else {
                Button("Allow Accessibility Access…") { DockWatcher.requestAccess() }
            }
        }
        .task {
            // macOS does not tell anyone about the change, so look while this is on screen.
            while !Task.isCancelled { model.checkTrust(); try? await Task.sleep(for: .seconds(1)) }
        }
    }
}

/// The Edit Pet window. The animal on the desktop follows every change; Cancel puts it back.
struct EditPetView: View {
    let model: AppModel
    /// Given from the start only in the debug pictures.
    @State var draft: PetDraft?
    /// The animal this draft belongs to.
    @State private var pet: Companion?
    @State private var isDone = false
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(spacing: 0) {
            if let draft {
                @Bindable var draft = draft
                HStack(alignment: .top, spacing: 0) {
                    LookEditor(look: $draft.look, isEditing: true, celebrates: $draft.celebrates, feast: draft.feast, chooseKind: { draft.choose($0) }, changedBody: { draft.keepBody() })
                    VStack(spacing: 14) {
                        PetStage(look: draft.shown, height: draft.height, tag: pet?.saved.showsName == true ? pet?.saved.name : nil)
                        SizeAndBuild(draft: draft)
                        PhotoStrip(tray: draft.photos)
                        if !draft.photos.readings.isEmpty {
                            Button("Use Colors From Photos") { draft.usePhotos() }.disabled(draft.fromPhotos == draft.look.look)
                        }
                    }
                    .frame(width: 330).padding(.top, 20).padding(.trailing, 24)
                }
                .opensPhotos(of: draft)
                HStack {
                    Spacer()
                    Button("Cancel") { dismissWindow(id: WindowID.edit) }.keyboardShortcut(.cancelAction)
                    Button("Done") { isDone = true; pet?.setLook(draft.look.look, height: draft.height, celebrates: draft.celebrates); dismissWindow(id: WindowID.edit) }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                }
                .controlSize(.large).padding(.horizontal, 24).padding(.vertical, 18)
                .onChange(of: draft.look) { tryOut(draft) }
                .onChange(of: draft.height) { tryOut(draft) }
                .onChange(of: draft.celebrates) { tryOut(draft) }
                .onChange(of: pet?.saved.height) { _, h in if let h { draft.follow(height: h) } }
            } else { Color.clear }
        }
        .frame(width: AddPetView.size.width, height: AddPetView.size.height)
        .onAppear { begin() }
        .onDisappear { end() }
        // Edit was chosen for another animal while this window was open.
        .onChange(of: model.editing) { if pet != nil, model.pet(model.editing) != nil { end(); begin() } }
        // Deleted: there is nothing left to edit here.
        .onChange(of: model.pets.map(\.id)) { if let pet, model.pet(pet.id) == nil { draft?.photos.opened = nil; dismissWindow(id: WindowID.edit) } }
    }

    private func begin() {
        let p = model.pet(model.editing) ?? model.pet
        isDone = false; pet = p
        if draft == nil { draft = p.map { PetDraft($0.saved.appearance, height: $0.saved.height, celebrates: $0.saved.celebrates, since: $0.saved.since, isEditing: true) } }
    }

    private func end() {
        if !isDone { pet?.tryOut(nil) }
        draft?.photos.opened = nil
        draft?.photos.clear(); draft = nil; pet = nil
    }

    private func tryOut(_ d: PetDraft) { pet?.tryOut(d.shown, height: d.height) }
}

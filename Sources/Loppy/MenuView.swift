import AppKit
import PetCore
import SwiftUI

/// What opens from the paw in the menu bar.
struct MenuView: View {
    let model: AppModel
    var updater = Updater.shared
    @State var startingOver = false
    @State private var problem: String?
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let pet = model.pet {
                VStack(alignment: .leading, spacing: 14) {
                    if several { PetPicker(model: model) }
                    header(pet)
                    if !pet.isDead, model.paused || model.hidden { away }
                    if pet.isDead { farewell(pet) } else { care(pet) }
                    if let text = problem ?? model.saveProblem {
                        Label(text, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                    if let untouched {
                        Label(untouched, systemImage: "exclamationmark.triangle").font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 10)
                line
                if !pet.isDead { MenuRow("Call", "hand.wave") { model.call([pet]) } }
                if !pet.isDead {
                    if !pet.life.isWeak { MenuRow("Throw Ball", "tennisball") { model.play(pet) { $0.controller?.throwBall() } } }
                    MenuRow("Give Treat", pet.look.species.treat) { model.play(pet) { $0.snack() } }
                }
                if several { MenuRow("Call All", "pawprint") { model.call(model.pets) } }
                if model.pets.contains(where: { !$0.isDead }) {
                    MenuRow(model.paused ? "Resume" : "Pause", model.paused ? "play" : "pause") { model.setPaused(!model.paused) }
                }
                MenuRow(pet.saved.showsName ? "Hide Name" : "Show Name", "character.bubble") { pet.change { $0.showsName.toggle() } }
                MenuRow(several ? (model.hidden ? "Show Pets" : "Hide Pets") : (model.hidden ? "Show Pet" : "Hide Pet"), model.hidden ? "eye" : "eye.slash") { model.setHidden(!model.hidden) }
                line
                if !pet.isDead { MenuRow("Edit Pet…", "paintbrush") { model.editing = pet.id; open(WindowID.edit) } }
                if model.canAdd { MenuRow("Add Another Pet…", "plus") { open(WindowID.add) } }
            } else if model.canAdopt { invitation } else {
                if let untouched { Text(untouched).fixedSize(horizontal: false, vertical: true).padding(10) }
                line
            }
            UpdateRow(updater: updater, model: model)
            MenuRow("Settings…", "gearshape", shortcut: ",") { openSettings(); NSApp.activate() }
            MenuRow("Quit \(AppInfo.name)", "power", shortcut: "q") { NSApp.terminate(nil) }
        }
        .padding(8)
        .frame(width: 300)
    }

    private var several: Bool { model.pets.count > 1 }

    /// An animal is here that can't be shown.
    private var untouched: LocalizedStringKey? {
        switch model.trouble {
        case .unreadable: "Your pet's file can't be read right now. Nothing was changed. Quit \(AppInfo.name) and open it again to try once more."
        case .newer: "Your pet comes from a newer version of \(AppInfo.name). It was left untouched. Install the latest version to see it again."
        default: nil
        }
    }

    private var line: some View { Divider().padding(.horizontal, 10).padding(.vertical, 5) }

    private func open(_ id: String) { openWindow(id: id); NSApp.activate() }

    private func header(_ pet: Companion) -> some View {
        HStack(spacing: 14) {
            Portrait(look: pet.look, pose: pet.isDead ? .dead : .idle, height: 60).frame(width: 68)
            VStack(alignment: .leading, spacing: 2) {
                Text(pet.saved.name).font(.title3.weight(.semibold)).lineLimit(1).truncationMode(.tail).help(pet.saved.name)
                Text(Mood(pet, in: model).text).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// Both last until they are switched off, also over a restart, so they must not be overlooked.
    private var away: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.paused { Label(several ? "Paused. Your pets sleep until you resume." : "Paused. Your pet sleeps until you resume.", systemImage: "pause.circle.fill") }
            if model.hidden { Label(several ? "Hidden. Your pets are not on the desktop." : "Hidden. Your pet is not on the desktop.", systemImage: "eye.slash.circle.fill") }
        }
        .font(.callout).padding(.horizontal, 10).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func care(_ pet: Companion) -> some View {
        if pet.life.mode == .survival {
            let v = pet.life.vitals, a = pet.alerts
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 9) {
                VitalRow(title: "Food", symbol: "fork.knife", color: .orange, value: v.food, isLow: a.contains(.hungry))
                VitalRow(title: "Water", symbol: "drop.fill", color: .blue, value: v.water, isLow: a.contains(.thirsty))
                VitalRow(title: "Health", symbol: "heart.fill", color: .pink, value: v.health, isLow: a.contains(.ill))
            }
        }
        HStack(spacing: 8) {
            Button { model.serve(.food, to: pet) } label: { Label("Feed", systemImage: "fork.knife").frame(maxWidth: .infinity, minHeight: 18) }
            Button { model.serve(.water, to: pet) } label: { Label("Give Water", systemImage: "drop.fill").frame(maxWidth: .infinity, minHeight: 18) }
        }
        .controlSize(.large)
    }

    /// Nothing reproachful here.
    @ViewBuilder private func farewell(_ pet: Companion) -> some View {
        if startingOver {
            Text("Your current pet will be deleted. This can't be undone.").fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button { startingOver = false } label: { Text("Cancel").frame(maxWidth: .infinity) }
                Button(role: .destructive) {
                    do { try model.delete(pet); startingOver = false; open(WindowID.add) } catch { problem = model.explain(error) }
                } label: { Text("Start Over").frame(maxWidth: .infinity) }
            }
            .controlSize(.large)
        } else {
            Text("Thank you for the time together. You can bring your pet back, or start over with a new one.")
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button { model.revive(pet) } label: { Text("Bring Back").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                Button { startingOver = true } label: { Text("Start Over…").frame(maxWidth: .infinity) }
            }
            .controlSize(.large)
        }
    }

    private var invitation: some View {
        VStack(spacing: 10) {
            Image(systemName: "pawprint.fill").font(.system(size: 34)).foregroundStyle(.tint).accessibilityHidden(true)
            Text("Your pet on your desktop").font(.headline)
            Text("Drop in a few photos of your cat, dog or rabbit and see it come to life.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Button { open(WindowID.add) } label: { Text("Add Pet…").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 4)
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 12)
    }
}

private extension Species {
    var treat: String { switch self { case .rabbit: "carrot"; case .cat: "fish"; case .dog: "gift" } }
}

/// All animals side by side; the one the rest of the menu is about has a ring, one that needs something a mark.
struct PetPicker: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 5) {
            ForEach(model.pets) { p in
                let on = p === model.pet
                Button { model.select(p) } label: {
                    Portrait(look: p.look, pose: p.isDead ? .dead : .idle, height: 28).frame(width: 42, height: 42)
                        .background(.quaternary.opacity(on ? 1 : 0.5), in: .rect(cornerRadius: 11))
                        .overlay { if on { RoundedRectangle(cornerRadius: 11).strokeBorder(.tint, lineWidth: 2) } }
                        .overlay(alignment: .topTrailing) {
                            if !p.alerts.isEmpty {
                                Image(systemName: "exclamationmark.circle.fill").font(.system(size: 12)).symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .orange).offset(x: 3, y: -3)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain).help(p.saved.name)
                .accessibilityLabel(Text(verbatim: "\(p.saved.name): \(Mood(p, in: model).text)"))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

private struct VitalRow: View {
    let title: LocalizedStringKey, symbol: String, color: Color, value: Double, isLow: Bool

    var body: some View {
        GridRow {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 18)
            Text(title)
            // The system's bar turns gray whenever the window is not in front; the colors tell the rows apart.
            GeometryReader { g in
                Capsule().fill(.quaternary)
                Capsule().fill(color.gradient).frame(width: value <= 0 ? 0 : max(g.size.height, g.size.width * value / 100))
            }
            .frame(height: 7)
            // Rounded up: 0 % means really nothing left.
            Text(value.rounded(.up) / 100, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                .foregroundStyle(isLow ? .primary : .secondary).fontWeight(isLow ? .semibold : .regular).gridColumnAlignment(.trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(Text(value.rounded(.up) / 100, format: .percent.precision(.fractionLength(0))))
    }
}

/// Looks and behaves like a menu item.
struct MenuRow: View {
    let title: LocalizedStringKey, symbol: String, shortcut: Character?, action: () -> Void
    @State private var hovered = false

    init(_ title: LocalizedStringKey, _ symbol: String, shortcut: Character? = nil, action: @escaping () -> Void) {
        self.title = title; self.symbol = symbol; self.shortcut = shortcut; self.action = action
    }

    var body: some View {
        let b = Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 18).foregroundStyle(hovered ? .primary : .secondary)
                Text(title)
                Spacer()
                if let shortcut { Text(verbatim: "⌘\(shortcut.uppercased())").foregroundStyle(.tertiary).accessibilityHidden(true) }
            }
            .padding(.horizontal, 10).frame(height: 26)
            .background(hovered ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).onHover { hovered = $0 }
        if let shortcut { b.keyboardShortcut(KeyEquivalent(shortcut)) } else { b }
    }
}

/// The paw in the menu bar.
enum BarIcon {
    /// With a small exclamation mark cut out of the corner when the animal needs something.
    @MainActor static func image(filled: Bool, warns: Bool) -> NSImage {
        let paw = NSImage(systemSymbolName: filled ? "pawprint.fill" : "pawprint", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .regular)) ?? NSImage()
        guard warns, let mark = NSImage(systemSymbolName: "exclamationmark.circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .bold)) else { paw.isTemplate = true; return paw }
        let s = NSSize(width: paw.size.width + 4, height: paw.size.height + 1)
        let out = NSImage(size: s, flipped: false) { _ in
            paw.draw(in: NSRect(x: 0, y: 1, width: paw.size.width, height: paw.size.height))
            let r = NSRect(x: s.width - mark.size.width, y: 0, width: mark.size.width, height: mark.size.height)
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: r.insetBy(dx: -1.2, dy: -1.2)).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            mark.draw(in: r)
            return true
        }
        out.isTemplate = true
        return out
    }
}

struct BarLabel: View {
    let model: AppModel

    var body: some View {
        let warns = model.needsCare || model.trouble != nil
        // The system hands the picture's own description to VoiceOver, not a label of this view.
        let icon = BarIcon.image(filled: !model.pets.isEmpty && !model.hidden && !model.paused, warns: warns)
        let _ = icon.accessibilityDescription = ([AppInfo.name] + model.pets.map { "\($0.saved.name): \(Mood($0, in: model).text)" }).joined(separator: ", ")
        Image(nsImage: icon)
    }
}

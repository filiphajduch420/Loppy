import PetArt
import PetPhoto
import SwiftUI

/// The large photo with the points the colors are read at, next to the animal they make.
struct PhotoSheet: View {
    let editor: PhotoEditor
    let draft: PetDraft
    @FocusState private var focused: PhotoPoint.Part?

    private static let area = CGSize(width: 470, height: 372)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Is everything in the right place?").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text(subtitle).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 20) {
                photo.frame(width: Self.area.width, height: Self.area.height)
                    .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 12))
                side.frame(maxWidth: .infinity, alignment: .topLeading)
            }
            HStack {
                Button("Reset Points") { editor.reset() }.disabled(!editor.isCorrected)
                Spacer()
                Button("Cancel") { editor.cancel() }.keyboardShortcut(.cancelAction)
                Button("Done") { editor.done() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(editor.scan == nil)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 760)
        .interactiveDismissDisabled()
        .task { await editor.load() }
    }

    private var subtitle: LocalizedStringKey {
        if editor.failed { return "This file can't be opened as a photo" }
        guard let s = editor.scan else { return "Looking for your pet…" }
        if !s.hasMask { return "No animal was found by itself. Drag the points to where they belong, the colors are read there." }
        return s.candidates.count > 1 ? "If this isn't your pet, click the right one. Then drag any point that is off."
            : "Drag any point that is off. The colors are read there."
    }

    // MARK: The photo

    private var fitted: CGSize {
        let w = Double(editor.picture.width), h = Double(editor.picture.height), k = min(Self.area.width / w, Self.area.height / h)
        return CGSize(width: w * k, height: h * k)
    }

    private var photo: some View {
        let size = fitted
        let seen = editor.points.compactMap(\.position), xs = seen.map(\.x), ys = seen.map(\.y)
        let middle = xs.isEmpty ? 0.5 : xs.reduce(0, +) / Double(xs.count)
        // On an animal that is small in the photo the names would cover it and each other.
        let crowded = ((ys.max() ?? 1) - (ys.min() ?? 0)) * size.height < 170
        return ZStack(alignment: .topLeading) {
            Image(decorative: editor.picture, scale: 1).resizable().interpolation(.high).frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: 12))
                .contentShape(.rect)
                .onTapGesture(coordinateSpace: .local) { editor.choose(at: CGPoint(x: $0.x / size.width, y: $0.y / size.height)) }
            if editor.candidates.count > 1 {
                ForEach(editor.candidates) { outline($0, size) }
            }
            ForEach(editor.points) { p in
                if let at = p.position {
                    PointHandle(part: p.part, at: at, size: size, editor: editor, isFocused: focused == p.part,
                                namedLeft: at.x > 0.82 || at.x > 0.18 && at.x < middle, namesAlways: !crowded) { focused = p.part }
                        .focusable(interactions: .edit)
                        .focused($focused, equals: p.part)
                        .focusEffectDisabled()
                        .position(x: at.x * size.width, y: at.y * size.height)
                }
            }
            if editor.scan == nil, !editor.failed {
                ProgressView().padding(14).background(.regularMaterial, in: .circle).frame(width: size.width, height: size.height)
            }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(.named(PointHandle.space))
    }

    /// Clicks go to the photo underneath, which knows what to do where boxes overlap.
    private func outline(_ c: PhotoScan.Candidate, _ size: CGSize) -> some View {
        let chosen = c.id == editor.scan?.chosen
        return RoundedRectangle(cornerRadius: 8)
            .strokeBorder(chosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.white), style: StrokeStyle(lineWidth: 2, dash: chosen ? [] : [6, 4]))
            .shadow(color: .black.opacity(0.5), radius: 1.5)
            .frame(width: c.box.width * size.width, height: c.box.height * size.height)
            .offset(x: c.box.minX * size.width, y: c.box.minY * size.height)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    // MARK: Next to it

    private var side: some View {
        VStack(alignment: .leading, spacing: 12) {
            Portrait(look: draft.fromPhotos, height: 104).frame(maxWidth: .infinity)
            if editor.candidates.count > 1 {
                Picker("Your pet", selection: Binding(get: { editor.scan?.chosen ?? 0 }, set: { editor.choose($0) })) {
                    ForEach(editor.candidates) { Text("Object \($0.id + 1)").tag($0.id) }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(PhotoPoint.Part.allCases, id: \.self) { part in
                    let seen = editor.position(part) != nil
                    Toggle(isOn: Binding(get: { seen }, set: { editor.setVisible(part, $0) })) {
                        HStack {
                            Text(part.title)
                            Spacer()
                            if !seen, editor.scan != nil { Text("Not Visible").font(.callout).foregroundStyle(.secondary) }
                        }
                    }
                    .frame(height: 26)
                }
            }
            .toggleStyle(.checkbox).disabled(editor.scan == nil)
        }
    }
}

/// A ring to drag, with its name beside it.
private struct PointHandle: View {
    static let space = "photo"
    let part: PhotoPoint.Part, at: CGPoint, size: CGSize
    let editor: PhotoEditor
    let isFocused: Bool, namedLeft: Bool, namesAlways: Bool, focus: () -> Void
    @State private var grab: CGSize?
    @State private var hovered = false

    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(0.25))
            Circle().strokeBorder(.white, lineWidth: 2.5)
            if isFocused { Circle().strokeBorder(.tint, lineWidth: 2.5).padding(-3) }
            Circle().fill(.white).frame(width: 3, height: 3)
        }
        .shadow(color: .black.opacity(0.6), radius: 1.5)
        .frame(width: 18, height: 18)
        .overlay(alignment: namedLeft ? .trailing : .leading) {
            Text(part.title).font(.caption.weight(.medium)).foregroundStyle(.white).fixedSize()
                .padding(.horizontal, 6).padding(.vertical, 1.5).background(.black.opacity(0.6), in: .capsule)
                .offset(x: namedLeft ? -22 : 22)
                .opacity(namesAlways || hovered || isFocused ? 1 : 0).allowsHitTesting(false)
        }
        .contentShape(.rect.inset(by: -5))
        .onHover { hovered = $0 }.zIndex(hovered || isFocused ? 1 : 0)
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { d in
                focus()
                // Held where it was grabbed, so that a click alone moves nothing.
                let g = grab ?? CGSize(width: d.startLocation.x - at.x * size.width, height: d.startLocation.y - at.y * size.height)
                grab = g
                if d.translation != .zero {
                    editor.place(part, at: CGPoint(x: (d.location.x - g.width) / size.width, y: (d.location.y - g.height) / size.height))
                }
            }
            .onEnded { _ in grab = nil })
        .contextMenu { Button("Not Visible") { editor.setVisible(part, false) } }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow], phases: [.down, .repeat]) { k in
            let step = k.modifiers.contains(.shift) ? 10.0 : 1
            let x = k.key == .leftArrow ? -step : k.key == .rightArrow ? step : 0, y = k.key == .upArrow ? -step : k.key == .downArrow ? step : 0
            editor.nudge(part, x: x / size.width, y: y / size.height)
            return .handled
        }
        .onKeyPress(keys: [.delete, .deleteForward]) { _ in editor.setVisible(part, false); return .handled }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(part.title)
        .accessibilityValue("\(Int(at.x * 100)) percent from the left, \(Int(at.y * 100)) percent from the top")
        .accessibilityAction(named: "Move Left") { editor.nudge(part, x: -0.02, y: 0) }
        .accessibilityAction(named: "Move Right") { editor.nudge(part, x: 0.02, y: 0) }
        .accessibilityAction(named: "Move Up") { editor.nudge(part, x: 0, y: -0.02) }
        .accessibilityAction(named: "Move Down") { editor.nudge(part, x: 0, y: 0.02) }
        .accessibilityAction(named: "Not Visible") { editor.setVisible(part, false) }
    }
}

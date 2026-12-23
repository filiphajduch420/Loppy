import AppKit
import PetUpdate
import SwiftUI

extension UpdateProblem {
    var text: String {
        switch self {
        case .network(let s): s
        case .server(let code): String(localized: "GitHub answered with error \(code). \(AppInfo.name) will try again later.")
        case .answer: String(localized: "GitHub's answer makes no sense to \(AppInfo.name). It will try again later.")
        case .incomplete: String(localized: "This version isn't completely published yet. \(AppInfo.name) will try again later.")
        // Never sends anyone to the download page: whoever changed one file may have changed the others too.
        case .notGenuine: String(localized: "The download couldn't be verified, so nothing was installed. Please don't install it by hand either, and report the problem.")
        case .needsSystem(let v): String(localized: "This version needs macOS \(v) or later.")
        case .otherMac: String(localized: "This version doesn't run on this Mac's processor.")
        case .replacing(let s): String(localized: "\(AppInfo.name) couldn't be replaced, so the current version stays. (\(s))")
        case .unsaved: String(localized: "Your pet isn't saved at the moment, so nothing was installed. Please try again in a while.")
        }
    }
}

private func open(_ path: String) { NSWorkspace.shared.open(path.isEmpty ? UpdateSource.web : UpdateSource.web.appending(path: path)) }

/// The line in the menu. It is there only when there is something to know.
struct UpdateRow: View {
    let updater: Updater, model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        switch updater.note(model) {
        case .none: EmptyView()
        case .available(let v): MenuRow("Version \(v.description) Is Available…", "arrow.down.circle", action: show)
        case .news(let v): MenuRow("What's New in \(v.description)…", "sparkles", action: show)
        case .access: MenuRow("Allow Access Again…", "lock.open", action: show)
        }
    }
    private func show() { openWindow(id: WindowID.update); NSApp.activate() }
}

/// The Software Update window: a version that can be installed, or the one that just was.
struct UpdateView: View {
    let updater: Updater, model: AppModel
    /// Stays while the window is open, although the menu has forgotten it by then.
    @State private var isAfter: Bool
    @State private var needsAccess: Bool
    @State private var isEditing = false
    @Environment(\.dismissWindow) private var dismissWindow

    init(updater: Updater, model: AppModel) {
        self.updater = updater; self.model = model
        _isAfter = State(initialValue: updater.news != nil || updater.lostAccess(model))
        _needsAccess = State(initialValue: updater.lostAccess(model))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    if isAfter {
                        Text("\(AppInfo.name) is updated").font(.title3.weight(.semibold))
                        Text("Version \(AppInfo.version)").foregroundStyle(.secondary)
                    } else if let r = updater.latest {
                        Text("\(AppInfo.name) \(r.version.description) is available").font(.title3.weight(.semibold))
                        Text("You have version \(AppInfo.version).").foregroundStyle(.secondary)
                    } else {
                        Text("\(AppInfo.name) is up to date").font(.title3.weight(.semibold))
                    }
                }
            }
            if needsAccess { access }
            if let r = isAfter ? updater.news : updater.latest { Notes(text: r.notes) }
            if !isAfter, updater.latest != nil { status }
            buttons
        }
        .padding(20).frame(width: 480)
        .onDisappear { if isAfter { updater.sawNews() } }
        .task {
            // The other windows can be opened and closed meanwhile.
            while !Task.isCancelled { isEditing = Updater.isEditing; try? await Task.sleep(for: .seconds(1)) }
        }
    }

    private var access: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("One thing is left: allow Accessibility once more").font(.headline)
            Text("macOS takes an updated \(AppInfo.name) for a new app. Your pet needs the access to know exactly where the Dock is. Without it, it walks around too, it just guesses.")
                .foregroundStyle(.secondary)
            Text("1. Open Settings and select \(AppInfo.name) in the list. The switch looks on, but it belongs to the old version.")
            Text("2. Remove it with the minus button below the list.")
            Text("3. Come back here, click Allow and turn \(AppInfo.name) on.")
            HStack {
                Button("Open Settings…") {
                    if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(u) }
                }
                AccessStatus(model: model)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var status: some View {
        switch updater.work {
        case .downloading(let p): ProgressView(value: p) { Text("Downloading…") }
        case .replacing: HStack { ProgressView().controlSize(.small); Text("Installing…") }
        case .failed(let p):
            Label { Text(verbatim: p.text) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                .fixedSize(horizontal: false, vertical: true)
        case .none, .ready:
            if updater.obstacle != nil { UpdateObstacle(updater: updater) }
            else if isEditing { Text("Please finish with your pet's window first.").foregroundStyle(.secondary) }
        }
    }

    private var buttons: some View {
        HStack {
            if isAfter || updater.latest == nil {
                Spacer()
                Button("Done") { dismissWindow(id: WindowID.update) }.keyboardShortcut(.defaultAction)
            } else {
                Button("Skip This Version") { updater.skip(); dismissWindow(id: WindowID.update) }
                Spacer()
                Button("Later") { dismissWindow(id: WindowID.update) }.keyboardShortcut(.cancelAction)
                if updater.obstacle != nil {
                    Button("Download Page") { open("releases/latest") }.keyboardShortcut(.defaultAction)
                } else if updater.work == .failed(.notGenuine) {
                    Button("Report a Problem") { open("issues/new/choose") }.keyboardShortcut(.defaultAction)
                } else {
                    Button("Install and Relaunch") { updater.install() }.keyboardShortcut(.defaultAction).disabled(isEditing)
                }
            }
        }
        .disabled(updater.isBusy && !isAfter)
    }
}

private struct Notes: View {
    let text: String

    var body: some View {
        let lines = ReleaseNotes.lines(text)
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                if lines.isEmpty { Text("There are no notes for this version.").foregroundStyle(.secondary) }
                ForEach(lines) { l in
                    switch l.kind {
                    case .heading: Text(verbatim: l.text).font(.headline).padding(.top, l.id == 0 ? 0 : 6)
                    case .bullet: HStack(alignment: .firstTextBaseline, spacing: 7) { Text(verbatim: "•").accessibilityHidden(true); Text(verbatim: l.text) }
                    case .text: Text(verbatim: l.text)
                    }
                }
            }
            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(12)
        }
        .frame(height: 190)
        .background(.background.secondary, in: .rect(cornerRadius: 10))
    }
}

/// Why this copy can't be replaced, and what helps.
private struct UpdateObstacle: View {
    let updater: Updater

    var body: some View {
        Group {
            if updater.obstacle == .temporaryPlace {
                Text("Move \(AppInfo.name) to the Applications folder and open it from there. Then it can update itself.")
            } else {
                Text("\(AppInfo.name) isn't allowed to replace itself in this folder. You can download new versions from GitHub.")
            }
        }
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// The Software Update section in Settings › About.
struct UpdateSettings: View {
    @Bindable var updater: Updater
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Section("Software Update") {
            if !updater.isPossible {
                HStack {
                    Text("This copy of \(AppInfo.name) can't update itself.").foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Button("Open GitHub") { open("") }
                }
            } else {
                HStack {
                    status
                    Spacer(minLength: 12)
                    if updater.latest != nil {
                        Button("Show Update…") { openWindow(id: WindowID.update) }
                    } else {
                        Button("Check Now") { updater.look() }.disabled(updater.isChecking)
                    }
                }
                Toggle("Check for updates automatically", isOn: $updater.checks)
                Toggle("Install updates automatically", isOn: $updater.installs).disabled(!updater.checks || updater.obstacle != nil)
                if updater.obstacle != nil { UpdateObstacle(updater: updater).font(.callout) }
                Group {
                    if updater.checks, updater.installs, updater.obstacle == nil {
                        Text("Once a day, \(AppInfo.name) asks GitHub for the latest version. New versions are installed while you're away from your Mac.")
                    } else { Text("Once a day, \(AppInfo.name) can ask GitHub for the latest version. Nothing about you or your Mac is sent.") }
                }
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var status: some View {
        if updater.isChecking { Text("Checking…") }
        else if let v = updater.latest?.version.description {
            switch updater.work {
            case .none: Text("Version \(v) is available")
            case .downloading: Text("Downloading version \(v)…")
            case .ready: Text("Version \(v) is ready to install")
            case .replacing: Text("Installing…")
            case .failed(let p): problem(p)
            }
        } else if let p = updater.checkProblem { problem(p) }
        else if let d = updater.lastCheck {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(AppInfo.name) is up to date")
                Text("Last checked \(d.formatted(date: .abbreviated, time: .shortened))").font(.callout).foregroundStyle(.secondary)
            }
        } else { Text("Not checked yet").foregroundStyle(.secondary) }
    }
    private func problem(_ p: UpdateProblem) -> some View { Text(verbatim: p.text).fixedSize(horizontal: false, vertical: true) }
}

import AppKit
import PetUpdate
import SwiftUI

/// Settings › About › Privacy and Licenses. The long version is PRIVACY.md and LICENSE in the repository; keep them in step.
struct LegalView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            part("Your Privacy", "hand.raised") {
                Text("Photos are processed only on this Mac. They are never stored or sent anywhere. There is no account, and nothing about how you use \(AppInfo.name) is collected.")
                Text("The only connection is the update check. It asks GitHub for the latest version and downloads it. As with any web request, GitHub sees your IP address. You can switch this off in Settings.")
            }
            part("License", "doc.text") {
                Text("\(AppInfo.name) is free software under the MIT License. You may use, change and share it. It comes without any warranty.")
                Text(verbatim: "© 2026 Filip Hajduch").foregroundStyle(.secondary)
            }
            part("Good to Know", "info.circle") {
                Text("\(AppInfo.name) is an independent project, not affiliated with or endorsed by Apple. Apple, Mac, macOS and Dock are named only to describe what it works with. Apple, Mac and macOS are trademarks of Apple Inc.")
                Text("The animal on your desktop is a toy. How often it eats and drinks says nothing about how to care for a real one.")
            }
            HStack {
                link("Source Code", "")
                link("License Text", "blob/main/LICENSE")
                link("Report a Problem", "issues/new/choose")
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(.top, 2)
        }
        .padding(24).frame(width: 520)
    }

    private func part(_ title: LocalizedStringKey, _ symbol: String, @ViewBuilder _ text: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.tint).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                text()
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func link(_ title: LocalizedStringKey, _ path: String) -> some View {
        Button(title) { NSWorkspace.shared.open(path.isEmpty ? UpdateSource.web : UpdateSource.web.appending(path: path)) }
    }
}

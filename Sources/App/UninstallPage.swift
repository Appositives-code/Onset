import AppKit
import SwiftUI

/// Every app on the left. On the right, the chosen one and each file that would go with it.
struct UninstallerPage: View {
    @ObservedObject var u = Uninstaller.shared
    @Environment(\.hue) private var hue
    @State private var find = ""
    @State private var confirm = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Head(t: "Uninstaller", d: "Remove an app with everything it left behind")
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 8) {
                    HStack(spacing: 7) { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); TextField("Search apps", text: $find).textFieldStyle(.plain) }.font(.system(size: 13)).padding(.horizontal, 11).frame(height: 30).background(Color.primary.opacity(0.06), in: Capsule())
                    ScrollView { LazyVStack(spacing: 1) { ForEach(u.apps.filter { find.isEmpty || $0.name.localizedCaseInsensitiveContains(find) }) { a in
                        let on = u.selected == a
                        Button { u.pick(a) } label: { HStack(spacing: 10) { Image(nsImage: NSWorkspace.shared.icon(forFile: a.url.path)).resizable().frame(width: 26, height: 26); Text(a.name).font(.system(size: 13, weight: on ? .semibold : .regular)).lineLimit(1); Spacer(minLength: 0) }
                            .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary)).padding(.horizontal, 8).frame(height: 36).background(on ? AnyShapeStyle(hue.fill) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    } } }
                }.padding(10).frame(width: 226).card(18)
                detail.frame(maxWidth: .infinity, maxHeight: .infinity).card(18)
            }.frame(maxHeight: .infinity)
        }.padding(.horizontal, 30).padding(.top, 38).padding(.bottom, 20).frame(minHeight: 0, maxHeight: .infinity, alignment: .top).onAppear { u.load() }
        .alert("Uninstall \(u.selected?.name ?? "")?", isPresented: $confirm) { Button("Uninstall", role: .destructive) { u.remove() }; Button("Cancel", role: .cancel) {} } message: { Text("\(u.items.filter(\.on).count) items (\(bytes(u.chosen))) move to the Trash. The app quits first if it is open.") }
    }
    @ViewBuilder private var detail: some View {
        if let a = u.selected {
            VStack(spacing: 0) {
                HStack(spacing: 15) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: a.url.path)).resizable().frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 2) { Text(a.name).font(.system(size: 18, weight: .bold)); Text(a.bundleID).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }; Spacer()
                    VStack(alignment: .trailing, spacing: 1) { Text(bytes(u.chosen)).font(.system(size: 18, weight: .bold)).monospacedDigit(); Text("\(u.items.filter(\.on).count) items").font(.system(size: 11.5)).foregroundStyle(.secondary) }
                }.padding(18)
                if let r = u.result { Text(r).font(.system(size: 12.5, weight: .semibold)).padding(.horizontal, 18).padding(.bottom, 10) }
                if !u.failed.isEmpty { HStack { Text("\(u.failed.count) protected item\(u.failed.count == 1 ? "" : "s") could not be removed. Allow Full Disk Access, then try again.").font(.system(size: 12)).foregroundStyle(.secondary); Button("Allow access") { openPrivacy("Privacy_AllFiles") }.controlSize(.small) }.padding(.horizontal, 18).padding(.bottom, 10) }
                Divider()
                ScrollView { VStack(spacing: 10) { ForEach($u.items) { $x in
                    HStack(spacing: 10) {
                        Toggle(x.kind, isOn: $x.on).labelsHidden().toggleStyle(.checkbox)
                        VStack(alignment: .leading, spacing: 1) { HStack(spacing: 6) { Text(x.kind); if x.needsAdmin { Image(systemName: "lock").font(.system(size: 9)).foregroundStyle(.secondary).help("Asks for an administrator password") } }
                            Text(x.url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                        Spacer(); Text(bytes(x.size)).foregroundStyle(.secondary).monospacedDigit()
                    }.font(.system(size: 12.5))
                } }.padding(18) }
                Divider()
                HStack { if let w = u.working { ProgressView().controlSize(.small); Text(w).foregroundStyle(.secondary) } else { Text("Everything goes to the Trash").foregroundStyle(.secondary) }; Spacer(); Button("Uninstall") { confirm = true }.buttonStyle(.borderedProminent).disabled(u.working != nil || u.items.filter(\.on).isEmpty) }.font(.system(size: 12.5)).padding(.horizontal, 18).frame(height: 52)
            }
        } else {
            VStack(spacing: 13) {
                Image(systemName: "shippingbox").font(.system(size: 30, weight: .medium)).foregroundStyle(.white).frame(width: 70, height: 70).background(hue.fill, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
                Text(u.result ?? "Pick an app").font(.system(size: 17, weight: .bold)).multilineTextAlignment(.center)
                Text("You'll see every file it has stored on this Mac before anything moves. It all goes to the Trash, so you can put it back.").font(.system(size: 12.5)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 290)
            }.padding(30)
        }
    }
}

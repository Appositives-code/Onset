import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// Every optional tool, with its options and shortcuts.
struct FeaturesPage: View {
    @ObservedObject var t = Tools.shared
    @State var find = ""
    /// Only one group, or only the ones that are on.
    @State var group: Feat.Group?
    @State var open: Set<Feat> = []
    @State private var onlyOn = false
    @State private var note: String?
    private func list(_ g: Feat.Group) -> [Feat] { Feat.allCases.filter { $0.group == g && (find.isEmpty ? !onlyOn || t.has($0) : Fuzzy.score(find, $0.title) != nil || $0.blurb.localizedStandardContains(find)) } }
    var body: some View {
        let groups = Feat.Group.allCases.filter { (group == nil || !find.isEmpty || group == $0) && !list($0).isEmpty }
        Scroll {
            Head(t: "Features", d: "\(t.on.isEmpty ? "None" : "\(t.on.count) of \(Feat.allCases.count)") on. Anything off uses no memory or battery.") { Menu("Settings file") { Button("Export…") { note = SettingsFile.export() ?? note }; Button("Import…") { note = SettingsFile.open() ?? note } }.fixedSize() }
            HStack(spacing: 10) {
                HStack(spacing: 7) { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); TextField("Search features", text: $find).textFieldStyle(.plain); if !find.isEmpty { Button { find = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear the search") } }.font(.system(size: 13)).padding(.horizontal, 12).frame(height: 34).card(17)
                Choices($onlyOn, [(false, "All", nil), (true, "On", nil)]).frame(width: 130)
                Picker("Group", selection: $group) { Text("Every group").tag(Feat.Group?.none); Divider(); ForEach(Feat.Group.allCases) { Text($0.rawValue).tag(Feat.Group?.some($0)) } }.labelsHidden().frame(width: 180, alignment: .trailing)
            }
            if find.isEmpty, !onlyOn, group == nil {
                HStack(spacing: 10) { ForEach(Feat.bundles, id: \.0) { n, d, s in
                    let on = s.isSubset(of: t.on), first = Feat.allCases.first { s.contains($0) }?.symbol ?? "star"
                    Button { withAnimation(.easeOut(duration: 0.2)) { for f in s { t.set(f, !on) } } } label: {
                        VStack(alignment: .leading, spacing: 9) { HStack { Glyph(symbol: first, size: 30, on: on); Spacer(); Image(systemName: on ? "checkmark.circle.fill" : "plus.circle").foregroundStyle(on ? AnyShapeStyle(Hue.tools.ink) : AnyShapeStyle(.tertiary)) }; VStack(alignment: .leading, spacing: 0) { Text(n).font(.system(size: 13, weight: .semibold)); Text("\(s.count) tools").font(.system(size: 11)).foregroundStyle(.secondary) } }.padding(12).frame(maxWidth: .infinity, alignment: .leading).card(14, on: on)
                    }.buttonStyle(Press()).help(d).accessibilityAddTraits(on ? .isSelected : [])
                } }
            }
            if let n = note { Text(n).font(.system(size: 12)).foregroundStyle(.secondary) }
            if groups.isEmpty { Text(find.isEmpty ? "Nothing is on yet. Choose All to see what there is." : "No feature matches “\(find)”").font(.system(size: 13)).foregroundStyle(.secondary) }
            ForEach(groups) { g in
                Group2(g.rawValue)
                VStack(spacing: 0) { ForEach(Array(list(g).enumerated()), id: \.element) { i, f in if i > 0 { Divider().padding(.leading, 54) }; row(f) } }.card()
            }
        }
    }
    private func row(_ f: Feat) -> some View {
        let on = t.has(f), more = FeatureOptions.has(f), shown = on && more && open.contains(f), acts = Act.all.filter { $0.feat == f }
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) {
                Glyph(symbol: f.symbol, size: 28, on: on)
                label(f.title, f.blurb); Spacer()
                if on, let n = f.needs.first(where: { !Access.ok($0) }) { Button("Allow \(n.rawValue)") { Access.ask(n) }.controlSize(.small) }
                if on, more { Button { withAnimation(.easeOut(duration: 0.18)) { if shown { open.remove(f) } else { open.insert(f) } } } label: { Image(systemName: "chevron.right").rotationEffect(.degrees(shown ? 90 : 0)).frame(width: 24, height: 24).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(shown ? "Hide options for \(f.title)" : "Options for \(f.title)") }
                Toggle(f.title, isOn: Binding(get: { t.has(f) }, set: { v in withAnimation(.easeOut(duration: 0.18)) { t.set(f, v); if v, more { open.insert(f) } } })).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Hue.tools.ink)
            }
            if shown {
                VStack(alignment: .leading, spacing: 10) {
                    FeatureOptions(f: f)
                    ForEach(acts) { a in HStack { Text(a.title).font(.system(size: 12.5)); if let c = t.clash(a.id) { warn("Same as \(c)") } else if t.taken.contains(a.id) { warn("Used by another app") }; Spacer(); ShortcutField(value: Binding(get: { t.shortcuts[a.id] }, set: { t.shortcuts[a.id] = $0 })) } }
                }.padding(13).background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 11, style: .continuous)).padding(.leading, 40).toggleStyle(Trailing())
            }
        }.padding(.horizontal, 14).padding(.vertical, 10)
    }
    private func warn(_ s: String) -> some View { Text(s).font(.system(size: 11)).foregroundStyle(Theme.ember) }
}
enum Access {
    static func ok(_ n: Feat.Need) -> Bool { switch n { case .accessibility: return AXIsProcessTrusted(); case .screen: return CGPreflightScreenCaptureAccess(); case .camera: return AVCaptureDevice.authorizationStatus(for: .video) != .denied; case .audio, .automation: return true } }
    static func ask(_ n: Feat.Need) { switch n { case .accessibility: KeyTap.ask(); case .screen: Permit.screen.ask(); case .camera: openPrivacy("Privacy_Camera"); case .audio: openPrivacy("Privacy_AudioCapture"); case .automation: openPrivacy("Privacy_Automation") } }
}

// MARK: Building blocks

private struct Pick<V: Hashable & Identifiable>: View {
    let t: String, all: [V], name: (V) -> String; @Binding var v: V
    init(_ t: String, _ all: [V], _ v: Binding<V>, _ name: @escaping (V) -> String) { self.t = t; self.all = all; _v = v; self.name = name }
    var body: some View { HStack { Text(t).font(.system(size: 12.5)); Spacer(); Picker(t, selection: $v) { ForEach(all) { Text(name($0)).tag($0) } }.labelsHidden().frame(width: 190, alignment: .trailing).controlSize(.small) } }
}
private struct Slide: View {
    let t: String, r: ClosedRange<Double>, say: (Double) -> String; @Binding var v: Double
    init(_ t: String, _ v: Binding<Double>, _ r: ClosedRange<Double>, _ say: @escaping (Double) -> String) { self.t = t; _v = v; self.r = r; self.say = say }
    var body: some View { HStack { Text(t).font(.system(size: 12.5)); Spacer(); Slider(value: $v, in: r).frame(width: 150).controlSize(.small).accessibilityLabel(t); Text(say(v)).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.secondary).frame(width: 62, alignment: .trailing) } }
}
struct Count: View {
    let t: String, r: ClosedRange<Int>, say: (Int) -> String; @Binding var v: Int
    init(_ t: String, _ v: Binding<Int>, _ r: ClosedRange<Int>, _ say: @escaping (Int) -> String) { self.t = t; _v = v; self.r = r; self.say = say }
    var body: some View { HStack { Text(t).font(.system(size: 12.5)); Spacer(); Text(say(v)).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.secondary); Stepper(t, value: $v, in: r).labelsHidden().controlSize(.small) } }
}
private struct Switch: View { let t: String; @Binding var v: Bool; init(_ t: String, _ v: Binding<Bool>) { self.t = t; _v = v }; var body: some View { Toggle(isOn: $v) { Text(t).font(.system(size: 12.5)) } } }
private struct Field: View { let t: String, hint: String; @Binding var v: String; init(_ t: String, _ v: Binding<String>, _ hint: String = "") { self.t = t; _v = v; self.hint = hint }; var body: some View { HStack { Text(t).font(.system(size: 12.5)); Spacer(); TextField(hint, text: $v).textFieldStyle(.roundedBorder).controlSize(.small).frame(width: 240) } } }
private struct Folder: View { let t: String, usual: String; @Binding var v: String; init(_ t: String, _ v: Binding<String>, _ usual: String) { self.t = t; _v = v; self.usual = usual }
    var body: some View { HStack { Text(t).font(.system(size: 12.5)); Spacer(); Text(v.isEmpty ? usual : (v as NSString).lastPathComponent).font(.system(size: 11.5)).foregroundStyle(.secondary); if !v.isEmpty { Button("Reset") { v = "" } }; Button("Choose…") { let p = NSOpenPanel(); p.canChooseFiles = false; p.canChooseDirectories = true; p.canCreateDirectories = true; if p.runModal() == .OK, let u = p.url { v = u.path } } }.controlSize(.small) } }
/// A list of apps, kept by bundle identifier.
private struct Apps: View {
    let t: String; @Binding var v: [String]
    init(_ t: String, _ v: Binding<[String]>) { self.t = t; _v = v }
    static func name(_ b: String) -> String { NSWorkspace.shared.urlForApplication(withBundleIdentifier: b).map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? b }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack { Text(t).font(.system(size: 12.5)); Spacer(); Menu("Add app") { ForEach(Quitter.apps(), id: \.processIdentifier) { a in if let b = a.bundleIdentifier, !v.contains(b) { Button(a.localizedName ?? b) { v.append(b) } } }; Divider(); Button("Choose another…") { let p = NSOpenPanel(); p.directoryURL = URL(fileURLWithPath: "/Applications"); p.allowedContentTypes = [.application]; if p.runModal() == .OK, let b = p.url.flatMap({ Bundle(url: $0)?.bundleIdentifier }), !v.contains(b) { v.append(b) } } }.fixedSize().controlSize(.small) }
            if !v.isEmpty { LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 6)], alignment: .leading, spacing: 6) { ForEach(v, id: \.self) { b in HStack(spacing: 5) { AppIcon(bundle: b, size: 16); Text(Self.name(b)).font(.system(size: 11.5)).lineLimit(1); Spacer(minLength: 0); Button { v.removeAll { $0 == b } } label: { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)) }.buttonStyle(.plain).accessibilityLabel("Remove \(Self.name(b))") }.padding(.horizontal, 7).padding(.vertical, 4).background(Color.primary.opacity(0.06), in: Capsule()) } } }
        }
    }
}
private struct Words: View { let t: String, hint: String; @Binding var v: [String]; init(_ t: String, _ v: Binding<[String]>, _ hint: String) { self.t = t; _v = v; self.hint = hint }
    /// What is being typed, kept as it is so a comma can be entered.
    @State private var text: String?
    static func split(_ s: String) -> [String] { s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
    var body: some View { Field(t, Binding(get: { text ?? v.joined(separator: ", ") }, set: { text = $0; v = Self.split($0) }), hint) } }
/// Devices in order of preference.
private struct Order: View {
    let t: String, input: Bool; @Binding var v: [String]; @State private var there: [Audio.Device] = []
    init(_ t: String, _ v: Binding<[String]>, input: Bool) { self.t = t; _v = v; self.input = input }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack { Text(t).font(.system(size: 12.5)); Spacer(); Menu("Add") { ForEach(there.filter { !v.contains($0.uid) }) { d in Button(d.name) { Tools.shared.sound.names[d.uid] = d.name; v.append(d.uid) } } }.fixedSize().controlSize(.small) }
            ForEach(Array(v.enumerated()), id: \.element) { i, u in HStack { Text("\(i + 1). " + (there.first { $0.uid == u }?.name ?? Tools.shared.sound.names[u] ?? "Not connected")).font(.system(size: 12)); Spacer(); Button { v.swapAt(i, i - 1) } label: { Image(systemName: "chevron.up") }.disabled(i == 0).accessibilityLabel("Move up"); Button { v.remove(at: i) } label: { Image(systemName: "xmark") }.accessibilityLabel("Remove") }.buttonStyle(.plain) }
        }.onAppear { there = Audio.devices(input: input) }
    }
}
private func ms(_ v: Double) -> String { "\(Int((v * 1000).rounded())) ms" }
private func px(_ v: Double) -> String { "\(Int(v)) pt" }
private func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

struct FeatureOptions: View {
    let f: Feat
    /// These are only on or off.
    static func has(_ f: Feat) -> Bool { ![.spaceOrder, .noAcceleration, .finderRename].contains(f) }
    var body: some View { switch f.group { case .windows: WindowOptions(f: f); case .input: InputOptions(f: f); case .clip: ClipOptions(f: f); case .sound: SoundOptions(f: f); case .energy: EnergyOptions(f: f); case .tools: ToolOptionsView(f: f); case .monitor: MonitorOptions(f: f) } }
}
private struct WindowOptions: View {
    let f: Feat; @ObservedObject var t = Tools.shared
    var body: some View {
        switch f {
        case .layouts: Slide("Gap between windows", $t.windows.gap, 0...40, px); Slide("Gap at the edges", $t.windows.edge, 0...40, px); Slide("Almost maximize", $t.windows.almost, 0.5...0.98, pct); Switch("Repeat a shortcut to change the width", $t.windows.cycle); Apps("Leave these apps alone", $t.windows.skip)
        case .edgeSnap:
            Switch("Restore the size when dragged away", $t.windows.unsnap)
            ForEach(SnapZone.allCases) { z in HStack { Text(z.title).font(.system(size: 12.5)); Spacer(); Picker(z.title, selection: Binding(get: { t.windows.action(z)?.rawValue ?? "" }, set: { v in if let s = Snap(rawValue: v) { t.windows.zonesOff.removeAll { $0 == z.rawValue }; t.windows.zones[z.rawValue] = s } else if !t.windows.zonesOff.contains(z.rawValue) { t.windows.zonesOff.append(z.rawValue) } })) { Text("Nothing").tag(""); ForEach(Snap.allCases.filter { $0.unit != nil }) { Text($0.title).tag($0.rawValue) } }.labelsHidden().frame(width: 190, alignment: .trailing).controlSize(.small) } }
        case .dragWindows: Held(v: $t.windows.dragKeys); Switch("Bring the window forward", $t.windows.dragRaise); Text("Drag with the left button to move, with the right button to resize from the nearest corner.").font(.system(size: 11.5)).foregroundStyle(.secondary)
        case .switcher:
            Switch("Use Command-Tab", $t.windows.takeTab); Switch("Show previews", $t.windows.previews); Slide("Preview size", $t.windows.preview, 120...360, px); Count("Columns", $t.windows.columns, 2...10) { "\($0)" }; Slide("Wait before showing", $t.windows.delay, 0...0.6, ms)
            Switch("Only this desktop", $t.windows.thisSpace); Switch("Only this display", $t.windows.thisScreen); Switch("Include minimized windows", $t.windows.minimized); Switch("Include hidden apps", $t.windows.hidden); Switch("Include full screen windows", $t.windows.fullscreen); Switch("One entry for each app", $t.windows.oneEach); Switch("Choose with the pointer", $t.windows.hoverPicks); Switch("Show key hints", $t.windows.hints); Apps("Never show", $t.windows.switchSkip)
        case .dockPreview: Slide("Wait before showing", $t.windows.dockDelay, 0.05...1.2, ms); Slide("Preview size", $t.windows.dockSize, 120...360, px); Switch("Only this desktop", $t.windows.dockThisSpace); Switch("Quit an app when its last window is closed here", $t.windows.dockQuit); Apps("No previews for", $t.windows.dockSkip)
        case .dockClick: Pick("Clicking the front app", WindowPrefs.DockAct.allCases, $t.windows.dockAct) { $0.title }
        case .greenButton: Apps("Keep full screen for", $t.windows.greenSkip)
        case .quitOnClose: Apps("Only these apps (empty means all)", $t.windows.quitOnly); Apps("Never quit", $t.windows.quitSkip)
        default: EmptyView()
        }
    }
}
private struct Held: View { @Binding var v: [HeldKey]; var body: some View { HStack { Text("Hold").font(.system(size: 12.5)); Spacer(); ForEach(HeldKey.allCases) { k in Toggle(k.title, isOn: Binding(get: { v.contains(k) }, set: { on in if on { v.append(k) } else if v.count > 1 { v.removeAll { $0 == k } } })).toggleStyle(.button).controlSize(.small) } } } }
private struct InputOptions: View {
    let f: Feat; @ObservedObject var t = Tools.shared
    var body: some View {
        switch f {
        case .reverseScroll: Switch("Up and down", $t.mouse.reverseY); Switch("Left and right", $t.mouse.reverseX); Apps("Leave these apps alone", $t.mouse.skip)
        case .smoothScroll: Slide("Distance", $t.mouse.smoothStep, 20...160, px); Slide("Glide", $t.mouse.smoothTime, 0.03...0.3, ms); Apps("Leave these apps alone", $t.mouse.skip)
        case .linearScroll: Count("Lines for each notch", $t.mouse.lines, 1...20) { "\($0)" }
        case .fastScroll: Pick("Hold", HeldKey.allCases, $t.mouse.fastKey) { $0.title }; Slide("Speed", $t.mouse.fastTimes, 2...12) { "\(Int($0.rounded()))×" }
        case .sideScroll: Pick("Hold", HeldKey.allCases, $t.mouse.sideKey) { $0.title }
        case .zoomScroll: Pick("Hold", HeldKey.allCases, $t.mouse.zoomKey) { $0.title }; Switch("Pinch like a trackpad", $t.mouse.pinch); Text(t.mouse.pinch ? "Smooth zoom in maps, photos and web pages. It uses a part of macOS that Apple hasn't published, so turn it off if zooming stops working." : "Presses Command-plus and Command-minus, which works almost everywhere.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        case .focusFollows: Slide("Wait", $t.mouse.focusDelay, 0...1.5, ms); Switch("Bring the window forward", $t.mouse.focusRaise); Apps("Leave these apps alone", $t.mouse.focusSkip)
        case .sideButtons: Text("The two thumb buttons go back and forward in browsers, Finder, System Settings and other apps.").font(.system(size: 11.5)).foregroundStyle(.secondary)
        case .buttonKeys:
            ForEach(2..<8, id: \.self) { b in HStack { Text(b == 2 ? "Middle button" : "Button \(b + 1)").font(.system(size: 12.5)); Spacer(); ShortcutField(value: Binding(get: { t.mouse.buttons["\(b)"] }, set: { t.mouse.buttons["\(b)"] = $0 })).controlSize(.small) } }
            Switch("Hold a button and drag to change desktop", $t.mouse.dragSpaces); if t.mouse.dragSpaces { Count("Drag button", $t.mouse.dragButton, 2...7) { $0 == 2 ? "Middle" : "Button \($0 + 1)" }; Switch("Desktops follow the drag", $t.mouse.dragFollows) }
        case .middleClick: Count("Fingers", $t.mouse.tapFingers, 3...4) { "\($0)" }; Switch("Tapping counts too", $t.mouse.tapToo)
        case .clickFilter: Slide("Ignore clicks within", $t.mouse.clickWindow, 0.02...0.2, ms)
        case .keyFilter: Slide("Ignore repeats within", $t.keys.bounce, 0.02...0.15, ms)
        case .superKey: Pick("Key", KeyPrefs.Source.allCases, $t.keys.source) { $0.title }; Switch("Include Shift (all four modifiers)", $t.keys.withShift); Pick("Pressed alone", KeyPrefs.Solo.allCases, $t.keys.solo) { $0.title }; Apps("Leave these apps alone", $t.keys.superSkip)
        case .quitGuard: Pick("Command-Q", KeyPrefs.Guard.allCases, $t.keys.quit) { $0.title }; Pick("Command-W", KeyPrefs.Guard.allCases, $t.keys.close) { $0.title }; Slide("Hold for", $t.keys.holdTime, 0.2...2, ms); Slide("Press twice within", $t.keys.twiceTime, 0.2...1.5, ms); Switch("Show what to do", $t.keys.guardShow); Apps("Only these apps (empty means all)", $t.keys.guardOnly); Apps("Leave these apps alone", $t.keys.guardSkip)
        case .snippets: SnippetEditor()
        default: EmptyView()
        }
    }
}
private struct SnippetEditor: View {
    @ObservedObject var t = Tools.shared; @State private var pick: UUID?
    var body: some View {
        Text("Type the trigger anywhere and it becomes the text. {clipboard}, {date}, {time} and {cursor} fill themselves in. Password fields are always left alone.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        ForEach(t.keys.snippets) { s in
            HStack { Text(s.trigger.isEmpty ? "No trigger" : s.trigger).font(.system(size: 12, design: .monospaced)).frame(width: 90, alignment: .leading); Text(s.name.isEmpty ? s.text : s.name).font(.system(size: 12)).lineLimit(1).foregroundStyle(.secondary); Spacer(); Button(pick == s.id ? "Done" : "Edit") { pick = pick == s.id ? nil : s.id }; Button { t.keys.snippets.removeAll { $0.id == s.id } } label: { Image(systemName: "trash") }.accessibilityLabel("Delete") }.controlSize(.small)
            if pick == s.id { Field("Trigger", of(s.id, \.trigger), ";email"); Field("Name", of(s.id, \.name)); Field("Folder", of(s.id, \.folder)); TextEditor(text: of(s.id, \.text)).font(.system(size: 12)).frame(height: 80).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary)) }
        }
        HStack { Button("New snippet") { let s = Snippet(); t.keys.snippets.append(s); pick = s.id }.controlSize(.small); Spacer() }; Switch("Play a sound", $t.keys.snippetSound)
    }
    private func of(_ id: UUID, _ k: WritableKeyPath<Snippet, String>) -> Binding<String> { Binding(get: { t.keys.snippets.first { $0.id == id }?[keyPath: k] ?? "" }, set: { v in if let i = t.keys.snippets.firstIndex(where: { $0.id == id }) { t.keys.snippets[i][keyPath: k] = v } }) }
}
private struct ClipOptions: View {
    let f: Feat; @ObservedObject var t = Tools.shared
    var body: some View {
        switch f {
        case .clipHistory: Count("Keep", $t.clip.limit, 20...1000) { "\($0) items" }; Count("Forget after", $t.clip.days, 1...365) { "\($0) days" }; Switch("Remember between launches (encrypted)", $t.clip.keep); Switch("Pictures", $t.clip.pictures); Switch("Skip passwords and card numbers", $t.clip.sensitive); Switch("Show as cards", $t.clip.cards); Switch("Show app icons", $t.clip.icons); Apps("Never remember from", $t.clip.skip)
        case .clipClear: Count("Clear after", $t.clip.clearAfter, 0...120) { $0 == 0 ? "Never" : "\($0) min" }; Switch("When the Mac sleeps", $t.clip.clearSleep); Switch("When the screen locks", $t.clip.clearLock)
        case .cleanLinks: Words("Also remove", $t.clip.linkRemove, "ref, source"); Words("Always keep", $t.clip.linkKeep, "id")
        case .finderCut: Switch("Paste copied pictures as files", $t.clip.cutPictures)
        case .finderNew: Field("File name", $t.clip.newName, "Untitled.txt"); Text("The second shortcut opens a list with Word, Markdown, web and other files, and your own templates.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true); HStack { Button("Open the Templates folder") { OwnFolder.templates.show() }.controlSize(.small); Spacer() }
        case .shelfNear: Switch("Shake to open", $t.clip.shake); Switch("Hold Shift while dragging to open", $t.clip.shiftShelf)
        case .phone: PhoneOptions()
        case .links: LinkOptions()
        case .diskImages: Switch("Move the disk image to the Trash", $t.clip.trashImage); Switch("Install for this user only", $t.clip.userApps)
        default: EmptyView()
        }
    }
}
private struct SoundOptions: View {
    let f: Feat; @ObservedObject var t = Tools.shared
    var body: some View {
        switch f {
        case .mixer: MicRow(); MixerList(); Switch("Hide apps that are silent", $t.sound.hideQuiet); Switch("Scroll on a slider to move it", $t.sound.scrollSliders)
        case .earModes: EarModeOptions()
        case .airplay: CastOptions()
        case .outputKey: Order("Step through (empty means all)", $t.sound.cycle, input: false)
        case .audioOrder: Order("Speakers and headphones", $t.sound.outputs, input: false); Order("Microphones", $t.sound.inputs, input: true)
        case .musicBlock: Apps("Open this instead", Binding(get: { t.sound.musicInstead.isEmpty ? [] : [t.sound.musicInstead] }, set: { t.sound.musicInstead = $0.last ?? "" }))
        case .quietUnplug: Slide("Volume", $t.sound.unplugLevel, 0...1, pct)
        default: EmptyView()
        }
    }
}
private struct EarModeOptions: View {
    @ObservedObject var e = EarModes.shared
    var body: some View {
        if let n = e.name { HStack { Text(n).font(.system(size: 13)); Spacer(); Picker("Mode", selection: Binding(get: { e.mode ?? .off }, set: { e.use($0) })) { ForEach(e.choices) { Text($0.title).tag($0) } }.labelsHidden().fixedSize() } }
        else { Text(EarModes.possible ? "Connect AirPods or Beats with noise cancelling and their modes appear in the island." : "This version of macOS no longer lets apps do this.").font(.system(size: 12.5)).foregroundStyle(.secondary) }
        Text("macOS has no official way to do this. Onset uses a part Apple doesn't document, so a future update may break it.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).onAppear { e.refresh() }
    }
}
struct LyricOptions: View {
    @ObservedObject var t = Tools.shared
    @ObservedObject var l = Lyrics.shared
    @State private var over = false
    var body: some View {
        Group {
            Switch("Light up words as they are sung", $t.monitor.lyricsFill)
            Toggle(isOn: $t.monitor.lyricsOnline) { label("Look lyrics up online", "LRCLIB is sent the song's title, artist, album and length") }
            if !l.lines.isEmpty { HStack { label("Timing for this song", l.own ? "From your own file" : "From LRCLIB"); Spacer(); Text(l.shift == 0 ? "As written" : String(format: "%.2f s %@", abs(l.shift), l.shift > 0 ? "sooner" : "later")).font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit(); Stepper("Timing", onIncrement: { l.nudge(0.25) }, onDecrement: { l.nudge(-0.25) }).labelsHidden() } }
            HStack { label("Your own files", "LRC, SRT or VTT, named after the song. They win over LRCLIB."); Spacer(); Button("Add files…") { LyricFiles.choose() }; Button("Open folder") { try? FileManager.default.createDirectory(at: LyricFiles.folder, withIntermediateDirectories: true); NSWorkspace.shared.open(LyricFiles.folder) } }.controlSize(.small)
                .padding(6).background(Color.primary.opacity(over ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).padding(-6).dropDestination(for: URL.self) { u, _ in LyricFiles.take(u); return true } isTargeted: { over = $0 }
            Folder("Kept in", $t.monitor.lyricFolder, "Onset's own folder")
        }
    }
}
private struct EnergyOptions: View {
    let f: Feat; @ObservedObject var t = Tools.shared; @ObservedObject var a = Awake.shared; @ObservedObject var p = Power.shared
    var body: some View {
        switch f {
        case .awakeRules:
            HStack { Text(a.until.map { "Awake until \($0.formatted(date: .omitted, time: .shortened))" } ?? (p.awake ? "Awake" : "Sleeping normally")).font(.system(size: 12.5, weight: .medium)); Spacer(); ForEach([30, 60, 120, 480], id: \.self) { m in Button(m < 60 ? "\(m) min" : "\(m / 60) h") { a.start(minutes: m) } }; Button("Stop") { a.stop() }.disabled(!p.awake) }.controlSize(.small)
            Count("The shortcut keeps it awake for", $t.energy.rules.minutes, 0...720) { $0 == 0 ? "No limit" : "\($0) min" }; Switch("While connected to power", $t.energy.rules.onPower); if t.energy.rules.active { Count("Wait before letting it sleep", $t.energy.rules.grace, 0...60) { $0 == 0 ? "No" : "\($0) s" } }; Switch("While an external display is connected", $t.energy.rules.onDisplay); Apps("While these apps are open", $t.energy.rules.apps); Switch("Only when every rule is met", $t.energy.rules.all)
            Switch("Let it sleep while locked", $t.energy.pauseLocked); Switch("Nudge the pointer so apps show you as active", $t.energy.jiggle); if t.energy.jiggle { Count("Every", $t.energy.jiggleMinutes, 1...30) { "\($0) min" } }
            Toggle(isOn: $t.energy.lid) { label("Stay awake with the lid closed", p.installed ? "Stops at 15% battery. Don't carry it in a bag like this." : "Needs the helper from the Performance page") }.disabled(!p.installed)
        case .displays: DisplayList(); Switch("Allow darker than the monitor's minimum", $t.energy.dimBelow)
        case .extraBright: if ExtraBright.supported { Slide("Brightness", $t.energy.boost, 1.1...2, pct) } else { Text("None of the connected displays has extra brightness to give.").font(.system(size: 12)).foregroundStyle(.secondary) }
        case .corners: Slide("Size", $t.energy.corner, 4...40, px)
        case .faceDoor: DoorOptions()
        case .bluetoothSleep: Switch("Turn it back on after waking", $t.energy.restoreBluetooth)
        default: EmptyView()
        }
    }
}
private struct ToolOptionsView: View {
    let f: Feat; @ObservedObject var t = Tools.shared
    private func go(_ s: String, _ a: @escaping () -> Void) -> some View { HStack { Button(s, action: a).controlSize(.small); Spacer() } }
    var body: some View {
        switch f {
        case .commandBar: HStack { Button("Open my Scripts folder") { OwnFolder.scripts.show() }.controlSize(.small); Spacer() }; Text("Shell, Python and AppleScript files you put there run from the command bar by name. Only add scripts you trust.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true); Switch("Copy what a script writes", $t.tools.scriptCopy); Divider(); ForEach(CommandBar.sources, id: \.0) { k, n in Switch(n, Binding(get: { !t.tools.barOff.contains(k) }, set: { on in if on { t.tools.barOff.removeAll { $0 == k } } else { t.tools.barOff.append(k) } })) }; Aliases()
        case .radial: RingEditor()
        case .scratchpad: Slide("Text size", $t.tools.noteSize, 11...24, px); go("Open the scratchpad") { Scratchpad.shared.show() }
        case .colorPick: Pick("Copy as", ColorText.allCases, $t.tools.color) { $0.title }
        case .textScan: Switch("Join lines into one", $t.tools.oneLine); Switch("Read QR codes and barcodes", $t.tools.readQR)
        case .screenshot:
            Folder("Save in", $t.tools.shotFolder, "Desktop"); Field("Name", $t.tools.shotName, "{date} {time} {app} {n}"); Switch("Save the file", $t.tools.shotSave); Switch("Copy it", $t.tools.shotCopy); Switch("Add it to the shelf", $t.tools.shotShelf); Switch("Open the editor right away", $t.tools.shotEdit)
            Slide("Show a preview for", $t.tools.shotPreview, 0...30) { $0 < 1 ? "Off" : "\(Int($0)) s" }; Count("Wait first", $t.tools.shotDelay, 0...10) { $0 == 0 ? "No" : "\($0) s" }; Switch("Include the pointer", $t.tools.shotPointer); Switch("Save at normal size on Retina displays", $t.tools.shotHalf); Switch("Leave Onset's own windows out", $t.tools.shotMine)
            Text("While choosing: Return takes the whole screen, L repeats the last area, Tab changes the mode, and Shift keeps a square.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        case .recorder: Folder("Save in", $t.tools.recFolder, "Movies"); Pick("Frames each second", [24, 30, 60].map(Fps.init), Binding(get: { Fps(id: t.tools.recFPS) }, set: { t.tools.recFPS = $0.id })) { "\($0.id)" }; Switch("Record the Mac's sound", $t.tools.recSound); Switch("Record the microphone", $t.tools.recMic); Switch("Show the pointer", $t.tools.recPointer); Count("Countdown", $t.tools.recCount, 0...10) { $0 == 0 ? "None" : "\($0) s" }; Switch("Open the editor when it ends", $t.tools.recEdit); Switch("Note where I click, to zoom in there later", $t.tools.recZoom); Divider(); Switch("Sound only: the Mac's sound", $t.tools.takeMac); Switch("Sound only: the microphone", $t.tools.takeMic); go(SoundTake.shared.began == nil ? "Record sound now" : "Stop") { SoundTake.shared.toggle() }
        case .cleaning: Switch("Turn the screen black", $t.tools.cleanDark); go("Lock the keyboard now") { Cleaning.shared.start() }
        case .camera: go("Show the camera") { Mirror.shared.toggle() }
        case .quitApps: Apps("Always keep open", $t.tools.quitKeep)
        case .ports, .brew, .wallpaper: go("Open in Utilities") { MainWindow.shared.show(.utilities) }
        case .appUpdates: Count("Check every", $t.tools.updateDays, 1...30) { $0 == 1 ? "day" : "\($0) days" }; Apps("Skip", $t.tools.updateSkip); go("Open in Utilities") { MainWindow.shared.show(.utilities) }
        case .autoClean: Count("Every", $t.tools.cleanEvery, 1...60) { $0 == 1 ? "day" : "\($0) days" }; Text("Only app caches and logs, and only while the Mac is idle.").font(.system(size: 11.5)).foregroundStyle(.secondary)
        case .trashWatch: Text("Needs Full Disk Access to see the Trash.").font(.system(size: 11.5)).foregroundStyle(.secondary); go("Allow access") { openPrivacy("Privacy_AllFiles") }
        default: EmptyView()
        }
    }
    struct Fps: Hashable, Identifiable { let id: Int }
}
private struct Aliases: View {
    @ObservedObject var t = Tools.shared; @State private var word = ""; @State private var target = ""
    var body: some View {
        ForEach(t.tools.barAliases.keys.sorted(), id: \.self) { k in HStack { Text(k).font(.system(size: 12, design: .monospaced)); Image(systemName: "arrow.right").font(.system(size: 9)); Text(ToolList.all.first { $0.id == t.tools.barAliases[k] }?.title ?? "").font(.system(size: 12)).lineLimit(1); Spacer(); Button { t.tools.barAliases[k] = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain).accessibilityLabel("Remove") } }
        HStack { TextField("Short word", text: $word).textFieldStyle(.roundedBorder).frame(width: 90); Picker("Action", selection: $target) { Text("Choose an action").tag(""); ForEach(ToolList.all) { Text($0.title).tag($0.id) } }.labelsHidden(); Button("Add") { t.tools.barAliases[word.trimmingCharacters(in: .whitespaces)] = target; word = ""; target = "" }.disabled(word.trimmingCharacters(in: .whitespaces).isEmpty || target.isEmpty) }.controlSize(.small)
    }
}
private struct RingEditor: View {
    @ObservedObject var t = Tools.shared
    /// The group being filled, or the ring itself.
    @State private var inside: UUID?
    private var ring: [ToolPrefs.Quick] { t.tools.ring.isEmpty ? RadialMenu.starter : t.tools.ring }
    private func edit(_ f: (inout [ToolPrefs.Quick]) -> Void) {
        var r = ring; if let g = inside, let i = r.firstIndex(where: { $0.id == g }) { var l = r[i].items ?? []; f(&l); r[i].items = l } else { f(&r) }; t.tools.ring = r
    }
    private func add(_ q: ToolPrefs.Quick) { edit { $0.append(q) } }
    var body: some View {
        let g = inside.flatMap { k in ring.first { $0.id == k } }, l = g.map { $0.items ?? [] } ?? ring
        Count("Open while holding mouse button", $t.tools.ringButton, 0...7) { $0 < 2 ? "Off" : $0 == 2 ? "Middle" : "Button \($0 + 1)" }
        if let g { HStack { Button { inside = nil } label: { Label("Back to the ring", systemImage: "chevron.left") }; Spacer(); TextField("Name", text: Binding(get: { g.name }, set: { v in var r = ring; if let i = r.firstIndex(where: { $0.id == g.id }) { r[i].name = v; t.tools.ring = r } })).textFieldStyle(.roundedBorder).frame(width: 170) }.controlSize(.small) }
        ForEach(Array(l.enumerated()), id: \.element.id) { i, x in HStack {
            Image(systemName: x.target.hasPrefix("/") ? "app" : x.symbol).frame(width: 18); Text(x.name).font(.system(size: 12.5)); if x.group { Text("\(x.items?.count ?? 0) inside").font(.system(size: 11)).foregroundStyle(.secondary) }; Spacer()
            if x.group { Button("Fill") { inside = x.id }.buttonStyle(.bordered).controlSize(.small) }
            Button { edit { $0.swapAt(i, i - 1) } } label: { Image(systemName: "chevron.up") }.disabled(i == 0).accessibilityLabel("Move up"); Button { edit { $0.remove(at: i) } } label: { Image(systemName: "xmark") }.disabled(g == nil && l.count < 2).accessibilityLabel("Remove \(x.name)")
        }.buttonStyle(.plain) }
        HStack {
            Menu("Add action") { ForEach(ToolList.all) { c in Button(c.title) { add(.init(name: c.title, target: c.id, symbol: c.symbol)) } } }.fixedSize()
            Button("Add app or file…") { let p = NSOpenPanel(); p.canChooseDirectories = true; p.directoryURL = URL(fileURLWithPath: "/Applications"); if p.runModal() == .OK, let u = p.url { add(.init(name: u.deletingPathExtension().lastPathComponent, target: u.path)) } }
            if g == nil { Button("Add group") { let q = ToolPrefs.Quick(name: "Group", target: "group", symbol: "square.grid.2x2", items: []); add(q); inside = q.id } }; Spacer()
        }.controlSize(.small).disabled(l.count >= 12)
    }
}
private struct MonitorOptions: View {
    let f: Feat; @ObservedObject var t = Tools.shared
    var body: some View {
        switch f {
        case .readouts: ForEach(MonitorPrefs.Item.allCases) { i in Switch(i.title, Binding(get: { t.monitor.items.contains(i) }, set: { on in if on { t.monitor.items.append(i) } else { t.monitor.items.removeAll { $0 == i } } })) }; Switch("Labels", $t.monitor.labels); Switch("Bars instead of numbers", $t.monitor.bars)
        case .alerts:
            Slide("Processor above", $t.monitor.cpu, 0...100) { $0 < 1 ? "Off" : "\(Int($0))%" }; Slide("Memory above", $t.monitor.memory, 0...100) { $0 < 1 ? "Off" : "\(Int($0))%" }; Slide("Temperature above", $t.monitor.heat, 0...110) { $0 < 1 ? "Off" : Prefs.shared.temp($0, digits: 0) }; Slide("Free storage below", $t.monitor.disk, 0...200) { $0 < 1 ? "Off" : "\(Int($0)) GB" }; Slide("Battery below", $t.monitor.battery, 0...60) { $0 < 1 ? "Off" : "\(Int($0))%" }; Count("Only after", $t.monitor.wait, 0...300) { "\($0) s" }
        case .lyrics: LyricOptions()
        case .downloads: Folder("Folder", $t.monitor.downloadFolder, "Downloads")
        case .agents: Slide("Tell me at", $t.monitor.agentLimit, 0...50) { $0 < 0.5 ? "Off" : String(format: "%.0fM tokens", $0) }; Switch("Tell me when one finishes", $t.monitor.agentDone); Switch("Tell me when one needs me", $t.monitor.agentAsk); Text("Read from the agents' own logs on this Mac. Nothing is sent anywhere.").font(.system(size: 11.5)).foregroundStyle(.secondary)
        case .watchArea: Slide("Look every", $t.monitor.watchEvery, 1...60) { "\(Int($0)) s" }; HStack { Button(AreaWatch.shared.on ? "Stop watching" : "Choose an area") { AreaWatch.shared.toggle() }.controlSize(.small); Spacer() }
        case .weather: WeatherOptions()
        case .movingCovers: CoverOptions()
        case .companion: Text("Sits beside the island and follows the pointer. It dances to music, glows while the Mac is busy and naps when you're away.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        default: EmptyView()
        }
    }
}

// MARK: Utilities

struct UtilitiesPage: View {
    enum Part: String, CaseIterable, Identifiable { case updates = "Updates", brew = "Homebrew", processes = "Processes", ports = "Ports", wallpaper = "Wallpaper", quit = "Open apps"; var id: String { rawValue } }
    @State var part = Part.updates
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Head(t: "Utilities", d: "Jobs that usually need a separate app or Terminal")
            Choices($part, Part.allCases.map { ($0, $0.rawValue, nil) })
            VStack(alignment: .leading, spacing: 13) { switch part { case .updates: UpdatesView(); case .brew: BrewView(); case .processes: ProcsView(ports: false); case .ports: ProcsView(ports: true); case .wallpaper: WallView(); case .quit: QuitView() } }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).card(18)
        }.padding(.horizontal, 30).padding(.top, 38).padding(.bottom, 20).frame(minHeight: 0, maxHeight: .infinity, alignment: .topLeading).frame(maxWidth: .infinity)
    }
}
private struct Empty: View { let s: String; var body: some View { Text(s).font(.system(size: 13)).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 30) } }
private struct UpdatesView: View {
    @ObservedObject var u = AppUpdates.shared
    var body: some View {
        HStack { Text(u.busy ? "Checking your apps" : u.checked == nil ? "Asks each app's own update address and the App Store." : u.list.isEmpty ? "Every app that can be checked is up to date." : "\(u.list.count) update\(u.list.count == 1 ? "" : "s")").font(.system(size: 12.5)).foregroundStyle(.secondary); Spacer(); if u.busy { ProgressView().controlSize(.small) }; Button("Check now") { u.check() }.disabled(u.busy) }
        ScrollView { LazyVStack(spacing: 8) { ForEach(u.list) { x in HStack(spacing: 11) { AppIcon(bundle: nil, path: x.path, size: 30); label(x.name, "\(x.have) → \(x.new), from \(x.from.lowercased() == "app store" ? "the App Store" : "the developer")"); Spacer(); Button("Skip") { Tools.shared.tools.updateSkip.append(x.id); u.check() }; Button(x.page.isEmpty ? "Open app" : "Update") { if let p = URL(string: x.page), !x.page.isEmpty { NSWorkspace.shared.open(p) } else { NSWorkspace.shared.open(URL(fileURLWithPath: x.path)) } }.buttonStyle(.borderedProminent) }.controlSize(.small).padding(10).background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10)) } } }
    }
}
private struct BrewView: View {
    @ObservedObject var b = BrewDesk.shared; @State private var find = ""; @State private var drop: Brew?
    var body: some View {
        if BrewDesk.path == nil { VStack(alignment: .leading, spacing: 10) { Text("Homebrew isn't installed on this Mac.").font(.system(size: 13)); Button("Open brew.sh") { NSWorkspace.shared.open(URL(string: "https://brew.sh")!) } } } else {
            HStack { TextField("Find a package", text: $find).textFieldStyle(.roundedBorder).onSubmit { b.search(find) }; Button("Search") { b.search(find) }.disabled(!BrewDesk.valid(find)); let o = b.list.filter(\.outdated).count; Button(o > 0 ? "Update all (\(o))" : "Up to date") { b.act("upgrade", "Updating packages", []) }.disabled(o == 0) }.disabled(b.busy != nil)
            if let w = b.busy { HStack { ProgressView().controlSize(.small); Text(w).font(.system(size: 12)).foregroundStyle(.secondary) } } else if !b.log.isEmpty { Text(b.log).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(6).textSelection(.enabled) }
            ScrollView { LazyVStack(spacing: 3) {
                ForEach(b.found, id: \.self) { f in let n = String(f.dropFirst(2)), cask = f.hasPrefix("c:"); HStack { Text(n); Text(cask ? "App" : "Tool").font(.system(size: 11)).foregroundStyle(.secondary); Spacer(); if b.list.contains(where: { $0.id == f }) { Text("Installed").foregroundStyle(.secondary) } else { Button("Install") { b.act("install", "Installing \(n)", [cask ? "--cask" : "--formula", n]) } } }.padding(.vertical, 3) }
                if !b.found.isEmpty { Divider(); HStack { Text("Installed").font(.headline); Spacer(); Button("Close results") { b.found = [] } } }
                ForEach(b.list.sorted { $0.outdated && !$1.outdated }) { x in HStack { Text(x.name); Text(x.installed).font(.system(size: 11)).foregroundStyle(.secondary); Spacer(); if x.outdated { Button("Update to \(x.latest)") { b.act("upgrade", "Updating \(x.name)", [x.cask ? "--cask" : "--formula", x.name]) } }; Button("Remove") { drop = x } }.padding(.vertical, 3) }
            }.font(.system(size: 12.5)).controlSize(.small).disabled(b.busy != nil) }.onAppear { if b.list.isEmpty { b.load() } }
            .alert("Remove \(drop?.name ?? "")?", isPresented: Binding(get: { drop != nil }, set: { if !$0 { drop = nil } })) { Button("Remove", role: .destructive) { if let x = drop { b.act("uninstall", "Removing \(x.name)", [x.cask ? "--cask" : "--formula", x.name]) } }; Button("Cancel", role: .cancel) {} }
        }
    }
}
private struct ProcsView: View {
    let ports: Bool; @ObservedObject var p = Procs.shared; @State private var find = ""; @State private var stop: (Int32, String)?
    var body: some View {
        HStack { TextField(ports ? "Search by port or name" : "Search", text: $find).textFieldStyle(.roundedBorder); if p.busy { ProgressView().controlSize(.small) }; Button("Refresh") { p.refresh() } }
        ScrollView { LazyVStack(spacing: 2) {
            if ports { ForEach(p.ports.filter { find.isEmpty || $0.name.localizedCaseInsensitiveContains(find) || String($0.port).hasPrefix(find) }) { x in HStack { Text(String(x.port)).font(.system(size: 13, weight: .semibold)).frame(width: 60, alignment: .leading); Text(x.udp ? "UDP" : "TCP").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary).frame(width: 30, alignment: .leading); Text(x.name); Text(x.address == "*" ? "Open to the network" : "This Mac only").font(.system(size: 11)).foregroundStyle(x.address == "*" ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(.secondary)); Spacer(); if !x.udp { Button("Open") { if let u = URL(string: "http://localhost:\(x.port)") { NSWorkspace.shared.open(u) } } }; Button("Stop") { stop = (x.pid, x.name) } }.frame(height: 26) } }
            else { ForEach(p.list.filter { find.isEmpty || $0.name.localizedCaseInsensitiveContains(find) || String($0.id) == find }.prefix(300)) { x in HStack { Text(x.name).lineLimit(1); Text(String(x.id)).font(.system(size: 11)).foregroundStyle(.secondary); Spacer(); Text(String(format: "%.0f%%", x.cpu)).frame(width: 50, alignment: .trailing); Text(bytes(x.memory)).frame(width: 80, alignment: .trailing); Button("Stop") { stop = (x.id, x.name) }.disabled(!x.mine) }.frame(height: 24) } }
        }.font(.system(size: 12.5)).monospacedDigit().controlSize(.small) }.onAppear { p.refresh() }
        .alert("Stop \(stop?.1 ?? "")?", isPresented: Binding(get: { stop != nil }, set: { if !$0 { stop = nil } })) { Button("Stop") { if let s = stop { p.stop(s.0, name: s.1, force: false) } }; Button("Force stop", role: .destructive) { if let s = stop { p.stop(s.0, name: s.1, force: true) } }; Button("Cancel", role: .cancel) {} } message: { Text("Anything it hasn't saved is lost.") }
    }
}
private struct WallView: View {
    @ObservedObject var w = Wallpapers.shared; @State private var every = true
    var body: some View {
        HStack { Toggle("Every display", isOn: $every); Spacer(); Button("Add a folder…") { w.addFolder() } }
        ScrollView { LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) { ForEach(w.list, id: \.path) { u in Button { w.use(u, everywhere: every) } label: { VStack(spacing: 4) { Thumb(u: u).frame(height: 92).clipShape(RoundedRectangle(cornerRadius: 8)); Text(u.deletingPathExtension().lastPathComponent).font(.system(size: 11)).lineLimit(1) } }.buttonStyle(.plain).help("Set as wallpaper") } } }.onAppear { if w.list.isEmpty { w.load() } }
    }
}
private struct Thumb: View {
    let u: URL; @State private var i: CGImage?
    var body: some View { ZStack { Color.primary.opacity(0.06); if let i { Image(decorative: i, scale: 2).resizable().aspectRatio(contentMode: .fill) } }.frame(maxWidth: .infinity).clipped().task(id: u) { i = await Task.detached(priority: .utility) { CGImageSourceCreateWithURL(u as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 340] as CFDictionary) } }.value } }
}
private struct QuitView: View {
    @State private var l = Quitter.apps()
    private func again() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { l = Quitter.apps() } }
    var body: some View {
        HStack { Text("Apps with unsaved work ask before they quit.").font(.system(size: 12.5)).foregroundStyle(.secondary); Spacer(); Button("Quit all") { Quitter.all(); again() } }
        ScrollView { LazyVStack(spacing: 3) { ForEach(l, id: \.processIdentifier) { a in let b = a.bundleIdentifier ?? "", keep = Tools.shared.tools.quitKeep.contains(b); HStack(spacing: 10) { if let i = a.icon { Image(nsImage: i).resizable().frame(width: 24, height: 24) }; Text(a.localizedName ?? b); if keep { Text("Kept open").font(.system(size: 11)).foregroundStyle(.secondary) }; Spacer(); Button("Force quit") { a.forceTerminate(); again() }; Button("Quit") { a.terminate(); again() } }.frame(height: 32) } }.font(.system(size: 13)).controlSize(.small) }
    }
}

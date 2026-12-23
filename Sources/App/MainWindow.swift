import AppKit
import ServiceManagement
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case activity, temperature, performance, features, utilities, convert, launcher, cleaner, uninstaller, appearance, settings
    var id: String { rawValue }
    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    var symbol: String { ["features": "switch.2", "utilities": "wrench.and.screwdriver", "convert": "arrow.triangle.2.circlepath", "launcher": "square.grid.3x3", "appearance": "paintbrush", "activity": "waveform.path.ecg", "temperature": "thermometer.medium", "performance": "gauge.with.dots.needle.50percent", "cleaner": "sparkles", "uninstaller": "xmark.bin", "settings": "slider.horizontal.3"][rawValue]! }
}
final class Nav: ObservableObject { @Published var page: Page = .activity }

final class MainWindow: NSObject, NSWindowDelegate {
    static let shared = MainWindow()
    let nav = Nav(); private var win: NSWindow?, counted = false, closedAt = Date.distantPast
    func show(_ p: Page? = nil) {
        if let p { nav.page = p }
        if win == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 580), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Onset"; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isReleasedWhenClosed = false
            w.contentMinSize = NSSize(width: 760, height: 500); w.delegate = self; w.contentView = NSHostingView(rootView: Shell(nav: nav)); w.center(); win = w; restyle()
        }
        if let w = win, !(w.contentView is NSHostingView<Shell>) { w.contentView = NSHostingView(rootView: Shell(nav: nav)) }
        if !counted { counted = true; Stats.shared.watchers += 1 } // a window in the Dock isn't visible but was counted already
        NSApp.setActivationPolicy(.regular); win?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    /// Every skin but Standard is kept dark enough for light text.
    func restyle() {
        guard let w = win else { return }; let f = Prefs.shared.windowSkin.finish
        w.isOpaque = !f.glass; w.backgroundColor = f.glass ? .clear : .windowBackgroundColor
        w.appearance = f == .system ? nil : NSAppearance(named: .darkAqua)
    }
    func windowWillClose(_ n: Notification) { if counted { counted = false; Stats.shared.watchers -= 1 }; NSApp.setActivationPolicy(.accessory); closedAt = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in guard let self, Date().timeIntervalSince(self.closedAt) > 55 else { return }; self.letGo(); Footprint.trim() }
    }
    func close() { win?.close() }
    /// The window stays, so it opens where it was. Its pages are built again when needed.
    func letGo() { guard let w = win, !w.isVisible, !w.isMiniaturized else { return }; w.contentView = NSView() }
}

struct Shell: View {
    @ObservedObject var nav: Nav
    @ObservedObject var prefs = Prefs.shared
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Onset").font(.system(size: 17, weight: .bold).width(.expanded)).padding(.leading, 10).padding(.bottom, 12)
                ForEach(Page.allCases) { p in
                    let on = nav.page == p
                    if p == .appearance { Spacer() }
                    Button { nav.page = p } label: {
                        HStack(spacing: 9) { Image(systemName: p.symbol).frame(width: 18).foregroundStyle(on ? Color.accentColor : .secondary); Text(p.title); Spacer() }
                            .font(.system(size: 13, weight: on ? .semibold : .regular)).padding(.horizontal, 10).padding(.vertical, 7)
                            .background(on ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }.padding(.horizontal, 12).padding(.top, 48).padding(.bottom, 14).frame(width: 190).background(Color.primary.opacity(0.035))
            Divider()
            Group {
                switch nav.page {
                case .activity: ActivityPage()
                case .temperature: TemperaturePage()
                case .performance: PerformancePage()
                case .cleaner: CleanerPage()
                case .uninstaller: UninstallerPage()
                case .features: FeaturesPage()
                case .utilities: UtilitiesPage()
                case .convert: ConvertPage()
                case .launcher: LauncherPage()
                case .appearance: AppearancePage()
                case .settings: SettingsPage()
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }.background { SkinFill(skin: prefs.windowSkin) }.ignoresSafeArea().tint(Theme.accentDeep).accentColor(Theme.accentDeep)
    }
}
extension Theme {
    /// The accent, darkened in light mode so text and controls keep their contrast.
    static var accentDeep: Color { let c = Prefs.shared.look.accent; return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? c.ns : c.mixed(with: .black, 0.42).ns }) }
}

struct Head: View {
    let t: String, d: String
    var body: some View { VStack(alignment: .leading, spacing: 3) { Text(t).font(.system(size: 22, weight: .bold)); Text(d).font(.system(size: 13)).foregroundStyle(.secondary) } }
}
struct Scroll<C: View>: View {
    @ViewBuilder let c: () -> C
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 20, content: c).padding(28).padding(.top, 12).frame(maxWidth: .infinity, alignment: .leading) } }
}
struct Panel<C: View>: View {
    var pad: CGFloat = 16
    @ViewBuilder let c: () -> C
    var body: some View { VStack(alignment: .leading, spacing: 10, content: c).padding(pad).frame(maxWidth: .infinity, alignment: .leading).background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous)) }
}

struct ActivityPage: View {
    @ObservedObject var speed = SpeedTest.shared
    @ObservedObject var s = Stats.shared
    @ObservedObject var b = Battery.shared
    var body: some View {
        Scroll {
            Head(t: "Activity", d: "What your Mac is doing right now")
            Panel {
                HStack(alignment: .firstTextBaseline) { Text("Processor").font(.headline); Spacer(); Text("\(Int((s.cpu * 100).rounded()))%").font(.system(size: 26, weight: .medium)).monospacedDigit() }
                Spark(values: s.cpuHistory, range: 0...1, tint: Theme.accentDeep).frame(height: 64)
                if s.speedLimit < 100 { Label("macOS is limiting the processor to \(s.speedLimit)% because of heat", systemImage: "exclamationmark.triangle").font(.system(size: 12)).foregroundStyle(Theme.ember) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 8), spacing: 8) {
                    ForEach(Array(s.cores.enumerated()), id: \.offset) { i, v in
                        VStack(spacing: 3) { Meter(value: v, tint: Theme.accentDeep, height: 5); Text("\(Int((v * 100).rounded()))%").font(.system(size: 10)).foregroundStyle(.secondary).monospacedDigit() }.help("Thread \(i + 1)")
                    }
                }
            }
            HStack(alignment: .top, spacing: 14) {
                Panel {
                    line("Graphics", s.gpu ?? 0, s.gpu.map { "\(Int(($0 * 100).rounded()))%" } ?? "n/a")
                    line("Memory", s.memPressure, "\(gb(s.memUsed)) of \(gb(s.memTotal))")
                    line("Storage", s.diskTotal > 0 ? 1 - Double(s.diskFree) / Double(s.diskTotal) : 0, "\(bytes(s.diskFree)) free")
                }
                Panel {
                    kv("Download", rate(s.netIn)); kv("Upload", rate(s.netOut))
                    kv("Power draw", s.watts.map { String(format: "%.1f W", $0) } ?? "n/a")
                    kv("Unread", "\(Inbox.shared.unread)")
                    HStack { Text(speed.result ?? "Connection speed").font(.system(size: 12.5)); Spacer(); if speed.busy { ProgressView().controlSize(.small) } else { Button(speed.result == nil ? "Test" : "Again") { speed.start() }.controlSize(.small).help("Uses Apple's test servers and some data") } }
                }
            }
            if b.present { Panel {
                HStack(alignment: .firstTextBaseline) { Text("Battery").font(.headline); Text(b.status).font(.system(size: 12)).foregroundStyle(.secondary); Spacer(); Text("\(b.percent)%").font(.system(size: 26, weight: .medium)).monospacedDigit() }
                Meter(value: Double(b.percent) / 100, tint: b.percent <= 20 && !b.charging ? Theme.flare : Theme.accentDeep, height: 8)
                HStack(alignment: .top, spacing: 28) {
                    VStack { kv("Health", b.health.map { "\($0)% of original" } ?? "n/a"); kv("Charge cycles", b.cycles.map(String.init) ?? "n/a") }
                    VStack { kv(b.watts ?? 0 < 0 ? "Using" : "Charging at", b.watts.map { String(format: "%.1f W", abs($0)) } ?? "n/a"); kv("Power adapter", b.plugged ? b.adapter.map { "\($0) W" } ?? "Connected" : "Not connected") }
                }
                ForEach(b.devices) { d in kv(d.name, "\(d.percent)%") }
            }.onAppear { b.loadDetails() } }
            Panel {
                HStack { Text("Busiest apps").font(.headline).foregroundStyle(.primary); Spacer(); Text("CPU").frame(width: 60, alignment: .trailing); Text("Memory").frame(width: 80, alignment: .trailing); Color.clear.frame(width: 50, height: 1) }.font(.system(size: 11)).foregroundStyle(.secondary)
                ForEach(s.procs) { p in
                    HStack {
                        Text(p.name).lineLimit(1); Spacer()
                        Text(String(format: "%.0f%%", p.cpu)).frame(width: 60, alignment: .trailing); Text(bytes(p.memory)).frame(width: 80, alignment: .trailing)
                        ZStack { Color.clear; if let r = NSRunningApplication(processIdentifier: p.id), p.mine, r.activationPolicy == .regular, p.id != getpid() { Button("Quit") { r.terminate() }.controlSize(.small) } }.frame(width: 50)
                    }.font(.system(size: 12.5)).monospacedDigit().frame(height: 20)
                }
            }
        }
    }
    private func gb(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .memory) }
    private func line(_ n: String, _ v: Double, _ t: String) -> some View { VStack(alignment: .leading, spacing: 5) { HStack { Text(n); Spacer(); Text(t).foregroundStyle(.secondary).monospacedDigit() }.font(.system(size: 12.5)); Meter(value: v, tint: Theme.accentDeep) } }
    private func kv(_ n: String, _ t: String) -> some View { HStack { Text(n); Spacer(); Text(t).foregroundStyle(.secondary).monospacedDigit() }.font(.system(size: 12.5)).frame(height: 18) }
}

struct TemperaturePage: View {
    @ObservedObject var s = Stats.shared
    @ObservedObject var p = Prefs.shared
    var body: some View {
        Scroll {
            Head(t: "Temperature", d: "Read directly from \(s.sensors.count) sensors inside this Mac, updated every 2 seconds")
            Panel {
                HStack(alignment: .firstTextBaseline, spacing: 28) {
                    big("CPU package", s.cpuTemp); big("Graphics", s.gpuTemp); Spacer()
                    VStack(alignment: .trailing, spacing: 3) { ForEach(s.fans) { f in Text("Fan \(f.id + 1): \(Int(f.rpm)) rpm").font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit() } }
                }
                Spark(values: s.tempHistory, range: 30...105, tint: Theme.heat(s.cpuTemp ?? 0)).frame(height: 60)
                Text("Last few minutes, from \(p.temp(30, digits: 0)) to \(p.temp(105, digits: 0))").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            ForEach(Sensor.Group.allCases, id: \.self) { g in
                let l = s.sensors.filter { $0.group == g }
                if !l.isEmpty { Panel {
                    Text(g.rawValue).font(.headline)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 28), GridItem(.flexible())], spacing: 7) {
                        ForEach(l) { x in HStack(spacing: 7) {
                            Text(x.name).lineLimit(1).help("Sensor \(x.id)"); Spacer(minLength: 4)
                            if x.value >= 75 { Image(systemName: x.value >= 90 ? "flame.fill" : "thermometer.high").foregroundStyle(Theme.heat(x.value)).font(.system(size: 10)) }
                            Text(p.temp(x.value)).monospacedDigit()
                        }.font(.system(size: 12.5)) }
                    }
                } }
            }
        }
    }
    private func big(_ n: String, _ v: Double?) -> some View { VStack(alignment: .leading, spacing: 0) { Text(n).font(.system(size: 12)).foregroundStyle(.secondary); Text(v.map { p.temp($0) } ?? "n/a").font(.system(size: 34, weight: .medium).width(.expanded)).monospacedDigit() } }
}

struct PerformancePage: View {
    @ObservedObject var p = Power.shared
    @ObservedObject var s = Stats.shared
    @State private var pct = 40.0
    var body: some View {
        Scroll {
            Head(t: "Performance", d: "Choose between quiet and fast")
            if !p.installed { Panel {
                Text("One-time setup").font(.headline)
                Text("macOS only lets an administrator change fans, Low Power Mode and graphics switching. Onset installs a small helper that can do those three things and nothing else.").font(.system(size: 12.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Install helper") { p.install() }.buttonStyle(.borderedProminent).disabled(p.busy)
            } }
            if let m = p.message { Label(m, systemImage: "exclamationmark.triangle").font(.system(size: 12.5)).foregroundStyle(Theme.ember) }
            Group {
                HStack(spacing: 10) { ForEach(Power.Profile.allCases) { x in
                    let on = p.installed && p.profile == x
                    Button { p.apply(x) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack { Image(systemName: x.symbol).foregroundStyle(Theme.accentDeep); Text(x.title).font(.system(size: 14, weight: .semibold)); Spacer(); if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accentDeep) } }
                            Text(x.blurb).font(.system(size: 11.5)).foregroundStyle(.secondary).multilineTextAlignment(.leading); Spacer(minLength: 0)
                        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).frame(height: 100).background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Theme.accentDeep : .clear, lineWidth: 2)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                } }
                #if arch(x86_64)
                if !s.fans.isEmpty { Panel {
                    HStack { Text("Fans").font(.headline); Spacer(); Text(s.fans.map { "\(Int($0.rpm))" }.joined(separator: " and ") + " rpm").foregroundStyle(.secondary).monospacedDigit() }.font(.system(size: 12.5))
                    Picker("Control", selection: Binding(get: { p.keep.on ? 2 : p.fanPercent != nil ? 1 : 0 }, set: { if $0 == 2 { p.setKeep(true) } else { p.setFan($0 == 1 ? pct : nil) } })) { Text("Automatic").tag(0); Text("Manual").tag(1); Text("Keep a temperature").tag(2) }.pickerStyle(.segmented).labelsHidden().fixedSize().frame(maxWidth: .infinity, alignment: .leading)
                    if p.keep.on { KeepEditor() } else if p.fanPercent != nil { HStack { Slider(value: $pct, in: 0...100, step: 5) { editing in if !editing { p.setFan(pct) } }; Text("\(Int(pct))%").monospacedDigit().frame(width: 40, alignment: .trailing) } }
                    Text("Onset gives control back to macOS if the CPU reaches \(Prefs.shared.temp(92, digits: 0)) or if Onset quits.").font(.system(size: 11.5)).foregroundStyle(.secondary)
                } }
                #endif
                Panel {
                    Toggle(isOn: Binding(get: { p.lowPower }, set: { p.setLowPower($0) })) { label("Low Power Mode", "Slows the processor to save battery and reduce heat") }
                    if p.gpuMode != nil {
                        Divider()
                        HStack { label("Graphics", "Integrated saves power, Radeon is faster"); Spacer()
                            Picker("Graphics", selection: Binding(get: { p.gpuMode ?? 2 }, set: { p.setGPU($0) })) { Text("Automatic").tag(2); Text("Integrated").tag(0); Text("Radeon").tag(1) }.labelsHidden().frame(width: 130) }
                    }
                }.toggleStyle(Trailing())
            }.disabled(!p.installed || p.busy)
            Panel { Toggle(isOn: Binding(get: { p.awake }, set: { p.setAwake($0) })) { label("Keep awake", "Stops the display and Mac from sleeping until you turn this off") } }.toggleStyle(Trailing())
            if p.installed { Button("Remove helper") { p.removeHelper() }.disabled(p.busy) }
        }.onAppear { p.refresh(); if let f = p.fanPercent { pct = f } }.onChange(of: p.fanPercent) { _, n in if let n { pct = n } }
    }
}
struct Trailing: ToggleStyle { func makeBody(configuration c: Configuration) -> some View { HStack { c.label; Spacer(); Toggle("", isOn: c.$isOn).labelsHidden().toggleStyle(.switch).controlSize(.small) } } }
func label(_ t: String, _ d: String) -> some View { VStack(alignment: .leading, spacing: 1) { Text(t).font(.system(size: 13)); Text(d).font(.system(size: 11.5)).foregroundStyle(.secondary) } }

struct CleanerPage: View {
    @ObservedObject var c = Cleaner.shared
    @State private var open: Set<String> = []
    @State private var confirm = false
    var body: some View {
        VStack(spacing: 0) {
            Scroll {
                Head(t: "Cleaner", d: "Remove files your Mac doesn't need")
                if let r = c.result { Panel {
                    Label(r, systemImage: "checkmark.circle.fill").font(.system(size: 13, weight: .semibold))
                    if !c.problems.isEmpty { Text("In use or protected, so left in place: " + c.problems.prefix(6).joined(separator: ", ") + (c.problems.count > 6 ? " and \(c.problems.count - 6) more" : "")).font(.system(size: 12)).foregroundStyle(.secondary) }
                } }
                if c.categories.isEmpty && c.working == nil { Panel { Text("Scan first, then choose what goes. Nothing is removed until you confirm.").font(.system(size: 13)); Button("Scan this Mac") { c.scan() }.buttonStyle(.borderedProminent) } }
                ForEach(c.categories.indices, id: \.self) { i in category(i) }
            }
            Divider()
            HStack(spacing: 10) {
                if let w = c.working { ProgressView().controlSize(.small); Text(w).foregroundStyle(.secondary).lineLimit(1) } else if !c.categories.isEmpty { Text("\(bytes(c.chosen)) selected").monospacedDigit() }
                Spacer()
                if !c.categories.isEmpty { Button("Scan again") { c.scan() } }
                Button(c.chosen == 0 ? "Clean" : "Clean \(bytes(c.chosen))") { confirm = true }.buttonStyle(.borderedProminent).disabled(c.chosen == 0)
            }.font(.system(size: 13)).disabled(c.working != nil).padding(.horizontal, 28).padding(.vertical, 12)
        }
        .alert("Clean \(bytes(c.chosen))?", isPresented: $confirm) { Button("Clean", role: .destructive) { c.clean() }; Button("Cancel", role: .cancel) {} } message: {
            Text("Selected caches, logs, developer files and Trash items are deleted permanently. Old installers move to the Trash.") }
    }
    @ViewBuilder private func category(_ i: Int) -> some View {
        let k = c.categories[i], isOpen = open.contains(k.id), all = !k.items.isEmpty && k.items.allSatisfy(\.on)
        Panel {
            HStack(spacing: 11) {
                Toggle("Select \(k.title)", isOn: Binding(get: { all }, set: { v in for j in c.categories[i].items.indices { c.categories[i].items[j].on = v } })).labelsHidden().toggleStyle(.checkbox).disabled(k.items.isEmpty)
                Image(systemName: k.symbol).foregroundStyle(Theme.accentDeep).frame(width: 20)
                VStack(alignment: .leading, spacing: 1) { Text(k.title).font(.system(size: 13, weight: .semibold)); Text(k.blurb).font(.system(size: 11.5)).foregroundStyle(.secondary) }
                Spacer()
                if k.blocked { Button("Allow access") { openPrivacy("Privacy_AllFiles") }.controlSize(.small).help("Turn on Onset under Full Disk Access") }
                else { Text(k.items.isEmpty ? "Nothing here" : k.chosen == k.total || k.chosen == 0 ? bytes(k.total) : "\(bytes(k.chosen)) of \(bytes(k.total))").monospacedDigit().foregroundStyle(.secondary) }
                if !k.items.isEmpty { Button { if isOpen { open.remove(k.id) } else { open.insert(k.id) } } label: { Image(systemName: "chevron.right").rotationEffect(.degrees(isOpen ? 90 : 0)).frame(width: 20, height: 20).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(isOpen ? "Hide files" : "Show files") }
            }.font(.system(size: 12.5))
            if isOpen { VStack(spacing: 5) { ForEach(Array(k.items.prefix(200).enumerated()), id: \.element.id) { j, x in
                HStack(spacing: 8) {
                    Toggle("", isOn: Binding(get: { c.categories.indices.contains(i) && c.categories[i].items.indices.contains(j) && c.categories[i].items[j].on }, set: { c.categories[i].items[j].on = $0 })).labelsHidden().toggleStyle(.checkbox)
                    Text(x.name).lineLimit(1).truncationMode(.middle).help(x.url.path); if let n = x.note { Text(n).font(.system(size: 11)).foregroundStyle(Theme.ember) }
                    Spacer(); Text(bytes(x.size)).foregroundStyle(.secondary).monospacedDigit()
                    Button { NSWorkspace.shared.activateFileViewerSelecting([x.url]) } label: { Image(systemName: "magnifyingglass") }.buttonStyle(.plain).foregroundStyle(.secondary).help("Show in Finder")
                }.font(.system(size: 12))
            } }.padding(.leading, 26) }
        }
    }
}

struct UninstallerPage: View {
    @ObservedObject var u = Uninstaller.shared
    @State private var find = ""
    @State private var confirm = false
    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                TextField("Search apps", text: $find).textFieldStyle(.roundedBorder).padding(12).padding(.top, 34)
                ScrollView { LazyVStack(spacing: 1) { ForEach(u.apps.filter { find.isEmpty || $0.name.localizedCaseInsensitiveContains(find) }) { a in
                    Button { u.pick(a) } label: { HStack(spacing: 9) { Image(nsImage: NSWorkspace.shared.icon(forFile: a.url.path)).resizable().frame(width: 24, height: 24); Text(a.name).lineLimit(1); Spacer() }.font(.system(size: 13))
                        .padding(.horizontal, 8).padding(.vertical, 5).background(u.selected == a ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 7)).contentShape(Rectangle()) }.buttonStyle(.plain)
                } }.padding(.horizontal, 8) }
            }.frame(width: 220)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                if let a = u.selected {
                    VStack(alignment: .leading, spacing: 12) {
                        Head(t: a.name, d: a.bundleID)
                        if let r = u.result { Text(r).font(.system(size: 12.5, weight: .semibold)) }
                        if !u.failed.isEmpty { HStack { Text("\(u.failed.count) protected item\(u.failed.count == 1 ? "" : "s") could not be removed. Allow Full Disk Access, then try again.").font(.system(size: 12)).foregroundStyle(.secondary); Button("Allow access") { openPrivacy("Privacy_AllFiles") }.controlSize(.small) } }
                    }.padding(24).padding(.top, 12)
                    ScrollView { VStack(spacing: 9) { ForEach($u.items) { $x in
                        HStack(spacing: 9) {
                            Toggle("", isOn: $x.on).labelsHidden().toggleStyle(.checkbox)
                            VStack(alignment: .leading, spacing: 1) { HStack(spacing: 6) { Text(x.kind); if x.needsAdmin { Image(systemName: "lock").font(.system(size: 9)).foregroundStyle(.secondary).help("Asks for an administrator password") } }
                                Text(x.url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                            Spacer(); Text(bytes(x.size)).foregroundStyle(.secondary).monospacedDigit()
                        }.font(.system(size: 12.5))
                    } }.padding(.horizontal, 24) }
                    Divider()
                    HStack { if let w = u.working { ProgressView().controlSize(.small); Text(w).foregroundStyle(.secondary) } else { Text("\(bytes(u.chosen)) in \(u.items.filter(\.on).count) items") }; Spacer()
                        Button("Uninstall") { confirm = true }.buttonStyle(.borderedProminent).disabled(u.working != nil || u.items.filter(\.on).isEmpty) }.font(.system(size: 13)).padding(.horizontal, 24).padding(.vertical, 12)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        Head(t: "Uninstaller", d: "Pick an app to see it and every file it has stored on this Mac")
                        if let r = u.result { Label(r, systemImage: "checkmark.circle.fill").font(.system(size: 13, weight: .semibold)) }
                        Text("Everything goes to the Trash, so you can put it back if you change your mind.").font(.system(size: 12.5)).foregroundStyle(.secondary)
                    }.padding(24).padding(.top, 12); Spacer()
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.onAppear { u.load() }
        .alert("Uninstall \(u.selected?.name ?? "")?", isPresented: $confirm) { Button("Uninstall", role: .destructive) { u.remove() }; Button("Cancel", role: .cancel) {} } message: { Text("\(u.items.filter(\.on).count) items (\(bytes(u.chosen))) move to the Trash. The app quits first if it is open.") }
    }
}

struct SettingsPage: View {
    @ObservedObject var tools = Tools.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var k = KeyTap.shared
    @ObservedObject var cal = CalendarStore.shared
    @ObservedObject var net = Online.shared
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    var body: some View {
        Scroll {
            Head(t: "Settings", d: "Choose what the notch shows and how it behaves")
            if Updater.justUpdated { Panel {
                Label("Onset is now version \(Updater.info(Bundle.main.bundleURL)?.version ?? "")", systemImage: "checkmark.circle.fill").font(.system(size: 13, weight: .semibold))
                if !KeyTap.trusted { Text("Your settings are unchanged. macOS asks for Accessibility access again after an update, so allow it below.").font(.system(size: 12.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            } }
            Panel {
                Text("Show in the notch").font(.headline)
                Toggle("Music and video", isOn: $p.showMedia); Toggle(isOn: $p.showMessages) { label("Messages, mail and other notifications", "Needs Accessibility access") }; Toggle("Show message text", isOn: $p.messagePreviews).disabled(!p.showMessages); Toggle("Charging and low battery", isOn: $p.showPower); Toggle("Remind me to unplug at 80%", isOn: $p.unplugReminder)
                Toggle("Headphones and Bluetooth devices", isOn: $p.showDevices); Toggle(isOn: $p.deviceBattery) { label("Keep their battery in the notch", "Shows while a Bluetooth device that reports its battery is connected") }.disabled(!p.showDevices); Toggle("Upcoming events", isOn: $p.showCalendar); Toggle("Overheating alert", isOn: $p.heatAlerts)
                Toggle("Lock Screen", isOn: $p.lockScreen)
                Toggle(isOn: $p.showFocus) { label("Focus changes", "Needs Full Disk Access") }
                Toggle(isOn: $p.replaceHUD) { label("Volume, brightness and keyboard light", KeyTap.trusted ? "Replaces the macOS indicators" : "Needs Accessibility access to replace the macOS indicators") }
            }.toggleStyle(Trailing())
            Panel {
                Text("When nothing is happening").font(.headline)
                side("Left side", $p.idleLeft); side("Right side", $p.idleRight)
                if !p.mutedApps.isEmpty { HStack { label("Muted apps", p.mutedApps.joined(separator: ", ")); Spacer(); Button("Unmute all") { p.mutedApps = [] }.controlSize(.small) } }
            }
            Panel {
                Text("Behavior").font(.headline)
                Toggle(isOn: $p.clipboardOn) { label("Clipboard history", "Last 20 text copies, kept in memory only") }
                Toggle("Open when the pointer rests on it", isOn: $p.openOnHover); Toggle("Show on every display", isOn: $p.allDisplays); Toggle("Hide in full screen", isOn: $p.hideFullscreen)
                Toggle("Hide when there is nothing to show", isOn: $p.hideWhenIdle); Toggle("Show temperatures in Fahrenheit", isOn: $p.fahrenheit)
                Toggle("Open Onset at login", isOn: Binding(get: { login }, set: { on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; loginError = nil } catch { loginError = "macOS refused that change. Move Onset to Applications and try again." }
                    login = SMAppService.mainApp.status == .enabled }))
                if let e = loginError { Text(e).font(.system(size: 12)).foregroundStyle(Theme.ember) }
            }.toggleStyle(Trailing())
            Panel {
                Text("Focus rounds").font(.headline)
                Count("Focus", $tools.tools.rounds.focus, 5...120) { "\($0) min" }; Count("Short break", $tools.tools.rounds.short, 1...30) { "\($0) min" }; Count("Long break", $tools.tools.rounds.long, 5...60) { "\($0) min" }
                Count("Long break after", $tools.tools.rounds.every, 2...10) { "\($0) rounds" }; Count("Finish after", $tools.tools.rounds.total, 1...16) { "\($0) rounds" }
            }
            Panel {
                Text("Permissions").font(.headline)
                perm("Accessibility", "Notifications, unread counts, volume and brightness keys", KeyTap.trusted) { KeyTap.ask() }
                perm("Calendar", "Upcoming events", cal.authorized) { cal.ask() }
                perm("Screen Recording", "Screenshots, previews, text from the screen", CGPreflightScreenCaptureAccess()) { CGRequestScreenCaptureAccess(); openPrivacy("Privacy_ScreenCapture") }
                perm("Full Disk Access", "Focus changes, Trash, and complete uninstalls", Self.fullDisk) { openPrivacy("Privacy_AllFiles") }
            }
            Panel {
                HStack { label("Onset \(Updater.info(Bundle.main.bundleURL)?.version ?? "")", net.status ?? (Online.available ? "Updates replace the app and keep your settings" : "To update, open a newer Onset disk image and double-click Onset")); Spacer()
                    if net.busy { ProgressView().controlSize(.small) }
                    else if let f = net.found { if let p = f.page { Button("What's new") { NSWorkspace.shared.open(p) }.controlSize(.small) }; Button("Update to \(f.version)") { net.install() }.buttonStyle(.borderedProminent).controlSize(.small) }
                    else if Online.available { Button("Check for updates") { net.check() }.controlSize(.small) } }
                if Online.available { Toggle(isOn: $p.autoCheck) { label("Check automatically", "Asks GitHub once a day. Nothing installs until you choose to.") } }
            }.toggleStyle(Trailing())
            Text("Two-finger swipe on the notch: down opens it, up closes it, sideways changes track. Drag files onto it to keep them on the shelf.").font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }
    private func side(_ t: String, _ b: Binding<Readout>) -> some View { HStack { Text(t).font(.system(size: 13)); Spacer(); Picker(t, selection: b) { ForEach(Readout.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 170) } }
    static var fullDisk: Bool { FileManager.default.isReadableFile(atPath: "/Library/Application Support/com.apple.TCC/TCC.db") }
    private func perm(_ t: String, _ d: String, _ ok: Bool, _ a: @escaping () -> Void) -> some View { HStack { label(t, d); Spacer(); if ok { Label("Allowed", systemImage: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(Theme.accentDeep) } else { Button("Allow", action: a).controlSize(.small) } } }
}

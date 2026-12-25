import AppKit
import SwiftUI

struct ActivityPage: View {
    @ObservedObject var speed = SpeedTest.shared
    @ObservedObject var s = Stats.shared
    @ObservedObject var b = Battery.shared
    @Environment(\.hue) private var hue
    var body: some View {
        Scroll {
            Head(t: "Activity", d: "What your Mac is doing right now")
            HStack(spacing: 0) {
                Dial(value: s.cpu, text: "\(Int((s.cpu * 100).rounded()))%", name: "Processor", note: "\(s.cores.count) threads")
                Dial(value: s.gpu, text: s.gpu.map { "\(Int(($0 * 100).rounded()))%" } ?? "–", name: "Graphics", note: s.watts.map { String(format: "%.0f W in all", $0) } ?? "")
                Dial(value: s.memPressure, text: gb(s.memUsed), name: "Memory", note: "of \(gb(s.memTotal))")
                Dial(value: s.diskTotal > 0 ? 1 - Double(s.diskFree) / Double(s.diskTotal) : nil, text: s.diskTotal > 0 ? "\(Int(((1 - Double(s.diskFree) / Double(s.diskTotal)) * 100).rounded()))%" : "–", name: "Storage", note: "\(bytes(s.diskFree)) free")
            }.padding(.vertical, 18).padding(.horizontal, 8).card(20)
            HStack(alignment: .top, spacing: 14) {
                Panel {
                    HStack { Text("Processor").font(.headline); Spacer(); Text("Last 2 minutes").font(.system(size: 11)).foregroundStyle(.secondary) }
                    Spark(values: s.cpuHistory, range: 0...1, tint: hue.ink).frame(height: 76)
                    if s.speedLimit < 100 { Label("macOS is limiting the processor to \(s.speedLimit)% because of heat", systemImage: "exclamationmark.triangle").font(.system(size: 12)).foregroundStyle(Theme.ember) }
                }
                Panel { Text("Threads").font(.headline); Bars(values: s.cores, height: 76) }
            }
            HStack(alignment: .top, spacing: 14) {
                Panel {
                    Text("Network").font(.headline)
                    HStack(spacing: 16) { flow("arrow.down", "Download", s.netIn); flow("arrow.up", "Upload", s.netOut) }
                    Fact("Since Onset opened", "\(bytes(s.sumIn)) down, \(bytes(s.sumOut)) up"); Fact("Address on this network", PhoneLink.address() ?? "Not connected")
                    HStack { Text(speed.result ?? "Connection speed").font(.system(size: 12.5)).foregroundStyle(.secondary); Spacer(); if speed.busy { ProgressView().controlSize(.small) } else { Button(speed.result == nil ? "Test" : "Again") { speed.start() }.controlSize(.small).help("Uses Apple's test servers and some data") } }.frame(minHeight: 22)
                }
                if b.present { Panel {
                    HStack(alignment: .firstTextBaseline) { Text("Battery").font(.headline); Spacer(); Text("\(b.percent)%").font(.system(size: 20, weight: .semibold)).monospacedDigit() }
                    Meter(value: Double(b.percent) / 100, tint: b.percent <= 20 && !b.charging ? Theme.flare : hue.ink, height: 8); Text(b.status).font(.system(size: 11.5)).foregroundStyle(.secondary)
                    Fact("Health", b.health.map { "\($0)% of original" } ?? "–"); Fact("Charge cycles", b.cycles.map(String.init) ?? "–"); Fact((b.watts ?? 0) < 0 ? "Using" : "Charging at", b.watts.map { String(format: "%.1f W", abs($0)) } ?? "–")
                    if b.plugged { Fact("Power adapter", b.adapter.map { "\($0) W" } ?? "Connected") }
                    ForEach(b.devices) { d in Fact(d.name, "\(d.percent)%") }
                }.onAppear { b.loadDetails() } }
            }
            Panel {
                HStack { Text("Busiest apps").font(.headline).foregroundStyle(.primary); Spacer(); Text("Processor").frame(width: 110, alignment: .trailing); Text("Memory").frame(width: 76, alignment: .trailing); Color.clear.frame(width: 46, height: 1) }.font(.system(size: 11)).foregroundStyle(.secondary)
                let top = max(1, s.procs.map(\.cpu).max() ?? 1)
                ForEach(s.procs) { p in
                    let r = p.mine ? NSRunningApplication(processIdentifier: p.id) : nil
                    HStack(spacing: 10) {
                        if let i = r?.icon { Image(nsImage: i).resizable().frame(width: 20, height: 20) } else { Image(systemName: "gearshape").font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 20) }
                        Text(p.name).lineLimit(1); Spacer()
                        Meter(value: p.cpu / top, tint: hue.ink, height: 4).frame(width: 60); Text(String(format: "%.0f%%", p.cpu)).frame(width: 40, alignment: .trailing); Text(bytes(p.memory)).foregroundStyle(.secondary).frame(width: 76, alignment: .trailing)
                        ZStack { Color.clear; if let r, r.activationPolicy == .regular, p.id != getpid() { Button("Quit") { r.terminate() }.controlSize(.small) } }.frame(width: 46)
                    }.font(.system(size: 12.5)).monospacedDigit().frame(height: 24)
                }
            }
        }
    }
    private func gb(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .memory).replacingOccurrences(of: #"[.,]\d+"#, with: "", options: .regularExpression) }
    private func flow(_ s: String, _ n: String, _ v: Double) -> some View { HStack(spacing: 10) { Glyph(symbol: s, size: 28, on: v > 1024); VStack(alignment: .leading, spacing: 0) { Text(rate(v)).font(.system(size: 14, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7); Text(n).font(.system(size: 11)).foregroundStyle(.secondary) } }.frame(maxWidth: .infinity, alignment: .leading) }
}

struct TemperaturePage: View {
    @ObservedObject var s = Stats.shared
    @ObservedObject var p = Prefs.shared
    var body: some View {
        Scroll {
            Head(t: "Temperature", d: "From \(s.sensors.count) sensors inside this Mac, every 2 seconds")
            HStack(alignment: .top, spacing: 14) {
                HStack(spacing: 0) { heat("Processor", s.cpuTemp); heat("Graphics", s.gpuTemp) }.padding(.vertical, 18).padding(.horizontal, 8).frame(width: 290).frame(minHeight: 168).card(20)
                VStack(alignment: .leading, spacing: 10) {
                    HStack { Text("Last 2 minutes").font(.headline); Spacer(); ForEach(s.fans) { f in Label("\(Int(f.rpm)) rpm", systemImage: "fan").font(.system(size: 11.5)).foregroundStyle(.secondary).monospacedDigit().help("Fan \(f.id + 1)") } }
                    Spark(values: s.tempHistory, range: 30...105, tint: Theme.heat(s.cpuTemp ?? 0)).frame(maxHeight: .infinity)
                    HStack { Text(p.temp(30, digits: 0)); Spacer(); Text(p.temp(105, digits: 0)) }.font(.system(size: 10.5)).foregroundStyle(.secondary)
                }.padding(16).frame(height: 168).frame(maxWidth: .infinity).card(20)
            }
            ForEach(Sensor.Group.allCases, id: \.self) { g in
                let l = s.sensors.filter { $0.group == g }
                if !l.isEmpty { Panel {
                    HStack { Text(g.rawValue).font(.headline); Spacer(); if let m = l.map(\.value).max() { Text("Hottest \(p.temp(m, digits: 0))").font(.system(size: 11.5)).foregroundStyle(.secondary).monospacedDigit() } }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 30), GridItem(.flexible())], spacing: 8) {
                        ForEach(l) { x in HStack(spacing: 9) {
                            Text(x.name).lineLimit(1).help("Sensor \(x.id)"); Spacer(minLength: 4)
                            Meter(value: (x.value - 25) / 75, tint: Theme.heat(x.value), height: 4).frame(width: 46)
                            Text(p.temp(x.value)).monospacedDigit().frame(width: 50, alignment: .trailing)
                        }.font(.system(size: 12.5)).accessibilityElement(children: .combine) }
                    }
                } }
            }
        }
    }
    private func heat(_ n: String, _ v: Double?) -> some View { Dial(value: v.map { ($0 - 25) / 80 }, text: v.map { p.temp($0, digits: 0) } ?? "–", name: n, note: v.map { $0 >= 90 ? "Very hot" : $0 >= 75 ? "Warm" : $0 >= 55 ? "Normal" : "Cool" } ?? "No sensor", size: 104, tint: Theme.heat(v ?? 0)) }
}

struct CleanerPage: View {
    @ObservedObject var c = Cleaner.shared
    @ObservedObject var t = Tools.shared
    @Environment(\.hue) private var hue
    @State private var wait: DispatchWorkItem?
    @State private var open: Set<String> = []
    @State private var confirm = false
    /// One shade for each kind of file, in the bar and beside its name.
    private static let shades = [0x3f8ff2, 0x8f74f2, 0xf08a4b, 0x35b8a0, 0xe0567f, 0xe9b43c, 0x6b7a90].map { RGB(hex: $0).color }
    private func shade(_ i: Int) -> Color { Self.shades[i % Self.shades.count] }
    var body: some View {
        VStack(spacing: 0) {
            Scroll {
                Head(t: "Cleaner", d: "Remove files your Mac doesn't need")
                if let r = c.result { Panel {
                    HStack { Label(r, systemImage: "checkmark.circle.fill").font(.system(size: 13, weight: .semibold)); Spacer(); if c.moved { Button("Empty the Trash…") { ToolList.emptyTrash(); c.moved = false }.controlSize(.small) } }
                    if c.moved { Text("The space is free once the Trash is emptied. Until then you can put anything back.").font(.system(size: 12)).foregroundStyle(.secondary) }
                    if !c.problems.isEmpty { Text("In use or protected, so left in place: " + c.problems.prefix(6).joined(separator: ", ") + (c.problems.count > 6 ? " and \(c.problems.count - 6) more" : "")).font(.system(size: 12)).foregroundStyle(.secondary) }
                } }
                if c.categories.isEmpty { welcome } else {
                    let all = c.categories.reduce(0) { $0 + $1.total }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) { Text(bytes(all)).font(.system(size: 34, weight: .bold)).monospacedDigit(); Text("can go").font(.system(size: 14)).foregroundStyle(.secondary); Spacer(); Text("\(bytes(c.chosen)) selected").font(.system(size: 12.5)).foregroundStyle(.secondary).monospacedDigit() }
                        GeometryReader { g in HStack(spacing: 2) { ForEach(Array(c.categories.enumerated()), id: \.element.id) { i, k in if k.total > 0 { shade(i).opacity(k.chosen == 0 ? 0.3 : 1).frame(width: max(4, (g.size.width - CGFloat(c.categories.count) * 2) * CGFloat(k.total) / CGFloat(max(1, all)))).help(k.title) } } }.clipShape(Capsule()) }.frame(height: 14).accessibilityHidden(true)
                    }.padding(18).card(20)
                    ForEach(c.categories.indices, id: \.self) { i in category(i) }
                }
            }
            if !c.categories.isEmpty || c.working != nil {
                HStack(spacing: 10) {
                    if let w = c.working { ProgressView().controlSize(.small); Text(w).foregroundStyle(.secondary).lineLimit(1) }
                    Spacer()
                    if !c.categories.isEmpty { Button("Scan again") { c.scan() }; Button(c.chosen == 0 ? "Clean" : "Clean \(bytes(c.chosen))") { confirm = true }.buttonStyle(.borderedProminent).disabled(c.chosen == 0) }
                }.font(.system(size: 13)).disabled(c.working != nil).padding(.horizontal, 18).frame(height: 50).card(16).padding(.horizontal, 30).padding(.bottom, 14).frame(maxWidth: 860)
            }
        }
        .alert("Clean \(bytes(c.chosen))?", isPresented: $confirm) { Button("Clean", role: .destructive) { c.clean() }; Button("Cancel", role: .cancel) {} } message: { Text(CleanCategory.promise) }
    }
    private var welcome: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles").font(.system(size: 34, weight: .medium)).foregroundStyle(.white).frame(width: 78, height: 78).background(hue.fill, in: RoundedRectangle(cornerRadius: 23, style: .continuous)).shadow(color: hue.glow.opacity(0.35), radius: 16, y: 7)
            Text("Look first, then choose").font(.system(size: 19, weight: .bold))
            Text("Onset lists every cache, log, installer and leftover it finds. Nothing goes until you've seen it and said yes.").font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
            Button { c.scan() } label: { Text("Scan this Mac").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 20).frame(height: 34).background(hue.fill, in: Capsule()) }.buttonStyle(Press()).disabled(c.working != nil)
        }.padding(.vertical, 40).padding(.horizontal, 24).frame(maxWidth: .infinity).card(20)
    }
    /// Looks again once the number stops changing.
    private func later() { wait?.cancel(); let w = DispatchWorkItem { c.scan() }; wait = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: w) }
    private func sortChats() { DispatchQueue.global(qos: .userInitiated).async { let n = ChatFiles.sort(in: FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]); DispatchQueue.main.async { Banner.shared.show(n == 0 ? "Nothing to sort" : "Sorted \(n) file\(n == 1 ? "" : "s") into From chats", symbol: "folder"); c.scan() } } }
    @ViewBuilder private func category(_ i: Int) -> some View {
        let k = c.categories[i], isOpen = open.contains(k.id), all = !k.items.isEmpty && k.items.allSatisfy(\.on)
        Panel(pad: 14) {
            HStack(spacing: 12) {
                Toggle("Select \(k.title)", isOn: Binding(get: { all }, set: { v in for j in c.categories[i].items.indices { c.categories[i].items[j].on = v } })).labelsHidden().toggleStyle(.checkbox).disabled(k.items.isEmpty)
                Image(systemName: k.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).frame(width: 30, height: 30).background(shade(i), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 1) { Text(k.title).font(.system(size: 13, weight: .semibold)); Text(k.blurb).font(.system(size: 11.5)).foregroundStyle(.secondary) }
                Spacer()
                if k.blocked { Button("Allow access") { openPrivacy("Privacy_AllFiles") }.controlSize(.small).help("Turn on Onset under Full Disk Access") }
                else { Text(k.items.isEmpty ? "Nothing here" : k.chosen == k.total || k.chosen == 0 ? bytes(k.total) : "\(bytes(k.chosen)) of \(bytes(k.total))").monospacedDigit().foregroundStyle(.secondary) }
                if !k.items.isEmpty { Button { withAnimation(.easeOut(duration: 0.18)) { if isOpen { open.remove(k.id) } else { open.insert(k.id) } } } label: { Image(systemName: "chevron.right").rotationEffect(.degrees(isOpen ? 90 : 0)).frame(width: 24, height: 24).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(isOpen ? "Hide files" : "Show files") }
            }.font(.system(size: 12.5))
            if isOpen, k.id == "chats" { HStack { Text("Older than").font(.system(size: 12)); Stepper("\(t.tools.chatDays) days", value: $t.tools.chatDays, in: 1...365, step: 1).font(.system(size: 12)); Spacer(); Button("Sort them into folders") { sortChats() }.help("Makes a folder for each app inside Downloads") }.controlSize(.small).padding(.leading, 26).onChange(of: t.tools.chatDays) { _, _ in later() } }
            if isOpen { VStack(spacing: 6) { ForEach(Array(k.items.prefix(200).enumerated()), id: \.element.id) { j, x in
                HStack(spacing: 8) {
                    Toggle(x.name, isOn: Binding(get: { c.categories.indices.contains(i) && c.categories[i].items.indices.contains(j) && c.categories[i].items[j].on }, set: { c.categories[i].items[j].on = $0 })).labelsHidden().toggleStyle(.checkbox)
                    Text(x.name).lineLimit(1).truncationMode(.middle).help(x.url.path); if let n = x.note { Text(n).font(.system(size: 11)).foregroundStyle(Theme.ember) }
                    Spacer(); Text(bytes(x.size)).foregroundStyle(.secondary).monospacedDigit()
                    Button { NSWorkspace.shared.activateFileViewerSelecting([x.url]) } label: { Image(systemName: "magnifyingglass") }.buttonStyle(.plain).foregroundStyle(.secondary).help("Show in Finder")
                }.font(.system(size: 12))
            }; if k.items.count > 200 { Text("And \(k.items.count - 200) more").font(.system(size: 11.5)).foregroundStyle(.secondary) } }.padding(.leading, 26) }
        }
    }
}

import AppKit
import PDFKit
import SwiftUI

/// The ring of choices that opens around the pointer while files are dragged with a key held down.
final class Wheel: ObservableObject {
    static let shared = Wheel()
    enum Mode { case convert, tools, actions
        var title: String { switch self { case .convert: return "Convert"; case .tools: return "Tools"; case .actions: return "Actions" } }
        /// Shift converts, Command opens tools, Control opens file actions. Option and Shift together also open tools.
        static func from(_ f: NSEvent.ModifierFlags) -> Mode? {
            let k = f.intersection([.shift, .command, .control, .option])
            return k == .shift ? .convert : k == .command || k == [.option, .shift] ? .tools : k == .control ? .actions : nil
        }
    }
    struct Choice: Identifiable { let id: String, title: String, symbol: String, run: ([URL]) -> Void }
    @Published private(set) var mode = Mode.convert
    @Published private(set) var choices: [Choice] = []
    @Published fileprivate(set) var hover: Int?
    private(set) var files: [URL] = []
    private(set) var panel: NSPanel?
    /// The window is larger than the drawing, so a pointer that strays a little past the edge still counts.
    static let size: CGFloat = 340, inner: CGFloat = 58, outer: CGFloat = 158, reach: CGFloat = 400
    /// Replaced only by the live check, so it needs no real drag.
    static var pointer: () -> NSPoint = { NSEvent.mouseLocation }, board: () -> NSPasteboard = { NSPasteboard(name: .drag) }
    /// Set when the wheel was left behind or had nothing to offer. It stays away until the key changes or another drag starts.
    private var refused: Mode?
    var visible: Bool { panel != nil }

    static func choices(_ m: Mode, _ files: [URL]) -> [Choice] {
        var c: [Choice]
        switch m {
        case .convert: c = Engine.formats(for: files).map { f in Choice(id: f.id, title: f.title, symbol: f.symbol) { Jobs.shared.convert($0, to: f) } }
        case .tools: c = Tool.for(files).map { t in Choice(id: t.id, title: t.title, symbol: t.symbol) { Studio.shared.open(t, $0) } }
        case .actions: c = FileAction.allCases.map { a in Choice(id: a.rawValue, title: a.title, symbol: a.symbol) { Jobs.shared.act(a, $0) } }
        }
        if c.count > 10 { c = Array(c.prefix(9)) + [Choice(id: "more", title: "More", symbol: "ellipsis") { ConvertDesk.shared.take($0); MainWindow.shared.show(.convert) }] }
        return c
    }
    /// Called for every movement of a file drag in any app.
    func dragged(_ flags: NSEvent.ModifierFlags) {
        guard Prefs.shared.convert.wheel, !Activities.shared.locked else { return }
        guard let m = Mode.from(flags) else { if flags.intersection([.shift, .command, .control, .option]).isEmpty { reset() }; return }
        if let w = panel {
            if m != mode { set(m) }
            let p = Self.pointer(); if choices.isEmpty || Self.left(CGPoint(x: p.x - w.frame.midX, y: p.y - w.frame.midY)) { hide(); refused = m }
            return
        }
        if refused == m { return }; refused = nil
        if let b = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, Prefs.shared.convert.excluded.contains(b) { return }
        files = Self.read(Self.board()); guard !files.isEmpty else { refused = m; return }
        set(m); guard !choices.isEmpty else { refused = m; return }
        show(Self.pointer())
    }
    /// Far enough from the middle to mean the drag is going somewhere else.
    static func left(_ p: CGPoint) -> Bool { hypot(p.x, p.y) > outer + 120 }
    /// Ready for the next drag, or for the key to be pressed again.
    func reset() { refused = nil; hide() }
    static func read(_ b: NSPasteboard) -> [URL] { (b.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []).filter { !$0.hasDirectoryPath || $0.pathExtension == "rtfd" } }
    func set(_ m: Mode, files f: [URL]? = nil) { if let f { files = f }; mode = m; hover = nil; choices = Self.choices(m, files) }
    private func show(_ p: NSPoint) {
        let s = Self.size, big = Self.reach, a = NSScreen.screens.first { $0.frame.contains(p) }?.frame ?? .zero
        let x = min(max(p.x - s / 2, a.minX), a.maxX - s), y = min(max(p.y - s / 2, a.minY), a.maxY - s)
        let w = NSPanel(contentRect: NSRect(x: x - (big - s) / 2, y: y - (big - s) / 2, width: big, height: big), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.level = .popUpMenu; w.isReleasedWhenClosed = false; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        // Said outright, or macOS lets drags fall through every see-through gap and the wheel would lose the file there.
        w.ignoresMouseEvents = false
        let t = DropRing(frame: NSRect(x: 0, y: 0, width: big, height: big)), h = NSHostingView(rootView: WheelView()); h.frame = t.bounds.insetBy(dx: (big - s) / 2, dy: (big - s) / 2); t.addSubview(h)
        w.contentView = t; w.orderFrontRegardless(); panel = w
    }
    func hide() { panel?.orderOut(nil); panel = nil; hover = nil }
    /// Which slice a point belongs to, measured from the middle with y pointing up. The middle cancels.
    static func slice(_ p: CGPoint, count: Int) -> Int? {
        guard count > 0 else { return nil }
        let d = hypot(p.x, p.y); guard d > inner, d < outer + 40 else { return nil }
        let step = 2 * Double.pi / Double(count); var a = atan2(Double(p.x), Double(p.y)); if a < 0 { a += 2 * .pi }
        return Int((a + step / 2) / step) % count
    }
    fileprivate func point(_ p: NSPoint) { let h = Self.slice(CGPoint(x: p.x - Self.reach / 2, y: p.y - Self.reach / 2), count: choices.count); if h != hover { hover = h } }
    /// The pointer went off the window. The wheel stays where it is, so coming back picks up where it was.
    fileprivate func away() { if hover != nil { hover = nil } }
    fileprivate func drop(_ f: [URL]) -> Bool {
        defer { hide() }
        guard let h = hover, choices.indices.contains(h), !f.isEmpty else { return false }
        let c = choices[h]; DispatchQueue.main.async { c.run(f) }; return true
    }
}
/// Accepts the drop. It sits above the drawing so SwiftUI never sees the drag.
private final class DropRing: NSView {
    override init(frame: NSRect) { super.init(frame: frame); registerForDraggedTypes([.fileURL]) }
    required init?(coder: NSCoder) { nil }
    /// Held keys narrow what the source allows, so answer with something it still accepts.
    private func op(_ i: NSDraggingInfo) -> NSDragOperation { [.copy, .generic, .link, .move].first { i.draggingSourceOperationMask.contains($0) } ?? [] }
    override func draggingEntered(_ i: NSDraggingInfo) -> NSDragOperation { draggingUpdated(i) }
    override func draggingUpdated(_ i: NSDraggingInfo) -> NSDragOperation { Wheel.shared.point(convert(i.draggingLocation, from: nil)); return Wheel.shared.hover == nil ? [] : op(i) }
    override func draggingExited(_ i: NSDraggingInfo?) { Wheel.shared.away() }
    override func draggingEnded(_ i: NSDraggingInfo) { Wheel.shared.hide() }
    override func prepareForDragOperation(_ i: NSDraggingInfo) -> Bool { Wheel.shared.hover != nil }
    override func performDragOperation(_ i: NSDraggingInfo) -> Bool { Wheel.shared.drop(Wheel.read(i.draggingPasteboard)) }
}
struct Slice: Shape {
    let from: Double, to: Double
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), gap = 0.018
        var p = Path(); p.addArc(center: c, radius: Wheel.outer, startAngle: .radians(from + gap), endAngle: .radians(to - gap), clockwise: false)
        p.addArc(center: c, radius: Wheel.inner, startAngle: .radians(to - gap * 2.4), endAngle: .radians(from + gap * 2.4), clockwise: true); p.closeSubpath(); return p
    }
}
struct WheelView: View {
    @ObservedObject var w = Wheel.shared
    @State private var shown = false
    private let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    var body: some View {
        let n = max(1, w.choices.count), step = 2 * Double.pi / Double(n)
        ZStack {
            ForEach(Array(w.choices.enumerated()), id: \.element.id) { i, c in
                let mid = Double(i) * step - .pi / 2, on = w.hover == i, s = Slice(from: mid - step / 2, to: mid + step / 2)
                ZStack {
                    s.fill(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color(white: 0.09).opacity(0.94))); s.stroke(.white.opacity(on ? 0.5 : 0.12), lineWidth: 1)
                    VStack(spacing: 4) { Image(systemName: c.symbol).font(.system(size: 17)); Text(c.title).font(.system(size: 11, weight: .semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).frame(width: 74) }
                        .foregroundStyle(on ? .black : .white).offset(x: cos(mid) * 109, y: sin(mid) * 109)
                }.scaleEffect(on && !still ? 1.045 : 1)
            }
            Circle().fill(Color(white: 0.05).opacity(0.95)).frame(width: 104, height: 104)
            VStack(spacing: 2) {
                Text(w.hover.flatMap { w.choices.indices.contains($0) ? w.choices[$0].title : nil } ?? w.mode.title).font(.system(size: 12.5, weight: .bold)).multilineTextAlignment(.center)
                Text(w.hover == nil ? "Middle cancels" : w.files.count == 1 ? "1 file" : "\(w.files.count) files").font(.system(size: 10)).foregroundStyle(Theme.dim)
            }.foregroundStyle(.white).frame(width: 92)
        }
        .frame(width: Wheel.size, height: Wheel.size).scaleEffect(shown || still ? 1 : 0.7).opacity(shown || still ? 1 : 0)
        .animation(still ? nil : .spring(response: 0.24, dampingFraction: 0.75), value: w.hover)
        .onAppear { withAnimation(still ? nil : .spring(response: 0.3, dampingFraction: 0.7)) { shown = true } }
    }
}

// MARK: Tool windows

/// Opens the small window a tool needs before it can run, or runs it at once.
final class Studio: NSObject, NSWindowDelegate {
    static let shared = Studio()
    private var windows: [NSWindow] = []
    func open(_ t: Tool, _ files: [URL]) {
        guard let u = files.first else { return }
        switch t.id {
        case "edit": show(ImageEditor(url: u, close: closer()), NSSize(width: 760, height: 580), "Crop and redact")
        case "organize": show(PageOrganizer(url: u, close: closer()), NSSize(width: 760, height: 560), "Organize pages")
        default: if t.fields.isEmpty { Jobs.shared.use(t, files) } else { show(ToolForm(tool: t, files: files, close: closer()), NSSize(width: 380, height: 210), t.title) }
        }
    }
    private func closer() -> () -> Void { { [weak self] in self?.windows.first { $0.isKeyWindow }?.close() } }
    private func show<V: View>(_ v: V, _ s: NSSize, _ title: String) {
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: s), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.title = title; w.isReleasedWhenClosed = false; w.delegate = self; w.contentView = NSHostingView(rootView: v); w.center(); w.level = .floating
        windows.append(w); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ n: Notification) { windows.removeAll { $0 === n.object as? NSWindow } }
}
struct ToolForm: View {
    let tool: Tool, files: [URL], close: () -> Void
    @State private var o = ToolOptions()
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(files.count == 1 ? files[0].lastPathComponent : "\(files.count) files").font(.system(size: 12.5)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            ForEach(tool.fields, id: \.self) { f in row(f) }
            Spacer(minLength: 0)
            HStack { Spacer(); Button("Cancel", action: close).keyboardShortcut(.cancelAction); Button(tool.title) { Jobs.shared.use(tool, files, o); close() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent) }
        }.padding(20).tint(Theme.accentDeep)
    }
    @ViewBuilder private func row(_ f: Tool.Field) -> some View {
        switch f {
        case .seconds: number(tool.fields.contains(.end) ? "Start" : "At", $o.seconds, "seconds")
        case .end: number("End", $o.end, "seconds")
        case .pixels: number("Longest side", $o.pixels, "pixels")
        case .speed: HStack { Text("Speed").frame(width: 90, alignment: .leading); Slider(value: $o.speed, in: 0.25...4, step: 0.25); Text(String(format: "%.2fx", o.speed)).monospacedDigit().frame(width: 46, alignment: .trailing) }
        case .degrees: HStack { Text("Turn").frame(width: 90, alignment: .leading); Picker("Turn", selection: $o.degrees) { Text("Right").tag(90.0); Text("Left").tag(270.0); Text("Half").tag(180.0) }.pickerStyle(.segmented).labelsHidden() }
        case .pages: HStack { Text("Pages").frame(width: 90, alignment: .leading); TextField("1-3, 6", text: $o.pages).textFieldStyle(.roundedBorder) }
        case .crop: HStack { Text("Size").frame(width: 90, alignment: .leading); TextField("1280x720", text: $o.crop).textFieldStyle(.roundedBorder) }
        }
    }
    private func number(_ t: String, _ b: Binding<Double>, _ unit: String) -> some View { HStack { Text(t).frame(width: 90, alignment: .leading); TextField(t, value: b, format: .number).textFieldStyle(.roundedBorder).frame(width: 90); Text(unit).foregroundStyle(.secondary) } }
}
struct ImageEditor: View {
    let url: URL, close: () -> Void
    @State private var image: CGImage? = nil
    @State private var error: String? = nil
    @State private var crop: CGRect? = nil
    @State private var redact: [CGRect] = []
    @State private var live: CGRect? = nil
    @State private var redacting = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Mode", selection: $redacting) { Text("Crop").tag(false); Text("Redact").tag(true) }.pickerStyle(.segmented).labelsHidden().frame(width: 170)
                Button { if let i = image { image = Engine().rotated(i, 90); crop = nil; redact = [] } } label: { Image(systemName: "rotate.right") }.help("Rotate right")
                Button("Undo") { if redacting, !redact.isEmpty { redact.removeLast() } else { crop = nil } }.disabled(crop == nil && redact.isEmpty)
                Spacer(); Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Save a copy") { guard let i = image else { return }; let c = crop, r = redact, u = url; Jobs.shared.start("Edit image", [(u.lastPathComponent, { [try $0.save($0.edited(i, crop: c, redact: r), like: u, " edited")] })]); close() }.buttonStyle(.borderedProminent).disabled(image == nil).keyboardShortcut(.defaultAction)
            }.padding(14)
            Divider()
            GeometryReader { g in
                if let i = image {
                    let k = min((g.size.width - 32) / CGFloat(i.width), (g.size.height - 32) / CGFloat(i.height)), w = CGFloat(i.width) * k, h = CGFloat(i.height) * k
                    ZStack(alignment: .topLeading) {
                        Image(decorative: i, scale: 1).resizable()
                        ForEach(redact.indices, id: \.self) { n in area(redact[n], w, h).background(Color.black) }
                        if let c = crop { Path { p in p.addRect(CGRect(x: 0, y: 0, width: w, height: h)); p.addRect(CGRect(x: c.minX * w, y: c.minY * h, width: c.width * w, height: c.height * h)) }.fill(.black.opacity(0.55), style: FillStyle(eoFill: true)); area(c, w, h).border(.white, width: 1.5) }
                        if let l = live { area(l, w, h).background(redacting ? Color.black.opacity(0.7) : Color.clear).border(Theme.accent, width: 1.5) }
                    }.frame(width: w, height: h).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 2).onChanged { live = Self.rect($0.startLocation, $0.location, w, h) }.onEnded { _ in if let l = live, l.width > 0.01, l.height > 0.01 { if redacting { redact.append(l) } else { crop = l } }; live = nil })
                        .position(x: g.size.width / 2, y: g.size.height / 2)
                } else { Text(error ?? "Opening").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity) }
            }.background(Color.black.opacity(0.25))
            Text(redacting ? "Drag over anything you want covered. Covered parts are gone from the saved copy." : "Drag to choose the part to keep.").font(.system(size: 12)).foregroundStyle(.secondary).padding(10)
        }.tint(Theme.accentDeep).onAppear { do { image = try Engine().load(url).0 } catch let e { error = e.localizedDescription } }
    }
    private func area(_ r: CGRect, _ w: CGFloat, _ h: CGFloat) -> some View { Color.clear.frame(width: r.width * w, height: r.height * h).offset(x: r.minX * w, y: r.minY * h) }
    static func rect(_ a: CGPoint, _ b: CGPoint, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        func c(_ v: CGFloat) -> CGFloat { min(1, max(0, v)) }
        let x0 = c(min(a.x, b.x) / w), x1 = c(max(a.x, b.x) / w), y0 = c(min(a.y, b.y) / h), y1 = c(max(a.y, b.y) / h); return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }
}

struct PageOrganizer: View {
    struct Sheet: Identifiable, Equatable { let id = UUID(), page: Int; var turn = 0 }
    let url: URL, close: () -> Void
    @State private var sheets: [Sheet] = []
    @State private var file: PDFDocument? = nil
    @State private var error: String? = nil
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                if let e = error { Text(e).foregroundStyle(.secondary).padding(40) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 16)], spacing: 18) { ForEach(Array(sheets.enumerated()), id: \.element.id) { i, s in cell(i, s) } }.padding(20)
            }
            Divider()
            HStack { Text("\(sheets.count) pages").foregroundStyle(.secondary); Spacer(); Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Save a copy") { let u = url, l = sheets.map { (page: $0.page, turn: $0.turn) }; Jobs.shared.start("Organize pages", [(u.lastPathComponent, { [try $0.assemble(u, l)] })]); close() }.buttonStyle(.borderedProminent).disabled(sheets.isEmpty).keyboardShortcut(.defaultAction) }.padding(14)
        }.tint(Theme.accentDeep).onAppear {
            guard let d = PDFDocument(url: url), !d.isLocked else { error = "The PDF could not be opened."; return }
            file = d; sheets = (0..<d.pageCount).map { Sheet(page: $0) }
        }
    }
    private func cell(_ i: Int, _ s: Sheet) -> some View {
        VStack(spacing: 7) {
                        PageThumb(page: file?.page(at: s.page)).rotationEffect(.degrees(Double(s.turn))).frame(width: 110, height: 130).shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                        Text("Page \(s.page + 1)").font(.system(size: 11)).foregroundStyle(.secondary)
                        HStack(spacing: 9) {
                            b("arrow.left", "Move earlier") { if i > 0 { sheets.swapAt(i, i - 1) } }.disabled(i == 0)
                            b("rotate.right", "Rotate") { sheets[i].turn = (sheets[i].turn + 90) % 360 }
                            b("plus.square.on.square", "Duplicate") { sheets.insert(Sheet(page: s.page, turn: s.turn), at: i + 1) }
                            b("trash", "Remove") { sheets.remove(at: i) }.disabled(sheets.count == 1)
                            b("arrow.right", "Move later") { if i < sheets.count - 1 { sheets.swapAt(i, i + 1) } }.disabled(i == sheets.count - 1)
                        }
                    }
    }
    private func b(_ s: String, _ t: String, _ a: @escaping () -> Void) -> some View { Button { withAnimation(.easeOut(duration: 0.15), a) } label: { Image(systemName: s).font(.system(size: 11)) }.buttonStyle(.plain).help(t).accessibilityLabel(t) }
}

/// Draws a page only once it scrolls into view, so long documents open at once.
private struct PageThumb: View {
    let page: PDFPage?; @State private var image: NSImage?
    var body: some View { ZStack { if let image { Image(nsImage: image).resizable().aspectRatio(contentMode: .fit) } else { Color.white.opacity(0.08) } }.onAppear { if image == nil { image = page?.thumbnail(of: NSSize(width: 220, height: 260), for: .cropBox) } } }
}

// MARK: Pages

/// Files waiting for a choice on the Convert page and tab.
final class ConvertDesk: ObservableObject {
    static let shared = ConvertDesk()
    @Published var files: [URL] = []
    var formats: [Format] { Engine.formats(for: files) }
    var tools: [Tool] { Tool.for(files) }
    func take(_ f: [URL]) { files = f.filter { !$0.hasDirectoryPath } }
    func choose() {
        let p = NSOpenPanel(); p.allowsMultipleSelection = true; p.canChooseDirectories = false; p.message = "Choose files to convert or edit"
        NSApp.activate(ignoringOtherApps: true); if p.runModal() == .OK { take(p.urls) }
    }
    func drop(_ p: [NSItemProvider]) -> Bool {
        let g = DispatchGroup(), lock = NSLock(); var got: [(Int, URL)] = []
        for (i, x) in p.enumerated() where x.canLoadObject(ofClass: URL.self) { g.enter(); _ = x.loadObject(ofClass: URL.self) { u, _ in if let u, u.isFileURL { lock.lock(); got.append((i, u)); lock.unlock() }; g.leave() } }
        g.notify(queue: .main) { if !got.isEmpty { self.take(got.sorted { $0.0 < $1.0 }.map(\.1)) } }; return true
    }
}
struct ConvertTab: View {
    @ObservedObject var d = ConvertDesk.shared
    @ObservedObject var j = Jobs.shared
    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text(d.files.isEmpty ? "Convert" : d.files.count == 1 ? d.files[0].lastPathComponent : "\(d.files.count) files").font(.system(size: 12, weight: .semibold)).lineLimit(1).truncationMode(.middle); Spacer()
                    Button(d.files.isEmpty ? "Choose files" : "Clear") { if d.files.isEmpty { d.choose() } else { d.files = [] } }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Theme.accent) }
                if d.files.isEmpty {
                    VStack(spacing: 4) { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 18)).foregroundStyle(Theme.accent); Text("Drop images, documents, sound or video").font(.system(size: 11.5)).foregroundStyle(Theme.dim); Text("Or hold Shift while dragging files anywhere").font(.system(size: 10.5)).foregroundStyle(Theme.dim) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                } else if d.formats.isEmpty && d.tools.isEmpty { Text("These files can't be converted together.").font(.system(size: 12)).foregroundStyle(Theme.dim) }
                else { ScrollView(showsIndicators: false) { LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
                    ForEach(d.formats) { f in chip(f.title, f.symbol, true) { Jobs.shared.convert(d.files, to: f); d.files = [] } }
                    ForEach(d.tools) { t in chip(t.title, t.symbol, false) { Studio.shared.open(t, d.files); d.files = [] } }
                } } }
            }.frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text("Recent").font(.system(size: 12, weight: .semibold)); Spacer(); if j.list.contains(where: { $0.state != .running }) { Button("Clear") { j.clear() }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Theme.accent) } }
                if j.list.isEmpty { Text("Finished files show up here.").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }
                ScrollView(showsIndicators: false) { VStack(spacing: 5) { ForEach(j.list) { JobRow(j: $0, dark: true) } } }
            }.frame(width: 230)
        }
    }
    private func chip(_ t: String, _ s: String, _ main: Bool, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { HStack(spacing: 5) { Image(systemName: s).font(.system(size: 10)); Text(t).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75) }.foregroundStyle(main ? .black : .white).padding(.horizontal, 7).frame(maxWidth: .infinity).frame(height: 26).background(main ? Theme.accent : Theme.faint, in: RoundedRectangle(cornerRadius: 8, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain).help(t)
    }
}
struct JobRow: View {
    let j: Jobs.Job; var dark = false
    var body: some View {
        HStack(spacing: 8) {
            Group { switch j.state {
            case .running: ProgressView(value: j.progress).progressViewStyle(.circular).controlSize(.small)
            case .done: Image(systemName: j.problems.isEmpty ? "checkmark.circle.fill" : "exclamationmark.circle.fill").foregroundStyle(j.problems.isEmpty ? Theme.accent : Theme.ember)
            case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.flare)
            case .cancelled: Image(systemName: "minus.circle").foregroundStyle(.secondary) } }.frame(width: 18)
            VStack(alignment: .leading, spacing: 0) { Text(j.outputs.count == 1 && j.state == .done ? j.outputs[0].lastPathComponent : j.title).font(.system(size: 11.5, weight: .medium)).truncationMode(.middle); Text(detail).font(.system(size: 10.5)).foregroundStyle(dark ? Theme.dim : .secondary) }.lineLimit(1).help(j.problems.joined(separator: "\n"))
            Spacer(minLength: 0)
            if j.state == .running { icon("xmark", "Stop") { Jobs.shared.cancel(j) } }
            else if !j.outputs.isEmpty { icon("arrow.up.forward.square", "Open") { NSWorkspace.shared.open(j.outputs[0]) }; icon("folder", "Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(j.outputs) } }
        }.frame(height: 28)
    }
    private var detail: String {
        switch j.state { case .running: return j.total > 1 ? "\(j.finished) of \(j.total), \(j.current)" : j.current; case .cancelled: return "Stopped"
        case .failed: return j.problems.first ?? "Not converted"; case .done: return j.problems.isEmpty ? (j.outputs.count == 1 ? j.title : "\(j.outputs.count) files") : "\(j.problems.count) not converted" }
    }
    private func icon(_ s: String, _ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Image(systemName: s).font(.system(size: 11)).frame(width: 18, height: 18).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(dark ? Theme.dim : .secondary).help(t).accessibilityLabel(t) }
}
struct ConvertPage: View {
    @ObservedObject var d = ConvertDesk.shared
    @ObservedObject var j = Jobs.shared
    @ObservedObject var p = Prefs.shared
    @State private var over = false
    var body: some View {
        Scroll {
            Head(t: "Convert", d: "Change files into other formats, or edit them, without leaving this Mac")
            VStack(spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 24)).foregroundStyle(Theme.accentDeep)
                Text(d.files.isEmpty ? "Drop files here" : d.files.count == 1 ? d.files[0].lastPathComponent : "\(d.files.count) files ready").font(.system(size: 14, weight: .semibold))
                HStack { Button(d.files.isEmpty ? "Choose files" : "Choose others") { d.choose() }; if !d.files.isEmpty { Button("Clear") { d.files = [] } } }
            }.frame(maxWidth: .infinity).padding(22).background(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(over ? Theme.accentDeep : .secondary.opacity(0.35), style: StrokeStyle(lineWidth: over ? 2 : 1, dash: [6, 5]))).contentShape(Rectangle())
                .onDrop(of: [.fileURL], isTargeted: $over) { d.drop($0) }
            if !d.files.isEmpty {
                if d.formats.isEmpty && d.tools.isEmpty { Text("These files can't be converted together. Try one kind at a time.").foregroundStyle(.secondary) }
                if !d.formats.isEmpty { Panel { Text("Convert to").font(.headline); grid(d.formats.map { f in (f.id, f.title, f.symbol, { Jobs.shared.convert(d.files, to: f) }) }) } }
                if !d.tools.isEmpty { Panel { Text("Tools").font(.headline); grid(d.tools.map { t in (t.id, t.title, t.symbol, { Studio.shared.open(t, d.files) }) }) } }
                Panel { Text("File actions").font(.headline); grid(FileAction.allCases.map { a in (a.id, a.title, a.symbol, { Jobs.shared.act(a, d.files) }) }) }
            }
            if !j.list.isEmpty { Panel { HStack { Text("Recent").font(.headline); Spacer(); Button("Clear") { j.clear() }.controlSize(.small) }; ForEach(j.list) { JobRow(j: $0) } } }
            Panel {
                Text("Saving").font(.headline)
                HStack { Text("Save files").font(.system(size: 13)); Spacer(); Picker("Save files", selection: $p.convert.place) { ForEach(ConvertPrefs.Place.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 190) }
                if p.convert.place == .chosen { HStack { Text(p.convert.folder.isEmpty ? "No folder chosen" : p.convert.folder).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle); Spacer(); Button("Choose folder") { let o = NSOpenPanel(); o.canChooseDirectories = true; o.canChooseFiles = false; if o.runModal() == .OK, let u = o.url { p.convert.folder = u.path } }.controlSize(.small) } }
                HStack { label("File name", "Use {name}, {date} and {format}"); Spacer(); TextField("{name}", text: $p.convert.naming).textFieldStyle(.roundedBorder).frame(width: 190) }
                slide("Quality", $p.convert.quality, 0.3...1, "\(Int(p.convert.quality * 100))%")
                HStack { Text("Largest image side").font(.system(size: 13)); Spacer(); Picker("Largest image side", selection: $p.convert.maxSize) { Text("Keep size").tag(0.0); ForEach([1024.0, 1920, 2560, 3840], id: \.self) { Text("\(Int($0)) px").tag($0) } }.labelsHidden().frame(width: 190) }
                HStack { Text("PDF page images").font(.system(size: 13)); Spacer(); Picker("PDF page images", selection: $p.convert.dpi) { Text("Screen").tag(96.0); Text("Sharp").tag(144.0); Text("Print").tag(300.0) }.labelsHidden().frame(width: 190) }
                Toggle(isOn: $p.convert.keepMetadata) { label("Keep photo details", "Camera, date and location stay in converted photos") }
                Toggle(isOn: $p.convert.hevc) { label("Save video as HEVC", "Smaller files that need a recent device") }
                Toggle("Show finished files in Finder", isOn: $p.convert.reveal); Toggle("Keep finished files on the shelf", isOn: $p.convert.addToShelf)
            }.toggleStyle(Trailing())
            Panel {
                Text("Drag wheel").font(.headline)
                Toggle(isOn: $p.convert.wheel) { label("Open a wheel while dragging files", "Hold Shift to convert, Command for tools, or Control for file actions") }
                if !p.convert.excluded.isEmpty { ForEach(p.convert.excluded, id: \.self) { b in HStack { AppIcon(bundle: b, size: 18); Text(CleanEngine.label(b)).font(.system(size: 12.5)); Spacer(); Button("Allow again") { p.convert.excluded.removeAll { $0 == b } }.controlSize(.small) } } }
                Button("Turn off in an app") { let o = NSOpenPanel(); o.allowedContentTypes = [.application]; o.directoryURL = URL(fileURLWithPath: "/Applications"); if o.runModal() == .OK, let u = o.url, let b = Bundle(url: u)?.bundleIdentifier, !p.convert.excluded.contains(b) { p.convert.excluded.append(b) } }.controlSize(.small)
                Text(Engine.ffmpeg == nil ? "MP3, Ogg, WebM, MKV and WebP need FFmpeg, which isn't installed. Everything else works without it." : "FFmpeg found, so MP3, Ogg, WebM, MKV and WebP are available.").font(.system(size: 11.5)).foregroundStyle(.secondary)
            }.toggleStyle(Trailing())
        }
    }
    private func grid(_ l: [(String, String, String, () -> Void)]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 8)], spacing: 8) { ForEach(l, id: \.0) { x in
            Button(action: x.3) { HStack(spacing: 7) { Image(systemName: x.2).foregroundStyle(Theme.accentDeep).frame(width: 18); Text(x.1).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 0) }.padding(.horizontal, 10).frame(height: 34).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain).help(x.1)
        } }
    }
}
func slide(_ t: String, _ b: Binding<Double>, _ r: ClosedRange<Double>, _ shown: String) -> some View {
    HStack { Text(t).font(.system(size: 13)); Spacer(minLength: 20); Slider(value: b, in: r).frame(width: 190).accessibilityLabel(t); Text(shown).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing) }
}

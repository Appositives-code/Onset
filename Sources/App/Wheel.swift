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
    /// For pictures only: shows a choice as if the pointer were on it.
    func preview(_ i: Int?) { hover = i }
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
        default: if t.fields.isEmpty { Jobs.shared.use(t, files) } else { show(ToolForm(tool: t, files: files, close: closer()), NSSize(width: 480, height: t.fields.contains(.seconds) ? 270 : 230), t.title) }
        }
    }
    private func closer() -> () -> Void { { [weak self] in self?.windows.first { $0.isKeyWindow }?.close() } }
    private func show<V: View>(_ v: V, _ s: NSSize, _ title: String) {
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: s), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.title = title; w.titlebarAppearsTransparent = true; w.styleMask.insert(.fullSizeContentView); w.titleVisibility = .hidden; w.isReleasedWhenClosed = false; w.delegate = self; w.contentView = NSHostingView(rootView: v); w.center(); w.level = .floating
        windows.append(w); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ n: Notification) { windows.removeAll { $0 === n.object as? NSWindow } }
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
                Choices($redacting, [(false, "Crop", "crop"), (true, "Redact", "eye.slash")]).frame(width: 210).environment(\.hue, .tools)
                Button { if let i = image { image = Engine().rotated(i, 90); crop = nil; redact = [] } } label: { Image(systemName: "rotate.right") }.help("Rotate right")
                Button("Undo") { if redacting, !redact.isEmpty { redact.removeLast() } else { crop = nil } }.disabled(crop == nil && redact.isEmpty)
                Spacer(); Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Save a copy") { guard let i = image else { return }; let c = crop, r = redact, u = url; Jobs.shared.start("Edit image", [(u.lastPathComponent, { [try $0.save($0.edited(i, crop: c, redact: r), like: u, " edited")] })]); close() }.buttonStyle(.borderedProminent).disabled(image == nil).keyboardShortcut(.defaultAction)
            }.padding(12).padding(.leading, 70)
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
    struct Sheet: Identifiable, Equatable { let id = UUID(); let page: Int; var turn = 0 }
    let url: URL, close: () -> Void
    @State private var sheets: [Sheet] = []
    @State private var file: PDFDocument? = nil
    @State private var error: String? = nil
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                if let e = error { Text(e).foregroundStyle(.secondary).padding(40) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 16)], spacing: 18) { ForEach(Array(sheets.enumerated()), id: \.element.id) { i, s in cell(i, s) } }.padding(20).padding(.top, 24)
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
func slide(_ t: String, _ b: Binding<Double>, _ r: ClosedRange<Double>, _ shown: String) -> some View {
    HStack { Text(t).font(.system(size: 13)); Spacer(minLength: 20); Slider(value: b, in: r).frame(width: 190).accessibilityLabel(t); Text(shown).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing) }
}

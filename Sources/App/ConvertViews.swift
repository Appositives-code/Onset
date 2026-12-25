import AppKit
import AVFoundation
import QuickLookThumbnailing
import SwiftUI

// MARK: Shared pieces

/// A small picture of a file, the way Finder would show it. Falls back to its icon.
struct FileThumb: View {
    let url: URL; var size: CGFloat = 96, corner: CGFloat = 10
    @State private var picture: NSImage?
    var body: some View {
        ZStack {
            if let p = picture { Image(nsImage: p).resizable().aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous)).shadow(color: .black.opacity(0.28), radius: 6, y: 3) }
            else { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().aspectRatio(contentMode: .fit) }
        }.frame(width: size, height: size).accessibilityHidden(true)
            .task(id: url) {
                picture = nil; let q = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: size, height: size), scale: 2, representationTypes: .thumbnail)
                if let r = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: q) { picture = r.nsImage }
            }
    }
}
/// Up to three files, fanned out like cards in a hand.
struct FileFan: View {
    let files: [URL]; var size: CGFloat = 96
    var body: some View {
        let l = Array(files.prefix(3))
        ZStack { ForEach(Array(l.enumerated().reversed()), id: \.element) { i, u in FileThumb(url: u, size: size).rotationEffect(.degrees(l.count == 1 ? 0 : Double(i) * 9 - Double(l.count - 1) * 4.5)).offset(x: l.count == 1 ? 0 : (CGFloat(i) - CGFloat(l.count - 1) / 2) * size * 0.26) } }.frame(width: size * 1.6, height: size * 1.12)
    }
}
extension Wheel.Mode { var hue: Hue { switch self { case .convert: return .tools; case .tools: return .island; case .actions: return .mac } } }
extension Format { var family: String { symbol == "photo" || symbol == "square.stack" ? "Picture" : symbol == "film" ? "Video" : symbol == "waveform" ? "Sound" : symbol == "captions.bubble" ? "Subtitles" : "Document" } }

// MARK: The ring

/// Round pieces of glass in a ring around a larger one. The chosen piece takes on color and leans in until it runs into the middle like a drop.
struct Orbit<P: View, M: View>: View {
    let count: Int, hover: Int?, hue: Hue
    @ViewBuilder let piece: (Int, Bool) -> P
    @ViewBuilder let middle: M
    @State private var shown = false
    private let still = Island.calm
    static func piece(_ n: Int) -> CGFloat { min(70, 2 * .pi * 114 / CGFloat(max(6, n)) - 6) }
    var body: some View {
        let n = max(1, count), step = 2 * Double.pi / Double(n), d = Self.piece(n)
        ZStack {
            Circle().fill(RadialGradient(colors: [.black.opacity(0.42), .black.opacity(0.24), .clear], center: .center, startRadius: 30, endRadius: 170))
            GlassGroup { ZStack {
                ForEach(0..<count, id: \.self) { i in
                    let on = hover == i, a = Double(i) * step - .pi / 2, far: CGFloat = shown || still ? (on ? 101 : 114) : 20
                    piece(i, on).foregroundStyle(.white).frame(width: on ? d * 1.16 : d, height: on ? d * 1.16 : d).background { if on { Circle().fill(hue.fill).opacity(0.86).padding(3) } }.modifier(Bead(on: on, hue: hue)).offset(x: cos(a) * far, y: sin(a) * far).zIndex(on ? 1 : 0)
                }
                middle.foregroundStyle(.white).frame(width: 108, height: 108).modifier(Bead(on: false, hue: hue))
            } }
        }
        .frame(width: Wheel.size, height: Wheel.size).opacity(shown || still ? 1 : 0)
        .animation(still ? nil : .spring(response: 0.28, dampingFraction: 0.72), value: hover)
        .onAppear { withAnimation(still ? nil : .spring(response: 0.38, dampingFraction: 0.74)) { shown = true } }.environment(\.colorScheme, .dark).steadyIfNeeded()
    }
}
/// One round piece of glass, and its nearest material before macOS 26.
private struct Bead: ViewModifier {
    let on: Bool, hue: Hue
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), !Effects.plain, !Island.solid { content.glassEffect(.regular.tint(on ? hue.glow.opacity(0.85) : .black.opacity(0.34)), in: Circle()) }
        else { content.background { Circle().fill(on ? AnyShapeStyle(hue.fill) : AnyShapeStyle(Color(white: 0.1).opacity(0.94))) }.overlay { Circle().strokeBorder(.white.opacity(on ? 0.5 : 0.14), lineWidth: 1) } }
    }
}
struct WheelView: View {
    @ObservedObject var w = Wheel.shared
    var body: some View {
        Orbit(count: w.choices.count, hover: w.hover, hue: w.mode.hue) { i, on in
            if w.choices.indices.contains(i) { let c = w.choices[i]
                if w.mode == .convert, c.id != "more" { VStack(spacing: 1) { Image(systemName: c.symbol).font(.system(size: 13, weight: .medium)); Text(c.title).font(.system(size: 12, weight: .bold)).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.75) }.padding(5).accessibilityElement(children: .combine) }
                else { Image(systemName: c.symbol).font(.system(size: 21, weight: .medium)).accessibilityLabel(c.title) }
            }
        } middle: {
            let on = w.hover.flatMap { w.choices.indices.contains($0) ? w.choices[$0] : nil }
            VStack(spacing: 3) {
                if let c = on { Image(systemName: c.symbol).font(.system(size: 19, weight: .semibold)) } else if let f = w.files.first { FileThumb(url: f, size: 38, corner: 5) }
                Text(on?.title ?? w.mode.title).font(.system(size: 12.5, weight: .bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                Text(on != nil ? "Let go" : w.files.count == 1 ? "1 file" : "\(w.files.count) files").font(.system(size: 10, weight: .medium)).opacity(0.7)
            }.padding(8)
        }
    }
}
struct RadialView: View {
    @ObservedObject var m = RadialMenu.shared
    var body: some View {
        Orbit(count: m.items.count, hover: m.hover, hue: .tools) { i, on in
            if m.items.indices.contains(i) { let c = m.items[i]
                Group { if c.target.hasPrefix("/") { Image(nsImage: NSWorkspace.shared.icon(forFile: c.target)).resizable().frame(width: 38, height: 38) } else { Image(systemName: c.symbol).font(.system(size: 21, weight: .medium)) } }.accessibilityElement().accessibilityLabel(c.name)
            }
        } middle: { Text(m.hover.flatMap { m.items.indices.contains($0) ? m.items[$0].name : nil } ?? (m.above.isEmpty ? "Choose" : "Back")).font(.system(size: 13, weight: .bold)).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.8).padding(10) }
    }
}

// MARK: The page

struct ConvertPage: View {
    @ObservedObject var d = ConvertDesk.shared
    @ObservedObject var j = Jobs.shared
    @ObservedObject var p = Prefs.shared
    @Environment(\.hue) private var hue
    @State private var over = false
    @State private var target: Format?
    @State private var options = false
    var body: some View {
        Scroll {
            Head(t: "Convert", d: "Change files into other formats, or edit them, without leaving this Mac") { Choices($options, [(false, "Files", nil), (true, "Options", nil)]).frame(width: 190) }
            if options { saving; dragging } else {
                stage
                if !d.files.isEmpty { ready }
                if !j.list.isEmpty { Panel { HStack { Text("Recent").font(.headline); Spacer(); Button("Clear") { j.clear() }.controlSize(.small) }; ForEach(j.list) { JobRow(j: $0) } } }
                if d.files.isEmpty { kinds }
            }
        }.onChange(of: d.files) { _, _ in guess() }.onAppear(perform: guess)
    }
    /// The first format that would change something.
    private func guess() { let f = d.formats, now = Set(d.files.map { $0.pathExtension.lowercased() }); target = f.first { t in !now.contains(t.ext) && !(t.id == "jpg" && now.contains("jpeg")) } ?? f.first }
    private var stage: some View {
        HStack(spacing: 22) {
            if d.files.isEmpty {
                ZStack { ForEach(Array([("doc.richtext", -13.0, -34.0), ("film", 11, 34), ("photo", 0, 0)].enumerated()), id: \.offset) { i, c in
                    RoundedRectangle(cornerRadius: 13, style: .continuous).fill(i == 2 ? AnyShapeStyle(hue.fill) : AnyShapeStyle(Color.primary.opacity(0.10))).overlay { Image(systemName: c.0).font(.system(size: 24, weight: .medium)).foregroundStyle(i == 2 ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary)) }
                        .frame(width: 66, height: 80).rotationEffect(.degrees(c.1 * (over ? 1.6 : 1))).offset(x: c.2 * (over ? 1.35 : 1), y: i == 2 ? -4 : 3).shadow(color: .black.opacity(i == 2 ? 0.2 : 0), radius: 8, y: 4)
                } }.frame(width: 170, height: 110).animation(Island.calm ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: over).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) { Text(over ? "Let go to add them" : "Drop files here").font(.system(size: 19, weight: .bold)); Text("Pictures, documents, sound or video. Everything happens on this Mac.").font(.system(size: 12.5)).foregroundStyle(.secondary)
                    Button("Choose files") { d.choose() }.padding(.top, 6) }
                Spacer(minLength: 0)
            } else {
                FileFan(files: d.files)
                VStack(alignment: .leading, spacing: 4) {
                    Text(d.files.count == 1 ? d.files[0].lastPathComponent : "\(d.files.count) files").font(.system(size: 17, weight: .bold)).lineLimit(2).truncationMode(.middle)
                    Text(facts).font(.system(size: 12.5)).foregroundStyle(.secondary); HStack { Button("Choose others") { d.choose() }; Button("Clear") { d.files = [] } }.controlSize(.small).padding(.top, 5)
                }
                Spacer(minLength: 0)
            }
        }.padding(20).frame(maxWidth: .infinity, minHeight: 150, alignment: .leading).card(20, on: over).contentShape(Rectangle()).onDrop(of: [.fileURL], isTargeted: $over) { d.drop($0) }
    }
    private var facts: String {
        let size = d.files.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }, kinds = Set(d.files.map { $0.pathExtension.uppercased() }).sorted()
        return (kinds.prefix(4) + [bytes(size)]).joined(separator: ", ")
    }
    @ViewBuilder private var ready: some View {
        if d.formats.isEmpty && d.tools.isEmpty { Text("These files can't be converted together. Try one kind at a time.").foregroundStyle(.secondary) }
        if !d.formats.isEmpty { Panel {
            Text("Convert to").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 9)], spacing: 9) { ForEach(d.formats) { f in
                let on = target == f
                Button { withAnimation(.easeOut(duration: 0.15)) { target = f } } label: {
                    HStack(spacing: 8) { Image(systemName: f.symbol).font(.system(size: 13, weight: .medium)).frame(width: 18); VStack(alignment: .leading, spacing: 0) { Text(f.title).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8); Text(f.family).font(.system(size: 10.5)).lineLimit(1).fixedSize().opacity(0.7) }; Spacer(minLength: 0) }
                        .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary)).padding(.horizontal, 11).frame(height: 44).background(on ? AnyShapeStyle(hue.fill) : AnyShapeStyle(Color.primary.opacity(0.055)), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
            } }
            if let f = target { Divider().padding(.vertical, 2); choices(f)
                HStack(spacing: 12) {
                    label("Saves \(p.convert.place == .beside ? "next to the original" : p.convert.place == .chosen ? "in \((p.convert.folder as NSString).lastPathComponent)" : "in \(p.convert.place.title)")", "Originals are never changed"); Spacer()
                    Button { Jobs.shared.convert(d.files, to: f) } label: { Text(d.files.count == 1 ? "Convert to \(f.title)" : "Convert \(d.files.count) files to \(f.title)").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 20).frame(height: 34).background(hue.fill, in: Capsule()) }.buttonStyle(Press()).keyboardShortcut(.defaultAction)
                } }
        }.toggleStyle(Trailing()) }
        if !d.tools.isEmpty { Panel { Text("Edit").font(.headline); grid(d.tools.map { t in (t.id, t.title, t.symbol, { Studio.shared.open(t, d.files) }) }) } }
        Panel { Text("Files").font(.headline); grid(FileAction.allCases.map { a in (a.id, a.title, a.symbol, { Jobs.shared.act(a, d.files) }) }) }
    }
    /// Only the settings that matter for this format.
    @ViewBuilder private func choices(_ f: Format) -> some View {
        if f.family == "Picture" {
            if ["jpg", "heic", "webp", "avif"].contains(f.id) { slide("Quality", $p.convert.quality, 0.3...1, "\(Int(p.convert.quality * 100))%") }
            if d.files.contains(where: { FileKind.of($0) == .pdf }) { dpi } else { side; Toggle(isOn: $p.convert.keepMetadata) { label("Keep photo details", "Camera, date and location") } }
        } else if ["mp4", "mov"].contains(f.id) { Toggle(isOn: $p.convert.hevc) { label("Save video as HEVC", "Smaller files that need a recent device") } }
    }
    private var side: some View { HStack { Text("Largest image side").font(.system(size: 13)); Spacer(); Picker("Largest image side", selection: $p.convert.maxSize) { Text("Keep size").tag(0.0); ForEach([1024.0, 1920, 2560, 3840], id: \.self) { Text("\(Int($0)) px").tag($0) } }.labelsHidden().frame(width: 190, alignment: .trailing) } }
    private var dpi: some View { HStack { Text("PDF page images").font(.system(size: 13)); Spacer(); Picker("PDF page images", selection: $p.convert.dpi) { Text("Screen").tag(96.0); Text("Sharp").tag(144.0); Text("Print").tag(300.0) }.labelsHidden().frame(width: 190, alignment: .trailing) } }
    /// What the page can do, while there is nothing on it.
    private var kinds: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            ForEach([("photo", "Pictures", "JPEG, PNG, HEIC, WebP, TIFF and PDF. Crop, resize, hide details, remove a background."), ("doc.text", "Documents", "PDF, Word, web pages and text. Merge, split, organize and read text from scans."), ("film", "Video", "MP4, MOV and GIF. Trim, join, change speed, or save just the sound."), ("waveform", "Sound", "MP3, M4A, WAV and FLAC. Trim, join, even out volume, or bleep a word.")], id: \.1) { s, t, l in
                HStack(alignment: .top, spacing: 13) { Glyph(symbol: s, size: 32); VStack(alignment: .leading, spacing: 3) { Text(t).font(.system(size: 13.5, weight: .semibold)); Text(l).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 0) }.padding(15).frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading).card()
            }
        }
    }
    private var saving: some View {
        Panel {
            Text("Saving").font(.headline)
            HStack { Text("Save files").font(.system(size: 13)); Spacer(); Picker("Save files", selection: $p.convert.place) { ForEach(ConvertPrefs.Place.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 190, alignment: .trailing) }
            if p.convert.place == .chosen { HStack { Text(p.convert.folder.isEmpty ? "No folder chosen" : p.convert.folder).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle); Spacer(); Button("Choose folder") { let o = NSOpenPanel(); o.canChooseDirectories = true; o.canChooseFiles = false; if o.runModal() == .OK, let u = o.url { p.convert.folder = u.path } }.controlSize(.small) } }
            HStack { label("File name", "Use {name}, {date} and {format}"); Spacer(); TextField("{name}", text: $p.convert.naming).textFieldStyle(.roundedBorder).frame(width: 190) }
            slide("Quality", $p.convert.quality, 0.3...1, "\(Int(p.convert.quality * 100))%"); side; dpi
            Toggle(isOn: $p.convert.keepMetadata) { label("Keep photo details", "Camera, date and location stay in converted photos") }
            Toggle(isOn: $p.convert.hevc) { label("Save video as HEVC", "Smaller files that need a recent device") }
            Toggle("Show finished files in Finder", isOn: $p.convert.reveal); Toggle("Keep finished files on the shelf", isOn: $p.convert.addToShelf)
        }.toggleStyle(Trailing())
    }
    private var dragging: some View {
        Panel {
            Toggle(isOn: $p.convert.wheel) { label("Ring around the pointer", "Appears while you drag files with a key held down") }
            if p.convert.wheel { HStack(spacing: 10) { ForEach([("shift", "Shift", "Convert", Hue.tools), ("command", "Command", "Edit", Hue.island), ("control", "Control", "File actions", Hue.mac)], id: \.1) { s, k, w, h in
                HStack(spacing: 10) { Glyph(symbol: s, size: 28); VStack(alignment: .leading, spacing: 0) { Text(w).font(.system(size: 12.5, weight: .semibold)); Text("Hold \(k)").font(.system(size: 11)).foregroundStyle(.secondary) }; Spacer(minLength: 0) }.padding(10).background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).environment(\.hue, h)
            } } }
            ForEach(p.convert.excluded, id: \.self) { b in HStack { AppIcon(bundle: b, size: 18); Text(CleanEngine.label(b)).font(.system(size: 12.5)); Spacer(); Button("Allow again") { p.convert.excluded.removeAll { $0 == b } }.controlSize(.small) } }
            Button("Turn off in an app") { let o = NSOpenPanel(); o.allowedContentTypes = [.application]; o.directoryURL = URL(fileURLWithPath: "/Applications"); if o.runModal() == .OK, let u = o.url, let b = Bundle(url: u)?.bundleIdentifier, !p.convert.excluded.contains(b) { p.convert.excluded.append(b) } }.controlSize(.small)
            Text(Engine.ffmpeg == nil ? "MP3, Ogg, WebM, MKV and WebP need FFmpeg, which isn't installed. Everything else works without it." : "FFmpeg found, so MP3, Ogg, WebM, MKV and WebP are available.").font(.system(size: 11.5)).foregroundStyle(.secondary)
        }.toggleStyle(Trailing())
    }
    private func grid(_ l: [(String, String, String, () -> Void)]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 9)], spacing: 9) { ForEach(l, id: \.0) { x in
            Button(action: x.3) { HStack(spacing: 9) { Image(systemName: x.2).font(.system(size: 13, weight: .medium)).foregroundStyle(hue.ink).frame(width: 20); Text(x.1).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 0) }.padding(.horizontal, 11).frame(height: 38).background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 11, style: .continuous)) }.buttonStyle(Press())
        } }
    }
}

// MARK: The island's page

struct ConvertTab: View {
    @ObservedObject var d = ConvertDesk.shared
    @ObservedObject var j = Jobs.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if d.files.isEmpty {
                PageHead("Convert") { Word("Choose files") { d.choose() } }
                DropArea(symbol: "arrow.triangle.2.circlepath", t: "Drop pictures, documents, sound or video", d: "Or hold Shift while dragging files anywhere").frame(height: j.list.isEmpty ? 122 : 88)
                if !j.list.isEmpty {
                    PageHead("Recent") { if j.list.contains(where: { $0.state != .running }) { Word("Clear") { j.clear() } } }.padding(.top, 2)
                    ScrollView(showsIndicators: false) { VStack(spacing: 5) { ForEach(j.list) { JobRow(j: $0, dark: true) } } }
                }
            } else {
                HStack(spacing: 11) {
                    ZStack { ForEach(Array(d.files.prefix(3).enumerated().reversed()), id: \.element) { i, u in FileThumb(url: u, size: 40, corner: 6).rotationEffect(.degrees(Double(i) * 8)).offset(x: CGFloat(i) * 5) } }.frame(width: 50, height: 44)
                    VStack(alignment: .leading, spacing: 1) { Text(d.files.count == 1 ? d.files[0].lastPathComponent : "\(d.files.count) files").font(.system(size: 13.5, weight: .semibold)).lineLimit(1).truncationMode(.middle); Text(d.formats.isEmpty ? "Choose an edit" : "Turn into").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }
                    Spacer(minLength: 0); Word("Clear") { d.files = [] }
                }
                if d.formats.isEmpty && d.tools.isEmpty { Text("These files can't be converted together.").font(.system(size: 12.5)).foregroundStyle(Theme.dim) }
                else { ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: 11) {
                    if !d.formats.isEmpty { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) { ForEach(d.formats) { f in
                        Button { Jobs.shared.convert(d.files, to: f); d.files = [] } label: { Text(f.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 32).tile(corner: 16) }.buttonStyle(Press()).help("Convert to \(f.title)")
                    } } }
                    if !d.tools.isEmpty { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 2), spacing: 7) { ForEach(d.tools) { t in
                        Button { Studio.shared.open(t, d.files); d.files = [] } label: { HStack(spacing: 7) { Image(systemName: t.symbol).font(.system(size: 12)).foregroundStyle(Theme.accent).frame(width: 18); Text(t.title).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75); Spacer(minLength: 0) }.padding(.horizontal, 9).frame(height: 32).tile(corner: 11) }.buttonStyle(Press()).help(t.title)
                    } } }
                } } }
            }
            Spacer(minLength: 0)
        }
    }
}
struct JobRow: View {
    let j: Jobs.Job; var dark = false
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                if let u = j.outputs.first, j.state == .done { FileThumb(url: u, size: 26, corner: 4) }
                else { switch j.state {
                case .running: Circle().stroke(Color.primary.opacity(0.14), lineWidth: 3); Circle().trim(from: 0, to: max(0.05, j.progress)).stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)).animation(.easeOut(duration: 0.25), value: j.progress)
                case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.flare)
                case .cancelled: Image(systemName: "minus.circle").foregroundStyle(.secondary) } }
            }.frame(width: j.state == .running ? 18 : 26, height: j.state == .running ? 18 : 26).frame(width: 26)
            VStack(alignment: .leading, spacing: 0) { Text(j.outputs.count == 1 && j.state == .done ? j.outputs[0].lastPathComponent : j.title).font(.system(size: 12, weight: .medium)).truncationMode(.middle); Text(detail).font(.system(size: 10.5)).foregroundStyle(!j.problems.isEmpty ? AnyShapeStyle(Theme.ember) : dark ? AnyShapeStyle(Theme.dim) : AnyShapeStyle(.secondary)) }.lineLimit(1).help(j.problems.joined(separator: "\n"))
            Spacer(minLength: 0)
            if j.state == .running { icon("xmark", "Stop") { Jobs.shared.cancel(j) } }
            else if !j.outputs.isEmpty { icon("arrow.up.forward.square", "Open") { NSWorkspace.shared.open(j.outputs[0]) }; icon("folder", "Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(j.outputs) } }
        }.frame(height: 32)
    }
    private var detail: String {
        switch j.state { case .running: return j.total > 1 ? "\(j.finished) of \(j.total), \(j.current)" : j.current; case .cancelled: return "Stopped"
        case .failed: return j.problems.first ?? "Not converted"; case .done: return j.problems.isEmpty ? (j.outputs.count == 1 ? j.title : "\(j.outputs.count) files") : "\(j.problems.count) not converted" }
    }
    private func icon(_ s: String, _ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Image(systemName: s).font(.system(size: 12)).frame(width: 24, height: 24).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(dark ? AnyShapeStyle(Theme.dim) : AnyShapeStyle(.secondary)).help(t).accessibilityLabel(t) }
}

// MARK: Tool windows

/// The few questions a tool has before it runs, under a picture of what it will change.
struct ToolForm: View {
    let tool: Tool, files: [URL], close: () -> Void
    @State private var o = ToolOptions()
    @State private var length = 0.0
    private var timed: Bool { tool.fields.contains(.seconds) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                if timed, files.count == 1 { Glyph(symbol: tool.symbol, size: 40) } else { FileThumb(url: files[0], size: 58, corner: 7) }
                VStack(alignment: .leading, spacing: 2) { Text(tool.title).font(.system(size: 18, weight: .bold)); Text(files.count == 1 ? files[0].lastPathComponent : "\(files.count) files").font(.system(size: 12.5)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
            }
            if timed, length > 0 { TimeStrip(url: files[0], length: length, from: $o.seconds, to: tool.fields.contains(.end) ? $o.end : nil) }
            else { ForEach(tool.fields, id: \.self) { f in row(f) } }
            Spacer(minLength: 0)
            HStack { Text("The original stays as it is").font(.system(size: 11.5)).foregroundStyle(.secondary); Spacer(); Button("Cancel", action: close).keyboardShortcut(.cancelAction); Button(tool.title) { Jobs.shared.use(tool, files, o); close() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent) }
        }.padding(22).padding(.top, 14).frame(minWidth: 460).ignoresSafeArea().environment(\.hue, .tools).background { Color(nsColor: .windowBackgroundColor) }.tint(Hue.tools.ink)
            .task { if timed, let t = try? await AVURLAsset(url: files[0]).load(.duration).seconds, t.isFinite, t > 0 { length = t; o.end = tool.fields.contains(.end) ? t : o.end; if !tool.fields.contains(.end) { o.seconds = t / 2 } } }
    }
    @ViewBuilder private func row(_ f: Tool.Field) -> some View {
        switch f {
        case .seconds: number(tool.fields.contains(.end) ? "Start" : "At", $o.seconds, "seconds")
        case .end: number("End", $o.end, "seconds")
        case .pixels: number("Longest side", $o.pixels, "pixels"); HStack(spacing: 7) { Text("").frame(width: 90); ForEach([1024.0, 1920, 2560, 3840], id: \.self) { n in Button("\(Int(n))") { o.pixels = n }.controlSize(.small) } }
        case .speed: HStack { Text("Speed").frame(width: 90, alignment: .leading); Slider(value: $o.speed, in: 0.25...4, step: 0.25).accessibilityLabel("Speed"); Text(String(format: "%.2fx", o.speed)).monospacedDigit().frame(width: 46, alignment: .trailing) }
        case .degrees: Choices($o.degrees, [(270.0, "Left", "rotate.left"), (90.0, "Right", "rotate.right"), (180.0, "Half", "arrow.up.arrow.down")])
        case .pages: HStack { Text("Pages").frame(width: 90, alignment: .leading); TextField("1-3, 6", text: $o.pages).textFieldStyle(.roundedBorder) }
        case .crop: HStack { Text("Size").frame(width: 90, alignment: .leading); TextField("1280x720", text: $o.crop).textFieldStyle(.roundedBorder) }
        }
    }
    private func number(_ t: String, _ b: Binding<Double>, _ unit: String) -> some View { HStack { Text(t).frame(width: 90, alignment: .leading); TextField(t, value: b, format: .number).textFieldStyle(.roundedBorder).frame(width: 90); Text(unit).foregroundStyle(.secondary) } }
}
/// The recording from end to end, as frames or as a wave, with handles to drag.
struct TimeStrip: View {
    let url: URL, length: Double; @Binding var from: Double; let to: Binding<Double>?
    @Environment(\.hue) private var hue
    @State private var frames: [NSImage] = []
    @State private var wave: [Float] = []
    static func clock(_ t: Double) -> String { let s = max(0, t); return String(format: "%d:%04.1f", Int(s) / 60, s.truncatingRemainder(dividingBy: 60)) }
    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { g in
                let w = g.size.width, a = w * from / length, b = to.map { w * $0.wrappedValue / length } ?? a
                ZStack(alignment: .leading) {
                    Group {
                        if !frames.isEmpty { HStack(spacing: 0) { ForEach(frames.indices, id: \.self) { i in Image(nsImage: frames[i]).resizable().aspectRatio(contentMode: .fill).frame(width: w / CGFloat(frames.count), height: g.size.height).clipped() } } }
                        else { Canvas { c, s in let n = max(1, wave.count), top = max(0.02, wave.max() ?? 1); for (i, v) in wave.enumerated() { let h = max(2, CGFloat(v / top) * (s.height - 14)); c.fill(Path(roundedRect: CGRect(x: CGFloat(i) * s.width / CGFloat(n), y: (s.height - h) / 2, width: max(1.2, s.width / CGFloat(n) - 1.6), height: h), cornerRadius: 1), with: .color(hue.ink)) } } }
                    }.frame(width: w, height: g.size.height).background(Color.primary.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    if to != nil { Path { p in p.addRect(CGRect(x: 0, y: 0, width: a, height: g.size.height)); p.addRect(CGRect(x: b, y: 0, width: max(0, w - b), height: g.size.height)) }.fill(.black.opacity(0.55)).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).allowsHitTesting(false)
                        RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(hue.fill, lineWidth: 3).frame(width: max(12, b - a)).offset(x: a).allowsHitTesting(false) }
                    handle(a, g.size.height, "Start") { x in from = min(max(0, x / w * length), (to?.wrappedValue ?? length) - 0.1) }
                    if let to { handle(b, g.size.height, "End") { x in to.wrappedValue = max(min(length, x / w * length), from + 0.1) } }
                }.coordinateSpace(name: "strip")
            }.frame(height: 62)
            HStack { Text(Self.clock(from)); Spacer(); if let to { Text("Keeps \(Self.clock(to.wrappedValue - from))").foregroundStyle(.secondary); Spacer(); Text(Self.clock(to.wrappedValue)) } else { Text(Self.clock(length)).foregroundStyle(.secondary) } }.font(.system(size: 12, weight: .medium)).monospacedDigit()
        }.task {
            let asset = AVURLAsset(url: url)
            if let t = try? await asset.loadTracks(withMediaType: .video), !t.isEmpty {
                let g = AVAssetImageGenerator(asset: asset); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 160, height: 160); var l: [NSImage] = []
                for i in 0..<8 { if let c = try? await g.image(at: CMTime(seconds: length * (Double(i) + 0.5) / 8, preferredTimescale: 600)).image { l.append(NSImage(cgImage: c, size: .zero)); frames = l } }
            } else { let u = url; wave = await Task.detached { Self.peaks(u, 110) }.value }
        }
    }
    private func handle(_ x: CGFloat, _ h: CGFloat, _ n: String, _ move: @escaping (CGFloat) -> Void) -> some View {
        Capsule().fill(.white).frame(width: 7, height: h * 0.62).shadow(color: .black.opacity(0.4), radius: 3).frame(width: 24, height: h).contentShape(Rectangle()).offset(x: x - 12)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("strip")).onChanged { move($0.location.x) }).accessibilityElement().accessibilityLabel(n).accessibilityAdjustableAction { d in move(x + (d == .increment ? 6 : -6)) }
    }
    /// How loud a recording is in each of `n` equal parts, read in small steps so long files stay light.
    static func peaks(_ u: URL, _ n: Int) -> [Float] {
        guard let f = try? AVAudioFile(forReading: u), f.length > 0, let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 4096) else { return [] }
        return (0..<n).map { i in f.framePosition = f.length * Int64(i) / Int64(n); guard (try? f.read(into: b, frameCount: 4096)) != nil, let d = b.floatChannelData, b.frameLength > 0 else { return 0 }; var m: Float = 0; for k in 0..<Int(b.frameLength) { m = max(m, abs(d[0][k])) }; return m }
    }
}

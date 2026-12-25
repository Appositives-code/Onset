import AppKit
import SwiftUI

/// The first few minutes with Onset, all inside the island.
final class Tour: ObservableObject {
    static let shared = Tour()
    enum Step: Equatable {
        case hello, look, features, permit(Permit), swipe, click, pages, ready
        var key: String { if case .permit(let p) = self { return "permit." + p.rawValue }; return "\(self)" }
        /// How tall its contents are.
        var height: CGFloat { switch self { case .hello: return 226; case .look: return 196; case .features: return 279; case .permit: return 228; case .swipe, .pages: return 190; case .click: return 0; case .ready: return 132 } }
        /// The width of a step shown on the small, closed island.
        var small: CGFloat? { self == .click ? 158 : nil }
    }
    @Published private(set) var step: Step?
    /// Which way the next step comes in from.
    private(set) var ahead = true
    private let d: UserDefaults
    /// Permissions already dealt with, so closing the app in the middle loses nothing.
    private var passed: Set<String> { get { Set(d.stringArray(forKey: "tour.passed") ?? []) } set { d.set(Array(newValue).sorted(), forKey: "tour.passed") } }
    var needed: () -> [Permit] = { Permit.allCases.filter { $0.wanted && $0.state != .on } }
    init(_ d: UserDefaults = .standard) { self.d = d }

    func begin() { d.removeObject(forKey: "tour.passed"); go(.hello) }
    /// After macOS made the app open again: the same step as before.
    @discardableResult func resume() -> Bool {
        guard let k = d.string(forKey: "tour.at") else { return false }
        if k.hasPrefix("permit."), let p = Permit(rawValue: String(k.dropFirst(7))) { go(p.state == .on ? after(p) : .permit(p)); return true }
        let all: [Step] = [.hello, .look, .features, .swipe, .click, .pages, .ready]; go(all.first { $0.key == k } ?? .hello); return true
    }
    private func ask(from i: Int) -> Step? { let all = Permit.allCases, want = needed(); return all[i...].first { want.contains($0) && !passed.contains($0.rawValue) }.map { .permit($0) } }
    private func after(_ p: Permit) -> Step { ask(from: Permit.allCases.firstIndex(of: p)! + 1) ?? .swipe }
    func next() {
        ahead = true
        switch step {
        case .hello: go(.look)
        case .look: go(.features)
        case .features: passed = []; go(ask(from: 0) ?? .swipe)
        case .permit(let p): passed.insert(p.rawValue); go(after(p))
        case .swipe: go(.click)
        case .click: go(.pages)
        case .pages: go(.ready)
        case .ready: end()
        case nil: break
        }
    }
    func back() {
        ahead = false
        switch step {
        case .look: go(.hello)
        case .features: go(.look)
        case .permit(let p):
            let all = Permit.allCases, i = all.firstIndex(of: p)!, want = needed()
            if let q = all[..<i].last(where: { want.contains($0) }) { passed.remove(q.rawValue); go(.permit(q)) } else { go(.features) }
        case .swipe: go(.features)
        case .pages: go(.swipe)
        case .ready: go(.pages)
        default: break
        }
    }
    func skip(_ p: Permit) { p.skip(); next() }
    func end() { d.removeObject(forKey: "tour.at"); d.removeObject(forKey: "tour.passed"); d.set(true, forKey: "welcomed"); withAnimation(Theme.spring) { step = nil }; if !KeyTap.quiet { Startup.permitted() } }
    private func go(_ s: Step) { d.set(s.key, forKey: "tour.at"); withAnimation(Theme.spring) { step = s } }

    enum Move { case up, side, click }
    /// The hands-on part: the real island, and the real gestures.
    func did(_ m: Move) -> Bool {
        switch (step, m) { case (.swipe, .up), (.click, .click), (.pages, .side): Haptic.tap(.levelChange); next(); return true; default: return false }
    }
}

/// What waits for its permission, so the first launch never shows a prompt before its step.
enum Startup {
    static func permitted() { if Prefs.shared.showDevices { Bluetooth.shared.start() } }
}

// MARK: The logo rises

/// A level line that lifts and bends into the horizon of the logo.
struct Horizon: Shape {
    /// 0 is the flat line along the island's lower edge, 1 the arc inside the logo.
    var rise: CGFloat
    let tile: CGFloat
    var animatableData: CGFloat { get { rise } set { rise = newValue } }
    func path(in r: CGRect) -> Path {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * rise }
        let top = r.midY - tile / 2, half = mix(r.width / 2, tile / 2), end = mix(r.maxY - 2, top + tile * 0.78), peak = mix(r.maxY - 2, top + tile * 0.545)
        var p = Path(); p.move(to: CGPoint(x: r.midX - half, y: end)); p.addQuadCurve(to: CGPoint(x: r.midX + half, y: end), control: CGPoint(x: r.midX, y: peak * 2 - end)); return p
    }
}
/// The greeting: a line of light crosses the island, rises, and becomes the logo.
struct Sunrise: View {
    var tile: CGFloat = 92, still = Island.calm || Effects.plain
    @State private var drawn: CGFloat = 0
    @State private var rise: CGFloat = 0
    var body: some View {
        let glass = RoundedRectangle(cornerRadius: tile * 0.23, style: .continuous), blue = Theme.accent
        ZStack {
            ZStack {
                glass.fill(LinearGradient(colors: [Color(red: 0.08, green: 0.10, blue: 0.15), Color(red: 0.02, green: 0.03, blue: 0.045)], startPoint: .top, endPoint: .bottom))
                RadialGradient(colors: [Color(red: 0.25, green: 0.55, blue: 1).opacity(0.75), .clear], center: .center, startRadius: 0, endRadius: tile * 0.6).scaleEffect(x: 1, y: 0.43).offset(y: tile * 0.05)
                Ellipse().fill(Color(red: 0.015, green: 0.024, blue: 0.04)).frame(width: tile * 1.3, height: tile * 1.3).offset(y: tile * 0.71)
            }.frame(width: tile, height: tile).clipShape(glass).overlay(glass.strokeBorder(.white.opacity(0.14), lineWidth: 0.8)).opacity(Double(max(0, rise * 1.6 - 0.6))).scaleEffect(0.82 + 0.18 * rise)
            Horizon(rise: rise, tile: tile).trim(from: 0, to: drawn).stroke(LinearGradient(stops: [.init(color: blue.opacity(Double(rise)), location: 0), .init(color: blue, location: 0.28), .init(color: .white, location: 0.5), .init(color: blue, location: 0.72), .init(color: blue.opacity(Double(rise)), location: 1)], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: 1.6 + 1.2 * rise, lineCap: rise > 0.9 ? .butt : .round))
                .shadow(color: blue.opacity(0.8), radius: 5 - 2 * rise)
        }.accessibilityElement(children: .ignore).accessibilityLabel("Onset")
            .onAppear {
                if still { drawn = 1; rise = 1; return }
                withAnimation(.easeInOut(duration: 0.95).delay(0.25)) { drawn = 1 }
                withAnimation(.spring(response: 0.85, dampingFraction: 0.82).delay(1.2)) { rise = 1 }
            }
    }
}

/// The buttons of the first launch: the system's own glass, and one filled with the accent.
struct GlassButton: ButtonStyle {
    var main = false
    func makeBody(configuration c: Configuration) -> some View {
        let l = c.label.font(.system(size: 13, weight: .semibold)).lineLimit(1).foregroundStyle(main ? Theme.paper : Theme.ink).padding(.horizontal, 14).frame(maxWidth: .infinity).frame(height: 36).contentShape(Capsule())
        return Group {
            if main { l.background(Theme.accent, in: Capsule()) }
            else if Lens.on, Prefs.shared.look.liquid { l.background { ZStack { Lens(round: 18); Capsule().fill(Theme.ink.opacity(0.10)) } } }
            else if #available(macOS 26.0, *), !Effects.plain { l.background(Theme.ink.opacity(0.08), in: Capsule()).glassEffect(.regular.interactive(), in: .capsule) }
            else { l.background(Theme.ink.opacity(0.14), in: Capsule()) }
        }.scaleEffect(c.isPressed ? 0.97 : 1).opacity(c.isPressed ? 0.85 : 1).animation(.spring(response: 0.25, dampingFraction: 1), value: c.isPressed)
    }
}

/// One thing to switch on during the first launch. What it needs from macOS follows from it.
struct Offer: Identifiable {
    let t: String, symbol: String, on: () -> Bool, set: (Bool) -> Void
    var id: String { t }
    private static func tools(_ t: String, _ s: String, _ f: Set<Feat>) -> Offer { Offer(t: t, symbol: s, on: { f.isSubset(of: Tools.shared.on) }, set: { v in for x in f { Tools.shared.set(x, v) } }) }
    private static func bundle(_ n: String) -> Set<Feat> { Feat.bundles.first { $0.0 == n }?.2 ?? [] }
    private static func pref(_ t: String, _ s: String, _ k: ReferenceWritableKeyPath<Prefs, Bool>) -> Offer { Offer(t: t, symbol: s, on: { Prefs.shared[keyPath: k] }, set: { Prefs.shared[keyPath: k] = $0 }) }
    static let all: [Offer] = [
        pref("Music", "music.note", \.showMedia), pref("Volume keys", "speaker.wave.2", \.replaceHUD), pref("Notifications", "bell", \.showMessages),
        pref("Calendar", "calendar", \.showCalendar), tools("Weather", "cloud.sun", [.weather]), pref("Headphones", "airpodspro", \.showDevices),
        tools("Windows", "macwindow", bundle("Windows")), tools("Capture", "camera.viewfinder", bundle("Capture")), tools("App volumes", "slider.vertical.3", [.mixer]),
        tools("Writing", "text.cursor", bundle("Writing")), tools("iPhone", "iphone", [.phone]), tools("Assistants", "brain", [.agents])]
}

struct TourView: View {
    let step: Tour.Step
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var tools = Tools.shared
    @ObservedObject var book = PermitBook.shared
    @State private var asked = false
    @State private var shown = Island.calm
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch step {
            case .hello:
                Sunrise().frame(maxWidth: .infinity).frame(height: 134)
                VStack(spacing: 14) { Text("Onset").font(.system(size: 21, weight: .semibold)); Button("Begin") { Tour.shared.next() }.buttonStyle(GlassButton(main: true)).keyboardShortcut(.defaultAction).frame(width: 170) }.frame(maxWidth: .infinity).opacity(shown ? 1 : 0).offset(y: shown ? 0 : 8)
                    .onAppear { if !shown { withAnimation(.easeOut(duration: 0.5).delay(1.7)) { shown = true } } }
            case .look:
                title("Pick a look", "The island changes as you choose.")
                HStack(spacing: 10) { ForEach(IslandStyle.plain) { style($0) } }
                Spacer(minLength: 0); steps()
            case .features:
                title("What should Onset do?", "You can change all of this later.")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) { ForEach(Offer.all) { offer($0) } }
                Spacer(minLength: 0); steps()
            case .permit(let p): permit(p)
            case .swipe:
                title("Put it away", "Swipe up with two fingers, right here."); FingerDemo(way: .up); Spacer(minLength: 0)
                HStack(spacing: 10) { round("chevron.left", "Back") { Tour.shared.back() }; Button("Skip the tour") { Tour.shared.end() }.buttonStyle(GlassButton()); Button("Next") { Tour.shared.next() }.buttonStyle(GlassButton()) }
            case .pages:
                title("Turn the page", "Swipe sideways with two fingers."); FingerDemo(way: .side); Spacer(minLength: 0)
                HStack(spacing: 10) { round("chevron.left", "Back") { Tour.shared.back() }; Button("Next") { Tour.shared.next() }.buttonStyle(GlassButton()) }
            case .ready:
                title("That's everything", "The island stays at the top of your screen. Rest the pointer on it, or click, whenever you need it."); Spacer(minLength: 0)
                HStack(spacing: 10) { round("chevron.left", "Back") { Tour.shared.back() }; Button("Start using Onset") { Tour.shared.end() }.buttonStyle(GlassButton(main: true)).keyboardShortcut(.defaultAction) }
            case .click: EmptyView()
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    private func title(_ t: String, _ d: String) -> some View { VStack(alignment: .leading, spacing: 3) { Text(t).font(.system(size: 17, weight: .semibold)); Text(d).font(.system(size: 12.5)).foregroundStyle(Theme.ink.opacity(0.7)).fixedSize(horizontal: false, vertical: true) }.accessibilityElement(children: .combine) }
    private func round(_ s: String, _ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Image(systemName: s).accessibilityLabel(t) }.buttonStyle(GlassButton()).frame(width: 46).help(t) }
    private func steps() -> some View { HStack(spacing: 10) { round("chevron.left", "Back") { Tour.shared.back() }; Button("Next") { Tour.shared.next() }.buttonStyle(GlassButton(main: true)).keyboardShortcut(.defaultAction) } }

    private func style(_ s: IslandStyle) -> some View {
        let on = prefs.look.style == s
        return Button { withAnimation(Theme.spring) { prefs.look.style = s }; Haptic.tap() } label: {
            VStack(spacing: 6) {
                ZStack {
                    LinearGradient(colors: [Color(red: 0.32, green: 0.55, blue: 0.95), Color(red: 0.98, green: 0.64, blue: 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    let c = RoundedRectangle(cornerRadius: 11, style: .continuous)
                    Group { switch s { case .glass: c.fill(LinearGradient(colors: [.black.opacity(0.85), .black.opacity(0.22)], startPoint: .top, endPoint: .bottom)); case .light: c.fill(LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0.5)], startPoint: .top, endPoint: .bottom)); default: c.fill(.black) } }.overlay(c.strokeBorder(.white.opacity(s == .dark ? 0 : 0.4), lineWidth: 0.7)).frame(width: 66, height: 38)
                    VStack(alignment: .leading, spacing: 4) { Capsule().frame(width: 34, height: 4); Capsule().opacity(0.5).frame(width: 24, height: 3.5) }.foregroundStyle(s == .light ? .black : .white).offset(x: -9)
                }.frame(height: 66).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? Theme.accent : Theme.ink.opacity(0.18), lineWidth: on ? 2.5 : 1))
                Text(s.title).font(.system(size: 12, weight: on ? .semibold : .regular)).foregroundStyle(on ? Theme.ink : Theme.ink.opacity(0.7))
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func offer(_ o: Offer) -> some View {
        let on = o.on()
        return Button { let q = KeyTap.quiet; KeyTap.quiet = true; o.set(!on); KeyTap.quiet = q; Haptic.tap() } label: {
            VStack(spacing: 5) { Image(systemName: o.symbol).font(.system(size: 15)).frame(height: 19); Text(o.t).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85) }.foregroundStyle(on ? Theme.paper : Theme.ink).padding(.horizontal, 3).frame(maxWidth: .infinity).frame(height: 54).tile(on, corner: 16)
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    @ViewBuilder private func permit(_ p: Permit) -> some View {
        let on = book.on(p)
        PermitDemo(p: p)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) { Text(p.title).font(.system(size: 17, weight: .semibold)); if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 16)).foregroundStyle(Theme.accent).transition(.scale(scale: 0.4).combined(with: .opacity)).accessibilityLabel("Allowed") } }
            Text(asked && !on && p.reopens ? "Switched it on? macOS notices once Onset has been opened again. You'll come back to this step." : p.why).font(.system(size: 12.5)).foregroundStyle(Theme.ink.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
        HStack(spacing: 10) {
            round("chevron.left", "Back") { Tour.shared.back() }
            if on { Button("Next") { Tour.shared.next() }.buttonStyle(GlassButton(main: true)) }
            else {
                Button("Not now") { Tour.shared.skip(p) }.buttonStyle(GlassButton())
                if asked, p.reopens { Button("Reopen Onset") { Signing.reopen() }.buttonStyle(GlassButton(main: true)) } else { Button("Allow") { asked = true; p.ask() }.buttonStyle(GlassButton(main: true)).keyboardShortcut(.defaultAction) }
            }
        }
        .onAppear { book.watch(true) }.onDisappear { book.watch(false) }
        .onChange(of: on) { _, v in if v { Haptic.tap(.levelChange); DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { if Tour.shared.step == .permit(p) { Tour.shared.next() } } } }
    }
}
/// The one step shown on the small island: click it.
struct TourHint: View {
    let step: Tour.Step
    var body: some View { HStack(spacing: 6) { Image(systemName: "cursorarrow.click").foregroundStyle(Theme.accent); Text("Click to open") }.font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).accessibilityAddTraits(.isButton) }
}

/// Two fingertips acting out a swipe.
struct FingerDemo: View {
    enum Way { case up, side }
    let way: Way
    var body: some View {
        Group {
            if Island.calm || Effects.plain { frame(true) }
            else { PhaseAnimator([false, true]) { frame($0) } animation: { $0 ? .spring(response: 0.55, dampingFraction: 0.95).delay(0.35) : .easeInOut(duration: 0.4).delay(0.9) } }
        }.frame(maxWidth: .infinity).frame(height: 84).tile(corner: Island.inner).clipShape(RoundedRectangle(cornerRadius: Island.inner, style: .continuous)).accessibilityHidden(true)
    }
    private func frame(_ on: Bool) -> some View {
        ZStack {
            if way == .side { HStack(spacing: 6) { ForEach(0..<3, id: \.self) { i in Capsule().fill(Theme.ink.opacity(i == (on ? 1 : 0) ? 0.9 : 0.28)).frame(width: i == (on ? 1 : 0) ? 18 : 6, height: 6) } }.offset(y: 28) }
            HStack(spacing: 9) { tip(on); tip(on) }.offset(x: way == .side ? (on ? -44 : 44) : 0, y: way == .up ? (on ? -22 : 20) : -8)
        }
    }
    private func tip(_ on: Bool) -> some View { Circle().fill(Theme.accent.opacity(0.9)).frame(width: 20, height: 20).overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1)).opacity(on ? 0.45 : 1) }
}

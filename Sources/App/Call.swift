import SwiftUI

/// A spoken conversation: it listens, does what you ask, answers aloud, and listens again until you hang up.
struct CallView: View {
    @ObservedObject var a = Assistant.shared
    private var state: (String, String) {
        switch a.call { case .joining: return ("Connecting", "You can start talking"); case .listening: if a.muted { return ("Muted", "Press the microphone to go on") }; return ("Listening", a.words.isEmpty ? "Say what you need" : a.words); case .thinking: return ("Working on it", a.lines.last?.text ?? ""); case .speaking: return ("Speaking", a.question ?? a.lines.last?.text ?? ""); default: return ("", "") }
    }
    var body: some View {
        let s = state
        VStack(spacing: 0) {
            ZStack {
                ForEach(0..<3, id: \.self) { i in Circle().strokeBorder(.white.opacity(0.20 - Double(i) * 0.055), lineWidth: 1).frame(width: 118, height: 118).scaleEffect(1 + (a.call == .listening ? a.level : a.call == .speaking ? 0.35 : 0.1) * CGFloat(i + 1) * 0.27) }
                Orb(busy: a.call == .thinking || a.call == .speaking, size: 112).scaleEffect(1 + (a.call == .listening ? a.level * 0.14 : 0))
            }.frame(height: 206).contentShape(Circle()).onTapGesture { a.cutIn() }.animation(Island.calm ? nil : .spring(response: 0.28, dampingFraction: 0.7), value: a.level).animation(.easeInOut(duration: 0.4), value: a.call)
                .accessibilityElement().accessibilityLabel("Interrupt").accessibilityAddTraits(.isButton)
            Text(s.0).font(.system(size: 17, weight: .semibold)).contentTransition(.opacity)
            Text(s.1).font(.system(size: 14)).foregroundStyle(.white.opacity(0.74)).multilineTextAlignment(.center).lineLimit(4).truncationMode(.head).frame(height: 74, alignment: .top).padding(.top, 6).padding(.horizontal, 26)
            if a.question != nil { HStack(spacing: 10) { word("No", false) { a.decide(false) }; word("Yes", true) { a.decide(true) } }.padding(.bottom, 14) }
            HStack(spacing: 22) {
                round(a.muted ? "mic.slash.fill" : "mic.fill", a.muted ? "Turn the microphone on" : "Mute the microphone", a.muted) { a.mute() }
                round("phone.down.fill", "End the call", true) { a.hangUp() }
                round("text.bubble", "End the call and show what was said", false) { a.hangUp(keep: true) }
            }
        }.padding(.top, 6).padding(.bottom, 22).frame(width: 360).animation(.easeOut(duration: 0.18), value: a.question)
    }
    private func round(_ s: String, _ n: String, _ on: Bool, _ f: @escaping () -> Void) -> some View { Button(action: f) { Image(systemName: s).font(.system(size: 17, weight: .semibold)).foregroundStyle(on ? .black : .white).frame(width: 50, height: 50).background(.white.opacity(on ? 1 : 0.16), in: Circle()).contentShape(Circle()) }.buttonStyle(Press()).help(n).accessibilityLabel(n) }
    private func word(_ t: String, _ main: Bool, _ f: @escaping () -> Void) -> some View { Button(action: f) { Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(main ? .black : .white).frame(width: 84, height: 32).background(.white.opacity(main ? 0.96 : 0.17), in: Capsule()).contentShape(Capsule()) }.buttonStyle(Press()) }
}

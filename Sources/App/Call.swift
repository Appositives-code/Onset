import SwiftUI

/// A spoken conversation: it listens, does what you ask, answers aloud, and listens again until you hang up.
struct CallView: View {
    @ObservedObject var a = Assistant.shared
    private var state: (String, String) {
        switch a.call { case .joining: return ("Connecting", "You can start talking"); case .listening: if a.muted { return ("Muted", "Press the microphone to go on") }; return ("Listening", a.words.isEmpty ? "Say what you need" : a.words); case .thinking: return ("Working on it", a.lines.last?.text ?? ""); case .speaking: return ("Speaking", a.question ?? a.lines.last?.text ?? ""); default: return ("", "") }
    }
    var body: some View {
        let s = state, loud = a.call == .listening ? a.level : a.call == .speaking ? 0.35 : 0
        HStack(spacing: 9) {
            Button { a.cutIn() } label: { ZStack { Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1).frame(width: 24, height: 24).scaleEffect(1 + loud * 0.4); Orb(busy: a.call == .thinking || a.call == .speaking, size: 22).scaleEffect(1 + loud * 0.12) }.frame(width: 32, height: 32).contentShape(Circle()) }.buttonStyle(.plain).animation(Island.calm ? nil : .spring(response: 0.28, dampingFraction: 0.7), value: a.level).accessibilityLabel("Interrupt")
            Text(a.question != nil || s.1.isEmpty || a.call == .joining || a.call == .listening && a.words.isEmpty ? s.0 : s.1).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.head).frame(maxWidth: .infinity, alignment: .leading).contentTransition(.opacity).accessibilityLabel(s.0 + ". " + s.1)
            round(a.muted ? "mic.slash.fill" : "mic.fill", a.muted ? "Turn the microphone on" : "Mute the microphone", a.muted) { a.mute() }
            round("text.bubble", "End the call and show what was said", false) { a.hangUp(keep: true) }
            round("xmark", "End the call", true) { a.hangUp() }
        }.padding(.leading, 6).padding(.trailing, 7).frame(width: 270, height: 42)
    }
    private func round(_ s: String, _ n: String, _ on: Bool, _ f: @escaping () -> Void) -> some View { Button(action: f) { Image(systemName: s).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(on ? .black : .white).frame(width: 28, height: 28).background(.white.opacity(on ? 1 : 0.16), in: Circle()).contentShape(Circle()) }.buttonStyle(Press()).help(n).accessibilityLabel(n) }
}

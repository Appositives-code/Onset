import SwiftUI

/// A spoken conversation: it listens, does what you ask, answers aloud, and listens again until you hang up.
struct CallView: View {
    @ObservedObject var a = Assistant.shared
    /// Where it stands, and what it is doing right now. What is said stays behind the chat button.
    private var state: String {
        switch a.call { case .joining: return "Connecting"; case .listening: return a.muted ? "Muted" : a.live && !a.pretend && !a.hearing ? "Connecting" : "Listening"; case .thinking: return a.lines.last.flatMap { $0.who == .does ? $0.text : nil } ?? "Working on it"; case .speaking: return "Speaking"; default: return "" }
    }
    var body: some View {
        let s = state, loud = a.call == .listening ? a.level : a.call == .speaking ? 0.35 : 0
        HStack(spacing: 9) {
            Button { a.cutIn() } label: { ZStack { Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1).frame(width: 24, height: 24).scaleEffect(1 + loud * 0.4); Orb(busy: a.call == .thinking || a.call == .speaking, size: 22).scaleEffect(1 + loud * 0.12) }.frame(width: 32, height: 32).contentShape(Circle()) }.buttonStyle(.plain).animation(Island.calm ? nil : .spring(response: 0.28, dampingFraction: 0.7), value: a.level).accessibilityLabel("Interrupt")
            Text(s).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading).contentTransition(.opacity)
            round(a.muted ? "mic.slash.fill" : "mic.fill", a.muted ? "Turn the microphone on" : "Mute the microphone", a.muted) { a.mute() }
            if !a.lines.isEmpty { round("text.bubble", a.chat ? "Hide the conversation" : "Show the conversation", a.chat) { a.chat.toggle() } }
            round("xmark", "End the call", true) { a.hangUp() }
        }.padding(.leading, 6).padding(.trailing, 7).frame(width: 270, height: 42)
    }
    private func round(_ s: String, _ n: String, _ on: Bool, _ f: @escaping () -> Void) -> some View { Button(action: f) { Image(systemName: s).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(on ? .black : .white).frame(width: 28, height: 28).background(.white.opacity(on ? 1 : 0.16), in: Circle()).contentShape(Circle()) }.buttonStyle(Press()).help(n).accessibilityLabel(n) }
}

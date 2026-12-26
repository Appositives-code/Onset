import SwiftUI

/// The one round pane both wheels are made of: thick clear glass that bends what is behind it at the rim, a soft blur, and a dark pool that keeps icons and words readable.
struct WheelGlass: View {
    let size: CGFloat, hub: CGFloat
    var body: some View {
        let c = Circle(), light = LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.12), .white.opacity(0.08), .white.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
        ZStack {
            if Lens.ready, !Island.solid { Lens(round: size / 2, kind: 19); Haze(round: size / 2, radius: 5) }
            else { Behind().clipShape(c); c.fill(.black.opacity(Island.solid ? 0.8 : 0.2)) }
            c.fill(RadialGradient(stops: [.init(color: .black.opacity(0.44), location: 0), .init(color: .black.opacity(0.34), location: 0.72), .init(color: .black.opacity(0.10), location: 0.94), .init(color: .clear, location: 1)], center: .center, startRadius: 0, endRadius: size / 2))
            // Light falls on it from above.
            c.fill(LinearGradient(colors: [.white.opacity(0.16), .clear, .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)).blendMode(.plusLighter)
            c.strokeBorder(light, lineWidth: 1.2).blendMode(.plusLighter)
            // The middle is a drop in it.
            c.fill(.black.opacity(0.16)).overlay { c.strokeBorder(LinearGradient(colors: [.white.opacity(0.08), .white.opacity(0.4)], startPoint: .top, endPoint: .bottom), lineWidth: 1).blendMode(.plusLighter) }.frame(width: hub * 2, height: hub * 2)
        }.frame(width: size, height: size).allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// What is chosen on a wheel: a bead of light in the glass. It isn't glass itself, because glass inside glass goes dull.
struct WheelBead: View {
    let on: Bool
    var body: some View {
        let c = Circle()
        c.fill(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.16)], startPoint: .top, endPoint: .bottom)).overlay { c.strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.2)], startPoint: .top, endPoint: .bottom), lineWidth: 1).blendMode(.plusLighter) }
            .shadow(color: .black.opacity(0.28), radius: 7, y: 3).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.7)
    }
}

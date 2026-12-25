import AppKit
import SwiftUI

/// The word "hello" as one line of a pen. The letters are drawn here, point by point: across, and up from the line it is written on.
enum Hand {
    private static let word: [(Double, Double)] = [
        (-78, 2), (-44, 22), (-6, 58), (34, 112), (66, 172), (80, 222), (68, 246), (46, 230), (32, 176), (20, 96), (8, 6),
        (18, 52), (42, 88), (70, 98), (86, 76), (82, 38), (92, 6), (120, -2), (152, 18),
        (188, 52), (204, 84), (190, 103), (164, 92), (150, 54), (160, 14), (192, -2), (228, 16),
        (270, 78), (302, 152), (316, 218), (304, 246), (282, 232), (268, 168), (264, 84), (274, 18), (300, -2), (332, 16),
        (374, 78), (406, 152), (420, 218), (408, 246), (386, 232), (372, 168), (368, 84), (378, 18), (404, -2), (434, 12),
        (456, 46), (478, 86), (506, 100), (478, 86), (458, 48), (470, 10), (503, -4), (538, 16), (549, 56), (532, 90), (506, 100), (536, 84), (580, 86), (626, 108)]
    /// The line in even steps, about one for each unit.
    static let line: [CGPoint] = {
        let p = word.map { CGPoint(x: $0.0, y: $0.1) }; var fine: [CGPoint] = []
        for i in 0..<p.count - 1 {
            let a = p[max(0, i - 1)], b = p[i], c = p[i + 1], d = p[min(p.count - 1, i + 2)]
            // The curve leans on the root of each distance, so it never overshoots between close points.
            func step(_ u: CGPoint, _ v: CGPoint) -> Double { max(0.01, sqrt(Double(hypot(v.x - u.x, v.y - u.y)))) }
            let t1 = step(a, b), t2 = t1 + step(b, c), t3 = t2 + step(c, d)
            func mix(_ u: CGPoint, _ v: CGPoint, _ s: Double, _ e: Double, _ t: Double) -> CGPoint { let k = (t - s) / (e - s); return CGPoint(x: u.x + (v.x - u.x) * k, y: u.y + (v.y - u.y) * k) }
            for n in 0..<24 { let t = t1 + (t2 - t1) * Double(n) / 24, u = mix(a, b, 0, t1, t), v = mix(b, c, t1, t2, t), w = mix(c, d, t2, t3, t); fine.append(mix(mix(u, v, 0, t2, t), mix(v, w, t1, t3, t), t1, t2, t)) }
        }
        fine.append(p.last!); var o = [fine[0]], left = 1.0
        for i in 1..<fine.count { var a = fine[i - 1]; let b = fine[i]; var far = Double(hypot(b.x - a.x, b.y - a.y)); while far >= left { let k = left / far; a = CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k); o.append(a); far -= left; left = 1 }; left -= far }
        // A hand has no corners, so every point settles between its neighbors a few times over.
        for _ in 0..<3 { let q = o; for i in q.indices { let r = min(10, i, q.count - 1 - i); var x = 0.0, y = 0.0; for j in i - r...i + r { x += q[j].x; y += q[j].y }; o[i] = CGPoint(x: x / Double(2 * r + 1), y: y / Double(2 * r + 1)) } }
        return o
    }()
    static let box = CGRect(x: -94, y: -18, width: 736, height: 280)
}

/// The word as a shape, so the graphics chip can draw it and only as much of it as has been written.
struct Handwriting: Shape {
    func path(in r: CGRect) -> Path {
        let l = Hand.line, b = Hand.box, k = min(r.width / b.width, r.height / b.height), x = r.midX - b.width * k / 2, y = r.midY + b.height * k / 2
        var p = Path(); for i in stride(from: 0, to: l.count, by: 3) { let q = CGPoint(x: x + (l[i].x - b.minX) * k, y: y - (l[i].y - b.minY) * k); if i == 0 { p.move(to: q) } else { p.addLine(to: q) } }; return p
    }
}
/// The very first thing Onset shows, inside the notch: it writes hello by hand. It makes no sound, and the button is there before it is done, so nobody has to wait.
struct Hello: View {
    static let long = 2.4
    @State private var written = Island.calm || Effects.plain ? 1.0 : 0
    private static let colors: [Color] = [Color(red: 0.48, green: 0.72, blue: 1), Color(red: 0.60, green: 0.60, blue: 1), Color(red: 0.76, green: 0.55, blue: 0.96), Color(red: 0.95, green: 0.60, blue: 0.76), Color(red: 1, green: 0.70, blue: 0.62)]
    var body: some View {
        LinearGradient(colors: Self.colors, startPoint: .leading, endPoint: .trailing)
            .mask { Handwriting().trim(from: 0, to: written).stroke(style: StrokeStyle(lineWidth: 7.4, lineCap: .round, lineJoin: .round)) }
            .onAppear { if written == 0 { withAnimation(.timingCurve(0.45, 0.05, 0.35, 1, duration: Self.long).delay(0.4)) { written = 1 } } }
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isStaticText).accessibilityLabel("Hello")
    }
}

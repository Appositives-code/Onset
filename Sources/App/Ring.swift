import CoreGraphics
import Foundation

/// Onset Ring: round, thin and wide letters with parts left out, for one large word over a wallpaper.
enum RingLetters {
    /// A stroke on a grid ten high, from the foot. An arc has a middle, a radius, and the angles it runs between.
    enum Bit { case line([Double]), arc(Double, Double, Double, Double, Double) }
    struct Sign { let wide: Double, bits: [[Bit]]; var trim = false }
    private static func l(_ p: Double...) -> [Bit] { [.line(p)] }
    private static func o(_ x: Double, _ y: Double, _ r: Double, _ a: Double, _ b: Double) -> Bit { .arc(x, y, r, a, b) }
    static let signs: [Character: Sign] = [
        "A": Sign(wide: 10, bits: [l(0, 0, 5, 10, 7.2, 5.6), l(8.1, 3.8, 10, 0)]),
        "B": Sign(wide: 8, bits: [l(0, 0, 0, 10), [.line([2.4, 10, 5, 10]), o(5, 7.6, 2.4, 90, -90), .line([2.4, 5.2])], [.line([5, 5.2]), o(5.4, 2.6, 2.6, 90, -90), .line([2.4, 0])]]),
        "C": Sign(wide: 9.2, bits: [[o(5, 5, 5, 42, 318)]]),
        "D": Sign(wide: 7.6, bits: [[.line([0, 10, 2.6, 10]), o(2.6, 5, 5, 90, -90), .line([0, 0])]]),
        "E": Sign(wide: 7.6, bits: [l(0, 10, 7.6, 10), l(0, 5, 6, 5), l(0, 0, 7.6, 0)]),
        "F": Sign(wide: 7.6, bits: [l(0, 10, 7.6, 10), l(0, 0, 0, 5, 6, 5)]),
        "G": Sign(wide: 10, bits: [[o(5, 5, 5, 42, 352), .line([6, 4.3])]]),
        "H": Sign(wide: 9, bits: [l(0, 0, 0, 10), l(9, 0, 9, 10), l(2.4, 5, 6.6, 5)]),
        "I": Sign(wide: 0, bits: [l(0, 0, 0, 10)]),
        "J": Sign(wide: 7, bits: [[.line([7, 10, 7, 3.5]), o(3.5, 3.5, 3.5, 0, -150)]]),
        "K": Sign(wide: 8, bits: [l(0, 0, 0, 10), l(8, 10, 2.8, 5, 8, 0)]),
        "L": Sign(wide: 7, bits: [l(0, 10, 0, 0, 7, 0)]),
        "M": Sign(wide: 9.6, bits: [l(0, 9.6, 5, 4.4, 9.6, 9.4), l(9.6, 0, 9.6, 10)], trim: true),
        "N": Sign(wide: 8.4, bits: [l(0, 9.8, 8.4, 0.4), l(8.4, 0, 8.4, 10)], trim: true),
        "O": Sign(wide: 10, bits: [[o(5, 5, 5, 0, 360)]]),
        "P": Sign(wide: 7.8, bits: [l(0, 0, 0, 10), [.line([2.4, 10, 5, 10]), o(5, 7.2, 2.8, 90, -90), .line([2.4, 4.4])]]),
        "Q": Sign(wide: 10, bits: [[o(5, 5, 5, 0, 360)], l(6.4, 3.4, 9.8, 0)]),
        "R": Sign(wide: 7.8, bits: [l(0, 0, 0, 10), [.line([2.4, 10, 5, 10]), o(5, 7.2, 2.8, 90, -90), .line([2.4, 4.4])], l(5, 3, 7.6, 0)]),
        "S": Sign(wide: 8, bits: [[.line([7.6, 10, 2.45, 10]), o(2.45, 7.55, 2.45, 90, 270), .line([5.4, 5.1]), o(5.4, 2.55, 2.55, 90, -90), .line([0, 0])]]),
        "T": Sign(wide: 9, bits: [l(0, 10, 9, 10), l(4.5, 0, 4.5, 7.4)]),
        "U": Sign(wide: 9, bits: [[.line([0, 10, 0, 4.5]), o(4.5, 4.5, 4.5, 180, 360), .line([9, 10])]]),
        "V": Sign(wide: 10, bits: [l(0, 10, 1.9, 6.2), l(2.8, 4.4, 5, 0, 10, 10)]),
        "W": Sign(wide: 14, bits: [l(0, 10, 3.6, 0, 7, 8, 10.4, 0, 14, 10)]),
        "X": Sign(wide: 9.4, bits: [l(0, 0, 9.4, 10), l(0, 10, 3.5, 6.3), l(5.9, 3.7, 9.4, 0)]),
        "Y": Sign(wide: 9, bits: [l(1.6, 0, 9, 10), l(0, 10, 4.7, 4.9)]),
        "Z": Sign(wide: 8.4, bits: [l(0, 10, 8.4, 10, 0, 0, 8.4, 0)]),
        "0": Sign(wide: 8, bits: [[.line([0, 6]), o(4, 6, 4, 180, 0), .line([8, 4]), o(4, 4, 4, 0, -180), .line([0, 6.2])]]),
        "1": Sign(wide: 2.6, bits: [l(0, 7.9, 2.6, 10, 2.6, 0)]),
        "2": Sign(wide: 7.6, bits: [[o(3.8, 6.4, 3.6, 165, -38), .line([0, 0, 7.6, 0])]]),
        "3": Sign(wide: 7.2, bits: [[o(3.9, 7.5, 2.5, 150, -90), .line([2.4, 5])], [.line([3.9, 5]), o(4.4, 2.5, 2.5, 90, -90), .line([3, 0]), .line([0.4, 0.6])]]),
        "4": Sign(wide: 8, bits: [l(5.8, 0, 5.8, 10, 0, 2.7, 3.6, 2.7), l(7, 2.7, 8, 2.7)]),
        "5": Sign(wide: 7.2, bits: [[.line([6.8, 10, 0.4, 10, 0.4, 6]), .line([3.8, 6]), o(4, 3, 3, 90, -90), .line([0, 0])]]),
        "6": Sign(wide: 7.4, bits: [[o(3.7, 3.4, 3.4, 0, 360)], l(0.85, 5.2, 4.6, 10)]),
        "7": Sign(wide: 7.6, bits: [l(0, 10, 7.6, 10, 2.8, 0)]),
        "8": Sign(wide: 7.2, bits: [[o(3.6, 7.6, 2.4, 0, 360)], [o(3.6, 2.6, 2.6, 0, 360)]]),
        "9": Sign(wide: 7.4, bits: [[o(3.7, 6.6, 3.4, 0, 360)], l(6.55, 4.8, 2.8, 0)]),
        ":": Sign(wide: 0, bits: [l(0, 2.4, 0, 2.5), l(0, 7, 0, 7.1)]), ".": Sign(wide: 0, bits: [l(0, 0, 0, 0.1)]), "-": Sign(wide: 4, bits: [l(0, 5, 4, 5)]), "–": Sign(wide: 6, bits: [l(0, 5, 6, 5)])]

    static func path(_ s: String, tall: CGFloat, weight: Double, space: Double, other: (String) -> CGPath) -> CGPath {
        let o = CGMutablePath(), thick = tall * (0.05 + 0.2 * weight), h = (tall - thick) / 10; var x: CGFloat = 0
        for c in s.uppercased() {
            if c == " " { x += tall * 0.6; continue }
            guard let d = signs[c] else { let g = other(String(c)), b = g.boundingBoxOfPath; guard !b.isNull else { continue }; o.addPath(g, transform: CGAffineTransform(translationX: x - b.minX, y: 0)); x += b.width + tall * space; continue }
            func at(_ a: Double, _ b: Double) -> CGPoint { CGPoint(x: x + thick / 2 + a * h, y: thick / 2 + b * h) }
            let all = CGMutablePath(), wide = d.wide * h + thick
            for g in d.bits {
                let p = CGMutablePath(); var first = true
                for b in g { switch b {
                    case .line(let n): for i in stride(from: 0, to: n.count - 1, by: 2) { if first { p.move(to: at(n[i], n[i + 1])); first = false } else { p.addLine(to: at(n[i], n[i + 1])) } }
                    case .arc(let a, let e, let r, let from, let to): if to - from == 360 { p.addEllipse(in: CGRect(x: at(a - r, 0).x, y: at(0, e - r).y, width: r * 2 * h, height: r * 2 * h)) } else { p.addArc(center: at(a, e), radius: r * h, startAngle: from * .pi / 180, endAngle: to * .pi / 180, clockwise: to < from) }; first = false
                } }
                all.addPath(p.copy(strokingWithWidth: thick, lineCap: .square, lineJoin: .miter, miterLimit: 6))
            }
            // Slanted ends are cut straight at the foot and the top, and for some letters at the side.
            let side = d.trim ? 0 : tall; o.addPath(all.normalized(using: .winding).intersection(CGPath(rect: CGRect(x: x - side, y: 0, width: wide + side * 2, height: tall), transform: nil), using: .winding)); x += wide + tall * space
        }
        return o
    }
}

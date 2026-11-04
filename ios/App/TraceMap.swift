import SwiftUI

/// Light from the phone to where data tries to go. Port of traceSvg() in prototype/app.js (same geometry, colours and pulse timing).
/// Trackers stop at the on-device filter; app traffic passes through. With protection off, trackers get through (red).
struct TraceMap: View {
    let destinations: [Destination]
    let on: Bool
    var height: CGFloat = 236            // in the prototype's 330-wide coordinate space
    var device = "iPhone"
    var animated = true
    var onTap: ((Destination) -> Void)? = nil

    private let W: CGFloat = 330, px: CGFloat = 30, fx: CGFloat = 150, dx: CGFloat = 234

    private func yFor(_ i: Int, _ n: Int) -> CGFloat {
        let top: CGFloat = 20, bot = height - 20
        return n > 1 ? top + CGFloat(i) * (bot - top) / CGFloat(n - 1) : height / 2
    }

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width / W
            ZStack(alignment: .topLeading) {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animated)) { tl in
                    Canvas { ctx, _ in draw(&ctx, s: s, t: tl.date.timeIntervalSinceReferenceDate) }
                }
                if let onTap = onTap {
                    ForEach(Array(destinations.enumerated()), id: \.element.id) { i, d in
                        let y = yFor(i, destinations.count)
                        Button { onTap(d) } label: { Color.clear }
                            .frame(width: (W - dx + 14) * s, height: 34 * s)
                            .position(x: (dx - 14) * s + (W - dx + 14) * s / 2, y: (y + 14) * s)
                            .accessibilityLabel("\(d.name), \(d.isAppServers ? "\(d.allowed ?? 0) allowed" : "\(d.blocked) stopped")")
                    }
                }
            }
        }
        .aspectRatio(W / (height + 18), contentMode: .fit)
        .accessibilityElement(children: .contain)
    }

    // MARK: drawing
    private func bez(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, _ u: CGFloat) -> CGPoint {
        let a = 1 - u
        let x = a * a * a * p0.x + 3 * a * a * u * p1.x + 3 * a * u * u * p2.x + u * u * u * p3.x
        let y = a * a * a * p0.y + 3 * a * a * u * p1.y + 3 * a * u * u * p2.y + u * u * u * p3.y
        return CGPoint(x: x, y: y)
    }

    private func draw(_ ctx: inout GraphicsContext, s: CGFloat, t: Double) {
        let h = height, py = h / 2, n = destinations.count
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { return CGPoint(x: x * s, y: (y + 14) * s) }
        func text(_ str: String, _ size: CGFloat, _ weight: Font.Weight, _ color: Color, at p: CGPoint, anchor: UnitPoint, tracking: CGFloat = 0) {
            ctx.draw(Text(str).font(.system(size: size * s, weight: weight)).tracking(tracking * s).foregroundColor(color), at: p, anchor: anchor)
        }

        // the wall: the on-device filter
        if on {
            var wall = Path(); wall.move(to: P(fx, 2)); wall.addLine(to: P(fx, h - 2))
            ctx.stroke(wall, with: .color(Color(uiColor: .opaqueSeparator)), lineWidth: 1 * s)
            text("ON-DEVICE FILTER", 8.5, .semibold, T.text2, at: P(fx, -4), anchor: .center, tracking: 0.6)
        }

        var pulses: [(Path, Double, Bool, Int, [CGPoint])] = []
        for (i, d) in destinations.enumerated() {
            let y = yFor(i, n), yF = py + (y - py) * 0.5
            let isApp = d.isAppServers, stopped = on && !isApp, leak = !on && !isApp
            let sw = (isApp ? 1.2 : 0.9 + CGFloat(d.blocked) / 420 * 1.8) * s
            let a0 = P(px + 14, py), a1 = P(px + 64, py), a2 = P(fx - 56, yF), a3 = P(fx, yF)
            let b1 = P(fx + 44, yF), b2 = P(dx - 46, y), b3 = P(dx, y)
            var s1 = Path(); s1.move(to: a0); s1.addCurve(to: a3, control1: a1, control2: a2)
            var full = s1; full.addCurve(to: b3, control1: b1, control2: b2)
            var tail = Path(); tail.move(to: a3); tail.addCurve(to: b3, control1: b1, control2: b2)

            if stopped {
                ctx.stroke(tail, with: .color(T.text3), style: StrokeStyle(lineWidth: 1 * s, dash: [1.5 * s, 4 * s]))
                ctx.stroke(s1, with: .color(T.ink), lineWidth: sw)
                let hit = Path(ellipseIn: CGRect(x: a3.x - 3 * s, y: a3.y - 3 * s, width: 6 * s, height: 6 * s))
                ctx.stroke(hit, with: .color(T.card), lineWidth: 2 * s)
                ctx.fill(hit, with: .color(T.ink))
            } else {
                ctx.stroke(full, with: .color(leak ? T.bad : T.text3), lineWidth: sw)
            }
            if animated && !isApp { pulses.append((stopped ? s1 : full, stopped ? 1.9 : 2.8, leak, i, [a0, a1, a2, a3, b1, b2, b3])) }

            // destination dot and labels
            let dot = Path(ellipseIn: CGRect(x: b3.x - 3.2 * s, y: b3.y - 3.2 * s, width: 6.4 * s, height: 6.4 * s))
            if stopped {
                ctx.fill(dot, with: .color(T.card)); ctx.stroke(dot, with: .color(T.text3), lineWidth: 1.2 * s)
            } else {
                ctx.fill(dot, with: .color(leak ? T.bad : T.ink))
            }
            let name = d.name.count > 14 ? String(d.name.prefix(13)) + "…" : d.name
            let sub = isApp ? "\(Fmt.n(d.allowed ?? 0)) allowed" : (on ? "\(d.blocked) stopped" : "\(d.blocked) getting through")
            text(name, 11.5, .semibold, stopped ? T.text2 : T.ink, at: P(dx + 11, y - 1), anchor: .leading)
            text(sub, 9.5, leak ? .semibold : .regular, leak ? T.badInk : T.text2, at: P(dx + 11, y + 12), anchor: .leading)
        }

        // moving pulses (trackers heading out)
        for (_, dur0, leak, i, pts) in pulses {
            let dur = dur0 + Double(i % 3) * 0.27
            for k in 0..<2 {
                let begin = -(Double(k) * dur / 2 + Double(i) * 0.37)
                var phase = ((t - begin) / dur).truncatingRemainder(dividingBy: 1)
                if phase < 0 { phase += 1 }
                let opacity = phase < 0.12 ? phase / 0.12 : (phase < 0.8 ? 1.0 : (1 - phase) / 0.2)
                let u = CGFloat(phase)
                let pos: CGPoint
                if dur0 == 1.9 {                 // stopped: only along the first segment
                    pos = bez(pts[0], pts[1], pts[2], pts[3], u)
                } else if u < 0.5 {
                    pos = bez(pts[0], pts[1], pts[2], pts[3], u * 2)
                } else {
                    pos = bez(pts[3], pts[4], pts[5], pts[6], (u - 0.5) * 2)
                }
                let dotRect = CGRect(x: pos.x - 2 * s, y: pos.y - 2 * s, width: 4 * s, height: 4 * s)
                ctx.fill(Path(ellipseIn: dotRect), with: .color((leak ? T.bad : T.ink).opacity(opacity)))
            }
        }

        // the phone
        let c = P(px, py)
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 24 * s, y: c.y - 24 * s, width: 48 * s, height: 48 * s)), with: .color(T.soft1))
        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 12 * s, y: c.y - 12 * s, width: 24 * s, height: 24 * s)), with: .color(Color(uiColor: .opaqueSeparator)), lineWidth: 1 * s)
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5 * s, y: c.y - 5 * s, width: 10 * s, height: 10 * s)), with: .color(on ? T.ink : T.bad))
        text("This \(device)", 10, .semibold, T.text2, at: P(px, py + 30), anchor: .center)
    }
}

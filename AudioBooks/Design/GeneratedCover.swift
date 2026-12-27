import SwiftUI

/// Дизайнерская обложка для книги без картинки: пастельный «тканевый» переплёт,
/// автор, название с засечками и линейный рисунок. Всего 20 вариантов.
struct GeneratedCover: View {
    let title: String
    let author: String?
    let style: Int

    /// Пропорции обычной книги.
    static let aspect: CGFloat = 0.71
    static var count: Int { palettes.count }

    private static let palettes: [(paper: Color, ink: Color)] = [
        (Color(hex: 0xE9C4BC), Color(hex: 0x6E2F28)), // глина — веер
        (Color(hex: 0xBFD4DE), Color(hex: 0x24485A)), // берег — волны
        (Color(hex: 0xF0DCA8), Color(hex: 0x5E4514)), // мёд — кварталы
        (Color(hex: 0xC5D3BD), Color(hex: 0x33492F)), // шалфей — эллипсы
        (Color(hex: 0xF4CFB5), Color(hex: 0x7A3E20)), // персик — рассвет
        (Color(hex: 0xD3CBE3), Color(hex: 0x453A66)), // лаванда — горы
        (Color(hex: 0xC3DED3), Color(hex: 0x24524A)), // мята — точки
        (Color(hex: 0xF1CDD3), Color(hex: 0x743A4A)), // румянец — цветок
        (Color(hex: 0xD9DFB4), Color(hex: 0x4C5522)), // фисташка — ветка
        (Color(hex: 0xBEC7DB), Color(hex: 0x2C3A5C)), // сумерки — луна
        (Color(hex: 0xE8BFA4), Color(hex: 0x6B3418)), // терракота — арки
        (Color(hex: 0xCFE0EA), Color(hex: 0x2F5268)), // иней — дождь
        (Color(hex: 0xE3D3E4), Color(hex: 0x5B3860)), // сирень — спираль
        (Color(hex: 0xE8DCC6), Color(hex: 0x5C4A2E)), // песок — ступени
        (Color(hex: 0xB9DAD8), Color(hex: 0x1F5054)), // лагуна — чешуя
        (Color(hex: 0xF5E3A9), Color(hex: 0x6A5210)), // масло — солнце
        (Color(hex: 0xDCD5CB), Color(hex: 0x4A423A)), // лён — четверти
        (Color(hex: 0xF2C1B3), Color(hex: 0x7B3329)), // коралл — звук
        (Color(hex: 0xCDD1B0), Color(hex: 0x454A24)), // олива — рельеф
        (Color(hex: 0xC9CEEC), Color(hex: 0x373F78)), // барвинок — орбиты
    ]

    private var index: Int { ((style % Self.count) + Self.count) % Self.count }

    /// Основной цвет обложки — для фона плеера.
    static func paper(_ style: Int) -> Color {
        palettes[((style % count) + count) % count].paper
    }

    var body: some View {
        let colors = Self.palettes[index]
        GeometryReader { geo in
            let w = geo.size.width
            let tiny = w < 80 // на миниатюрах текст не читается — оставляем только рисунок
            ZStack(alignment: .topLeading) {
                colors.paper
                Canvas { ctx, size in
                    Self.drawCloth(&ctx, size)
                    CoverArt(size: size, tiny: tiny).draw(index, in: &ctx, ink: colors.ink)
                }
                spine(width: w)
                if !tiny {
                    VStack(alignment: .leading, spacing: w * 0.035) {
                        if let author {
                            Text(author.uppercased())
                                .font(.system(size: w * 0.05, weight: .semibold))
                                .tracking(w * 0.006)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .opacity(0.8)
                        }
                        Text(title)
                            .font(.system(size: titleSize(w), weight: .semibold, design: .serif))
                            .lineSpacing(w * 0.005)
                            .lineLimit(4)
                            .minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(colors.ink)
                    .multilineTextAlignment(.leading)
                    .padding(.leading, w * 0.13)
                    .padding(.trailing, w * 0.07)
                    .padding(.top, w * 0.12)
                    .frame(maxWidth: .infinity, maxHeight: geo.size.height * 0.62, alignment: .topLeading)
                }
            }
        }
        .compositingGroup() // тень снаружи ложится на книгу целиком, а не на буквы
        .accessibilityElement()
        .accessibilityLabel(title)
    }

    /// Кегль подбирается так, чтобы самое длинное слово не рвалось посередине.
    private func titleSize(_ w: CGFloat) -> CGFloat {
        let longest = title.split(whereSeparator: { $0 == " " || $0 == "-" }).map(\.count).max() ?? 1
        let byWord = 0.76 * w / (CGFloat(max(longest, 1)) * 0.62)
        let byLength: CGFloat = title.count > 45 ? 0.105 : title.count > 26 ? 0.125 : 0.155
        return min(byWord, byLength * w)
    }

    /// Корешок: лёгкая тень и блик на сгибе.
    private func spine(width w: CGFloat) -> some View {
        LinearGradient(stops: [
            .init(color: .black.opacity(0.10), location: 0),
            .init(color: .white.opacity(0.22), location: 0.35),
            .init(color: .black.opacity(0.09), location: 0.75),
            .init(color: .clear, location: 1),
        ], startPoint: .leading, endPoint: .trailing)
        .frame(width: w * 0.07)
    }

    /// Едва заметная фактура ткани.
    private static func drawCloth(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let step = max(2.5, size.width / 70)
        var a = Path(), b = Path()
        var x = -size.height
        while x < size.width {
            a.move(to: CGPoint(x: x, y: size.height))
            a.addLine(to: CGPoint(x: x + size.height, y: 0))
            b.move(to: CGPoint(x: x, y: 0))
            b.addLine(to: CGPoint(x: x + size.height, y: size.height))
            x += step
        }
        ctx.stroke(a, with: .color(.white.opacity(0.10)), lineWidth: step * 0.4)
        ctx.stroke(b, with: .color(.black.opacity(0.018)), lineWidth: step * 0.4)
    }
}

/// Двадцать линейных рисунков для нижней части обложки.
struct CoverArt {
    let size: CGSize
    var tiny = false

    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    /// Область рисунка с полями.
    private var box: CGRect {
        let height = tiny ? min(h * 0.72, w * 0.95) : min(h * 0.36, w * 0.5)
        let bottom = tiny ? (h + height) / 2 : h - w * 0.09
        return CGRect(x: w * 0.15, y: bottom - height, width: w * 0.75, height: height)
    }

    func draw(_ index: Int, in ctx: inout GraphicsContext, ink: Color) {
        let art = make(index)
        let line = max(0.6, w * (tiny ? 0.02 : 0.0065))
        for f in art.fills { ctx.fill(f.path, with: .color(ink.opacity(f.opacity))) }
        ctx.stroke(art.lines, with: .color(ink.opacity(0.62)),
                   style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
    }

    struct Art {
        var lines = Path()
        var fills: [(path: Path, opacity: Double)] = []
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGRect {
        CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
    }

    private func make(_ index: Int) -> Art {
        var art = Art()
        let b = box
        let cx = b.midX, cy = b.midY
        let n = tiny ? 5 : 9

        switch index {
        case 0: // веер
            for i in 0..<n {
                let t = CGFloat(i) / CGFloat(n)
                let x = w * (0.10 + 0.72 * t)
                art.lines.move(to: CGPoint(x: x, y: h))
                art.lines.addQuadCurve(to: CGPoint(x: w, y: b.minY + (h - b.minY) * 0.86 * t),
                                       control: CGPoint(x: x + (w - x) * 0.72, y: h - (h - b.minY) * 0.22 * (1 - t)))
            }
        case 1: // волны
            for i in 0..<n {
                let y0 = b.minY + b.height * (0.08 + 0.95 * CGFloat(i) / CGFloat(n))
                for s in 0...48 {
                    let t = CGFloat(s) / 48
                    let p = CGPoint(x: w * t, y: y0 + b.height * 0.13 * sin(t * .pi * 2 + CGFloat(i) * 0.12))
                    if s == 0 { art.lines.move(to: p) } else { art.lines.addLine(to: p) }
                }
            }
        case 2: // кварталы
            for i in 0..<(n - 1) {
                let t = CGFloat(i) / CGFloat(n - 1)
                art.lines.addRect(CGRect(x: b.minX + b.width * t, y: b.minY + b.height * t,
                                         width: b.width * (1 - t), height: b.height * (1 - t)))
            }
        case 3: // эллипсы
            for i in 1..<n {
                let t = CGFloat(i) / CGFloat(n - 1)
                art.lines.addEllipse(in: CGRect(x: cx - b.width / 2 * t, y: cy - b.height / 2 * t,
                                                width: b.width * t, height: b.height * t))
            }
        case 4: // рассвет
            let c = CGPoint(x: w * 0.53, y: tiny ? b.maxY : h)
            let r = tiny ? b.width / 2 : b.height * 1.1
            var sun = Path()
            sun.addArc(center: c, radius: r * 0.34, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            sun.closeSubpath()
            art.fills.append((sun, 0.55))
            for i in 1..<(n - 2) {
                let rr = r * (0.34 + 0.66 * CGFloat(i) / CGFloat(n - 3))
                art.lines.move(to: CGPoint(x: c.x - rr, y: c.y))
                art.lines.addArc(center: c, radius: rr, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            }
        case 5: // горы
            let ridges: [(peaks: [(CGFloat, CGFloat)], opacity: Double)] = [
                ([(0, 0.55), (0.22, 0.25), (0.40, 0.45), (0.66, 0.0), (0.86, 0.32), (1, 0.2)], 0.18),
                ([(0, 0.72), (0.30, 0.42), (0.52, 0.68), (0.78, 0.38), (1, 0.62)], 0.28),
                ([(0, 0.80), (0.16, 0.70), (0.44, 0.92), (0.70, 0.72), (1, 0.95)], 0.42),
            ]
            for ridge in ridges {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: h))
                for (x, y) in ridge.peaks { p.addLine(to: CGPoint(x: w * x, y: b.minY + (h - b.minY) * y)) }
                p.addLine(to: CGPoint(x: w, y: h))
                p.closeSubpath()
                art.fills.append((p, ridge.opacity))
            }
        case 6: // точки
            let cols = tiny ? 5 : 10
            let step = b.width / CGFloat(cols - 1)
            let rows = Int(b.height / step) + 1
            var p = Path()
            for r in 0..<rows {
                for c in 0..<cols {
                    let t = (CGFloat(c) / CGFloat(cols - 1) + CGFloat(r) / CGFloat(max(1, rows - 1))) / 2
                    p.addEllipse(in: circle(b.minX + CGFloat(c) * step, b.maxY - CGFloat(rows - 1 - r) * step,
                                            step * (0.07 + 0.34 * t)))
                }
            }
            art.fills.append((p, 0.55))
        case 7: // цветок
            let r = b.height * 0.27
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4
                art.lines.addEllipse(in: circle(cx + cos(a) * r * 0.85, cy + sin(a) * r * 0.85, r))
            }
            art.fills.append((Path(ellipseIn: circle(cx, cy, r * 0.2)), 0.6))
        case 8: // ветка
            let from = CGPoint(x: b.minX + b.width * 0.04, y: b.maxY - b.height * 0.16)
            let to = CGPoint(x: b.maxX - b.width * 0.04, y: b.minY + b.height * 0.12)
            let ctrl = CGPoint(x: b.midX, y: b.maxY - b.height * 0.22)
            art.lines.move(to: from)
            art.lines.addQuadCurve(to: to, control: ctrl)
            var leaves = Path()
            let count = tiny ? 4 : 7
            for i in 1...count {
                let t = CGFloat(i) / CGFloat(count + 1) * 1.05
                let u = 1 - t
                let p = CGPoint(x: u * u * from.x + 2 * u * t * ctrl.x + t * t * to.x,
                                y: u * u * from.y + 2 * u * t * ctrl.y + t * t * to.y)
                let dir = atan2(2 * u * (ctrl.y - from.y) + 2 * t * (to.y - ctrl.y),
                                2 * u * (ctrl.x - from.x) + 2 * t * (to.x - ctrl.x))
                let len = b.height * (0.38 - 0.12 * t)
                for side: CGFloat in [-1, 1] {
                    let a = dir + side * 0.85
                    let tip = CGPoint(x: p.x + cos(a) * len, y: p.y + sin(a) * len)
                    let mid = CGPoint(x: (p.x + tip.x) / 2, y: (p.y + tip.y) / 2)
                    let nx = -sin(a) * len * 0.3, ny = cos(a) * len * 0.3
                    leaves.move(to: p)
                    leaves.addQuadCurve(to: tip, control: CGPoint(x: mid.x + nx, y: mid.y + ny))
                    leaves.addQuadCurve(to: p, control: CGPoint(x: mid.x - nx, y: mid.y - ny))
                }
            }
            art.fills.append((leaves, 0.42))
        case 9: // луна и звёзды
            let r = b.height * 0.42
            let moon = Path(ellipseIn: circle(cx + b.width * 0.08, cy, r))
                .subtracting(Path(ellipseIn: circle(cx - b.width * 0.06, cy - r * 0.18, r * 0.92)))
            art.fills.append((moon, 0.6))
            var stars = Path()
            let points: [(CGFloat, CGFloat, CGFloat)] = [
                (0.05, 0.30, 0.018), (0.18, 0.72, 0.012), (0.30, 0.10, 0.012), (0.38, 0.50, 0.02),
                (0.92, 0.14, 0.016), (0.97, 0.62, 0.012), (0.22, 0.42, 0.009), (0.86, 0.94, 0.010), (0.06, 0.95, 0.014),
            ]
            for (x, y, s) in points {
                stars.addEllipse(in: circle(b.minX + b.width * x, b.minY + b.height * y, w * s * (tiny ? 2 : 1)))
            }
            art.fills.append((stars, 0.6))
        case 10: // арки
            let count = n - 2
            let bottom = tiny ? b.maxY : h
            for i in 0..<count {
                let t = CGFloat(i) / CGFloat(count)
                let half = b.width * 0.40 * (1 - t)
                let top = b.minY + b.height * 0.62 * t
                art.lines.move(to: CGPoint(x: cx - half, y: bottom))
                art.lines.addLine(to: CGPoint(x: cx - half, y: top + half))
                art.lines.addArc(center: CGPoint(x: cx, y: top + half), radius: half,
                                 startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                art.lines.addLine(to: CGPoint(x: cx + half, y: bottom))
            }
        case 11: // дождь
            let cols = tiny ? 5 : 11, rows = tiny ? 3 : 5
            let dx = b.width / CGFloat(cols), dy = b.height / CGFloat(rows)
            for r in 0..<rows {
                for c in 0..<cols {
                    let x = b.minX + (CGFloat(c) + (r % 2 == 0 ? 0.25 : 0.75)) * dx
                    let y = b.minY + CGFloat(r) * dy
                    let len = dy * (0.45 + 0.3 * CGFloat((c * 7 + r * 3) % 4) / 3)
                    art.lines.move(to: CGPoint(x: x + len * 0.35, y: y))
                    art.lines.addLine(to: CGPoint(x: x, y: y + len))
                }
            }
        case 12: // спираль
            let turns: CGFloat = tiny ? 3.5 : 6
            let steps = 240
            for s in 0...steps {
                let t = CGFloat(s) / CGFloat(steps)
                let a = t * turns * 2 * .pi
                let p = CGPoint(x: cx + cos(a) * b.height * 0.5 * t, y: cy + sin(a) * b.height * 0.5 * t)
                if s == 0 { art.lines.move(to: p) } else { art.lines.addLine(to: p) }
            }
        case 13: // ступени
            let steps = 6
            let bottom = h, rise = (bottom - b.minY) / CGFloat(steps), run = w / CGFloat(steps)
            for k in 0..<(tiny ? 3 : 5) {
                // каждая следующая лестница сдвинута по диагонали вниз
                let d = rise * 0.3 * CGFloat(k)
                art.lines.move(to: CGPoint(x: d, y: bottom + d))
                for i in 0..<steps {
                    let y = bottom - rise * CGFloat(i + 1) + d
                    art.lines.addLine(to: CGPoint(x: run * CGFloat(i) + d, y: y))
                    art.lines.addLine(to: CGPoint(x: run * CGFloat(i + 1) + d, y: y))
                }
            }
        case 14: // чешуя
            let r = w / (tiny ? 5 : 9)
            var row = 0
            var y = b.minY + r
            while y < h + r {
                var x = row % 2 == 0 ? 0 : r
                while x <= w + r {
                    for k in [1.0, 0.62, 0.28] as [CGFloat] {
                        art.lines.move(to: CGPoint(x: x - r * k, y: y))
                        art.lines.addArc(center: CGPoint(x: x, y: y), radius: r * k,
                                         startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                    }
                    x += r * 2
                }
                y += r
                row += 1
            }
        case 15: // солнце
            let r = b.height * 0.2
            art.fills.append((Path(ellipseIn: circle(cx, cy, r)), 0.55))
            let rays = tiny ? 14 : 32
            for i in 0..<rays {
                let a = CGFloat(i) / CGFloat(rays) * 2 * .pi
                let outer = b.height * (i % 2 == 0 ? 0.5 : 0.41)
                art.lines.move(to: CGPoint(x: cx + cos(a) * r * 1.3, y: cy + sin(a) * r * 1.3))
                art.lines.addLine(to: CGPoint(x: cx + cos(a) * outer, y: cy + sin(a) * outer))
            }
        case 16: // четверти круга
            let cols = tiny ? 3 : 5
            let s = b.width / CGFloat(cols)
            let rows = max(1, Int((b.height + s * 0.1) / s))
            for r in 0..<rows {
                for c in 0..<cols {
                    let x = b.minX + CGFloat(c) * s, y = b.maxY - CGFloat(rows - r) * s
                    let k = (c * 3 + r * 5) % 4
                    let corner = CGPoint(x: k == 0 || k == 3 ? x : x + s, y: k < 2 ? y : y + s)
                    var p = Path()
                    p.move(to: corner)
                    p.addArc(center: corner, radius: s, startAngle: .degrees(Double(k) * 90),
                             endAngle: .degrees(Double(k) * 90 + 90), clockwise: false)
                    p.closeSubpath()
                    art.fills.append((p, [0.5, 0.3, 0.18][(c + r * 2) % 3]))
                }
            }
        case 17: // звуковая волна
            let heights: [CGFloat] = [0.12, 0.26, 0.18, 0.42, 0.62, 0.38, 0.78, 1.0, 0.7, 0.88, 0.5, 0.64, 0.3, 0.4, 0.2, 0.1]
            let used = tiny ? [0.3, 0.65, 1.0, 0.65, 0.3] : heights
            let slot = b.width / CGFloat(used.count)
            var p = Path()
            for (i, v) in used.enumerated() {
                let bw = slot * 0.46, bh = max(bw, b.height * 0.9 * v)
                p.addRoundedRect(in: CGRect(x: b.minX + CGFloat(i) * slot + (slot - bw) / 2, y: cy - bh / 2, width: bw, height: bh),
                                 cornerSize: CGSize(width: bw / 2, height: bw / 2))
            }
            art.fills.append((p, 0.55))
        case 18: // рельеф
            let c = CGPoint(x: w * 0.64, y: tiny ? cy : h - b.height * 0.42)
            for i in 1...n {
                let base = b.height * 0.095 * CGFloat(i) * (tiny ? 1.3 : 1)
                for s in 0...72 {
                    let a = CGFloat(s) / 72 * 2 * .pi
                    let wobble = 1 + 0.16 * sin(a * 2 + 0.6) + 0.09 * sin(a * 3 + CGFloat(i) * 0.25) + 0.05 * cos(a * 5)
                    let p = CGPoint(x: c.x + cos(a) * base * wobble * 1.35, y: c.y + sin(a) * base * wobble)
                    if s == 0 { art.lines.move(to: p) } else { art.lines.addLine(to: p) }
                }
            }
        default: // орбиты
            let tilt: CGFloat = -0.35
            var planets = Path()
            let count = tiny ? 2 : 4
            for i in 1...count {
                let t = CGFloat(i) / CGFloat(count)
                let rx = b.width * 0.48 * t, ry = b.height * 0.36 * t
                func point(_ a: CGFloat) -> CGPoint {
                    let x = cos(a) * rx, y = sin(a) * ry
                    return CGPoint(x: cx + x * cos(tilt) - y * sin(tilt), y: cy + x * sin(tilt) + y * cos(tilt))
                }
                for s in 0...64 {
                    let p = point(CGFloat(s) / 64 * 2 * .pi)
                    if s == 0 { art.lines.move(to: p) } else { art.lines.addLine(to: p) }
                }
                let p = point(CGFloat(i) * 2.1 + 0.4)
                planets.addEllipse(in: circle(p.x, p.y, w * (tiny ? 0.05 : 0.014 + 0.006 * CGFloat(i % 3))))
            }
            planets.addEllipse(in: circle(cx, cy, b.height * 0.055))
            art.fills.append((planets, 0.75))
        }
        return art
    }
}

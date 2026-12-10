import SwiftUI

// MARK: - Sparkline

struct Sparkline: View {
    var values: [Double]
    var tint: Color
    var fill: Bool = true

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let maxV = max(values.max() ?? 1, 1)
            let minV = min(values.min() ?? 0, maxV)
            let span = max(maxV - minV, 1)
            let step = values.count > 1 ? w / CGFloat(values.count - 1) : w

            ZStack {
                if fill, values.count > 1 {
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: h))
                        for (i, v) in values.enumerated() {
                            let x = CGFloat(i) * step
                            let y = h - CGFloat((v - minV) / span) * (h - 4) - 2
                            p.addLine(to: CGPoint(x: x, y: y))
                        }
                        p.addLine(to: CGPoint(x: w, y: h))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.0)],
                                         startPoint: .top, endPoint: .bottom))
                }
                Path { p in
                    for (i, v) in values.enumerated() {
                        let x = CGFloat(i) * step
                        let y = h - CGFloat((v - minV) / span) * (h - 4) - 2
                        if i == 0 { p.move(to: CGPoint(x: x, y: y)) }
                        else { p.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

// MARK: - 12 月收支柱状图

struct TrendChart: View {
    var data: [(Date, Double, Double)]
    var height: CGFloat = 168

    private var maxValue: Double {
        let m = data.flatMap { [$0.1, $0.2] }.max() ?? 0
        return max(m, 100)
    }

    var body: some View {
        VStack(spacing: 8) {
            Canvas { ctx, size in
                let w = size.width
                let h = size.height
                guard !data.isEmpty, w > 1 else { return }

                // 网格
                for i in 0..<4 {
                    let y = h * CGFloat(i) / 3
                    var grid = Path()
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: w, y: y))
                    ctx.stroke(grid, with: .color(Theme.lineSoft),
                               style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                }

                let slot = w / CGFloat(data.count)
                let top = maxValue * 1.12
                let barW = min(11, slot * 0.24)
                let gap = max(2, barW * 0.30)

                for (idx, item) in data.enumerated() {
                    let incH = max(2, CGFloat(item.1 / top) * h)
                    let expH = max(2, CGFloat(item.2 / top) * h)
                    let baseX = slot * CGFloat(idx) + slot * 0.5 - barW - gap / 2

                    let incRect = Path(roundedRect: CGRect(x: baseX, y: h - incH, width: barW, height: incH),
                                       cornerRadius: barW / 2)
                    ctx.fill(incRect, with: .linearGradient(
                        Gradient(colors: [Theme.blue, Theme.blue.opacity(0.68)]),
                        startPoint: CGPoint(x: 0, y: h - incH),
                        endPoint: CGPoint(x: 0, y: h)))

                    let expRect = Path(roundedRect: CGRect(x: baseX + barW + gap, y: h - expH,
                                                          width: barW, height: expH),
                                       cornerRadius: barW / 2)
                    ctx.fill(expRect, with: .linearGradient(
                        Gradient(colors: [Theme.sky, Theme.sky.opacity(0.5)]),
                        startPoint: CGPoint(x: 0, y: h - expH),
                        endPoint: CGPoint(x: 0, y: h)))
                }
            }
            .frame(height: height)

            HStack(spacing: 0) {
                ForEach(0..<data.count, id: \.self) { idx in
                    Text(monthLabel(data[idx].0))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Theme.inkFaint)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func monthLabel(_ d: Date) -> String {
        let m = Calendar.current.component(.month, from: d)
        return "\(m)月"
    }
}

// MARK: - 环形占比图

struct DonutChart: View {
    var slices: [(String, Double)]
    var lineWidth: CGFloat = 16
    var centerTitle: String = "本月支出"
    var centerValue: String = ""

    private var total: Double { max(slices.reduce(0) { $0 + $1.1 }, 0.0001) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.lineSoft, lineWidth: lineWidth)

            GeometryReader { geo in
                let size = min(geo.size.width, geo.size.height)
                let radius = (size - lineWidth) / 2
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                ZStack {
                    ForEach(0..<segments.count, id: \.self) { idx in
                        let seg = segments[idx]
                        Path { p in
                            p.addArc(center: center, radius: radius,
                                     startAngle: .degrees(seg.start + 1.4),
                                     endAngle: .degrees(seg.end - 1.4),
                                     clockwise: false)
                        }
                        .stroke(seg.color,
                                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    }
                }
            }

            VStack(spacing: 3) {
                Text(centerTitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.inkFaint)
                Text(centerValue)
                    .font(.num(17, .bold))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
            }
        }
    }

    private struct Seg { var start: Double; var end: Double; var color: Color }

    private var segments: [Seg] {
        var out: [Seg] = []
        var cursor: Double = -90
        for (i, s) in slices.enumerated() {
            let sweep = s.1 / total * 360
            out.append(Seg(start: cursor, end: cursor + sweep, color: Theme.donut[i % Theme.donut.count]))
            cursor += sweep
        }
        return out
    }
}

// MARK: - 横向占比条

struct RatioBar: View {
    var label: String
    var value: Double
    var ratio: Double
    var tint: Color
    var symbol: String

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 14)
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink2)
                Spacer()
                Text(Fmt.amount(value))
                    .font(.num(12, .semibold))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                Text("\(Int(ratio * 100))%")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.inkFaint)
                    .frame(width: 34, alignment: .trailing)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.lineSoft)
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(0.55), tint],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(3, min(1, ratio) * geo.size.width))
                }
            }
            .frame(height: 6)
        }
    }
}

// MARK: - 预算环

struct BudgetRing: View {
    var progress: Double
    var tint: Color
    var size: CGFloat = 78
    var label: String

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.lineSoft, lineWidth: 8)
            Circle()
                .trim(from: 0, to: min(1, max(0.001, progress)))
                .stroke(
                    AngularGradient(colors: [tint.opacity(0.55), tint, tint.opacity(0.9)],
                                    center: .center),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(Int(progress * 100))%")
                    .font(.num(15, .bold))
                    .foregroundStyle(Theme.ink)
                Text(label)
                    .font(.system(size: 8.5))
                    .foregroundStyle(Theme.inkFaint)
            }
        }
        .frame(width: size, height: size)
    }
}

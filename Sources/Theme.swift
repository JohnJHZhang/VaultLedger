import SwiftUI

// MARK: - Palette (Apple minimalist + IT tech, blue & white, ink text)

enum Theme {
    static let ink       = Color(hex: 0x0A1222)
    static let ink2      = Color(hex: 0x2B3A50)
    static let inkSoft   = Color(hex: 0x6B7A90)
    static let inkFaint  = Color(hex: 0x9AA8BC)
    static let blue      = Color(hex: 0x2563EB)
    static let blueDeep  = Color(hex: 0x1D4ED8)
    static let blueInk   = Color(hex: 0x0F2C6B)
    static let sky       = Color(hex: 0x38BDF8)
    static let line      = Color(hex: 0xE3EAF5)
    static let lineSoft  = Color(hex: 0xEFF4FB)
    static let canvas    = Color(hex: 0xF3F7FD)
    static let card      = Color.white
    static let warn      = Color(hex: 0xE11D48)
    static let amber     = Color(hex: 0xF59E0B)
    static let ok        = Color(hex: 0x0EA5A5)

    static let brandGradient = LinearGradient(
        colors: [Color(hex: 0x1D4ED8), Color(hex: 0x2563EB), Color(hex: 0x38BDF8)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static let subtleGradient = LinearGradient(
        colors: [Color(hex: 0xEFF5FF), Color(hex: 0xF7FAFF)],
        startPoint: .top, endPoint: .bottom)

    static let donut: [Color] = [
        Color(hex: 0x1D4ED8), Color(hex: 0x2563EB), Color(hex: 0x3B82F6),
        Color(hex: 0x60A5FA), Color(hex: 0x38BDF8), Color(hex: 0x0EA5E9),
        Color(hex: 0x7DD3FC), Color(hex: 0x1E3A8A), Color(hex: 0x94A3B8),
        Color(hex: 0xB6C4D8)
    ]
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

extension Font {
    static func num(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

// MARK: - Formatters

enum Fmt {
    static let money: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.groupingSeparator = ","
        f.usesGroupingSeparator = true
        return f
    }()

    static let moneyShort: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 0
        f.usesGroupingSeparator = true
        return f
    }()

    static func amount(_ v: Double) -> String {
        (money.string(from: NSNumber(value: v)) ?? "0.00")
    }

    static func compact(_ v: Double) -> String {
        let a = abs(v)
        if a >= 100_000_000 { return String(format: "%.2f亿", v / 100_000_000) }
        if a >= 10_000 { return String(format: "%.2f万", v / 10_000) }
        return (moneyShort.string(from: NSNumber(value: v)) ?? "0")
    }

    static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f
    }()

    static let dayFull: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f
    }()

    static let month: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f
    }()

    static let monthKey: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM"
        return f
    }()

    static let weekday: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEEE"
        return f
    }()

    static let iso: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()
}

// MARK: - Card / Field chrome

struct CardBG: ViewModifier {
    var radius: CGFloat = 16
    var padding: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
            .shadow(color: Color(hex: 0x16305C).opacity(0.05), radius: 12, x: 0, y: 6)
    }
}

extension View {
    func card(radius: CGFloat = 16, padding: CGFloat = 18) -> some View {
        modifier(CardBG(radius: radius, padding: padding))
    }

    func fieldBox(height: CGFloat = 38) -> some View {
        self
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 11)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: 0xF8FBFF))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    var fullWidth: Bool = false
    var height: CGFloat = 38
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.brandGradient)
                    .opacity(configuration.isPressed ? 0.82 : 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: Theme.blue.opacity(configuration.isPressed ? 0.15 : 0.28),
                    radius: configuration.isPressed ? 4 : 10, x: 0, y: configuration.isPressed ? 2 : 5)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct GhostButtonStyle: ButtonStyle {
    var height: CGFloat = 34
    var tint: Color = Theme.ink2
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 14)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(configuration.isPressed ? Color(hex: 0xE9F1FC) : Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
    }
}

// MARK: - Segmented pill

struct PillSegment<T: Hashable>: View {
    var items: [(T, String)]
    @Binding var selection: T
    var namespace: Namespace.ID
    var tint: (T) -> Color = { _ in Theme.blue }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.0) { item in
                let selected = selection == item.0
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        selection = item.0
                    }
                } label: {
                    Text(item.1)
                        .font(.system(size: 13, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Color.white : Theme.inkSoft)
                        .padding(.horizontal, 16)
                        .frame(height: 28)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(tint(item.0))
                                    .matchedGeometryEffect(id: "seg", in: namespace)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color(hex: 0xEFF4FC))
        )
    }
}

// MARK: - Logo

/// 应用标识（与应用图标同构）：信任蓝底板 + 递增白柱 + 青色上升折线
struct LogoMark: View {
    var size: CGFloat = 34
    var showsShadow: Bool = true

    private var radius: CGFloat { size * 0.255 }
    private var detailed: Bool { size >= 30 }

    var body: some View {
        ZStack {
            // 底板：深蓝 → 科技蓝
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(hex: 0x06122E), Color(hex: 0x0C255E),
                             Color(hex: 0x1945C8), Color(hex: 0x2C74F2)],
                    startPoint: .bottomLeading, endPoint: .topTrailing))

            // 右上光晕
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(RadialGradient(
                    colors: [Color(hex: 0x86CCFF, alpha: detailed ? 0.42 : 0.26), .clear],
                    center: UnitPoint(x: 0.84, y: 0.14),
                    startRadius: 0, endRadius: size * 0.72))

            // 三个递增柱 + 折线
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let barW = w * 0.115
                let gap = w * 0.062
                let baseline = h * 0.655
                let groupW = barW * 3 + gap * 2
                let startX = (w - groupW) / 2
                let hs: [CGFloat] = [h * 0.20, h * 0.32, h * 0.44]

                ZStack(alignment: .topLeading) {
                    ForEach(0..<3, id: \.self) { i in
                        RoundedRectangle(cornerRadius: barW * 0.34, style: .continuous)
                            .fill(LinearGradient(colors: [.white, Color(hex: 0xDDECFF)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: barW, height: hs[i])
                            .position(x: startX + CGFloat(i) * (barW + gap) + barW / 2,
                                      y: baseline - hs[i] / 2)
                    }

                    // 上升折线（折点落在柱顶，末段冲出右上）
                    TrendLine(nodes: [
                        CGPoint(x: startX + barW / 2, y: baseline - hs[0]),
                        CGPoint(x: startX + barW + gap + barW / 2, y: baseline - hs[1]),
                        CGPoint(x: startX + (barW + gap) * 2 + barW / 2, y: baseline - hs[2])
                    ], tailOffset: CGSize(width: w * 0.115, height: h * 0.105))
                    .stroke(Color(hex: 0x62E4FF),
                            style: StrokeStyle(lineWidth: max(1.1, w * 0.062),
                                               lineCap: .round, lineJoin: .round))
                    .shadow(color: Color(hex: 0x62E4FF, alpha: detailed ? 0.65 : 0),
                            radius: size * 0.055)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))

            // 玻璃内描边
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.10)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: max(0.8, size * 0.022))
        }
        .frame(width: size, height: size)
        .shadow(color: showsShadow ? Color(hex: 0x0C255E, alpha: 0.42) : .clear,
                radius: size * 0.16, x: 0, y: size * 0.07)
    }
}

/// 上升折线形状（用于 LogoMark）
struct TrendLine: Shape {
    var nodes: [CGPoint]
    var tailOffset: CGSize

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard let first = nodes.first, let last = nodes.last else { return p }
        p.move(to: first)
        for n in nodes.dropFirst() { p.addLine(to: n) }
        p.addLine(to: CGPoint(x: last.x + tailOffset.width,
                              y: last.y + tailOffset.height))
        return p
    }
}

/// 品牌渐变的圆形徽标（用于空状态、封面等）
struct BrandBadge: View {
    var size: CGFloat = 64
    var body: some View {
        LogoMark(size: size)
    }
}

/// 品牌文字标（Logo + 名称）
struct BrandLockup: View {
    var size: CGFloat = 34
    var titleColor: Color = Theme.ink
    var subtitleColor: Color = Theme.inkFaint

    var body: some View {
        HStack(spacing: size * 0.30) {
            LogoMark(size: size)
            VStack(alignment: .leading, spacing: size * 0.03) {
                Text("VaultLedger")
                    .font(.system(size: size * 0.44, weight: .bold))
                    .foregroundStyle(titleColor)
                    .tracking(-0.2)
                Text("加密个人记账")
                    .font(.system(size: size * 0.285, weight: .medium))
                    .foregroundStyle(subtitleColor)
                    .tracking(0.9)
            }
        }
    }
}

/// 品牌渐变（与应用图标主色一致）
extension Theme {
    static let logoGradient = LinearGradient(
        colors: [Color(hex: 0x06122E), Color(hex: 0x0C255E),
                 Color(hex: 0x1945C8), Color(hex: 0x2C74F2)],
        startPoint: .bottomLeading, endPoint: .topTrailing)

    static let accentCyan = Color(hex: 0x62E4FF)
}

struct ShieldShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to: CGPoint(x: w / 2, y: 0))
        p.addLine(to: CGPoint(x: w, y: h * 0.16))
        p.addLine(to: CGPoint(x: w, y: h * 0.55))
        p.addQuadCurve(to: CGPoint(x: w / 2, y: h), control: CGPoint(x: w * 0.86, y: h * 0.86))
        p.addQuadCurve(to: CGPoint(x: 0, y: h * 0.55), control: CGPoint(x: w * 0.14, y: h * 0.86))
        p.addLine(to: CGPoint(x: 0, y: h * 0.16))
        p.closeSubpath()
        return p
    }
}

// MARK: - Small pieces

struct SectionTitle: View {
    var title: String
    var subtitle: String? = nil
    var trailing: AnyView? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                if let s = subtitle {
                    Text(s).font(.system(size: 11.5)).foregroundStyle(Theme.inkFaint)
                }
            }
            Spacer()
            if let trailing { trailing }
        }
    }
}

struct IconBadge: View {
    var symbol: String
    var tint: Color
    var size: CGFloat = 34
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(tint.opacity(0.10))
            Image(systemName: symbol)
                .font(.system(size: size * 0.44, weight: .medium))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
    }
}

struct TagChip: View {
    var text: String
    var tint: Color = Theme.blue
    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
                Capsule().fill(tint.opacity(0.10))
            )
    }
}

struct EmptyHint: View {
    var symbol: String
    var title: String
    var detail: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Theme.inkFaint)
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink2)
            Text(detail).font(.system(size: 11.5)).foregroundStyle(Theme.inkFaint)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
    }
}

struct ProgressTrack: View {
    var progress: Double
    var tint: Color
    var height: CGFloat = 7
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.lineSoft)
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.85), tint],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, min(1, progress)) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}

// MARK: - 数字输入框（绑定 Double）

struct NumField: View {
    @Binding var value: Double
    var width: CGFloat = 54
    var height: CGFloat = 26
    var suffix: String? = nil
    var placeholder: String = "0"

    @State private var text: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 2) {
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.num(10.5, .medium))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .focused($focused)
            if let suffix {
                Text(suffix)
                    .font(.system(size: 8.5))
                    .foregroundStyle(Theme.inkFaint)
            }
        }
        .padding(.horizontal, 5)
        .frame(width: width, height: height)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(focused ? Theme.blue.opacity(0.07) : Color(hex: 0xF8FBFF))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(focused ? Theme.blue.opacity(0.5) : Theme.line, lineWidth: 1)
        )
        .onAppear { text = format(value) }
        .onChange(of: value) { v in
            if Double(text) != v { text = format(v) }
        }
        .onChange(of: text) { t in
            let filtered = filter(t)
            if filtered != t { text = filtered; return }
            let parsed = Double(filtered) ?? 0
            if parsed != value { value = parsed }
        }
        .onChange(of: focused) { f in
            if !f { text = format(value) }
        }
    }

    private func filter(_ s: String) -> String {
        var out = s.filter { "0123456789.".contains($0) }
        if out.components(separatedBy: ".").count > 2 { out = String(out.dropLast()) }
        if out.count > 12 { out = String(out.prefix(12)) }
        return out
    }

    private func format(_ v: Double) -> String {
        if v == v.rounded() { return String(format: "%.0f", v) }
        let s = String(format: "%.4f", v)
        var t = s
        while t.hasSuffix("0") { t.removeLast() }
        if t.hasSuffix(".") { t.removeLast() }
        return t
    }
}

import SwiftUI
import AppKit
import AirNetCore

// MARK: - Brand Palette & Design Tokens

enum AirNetPalette {
    static let cyan = Color(red: 0.055, green: 0.647, blue: 0.914)      // #0EA5E9
    static let sky = Color(red: 0.220, green: 0.741, blue: 0.973)       // #38BDF8
    static let indigo = Color(red: 0.388, green: 0.400, blue: 0.945)    // #6366F1
    static let emerald = Color(red: 0.063, green: 0.725, blue: 0.506)   // #10B981
    static let amber = Color(red: 0.961, green: 0.620, blue: 0.043)     // #F59E0B
    static let rose = Color(red: 0.957, green: 0.247, blue: 0.369)      // #F43F5E

    static let brandGradient = LinearGradient(
        colors: [sky, cyan, indigo],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let emeraldGradient = LinearGradient(
        colors: [Color(red: 0.204, green: 0.827, blue: 0.600), emerald],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func delayColor(_ ms: Int) -> Color {
        if ms < 130 { return emerald }
        if ms < 320 { return amber }
        return rose
    }
}

// MARK: - Brand Icon Loader

enum BrandIcon {
    static func appIconNSImage() -> NSImage? {
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("Icons/AppIcon-256.png"),
            Bundle.main.resourceURL?.appendingPathComponent("AppIcon.icns"),
            URL(fileURLWithPath: "/opt/AirNet/Resources/Icons/AppIcon-256.png")
        ]
        for url in candidates.compactMap({ $0 }) {
            if let img = NSImage(contentsOf: url) {
                return img
            }
        }
        return nil
    }

    static func menuBarNSImage(dimmed: Bool = false) -> NSImage? {
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("Icons/MenuBarIcon@2x.png"),
            Bundle.main.resourceURL?.appendingPathComponent("Icons/MenuBarIcon.png"),
            URL(fileURLWithPath: "/opt/AirNet/Resources/Icons/MenuBarIcon@2x.png")
        ]
        for url in candidates.compactMap({ $0 }) {
            if let source = NSImage(contentsOf: url) {
                let targetSize = NSSize(width: 18, height: 18)
                guard dimmed else {
                    source.size = targetSize
                    source.isTemplate = true
                    return source
                }
                let result = NSImage(size: targetSize)
                result.lockFocus()
                source.draw(
                    in: NSRect(origin: .zero, size: targetSize),
                    from: NSRect(origin: .zero, size: source.size),
                    operation: .sourceOver,
                    fraction: 0.45
                )
                result.unlockFocus()
                result.isTemplate = true
                return result
            }
        }
        return nil
    }
}

struct AirNetBrandLogo: View {
    var size: CGFloat = 36
    var showGlow: Bool = false

    var body: some View {
        ZStack {
            if showGlow {
                Circle()
                    .fill(AirNetPalette.cyan.opacity(0.28))
                    .frame(width: size * 1.15, height: size * 1.15)
                    .blur(radius: size * 0.25)
            }
            if let nsImage = BrandIcon.appIconNSImage() {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
            } else {
                Image(systemName: "network")
                    .font(.system(size: size * 0.6))
                    .foregroundStyle(AirNetPalette.cyan)
                    .frame(width: size, height: size)
            }
        }
    }
}

// MARK: - Atmospheric Tech Backdrop

struct AirNetCanvasBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            if scheme == .dark {
                LinearGradient(
                    colors: [
                        Color(red: 0.043, green: 0.063, blue: 0.118),
                        Color(red: 0.055, green: 0.075, blue: 0.133),
                        Color(red: 0.039, green: 0.055, blue: 0.098)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Ambient cyan aurora top-right
                RadialGradient(
                    colors: [AirNetPalette.cyan.opacity(0.14), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 520
                )

                // Ambient indigo aura bottom-left
                RadialGradient(
                    colors: [AirNetPalette.indigo.opacity(0.12), .clear],
                    center: .bottomLeading,
                    startRadius: 20,
                    endRadius: 480
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.955, green: 0.972, blue: 0.996),
                        Color(red: 0.972, green: 0.980, blue: 0.996),
                        Color(red: 0.945, green: 0.960, blue: 0.990)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                RadialGradient(
                    colors: [AirNetPalette.sky.opacity(0.12), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 520
                )

                RadialGradient(
                    colors: [AirNetPalette.indigo.opacity(0.07), .clear],
                    center: .bottomLeading,
                    startRadius: 20,
                    endRadius: 460
                )
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Formatters

enum Formatters {
    static func bytes(_ count: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        formatter.countStyle = .binary
        return formatter.string(fromByteCount: max(0, count))
    }

    static func speed(_ bytesPerSec: Int64) -> String {
        "\(bytes(bytesPerSec))/s"
    }

    static func relativeDate(_ date: Date?) -> String {
        guard let date else { return "从未更新" }
        let fmt = RelativeDateTimeFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.unitsStyle = .short
        return fmt.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Modern Tech Components

struct PulsingStatusDot: View {
    let color: Color
    let isPulsing: Bool
    var size: CGFloat = 8

    @State private var animate = false

    var body: some View {
        ZStack {
            if isPulsing {
                Circle()
                    .fill(color.opacity(0.38))
                    .frame(width: size * 2.4, height: size * 2.4)
                    .scaleEffect(animate ? 1.15 : 0.65)
                    .opacity(animate ? 0.0 : 0.85)
                    .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false), value: animate)
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .shadow(color: isPulsing ? color.opacity(0.6) : .clear, radius: 3)
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .onAppear { animate = true }
    }
}

struct TargetBadge: View {
    let target: String

    private var tint: Color {
        let upper = target.uppercased()
        if upper == "DIRECT" { return AirNetPalette.emerald }
        if upper == "REJECT" || upper == "REJECT-DROP" { return AirNetPalette.rose }
        return AirNetPalette.cyan
    }

    private var display: String {
        let upper = target.uppercased()
        if upper == "DIRECT" { return "直连 DIRECT" }
        if upper == "REJECT" { return "屏蔽 REJECT" }
        return target
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(tint)
                .frame(width: 5, height: 5)
            Text(display)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .background(tint.opacity(0.14), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.28), lineWidth: 0.75))
        .foregroundStyle(tint)
    }
}

struct MatchTypeTag: View {
    let rawType: String

    private var label: String {
        RuleMatchType(rawValue: rawType.uppercased())?.displayName ?? rawType
    }

    var body: some View {
        Text(label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

struct LatencyPill: View {
    let delay: Int?
    let isTesting: Bool

    var body: some View {
        HStack(spacing: 5) {
            if isTesting {
                ProgressView()
                    .controlSize(.mini)
                Text("测速中")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            } else if let ms = delay {
                let color = AirNetPalette.delayColor(ms)
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                Text("\(ms) ms")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(color)
            } else {
                Text("未测速")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(pillBackground, in: Capsule())
        .overlay(Capsule().strokeBorder(pillBorder, lineWidth: 0.75))
    }

    private var pillBackground: Color {
        guard let ms = delay, !isTesting else { return Color.primary.opacity(0.06) }
        return AirNetPalette.delayColor(ms).opacity(0.13)
    }

    private var pillBorder: Color {
        guard let ms = delay, !isTesting else { return Color.primary.opacity(0.08) }
        return AirNetPalette.delayColor(ms).opacity(0.28)
    }
}

struct StatusPill: View {
    let isActive: Bool
    let activeText: String
    let inactiveText: String
    var activeColor: Color = AirNetPalette.emerald

    var body: some View {
        HStack(spacing: 4) {
            PulsingStatusDot(color: isActive ? activeColor : Color.secondary.opacity(0.55), isPulsing: isActive, size: 7)
            Text(isActive ? activeText : inactiveText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isActive ? .primary : .secondary)
        }
        .padding(.leading, 6)
        .padding(.trailing, 11)
        .padding(.vertical, 4)
        .background((isActive ? activeColor.opacity(0.12) : Color.primary.opacity(0.06)), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(isActive ? activeColor.opacity(0.32) : Color.primary.opacity(0.1), lineWidth: 0.75)
        )
    }
}

struct CardContainer<Content: View>: View {
    @Environment(\.colorScheme) private var scheme

    let accent: Color?
    let isHighlighted: Bool
    let padding: CGFloat
    let content: Content

    init(
        accent: Color? = nil,
        isHighlighted: Bool = false,
        padding: CGFloat = 16,
        @ViewBuilder content: () -> Content
    ) {
        self.accent = accent
        self.isHighlighted = isHighlighted
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        content
            .padding(padding)
            .background {
                ZStack {
                    shape.fill(scheme == .dark ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Color.white.opacity(0.76)))
                    if scheme == .dark {
                        shape.fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.06), Color.white.opacity(0.01)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                    if isHighlighted, let accent {
                        shape.fill(
                            LinearGradient(
                                colors: [accent.opacity(scheme == .dark ? 0.14 : 0.08), accent.opacity(0.01)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                }
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: borderColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: isHighlighted ? 1.25 : 1.0
                )
            )
            .shadow(
                color: (isHighlighted && accent != nil)
                    ? accent!.opacity(scheme == .dark ? 0.16 : 0.10)
                    : Color.black.opacity(scheme == .dark ? 0.25 : 0.05),
                radius: isHighlighted ? 12 : 8,
                y: 4
            )
    }

    private var borderColors: [Color] {
        if isHighlighted, let accent {
            return [accent.opacity(0.65), accent.opacity(0.18)]
        }
        return scheme == .dark
            ? [Color.white.opacity(0.16), Color.white.opacity(0.04)]
            : [Color.white.opacity(0.9), Color.black.opacity(0.07)]
    }
}

struct TrafficSparkline: View {
    let samples: [MihomoTrafficSample]

    var body: some View {
        Canvas { context, size in
            guard samples.count > 1, size.width > 10, size.height > 10 else { return }

            // Subtle horizontal gridlines
            for ratio in [0.25, 0.5, 0.75] {
                let y = size.height * ratio
                var grid = Path()
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(
                    grid,
                    with: .color(Color.primary.opacity(0.06)),
                    style: StrokeStyle(lineWidth: 0.75, dash: [4, 4])
                )
            }

            let maxVal = max(
                Double(samples.map { max($0.down, $0.up) }.max() ?? 1024),
                1024.0
            )
            let stepX = size.width / CGFloat(samples.count - 1)

            func smoothPoints(for values: [Int64]) -> [CGPoint] {
                values.enumerated().map { idx, val in
                    let x = CGFloat(idx) * stepX
                    let ratio = min(1.0, Double(val) / maxVal)
                    let y = size.height - CGFloat(ratio) * (size.height - 10) - 4
                    return CGPoint(x: x, y: y)
                }
            }

            func smoothCurve(points: [CGPoint]) -> Path {
                var path = Path()
                guard let first = points.first else { return path }
                path.move(to: first)
                for i in 1..<points.count {
                    let prev = points[i - 1]
                    let curr = points[i]
                    let mid = CGPoint(x: (prev.x + curr.x) * 0.5, y: (prev.y + curr.y) * 0.5)
                    path.addQuadCurve(to: mid, control: prev)
                    if i == points.count - 1 {
                        path.addLine(to: curr)
                    }
                }
                return path
            }

            let downPoints = smoothPoints(for: samples.map(\.down))
            let upPoints = smoothPoints(for: samples.map(\.up))

            let downStroke = smoothCurve(points: downPoints)
            var downFill = downStroke
            downFill.addLine(to: CGPoint(x: size.width, y: size.height))
            downFill.addLine(to: CGPoint(x: 0, y: size.height))
            downFill.closeSubpath()

            context.fill(
                downFill,
                with: .linearGradient(
                    Gradient(colors: [AirNetPalette.sky.opacity(0.32), AirNetPalette.cyan.opacity(0.02)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            context.stroke(downStroke, with: .color(AirNetPalette.sky), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))

            let upStroke = smoothCurve(points: upPoints)
            var upFill = upStroke
            upFill.addLine(to: CGPoint(x: size.width, y: size.height))
            upFill.addLine(to: CGPoint(x: 0, y: size.height))
            upFill.closeSubpath()

            context.fill(
                upFill,
                with: .linearGradient(
                    Gradient(colors: [AirNetPalette.emerald.opacity(0.18), AirNetPalette.emerald.opacity(0.0)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            context.stroke(upStroke, with: .color(AirNetPalette.emerald), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
        }
    }
}

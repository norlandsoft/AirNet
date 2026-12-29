import SwiftUI
import AppKit
import AirNetCore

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

    var body: some View {
        if let nsImage = BrandIcon.appIconNSImage() {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            Image(systemName: "network")
                .font(.system(size: size * 0.6))
                .foregroundStyle(.blue)
                .frame(width: size, height: size)
        }
    }
}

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

struct TargetBadge: View {
    let target: String

    private var tint: Color {
        let upper = target.uppercased()
        if upper == "DIRECT" { return .green }
        if upper == "REJECT" || upper == "REJECT-DROP" { return .red }
        return .blue
    }

    private var display: String {
        let upper = target.uppercased()
        if upper == "DIRECT" { return "直连 DIRECT" }
        if upper == "REJECT" { return "屏蔽 REJECT" }
        return target
    }

    var body: some View {
        Text(display)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14), in: Capsule())
            .foregroundStyle(tint)
            .lineLimit(1)
    }
}

struct MatchTypeTag: View {
    let rawType: String

    private var label: String {
        RuleMatchType(rawValue: rawType.uppercased())?.displayName ?? rawType
    }

    var body: some View {
        Text(label)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 4))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

struct StatusPill: View {
    let isActive: Bool
    let activeText: String
    let inactiveText: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isActive ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 8, height: 8)
            Text(isActive ? activeText : inactiveText)
                .font(.caption.weight(.medium))
                .foregroundStyle(isActive ? .primary : .secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.quaternary.opacity(0.6), in: Capsule())
    }
}

struct CardContainer<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(16)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }
}

struct TrafficSparkline: View {
    let samples: [MihomoTrafficSample]

    var body: some View {
        Canvas { context, size in
            guard samples.count > 1 else { return }
            let maxVal = max(
                Double(samples.map { max($0.down, $0.up) }.max() ?? 1024),
                1024.0
            )
            let stepX = size.width / CGFloat(samples.count - 1)

            func path(for values: [Int64]) -> Path {
                var p = Path()
                for (i, v) in values.enumerated() {
                    let x = CGFloat(i) * stepX
                    let ratio = min(1.0, Double(v) / maxVal)
                    let y = size.height - CGFloat(ratio) * (size.height - 6) - 3
                    if i == 0 {
                        p.move(to: CGPoint(x: x, y: y))
                    } else {
                        p.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                return p
            }

            let downPath = path(for: samples.map(\.down))
            let upPath = path(for: samples.map(\.up))

            context.stroke(downPath, with: .color(.blue), lineWidth: 2)
            context.stroke(upPath, with: .color(.green.opacity(0.85)), lineWidth: 1.5)
        }
    }
}

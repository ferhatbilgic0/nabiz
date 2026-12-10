import Charts
import SwiftUI

struct Card<Content: View>: View {
    let title: String
    let systemImage: String
    var trailing: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(title, systemImage: systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let trailing {
                    Text(trailing).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                }
            }
            content
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
    }
}

struct UsageBar: View {
    let value: Double // 0...1
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule().fill(Color.forLoad(value))
                    .frame(width: max(0, min(1, value)) * geo.size.width)
            }
        }
        .frame(height: height)
        .accessibilityValue(Text(String(format: "%.0f%%", value * 100)))
    }
}

struct KeyValueRow: View {
    let key: String
    let value: String
    var color: Color = .primary

    var body: some View {
        HStack {
            Text(key).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(color)
        }
        .font(.system(size: 12))
    }
}

struct Sparkline: View {
    let points: [(Date, Double)]
    var color: Color = .accentColor
    var yMax: Double? = nil

    var body: some View {
        Chart {
            ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                AreaMark(x: .value("t", p.0), y: .value("v", p.1))
                    .foregroundStyle(color.opacity(0.18))
                LineMark(x: .value("t", p.0), y: .value("v", p.1))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: 0...(yMax ?? max(1, (points.map(\.1).max() ?? 1) * 1.15)))
        .frame(height: 36)
    }
}

extension Color {
    static func forLoad(_ v: Double) -> Color {
        switch v {
        case ..<0.6: return .green
        case ..<0.85: return .orange
        default: return .red
        }
    }

    static func forTemp(_ c: Double) -> Color {
        switch c {
        case ..<70: return .primary
        case ..<90: return .orange
        default: return .red
        }
    }
}

func formatBytes(_ b: UInt64) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(clamping: b), countStyle: .memory)
}

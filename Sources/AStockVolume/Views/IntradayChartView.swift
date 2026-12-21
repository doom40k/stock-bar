import Charts
import SwiftUI

@MainActor
private final class ChartHoverState: ObservableObject {
    @Published var hoveredSlot: Int?
}

struct IntradayChartView: View {
    let points: [ChartComparisonPoint]
    let isExpanding: Bool
    let prevDateLabel: String

    @StateObject private var hoverState = ChartHoverState()

    private var accentColor: Color {
        isExpanding ? StockColors.up : StockColors.down
    }

    private var hoveredPoint: ChartComparisonPoint? {
        guard let slot = hoverState.hoveredSlot else { return nil }
        return points.first(where: { $0.slot == slot })
    }

    private var maxYValue: Double {
        let maxToday = points.compactMap(\.todayAmountYi).max() ?? 0
        let maxPrev = points.compactMap(\.prevAmountYi).max() ?? 0
        let rawMax = max(maxToday, maxPrev)
        return max(rawMax * 1.08, 1000)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            headerRow
            chartBody
        }
        .padding(13)
        .liquidGlassCard(cornerRadius: 14)
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            if let point = hoveredPoint {
                HStack(spacing: 6) {
                    Text(point.timeLabel)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.primary)

                    if let today = point.todayAmountYi {
                        Text("今 \(MarketFormatting.formatYiCompact(today))")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(accentColor)
                    }
                    if let prev = point.prevAmountYi {
                        Text("昨 \(MarketFormatting.formatYiCompact(prev))")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if let diff = point.diffYi {
                        let sign = diff >= 0 ? "+" : "-"
                        Text("\(sign)\(MarketFormatting.formatYiCompact(abs(diff)))")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(diff >= 0 ? StockColors.up : StockColors.down)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .liquidGlassPill()

                Spacer()
            } else {
                Text("分时累计成交额对比")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                HStack(spacing: 10) {
                    legendItem(label: "今日", color: accentColor, dashed: false)
                    legendItem(label: "昨日(\(String(prevDateLabel.suffix(5))))", color: .secondary.opacity(0.8), dashed: true)
                }
            }
        }
        .frame(height: 20)
    }

    private func legendItem(label: String, color: Color, dashed: Bool) -> some View {
        HStack(spacing: 4) {
            if dashed {
                Rectangle()
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                    .frame(width: 12, height: 1)
            } else {
                Capsule()
                    .fill(color)
                    .frame(width: 12, height: 2.4)
            }
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private var chartBody: some View {
        Chart {
            ForEach(points) { point in
                if let prev = point.prevAmountYi {
                    LineMark(
                        x: .value("时间", point.slot),
                        y: .value("昨日", prev),
                        series: .value("系列", "昨日")
                    )
                    .foregroundStyle(Color.secondary.opacity(0.62))
                    .lineStyle(StrokeStyle(lineWidth: 1.35, dash: [4, 3]))
                    .interpolationMethod(.monotone)
                }
            }

            ForEach(points) { point in
                if let today = point.todayAmountYi {
                    AreaMark(
                        x: .value("时间", point.slot),
                        y: .value("今日面积", today)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [accentColor.opacity(0.28), accentColor.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.monotone)

                    LineMark(
                        x: .value("时间", point.slot),
                        y: .value("今日", today),
                        series: .value("系列", "今日")
                    )
                    .foregroundStyle(accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                }
            }

            if let point = hoveredPoint {
                RuleMark(x: .value("选中", point.slot))
                    .foregroundStyle(Color.primary.opacity(0.28))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 2]))

                if let prev = point.prevAmountYi {
                    PointMark(
                        x: .value("时间", point.slot),
                        y: .value("昨日点", prev)
                    )
                    .symbolSize(26)
                    .foregroundStyle(Color.secondary)
                }

                if let today = point.todayAmountYi {
                    PointMark(
                        x: .value("时间", point.slot),
                        y: .value("今日点", today)
                    )
                    .symbolSize(40)
                    .foregroundStyle(accentColor)
                }
            }
        }
        .chartXScale(domain: 0...240)
        .chartYScale(domain: 0...maxYValue)
        .chartLegend(.hidden)
        .chartXAxis {
            AxisMarks(values: [0, 60, 120, 180, 240]) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                    .foregroundStyle(Color.primary.opacity(0.10))
                AxisValueLabel {
                    if let slot = value.as(Int.self) {
                        Text(TradingClock.timeLabel(forSlot: slot))
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Color.primary.opacity(0.08))
                AxisValueLabel {
                    if let yi = value.as(Double.self) {
                        Text(formatYAxis(yi))
                            .font(.system(size: 9.5).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            let plotFrame = geo[proxy.plotAreaFrame]
                            let relativeX = location.x - plotFrame.origin.x
                            if relativeX >= 0, relativeX <= plotFrame.width,
                               let slot: Int = proxy.value(atX: relativeX) {
                                hoverState.hoveredSlot = max(0, min(240, slot))
                            } else {
                                hoverState.hoveredSlot = nil
                            }
                        case .ended:
                            hoverState.hoveredSlot = nil
                        }
                    }
            }
        }
        .frame(height: 132)
    }

    private func formatYAxis(_ yi: Double) -> String {
        if yi <= 0 { return "0" }
        if yi >= 10_000 {
            return String(format: "%.1f万亿", yi / 10_000)
        }
        return String(format: "%.0f亿", yi)
    }
}

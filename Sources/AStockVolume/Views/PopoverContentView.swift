import AppKit
import SwiftUI

enum StockColors {
    /// A股习惯：红涨 / 放量
    static let up = Color(red: 0.92, green: 0.24, blue: 0.22)
    /// A股习惯：绿跌 / 缩量
    static let down = Color(red: 0.06, green: 0.68, blue: 0.37)
}

struct PopoverContentView: View {
    @ObservedObject var viewModel: MarketViewModel

    private var ambientAccent: Color {
        guard let snap = viewModel.snapshot else { return Color.accentColor }
        return snap.diffAmount >= 0 ? StockColors.up : StockColors.down
    }

    private let outerCornerRadius: CGFloat = 26
    private let cardCornerRadius: CGFloat = 14

    var body: some View {
        let outerShape = RoundedRectangle(cornerRadius: outerCornerRadius, style: .continuous)

        LiquidGlassContainer(spacing: 10) {
            VStack(spacing: 10) {
                headerBar

                if let snapshot = viewModel.snapshot {
                    heroVolumeCard(snapshot)
                    forecastCards(snapshot)
                    IntradayChartView(
                        points: snapshot.chartPoints,
                        isExpanding: snapshot.diffAmount >= 0,
                        prevDateLabel: snapshot.prevTradeDate
                    )
                    marketBreakdownCard(snapshot)
                } else if viewModel.isLoading {
                    loadingPlaceholder
                } else {
                    errorPlaceholder
                }

                if let error = viewModel.errorMessage, viewModel.snapshot != nil {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.orange)
                        Text(error)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .liquidGlassPill(tint: .orange.opacity(0.18))
                }

                footerBar
            }
            .padding(12)
        }
        .background {
            ZStack {
                // 真正的 behind-window 毛玻璃透底 + 极柔和的氛围光晕
                BehindWindowVibrancyView(material: .hudWindow, cornerRadius: outerCornerRadius)
                ambientLightLayer
            }
            .ignoresSafeArea()
        }
        .clipShape(outerShape)
        .overlay(
            outerShape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.45),
                            Color.white.opacity(0.10),
                            Color.white.opacity(0.20)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
        )
    }

    private var ambientLightLayer: some View {
        ZStack {
            RadialGradient(
                colors: [
                    ambientAccent.opacity(0.14),
                    ambientAccent.opacity(0.03),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 240
            )
            RadialGradient(
                colors: [
                    Color.white.opacity(0.10),
                    Color.clear
                ],
                center: .topLeading,
                startRadius: 0,
                endRadius: 200
            )
        }
        .allowsHitTesting(false)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 24, height: 24)
                    .liquidGlassCircle()

                Text("A股量能")
                    .font(.system(size: 14, weight: .semibold))
            }

            Spacer()

            Button {
                viewModel.manualRefresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .rotationEffect(.degrees(viewModel.isLoading ? 360 : 0))
                    .animation(
                        viewModel.isLoading
                            ? .linear(duration: 0.9).repeatForever(autoreverses: false)
                            : .default,
                        value: viewModel.isLoading
                    )
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary.opacity(0.82))
            .liquidGlassCircle()
            .help("立即刷新")
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Hero Card

    private func heroVolumeCard(_ snap: MarketSnapshot) -> some View {
        let isUp = snap.diffAmount >= 0
        let deltaColor = isUp ? StockColors.up : StockColors.down
        let verb = isUp ? "放量" : "缩量"
        let clampedProgress = min(max(snap.prevFullDayProgress, 0), 1.5)

        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text("沪深两市当前成交额")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("截至 \(snap.latestTimeLabel)")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary.opacity(0.8))
            }

            HStack(alignment: .center, spacing: 8) {
                Text(MarketFormatting.formatAmount(snap.currentTotalAmount))
                    .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary)

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: isUp ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 10.5, weight: .bold))
                    Text("\(verb) \(MarketFormatting.formatSignedAmount(snap.diffAmount))")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                }
                .foregroundStyle(deltaColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .liquidGlassPill(tint: deltaColor.opacity(0.24))
            }

            HStack(spacing: 6) {
                Text("较昨日同期 \(MarketFormatting.formatSignedPercent(snap.diffPercent))")
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(deltaColor)

                Text("·")
                    .foregroundStyle(.secondary.opacity(0.6))

                Text("昨日此时 \(MarketFormatting.formatAmount(snap.prevSameTimeAmount))")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            // 相对昨日全天玻璃进度条
            VStack(alignment: .leading, spacing: 5) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.09))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [deltaColor.opacity(0.7), deltaColor],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(5, geo.size.width * min(clampedProgress, 1.0)))
                            .shadow(color: deltaColor.opacity(0.35), radius: 3, x: 0, y: 0)
                    }
                }
                .frame(height: 5)

                HStack {
                    Text(String(format: "达昨日全天 %.1f%%", snap.prevFullDayProgress * 100))
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("昨日全天 \(MarketFormatting.formatAmount(snap.prevFullDayAmount))")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 2)
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: cardCornerRadius)
    }

    // MARK: - Forecast Cards

    private func forecastCards(_ snap: MarketSnapshot) -> some View {
        HStack(spacing: 10) {
            forecastTile(
                title: snap.isClosedDay ? "今日全天成交" : "预计全天 · 昨日节奏",
                amount: snap.estimatedByPrevDay,
                diffVsPrevFull: snap.estimatedByPrevDiff
            )

            forecastTile(
                title: snap.isClosedDay ? "昨日全天对比" : "预计全天 · 近\(snap.historyDayCount)日均线",
                amount: snap.isClosedDay ? snap.prevFullDayAmount : snap.estimatedByMultiDay,
                diffVsPrevFull: snap.isClosedDay ? nil : snap.estimatedByMultiDayDiff,
                subtitleOverride: snap.isClosedDay ? "较昨日 \(MarketFormatting.formatSignedPercent(snap.diffPercent))" : nil
            )
        }
    }

    private func forecastTile(
        title: String,
        amount: Double,
        diffVsPrevFull: Double?,
        subtitleOverride: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(MarketFormatting.formatAmount(amount))
                .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)

            if let subtitleOverride {
                Text(subtitleOverride)
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            } else if let diff = diffVsPrevFull {
                let color = diff >= 0 ? StockColors.up : StockColors.down
                Text("较昨全天 \(MarketFormatting.formatSignedAmount(diff))")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(color)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .liquidGlassCard(cornerRadius: cardCornerRadius)
    }

    // MARK: - Shanghai & Shenzhen Breakdown

    private func marketBreakdownCard(_ snap: MarketSnapshot) -> some View {
        VStack(spacing: 0) {
            indexRow(snap.shanghai, shortLabel: "沪市")
            Divider()
                .overlay(Color.primary.opacity(0.08))
                .padding(.horizontal, 12)
            indexRow(snap.shenzhen, shortLabel: "深市")
        }
        .liquidGlassCard(cornerRadius: cardCornerRadius)
    }

    private func indexRow(_ quote: IndexQuoteBrief, shortLabel: String) -> some View {
        let idxColor = quote.changePercent >= 0 ? StockColors.up : StockColors.down
        let volColor = quote.amountDiff >= 0 ? StockColors.up : StockColors.down

        return HStack(spacing: 8) {
            HStack(spacing: 6) {
                Text(shortLabel)
                    .font(.system(size: 12, weight: .semibold))
                Text(String(format: "%.2f", quote.price))
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(MarketFormatting.formatSignedPercent(quote.changePercent))
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(idxColor)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(MarketFormatting.formatAmount(quote.currentAmount))
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                Text("\(MarketFormatting.formatSignedAmount(quote.amountDiff)) (\(MarketFormatting.formatSignedPercent(quote.amountDiffPercent)))")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(volColor)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9.5)
    }

    // MARK: - States & Footer

    private var loadingPlaceholder: some View {
        VStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text("正在获取实时行情...")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .liquidGlassCard(cornerRadius: cardCornerRadius)
    }

    private var errorPlaceholder: some View {
        VStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
            Text(viewModel.errorMessage ?? "暂无数据")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("重试") {
                viewModel.manualRefresh()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .liquidGlassPill(interactive: true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .liquidGlassCard(cornerRadius: cardCornerRadius)
    }

    private var footerBar: some View {
        HStack {
            Spacer()
            Button("退出") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.primary.opacity(0.8))
            .padding(.horizontal, 12)
            .padding(.vertical, 4.5)
            .liquidGlassPill(interactive: true)
        }
        .padding(.top, 1)
    }
}

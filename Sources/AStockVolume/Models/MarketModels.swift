import Foundation

public enum MarketSessionState: Equatable, Sendable {
    case trading
    case lunchBreak
    case preOpen
    case closed

    public var label: String {
        switch self {
        case .trading: return "交易中"
        case .lunchBreak: return "午间休市"
        case .preOpen: return "集合竞价"
        case .closed: return "已收盘"
        }
    }

    public var shouldAutoRefresh: Bool {
        switch self {
        case .trading, .preOpen:
            return true
        case .lunchBreak, .closed:
            return false
        }
    }
}

public struct MinuteRecord: Equatable, Sendable {
    /// 连续交易分钟索引：0 (09:30) ... 120 (11:30/13:00) ... 240 (15:00)
    public let slot: Int
    /// 原始时间文本 "HH:MM"
    public let timeLabel: String
    /// 指数最新点位
    public let price: Double
    /// 当日累计成交量
    public let cumulativeVolume: Double
    /// 当日累计成交额（元）
    public let cumulativeAmount: Double
}

public struct IndexDaySeries: Equatable, Sendable {
    /// YYYYMMDD
    public let date: String
    /// 按 slot (0...240) 索引的记录（13:00 会与 11:30 合并到 slot 120）
    public let pointsBySlot: [Int: MinuteRecord]
    public let maxSlot: Int

    public var finalAmount: Double {
        pointsBySlot[maxSlot]?.cumulativeAmount ?? 0
    }

    public var finalVolume: Double {
        pointsBySlot[maxSlot]?.cumulativeVolume ?? 0
    }
}

public struct IndexQuoteBrief: Equatable, Sendable {
    public let code: String
    public let name: String
    public let price: Double
    public let prevClose: Double
    public let currentAmount: Double
    public let prevSameTimeAmount: Double
    public let quoteTimestamp: String?

    public var changePercent: Double {
        guard prevClose > 0 else { return 0 }
        return (price - prevClose) / prevClose * 100
    }

    public var amountDiff: Double {
        currentAmount - prevSameTimeAmount
    }

    public var amountDiffPercent: Double {
        guard prevSameTimeAmount > 0 else { return 0 }
        return amountDiff / prevSameTimeAmount * 100
    }
}

public struct ChartComparisonPoint: Identifiable, Equatable, Sendable {
    public var id: Int { slot }
    public let slot: Int
    public let timeLabel: String
    /// 单位：亿元
    public let todayAmountYi: Double?
    /// 单位：亿元
    public let prevAmountYi: Double?

    public var diffYi: Double? {
        guard let t = todayAmountYi, let p = prevAmountYi else { return nil }
        return t - p
    }
}

public struct MarketSnapshot: Equatable, Sendable {
    /// 最新交易日日期（格式化为 YYYY-MM-DD）
    public let tradeDate: String
    /// 上一交易日日期（格式化为 YYYY-MM-DD）
    public let prevTradeDate: String
    /// 最新数据对应的分钟标签，如 "10:20" 或 "15:00"
    public let latestTimeLabel: String
    /// 精确更新时间文本，如 "10:19:30"
    public let exactTimeLabel: String
    /// 市场交易状态
    public let sessionState: MarketSessionState

    /// 当前沪深两市累计成交额（元）
    public let currentTotalAmount: Double
    /// 上一交易日同一时刻累计成交额（元，已按当前分钟进度修正）
    public let prevSameTimeAmount: Double
    /// 上一交易日全天总成交额（元）
    public let prevFullDayAmount: Double

    /// 预计全天成交额（按昨日同比例外推，元）
    public let estimatedByPrevDay: Double
    /// 预计全天成交额（按近 N 日平均分时权重，元）
    public let estimatedByMultiDay: Double
    /// 用于均值计算的历史完整交易日数
    public let historyDayCount: Int

    /// 沪市 / 深市明细
    public let shanghai: IndexQuoteBrief
    public let shenzhen: IndexQuoteBrief

    /// 0...240 分时累计成交对比序列（用于折线图）
    public let chartPoints: [ChartComparisonPoint]

    /// 本次拉取时间
    public let fetchedAt: Date

    public var diffAmount: Double {
        currentTotalAmount - prevSameTimeAmount
    }

    public var diffPercent: Double {
        guard prevSameTimeAmount > 0 else { return 0 }
        return diffAmount / prevSameTimeAmount * 100
    }

    public var prevFullDayProgress: Double {
        guard prevFullDayAmount > 0 else { return 0 }
        return currentTotalAmount / prevFullDayAmount
    }

    public var estimatedByPrevDiff: Double {
        estimatedByPrevDay - prevFullDayAmount
    }

    public var estimatedByMultiDayDiff: Double {
        estimatedByMultiDay - prevFullDayAmount
    }

    public var isClosedDay: Bool {
        latestTimeLabel == "15:00"
    }
}

public enum MarketFormatting {
    /// 自动格式化成交额：>= 10000 亿显示 “X.XX 万亿”，否则显示 “X,XXX.X 亿”
    public static func formatAmount(_ yuan: Double) -> String {
        let yi = yuan / 1e8
        let absYi = abs(yi)
        if absYi >= 10_000 {
            return String(format: "%.2f 万亿", yi / 10_000)
        } else if absYi >= 100 {
            return String(format: "%.1f 亿", yi)
        } else {
            return String(format: "%.2f 亿", yi)
        }
    }

    /// 带正负号的增减格式化
    public static func formatSignedAmount(_ yuan: Double) -> String {
        let sign = yuan >= 0 ? "+" : "-"
        return "\(sign)\(formatAmount(abs(yuan)))"
    }

    public static func formatSignedPercent(_ pct: Double) -> String {
        String(format: "%+.2f%%", pct)
    }

    public static func formatYiCompact(_ yi: Double) -> String {
        if abs(yi) >= 10_000 {
            return String(format: "%.2f万亿", yi / 10_000)
        } else {
            return String(format: "%.0f亿", yi)
        }
    }

    public static func formatDateYYYYMMDD(_ raw: String) -> String {
        guard raw.count == 8 else { return raw }
        let y = raw.prefix(4)
        let m = raw.dropFirst(4).prefix(2)
        let d = raw.suffix(2)
        return "\(y)-\(m)-\(d)"
    }
}

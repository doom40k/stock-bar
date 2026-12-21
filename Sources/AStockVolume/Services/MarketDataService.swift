import Foundation

public enum MarketDataError: LocalizedError, Sendable {
    case invalidURL
    case networkFailure(String)
    case parseFailure(String)
    case insufficientHistory

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "接口地址无效"
        case .networkFailure(let detail):
            return "网络请求失败：\(detail)"
        case .parseFailure(let detail):
            return "行情数据解析失败：\(detail)"
        case .insufficientHistory:
            return "历史分时数据不足，无法对比上一交易日"
        }
    }
}

public struct ParsedIndexPayload: Sendable {
    public let code: String
    public let name: String
    public let currentPrice: Double
    public let prevClose: Double
    public let quoteTimestamp: String?
    /// 按日期降序排列（index 0 为最新交易日）
    public let days: [IndexDaySeries]
}

public enum TradingClock {
    public static let shanghaiTimeZone = TimeZone(identifier: "Asia/Shanghai")!

    /// 将 "HHMM" 转换为连续交易分钟 slot (0...240)
    /// 09:30 -> 0 ... 11:30 -> 120, 13:00 -> 120 ... 15:00 -> 240
    public static func slot(forHHMM hhmm: String) -> Int? {
        guard hhmm.count == 4,
              let hour = Int(hhmm.prefix(2)),
              let minute = Int(hhmm.suffix(2)) else {
            return nil
        }
        let totalMinutes = hour * 60 + minute
        let morningStart = 9 * 60 + 30   // 570
        let morningEnd = 11 * 60 + 30    // 690
        let afternoonStart = 13 * 60     // 780
        let afternoonEnd = 15 * 60       // 900

        if totalMinutes >= morningStart && totalMinutes <= morningEnd {
            return totalMinutes - morningStart
        }
        if totalMinutes >= afternoonStart && totalMinutes <= afternoonEnd {
            return 120 + (totalMinutes - afternoonStart)
        }
        return nil
    }

    /// 将连续 slot (0...240) 还原为 "HH:MM"
    public static func timeLabel(forSlot slot: Int) -> String {
        let clamped = max(0, min(240, slot))
        let totalMinutes: Int
        if clamped <= 120 {
            totalMinutes = 9 * 60 + 30 + clamped
        } else {
            totalMinutes = 13 * 60 + (clamped - 120)
        }
        return String(format: "%02d:%02d", totalMinutes / 60, totalMinutes % 60)
    }

    public static func currentSessionState(now: Date = Date(), latestTradeDateYYYYMMDD: String?) -> MarketSessionState {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = shanghaiTimeZone
        let comps = cal.dateComponents([.year, .month, .day, .weekday, .hour, .minute], from: now)
        let weekday = comps.weekday ?? 1 // 1=Sun, 7=Sat
        if weekday == 1 || weekday == 7 {
            return .closed
        }

        let todayStr = String(format: "%04d%02d%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
        let hhmm = (comps.hour ?? 0) * 100 + (comps.minute ?? 0)

        // 如果接口最新交易日不是今天（例如节假日），9:30 以后直接显示休市/已收盘
        if let latest = latestTradeDateYYYYMMDD, latest != todayStr, hhmm >= 930 {
            return .closed
        }

        if hhmm >= 915 && hhmm < 930 {
            return .preOpen
        }
        if (hhmm >= 930 && hhmm <= 1130) || (hhmm >= 1300 && hhmm <= 1500) {
            return .trading
        }
        if hhmm > 1130 && hhmm < 1300 {
            return .lunchBreak
        }
        return .closed
    }

    /// 根据腾讯 qt[30] 时间戳（YYYYMMDDHHMMSS）计算最新一根分钟柱的已完成比例 (0.0...1.0)
    /// 例如 10:19:30 时，最新分钟柱标为 1020，此时已完成 30/60 = 0.5
    public static func intraMinuteProgress(quoteTimestamp: String?, latestSlot: Int) -> Double {
        guard latestSlot > 0, latestSlot < 240, latestSlot != 120 else {
            return 1.0
        }
        guard let ts = quoteTimestamp, ts.count >= 14 else {
            return 1.0
        }
        let hhmmStart = ts.index(ts.startIndex, offsetBy: 8)
        let secStart = ts.index(ts.startIndex, offsetBy: 12)
        let secEnd = ts.index(ts.startIndex, offsetBy: 14)
        let hhmm = String(ts[hhmmStart..<secStart])
        guard let sec = Int(ts[secStart..<secEnd]),
              let qtSlot = slot(forHHMM: hhmm) else {
            return 1.0
        }

        // 当 qt 时间落在 latestSlot 的前一分钟（如 qt=10:19:30, bar=1020），说明第 latestSlot 分钟刚走了 sec 秒
        if qtSlot == latestSlot - 1 && sec > 0 && sec < 60 {
            return max(0.05, Double(sec) / 60.0)
        }
        return 1.0
    }

    public static func formatExactTime(quoteTimestamp: String?, fallbackTimeLabel: String) -> String {
        guard let ts = quoteTimestamp, ts.count >= 14 else {
            return fallbackTimeLabel
        }
        let hStart = ts.index(ts.startIndex, offsetBy: 8)
        let mStart = ts.index(ts.startIndex, offsetBy: 10)
        let sStart = ts.index(ts.startIndex, offsetBy: 12)
        let sEnd = ts.index(ts.startIndex, offsetBy: 14)
        return "\(ts[hStart..<mStart]):\(ts[mStart..<sStart]):\(ts[sStart..<sEnd])"
    }
}

public final class MarketDataService: @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 10
            config.timeoutIntervalForResource = 15
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.session = URLSession(configuration: config)
        }
    }

    public func fetchSnapshot(now: Date = Date()) async throws -> MarketSnapshot {
        async let shData = fetchRaw(code: "sh000001")
        async let szData = fetchRaw(code: "sz399106")

        let (rawSH, rawSZ) = try await (shData, szData)
        let parsedSH = try Self.parseTencentDayPayload(data: rawSH, code: "sh000001", fallbackName: "上证指数")
        let parsedSZ = try Self.parseTencentDayPayload(data: rawSZ, code: "sz399106", fallbackName: "深证综指")

        return try Self.buildSnapshot(sh: parsedSH, sz: parsedSZ, now: now)
    }

    private func fetchRaw(code: String) async throws -> Data {
        guard let url = URL(string: "https://web.ifzq.gtimg.cn/appstock/app/day/query?code=\(code)") else {
            throw MarketDataError.invalidURL
        }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw MarketDataError.networkFailure("HTTP \(http.statusCode)")
            }
            return data
        } catch let err as MarketDataError {
            throw err
        } catch {
            throw MarketDataError.networkFailure(error.localizedDescription)
        }
    }

    // MARK: - Parsing

    public static func parseTencentDayPayload(data: Data, code: String, fallbackName: String) throws -> ParsedIndexPayload {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataNode = root["data"] as? [String: Any],
              let codeNode = dataNode[code] as? [String: Any],
              let dayItems = codeNode["data"] as? [[String: Any]] else {
            throw MarketDataError.parseFailure("缺少 \(code) 分时节点")
        }

        var parsedDays: [IndexDaySeries] = []
        for item in dayItems {
            guard let date = item["date"] as? String,
                  let lines = item["data"] as? [String],
                  !lines.isEmpty else { continue }

            var pointsBySlot: [Int: MinuteRecord] = [:]
            var maxSlot = 0

            for line in lines {
                let parts = line.split(separator: " ")
                guard parts.count >= 4 else { continue }
                let hhmm = String(parts[0])
                guard let slot = TradingClock.slot(forHHMM: hhmm),
                      let price = Double(parts[1]),
                      let cumVol = Double(parts[2]),
                      let cumAmt = Double(parts[3]) else { continue }

                let record = MinuteRecord(
                    slot: slot,
                    timeLabel: TradingClock.timeLabel(forSlot: slot),
                    price: price,
                    cumulativeVolume: cumVol,
                    cumulativeAmount: cumAmt
                )
                pointsBySlot[slot] = record
                if slot > maxSlot { maxSlot = slot }
            }

            if !pointsBySlot.isEmpty {
                parsedDays.append(IndexDaySeries(date: date, pointsBySlot: pointsBySlot, maxSlot: maxSlot))
            }
        }

        // 确保按日期降序排列（最新日期在 index 0）
        parsedDays.sort { $0.date > $1.date }
        guard !parsedDays.isEmpty else {
            throw MarketDataError.parseFailure("\(code) 分时列表为空")
        }

        var name = fallbackName
        var currentPrice = parsedDays[0].pointsBySlot[parsedDays[0].maxSlot]?.price ?? 0
        var prevClose = parsedDays.count > 1 ? (parsedDays[1].pointsBySlot[parsedDays[1].maxSlot]?.price ?? currentPrice) : currentPrice
        var quoteTimestamp: String?

        if let qtNode = codeNode["qt"] as? [String: Any],
           let qtArr = qtNode[code] as? [Any] {
            if qtArr.count > 1, let n = qtArr[1] as? String, !n.isEmpty {
                name = n
            }
            if qtArr.count > 3, let p = Double("\(qtArr[3])"), p > 0 {
                currentPrice = p
            }
            if qtArr.count > 4, let pc = Double("\(qtArr[4])"), pc > 0 {
                prevClose = pc
            }
            if qtArr.count > 30 {
                let ts = "\(qtArr[30])"
                if ts.count >= 14 { quoteTimestamp = ts }
            }
        }

        return ParsedIndexPayload(
            code: code,
            name: name,
            currentPrice: currentPrice,
            prevClose: prevClose,
            quoteTimestamp: quoteTimestamp,
            days: parsedDays
        )
    }

    // MARK: - Aggregation & Forecasting

    public static func buildSnapshot(sh: ParsedIndexPayload, sz: ParsedIndexPayload, now: Date = Date()) throws -> MarketSnapshot {
        let shByDate = Dictionary(uniqueKeysWithValues: sh.days.map { ($0.date, $0) })
        let szByDate = Dictionary(uniqueKeysWithValues: sz.days.map { ($0.date, $0) })

        let commonDates = Set(shByDate.keys).intersection(szByDate.keys).sorted(by: >)
        guard commonDates.count >= 2 else {
            throw MarketDataError.insufficientHistory
        }

        let todayDate = commonDates[0]
        let prevDate = commonDates[1]
        let histDates = Array(commonDates.dropFirst())

        guard let shToday = shByDate[todayDate],
              let szToday = szByDate[todayDate],
              let shPrev = shByDate[prevDate],
              let szPrev = szByDate[prevDate] else {
            throw MarketDataError.insufficientHistory
        }

        // 取两市共同拥有的最新分钟槽位
        let latestSlot = min(shToday.maxSlot, szToday.maxSlot)
        let latestTimeLabel = TradingClock.timeLabel(forSlot: latestSlot)

        let quoteTs = sh.quoteTimestamp ?? sz.quoteTimestamp
        let sessionState = TradingClock.currentSessionState(now: now, latestTradeDateYYYYMMDD: todayDate)
        let progress = (sessionState == .trading)
            ? TradingClock.intraMinuteProgress(quoteTimestamp: quoteTs, latestSlot: latestSlot)
            : 1.0

        func amount(in series: IndexDaySeries, at slot: Int) -> Double {
            if let exact = series.pointsBySlot[slot] {
                return exact.cumulativeAmount
            }
            // 若某分钟缺失，向前回退最近已知点
            for s in stride(from: slot - 1, through: 0, by: -1) {
                if let prev = series.pointsBySlot[s] {
                    return prev.cumulativeAmount
                }
            }
            return 0
        }

        func interpolatedAmount(in series: IndexDaySeries, at slot: Int, progress: Double) -> Double {
            let cur = amount(in: series, at: slot)
            guard slot > 0, progress < 0.999 else { return cur }
            let prev = amount(in: series, at: slot - 1)
            return prev + (cur - prev) * progress
        }

        let shCurrentAmt = amount(in: shToday, at: latestSlot)
        let szCurrentAmt = amount(in: szToday, at: latestSlot)
        let currentTotalAmt = shCurrentAmt + szCurrentAmt

        let shPrevSameAmt = interpolatedAmount(in: shPrev, at: latestSlot, progress: progress)
        let szPrevSameAmt = interpolatedAmount(in: szPrev, at: latestSlot, progress: progress)
        let prevSameTimeAmt = shPrevSameAmt + szPrevSameAmt

        let prevFullDayAmt = shPrev.finalAmount + szPrev.finalAmount

        // 1) 按昨日节奏预测全天
        let estimatedByPrevDay: Double
        if latestSlot >= 240 || prevSameTimeAmt <= 0 {
            estimatedByPrevDay = currentTotalAmt
        } else {
            estimatedByPrevDay = prevFullDayAmt * (currentTotalAmt / prevSameTimeAmt)
        }

        // 2) 按近 N 个完整交易日平均分时占比预测全天
        var weights: [Double] = []
        for date in histDates {
            guard let shD = shByDate[date], let szD = szByDate[date] else { continue }
            let full = shD.finalAmount + szD.finalAmount
            guard full > 0 else { continue }
            let same = interpolatedAmount(in: shD, at: latestSlot, progress: progress)
                + interpolatedAmount(in: szD, at: latestSlot, progress: progress)
            let ratio = same / full
            if ratio > 0 && ratio <= 1.0 {
                weights.append(ratio)
            }
        }

        let estimatedByMultiDay: Double
        if latestSlot >= 240 || weights.isEmpty {
            estimatedByMultiDay = currentTotalAmt
        } else {
            let avgWeight = weights.reduce(0, +) / Double(weights.count)
            estimatedByMultiDay = avgWeight > 0 ? (currentTotalAmt / avgWeight) : estimatedByPrevDay
        }

        // 组装 0...240 分时累计成交额对比折线点（单位：亿元）
        var chartPoints: [ChartComparisonPoint] = []
        chartPoints.reserveCapacity(241)

        for slot in 0...240 {
            let prevAmt = amount(in: shPrev, at: slot) + amount(in: szPrev, at: slot)
            let todayAmt: Double? = (slot <= latestSlot)
                ? (amount(in: shToday, at: slot) + amount(in: szToday, at: slot))
                : nil

            chartPoints.append(
                ChartComparisonPoint(
                    slot: slot,
                    timeLabel: TradingClock.timeLabel(forSlot: slot),
                    todayAmountYi: todayAmt.map { $0 / 1e8 },
                    prevAmountYi: prevAmt > 0 ? prevAmt / 1e8 : nil
                )
            )
        }

        let shBrief = IndexQuoteBrief(
            code: "000001",
            name: sh.name,
            price: sh.currentPrice,
            prevClose: sh.prevClose,
            currentAmount: shCurrentAmt,
            prevSameTimeAmount: shPrevSameAmt,
            quoteTimestamp: sh.quoteTimestamp
        )

        let szBrief = IndexQuoteBrief(
            code: "399106",
            name: sz.name,
            price: sz.currentPrice,
            prevClose: sz.prevClose,
            currentAmount: szCurrentAmt,
            prevSameTimeAmount: szPrevSameAmt,
            quoteTimestamp: sz.quoteTimestamp
        )

        return MarketSnapshot(
            tradeDate: MarketFormatting.formatDateYYYYMMDD(todayDate),
            prevTradeDate: MarketFormatting.formatDateYYYYMMDD(prevDate),
            latestTimeLabel: latestTimeLabel,
            exactTimeLabel: TradingClock.formatExactTime(quoteTimestamp: quoteTs, fallbackTimeLabel: latestTimeLabel),
            sessionState: sessionState,
            currentTotalAmount: currentTotalAmt,
            prevSameTimeAmount: prevSameTimeAmt,
            prevFullDayAmount: prevFullDayAmt,
            estimatedByPrevDay: estimatedByPrevDay,
            estimatedByMultiDay: estimatedByMultiDay,
            historyDayCount: max(1, weights.count),
            shanghai: shBrief,
            shenzhen: szBrief,
            chartPoints: chartPoints,
            fetchedAt: now
        )
    }
}

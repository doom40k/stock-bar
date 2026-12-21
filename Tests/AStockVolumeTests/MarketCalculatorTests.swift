import Foundation
import XCTest
@testable import AStockVolume

final class MarketCalculatorTests: XCTestCase {
    func testTradingSlotMapping() {
        XCTAssertEqual(TradingClock.slot(forHHMM: "0930"), 0)
        XCTAssertEqual(TradingClock.slot(forHHMM: "1030"), 60)
        XCTAssertEqual(TradingClock.slot(forHHMM: "1130"), 120)
        XCTAssertEqual(TradingClock.slot(forHHMM: "1300"), 120)
        XCTAssertEqual(TradingClock.slot(forHHMM: "1400"), 180)
        XCTAssertEqual(TradingClock.slot(forHHMM: "1500"), 240)
        XCTAssertNil(TradingClock.slot(forHHMM: "1200"))

        XCTAssertEqual(TradingClock.timeLabel(forSlot: 0), "09:30")
        XCTAssertEqual(TradingClock.timeLabel(forSlot: 120), "11:30")
        XCTAssertEqual(TradingClock.timeLabel(forSlot: 121), "13:01")
        XCTAssertEqual(TradingClock.timeLabel(forSlot: 240), "15:00")
    }

    func testIntraMinuteProgress() {
        // qt at 10:19:30 while latest bar is 10:20 (slot 50) -> 0.5 progress
        let p = TradingClock.intraMinuteProgress(quoteTimestamp: "20261221101930", latestSlot: 50)
        XCTAssertEqual(p, 0.5, accuracy: 0.001)

        // Closed bar (15:00 = slot 240) -> 1.0
        XCTAssertEqual(TradingClock.intraMinuteProgress(quoteTimestamp: "20261221150000", latestSlot: 240), 1.0)
    }

    func testSnapshotAggregationAndForecast() throws {
        let shJSON = """
        {
          "code": 0,
          "data": {
            "sh000001": {
              "data": [
                {
                  "date": "20261221",
                  "data": [
                    "0930 3610.00 100 10000000000.0",
                    "0931 3620.00 200 30000000000.0"
                  ]
                },
                {
                  "date": "20261218",
                  "data": [
                    "0930 3600.00 100 10000000000.0",
                    "0931 3605.00 200 25000000000.0",
                    "1500 3610.00 900 500000000000.0"
                  ]
                }
              ],
              "qt": {
                "sh000001": ["1","上证指数","000001","3620.00","3610.00","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","20261221093100"]
              }
            }
          }
        }
        """.data(using: .utf8)!

        let szJSON = """
        {
          "code": 0,
          "data": {
            "sz399106": {
              "data": [
                {
                  "date": "20261221",
                  "data": [
                    "0930 2030.00 100 10000000000.0",
                    "0931 2040.00 200 30000000000.0"
                  ]
                },
                {
                  "date": "20261218",
                  "data": [
                    "0930 2020.00 100 10000000000.0",
                    "0931 2025.00 200 25000000000.0",
                    "1500 2030.00 900 500000000000.0"
                  ]
                }
              ],
              "qt": {
                "sz399106": ["51","深证综指","399106","2040.00","2030.00","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","0","20261221093100"]
              }
            }
          }
        }
        """.data(using: .utf8)!

        let sh = try MarketDataService.parseTencentDayPayload(data: shJSON, code: "sh000001", fallbackName: "上证指数")
        let sz = try MarketDataService.parseTencentDayPayload(data: szJSON, code: "sz399106", fallbackName: "深证综指")

        let snapshot = try MarketDataService.buildSnapshot(sh: sh, sz: sz)

        // Today at 09:31 = 300亿 + 300亿 = 600亿
        XCTAssertEqual(snapshot.currentTotalAmount, 60_000_000_000.0, accuracy: 1.0)
        // Prev at 09:31 = 250亿 + 250亿 = 500亿
        XCTAssertEqual(snapshot.prevSameTimeAmount, 50_000_000_000.0, accuracy: 1.0)
        // Diff = +100亿 (+20%)
        XCTAssertEqual(snapshot.diffAmount, 10_000_000_000.0, accuracy: 1.0)
        XCTAssertEqual(snapshot.diffPercent, 20.0, accuracy: 0.01)
        // Prev full day = 10000亿 -> Estimated full day = 10000亿 * (600/500) = 12000亿
        XCTAssertEqual(snapshot.estimatedByPrevDay, 1_200_000_000_000.0, accuracy: 1.0)
        XCTAssertEqual(snapshot.estimatedByMultiDay, 1_200_000_000_000.0, accuracy: 1.0)
        XCTAssertEqual(snapshot.chartPoints.count, 241)
    }
}

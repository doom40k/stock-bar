import Foundation
import SwiftUI

@MainActor
final class MarketViewModel: ObservableObject {
    @Published private(set) var snapshot: MarketSnapshot?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let service: MarketDataService
    private var pollingTask: Task<Void, Never>?
    private let tradingRefreshInterval: TimeInterval = 15
    private let idleStaleThreshold: TimeInterval = 45

    init(service: MarketDataService = MarketDataService()) {
        self.service = service
        startPolling()
    }

    deinit {
        pollingTask?.cancel()
    }

    func manualRefresh() {
        Task {
            await fetchLatest()
        }
    }

    func refreshIfStale() {
        guard !isLoading else { return }
        guard let last = snapshot?.fetchedAt else {
            manualRefresh()
            return
        }
        let session = TradingClock.currentSessionState(latestTradeDateYYYYMMDD: nil)
        let threshold = session.shouldAutoRefresh ? 8.0 : idleStaleThreshold
        if Date().timeIntervalSince(last) >= threshold {
            manualRefresh()
        }
    }

    private func startPolling() {
        pollingTask?.cancel()
        pollingTask = Task { [weak self] in
            guard let self else { return }
            await self.fetchLatest()

            while !Task.isCancelled {
                let state = TradingClock.currentSessionState(
                    latestTradeDateYYYYMMDD: self.snapshot?.tradeDate.replacingOccurrences(of: "-", with: "")
                )
                let sleepSeconds: UInt64 = state.shouldAutoRefresh ? UInt64(self.tradingRefreshInterval) : 60
                try? await Task.sleep(nanoseconds: sleepSeconds * 1_000_000_000)
                if Task.isCancelled { break }

                let currentState = TradingClock.currentSessionState(latestTradeDateYYYYMMDD: nil)
                if currentState.shouldAutoRefresh || self.snapshot == nil {
                    await self.fetchLatest()
                }
            }
        }
    }

    private func fetchLatest() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            let result = try await service.fetchSnapshot()
            self.snapshot = result
            self.errorMessage = nil
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
}

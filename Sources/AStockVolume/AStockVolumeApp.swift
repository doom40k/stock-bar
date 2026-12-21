import AppKit
import SwiftUI

@main
struct AStockVolumeApp: App {
    @StateObject private var viewModel = MarketViewModel()

    var body: some Scene {
        MenuBarExtra {
            PopoverContentView(viewModel: viewModel)
                .frame(width: 376)
                .onAppear {
                    viewModel.refreshIfStale()
                }
        } label: {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .symbolRenderingMode(.monochrome)
                .accessibilityLabel("A股量能")
        }
        .menuBarExtraStyle(.window)
    }
}

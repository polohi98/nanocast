import AppKit
import CalculatorEngine

@MainActor
final class CalculatorCoordinator {
    private let calcHistory: CalculatorHistoryStore
    private let paletteCoordinator: PaletteCoordinator
    private unowned let core: AppCore

    init(
        calcHistory: CalculatorHistoryStore, paletteCoordinator: PaletteCoordinator, core: AppCore
    ) {
        self.calcHistory = calcHistory
        self.paletteCoordinator = paletteCoordinator
        self.core = core
    }

    func loadRatesIfNeeded(_ feeds: Set<CurrencyFeed>) async {
        await core.currencyRates.refresh(feeds)
    }

    func refreshRates(_ feeds: Set<CurrencyFeed>) {
        Task { [rates = core.currencyRates] in await rates.refresh(feeds, force: true) }
    }

    func deleteAllHistory() async {
        guard
            await core.confirm(
                title: "Clear calculation history?",
                message: "Every past calculation goes. This can't be undone.",
                symbol: PaletteMode.calculatorHistory.systemImage,
                confirmTitle: "Clear History")
        else { return }
        calcHistory.clearAll()
    }

    private var format: CalcNumberFormat { core.calcNumberFormat }

    func copyCalculatorResult(_ result: CalcResult) {
        guard let entry = calcHistory.record(result) else { return }
        copyHistoryEntry(entry)
    }

    @discardableResult
    func putAnswerInSearchBar(_ result: CalcResult) -> Bool {
        guard result.canChain, !core.palette.isComposing, let entry = calcHistory.record(result)
        else { return false }
        core.palette.rewriteQuery(format.localized(entry.copyText))
        return true
    }

    func copyCalculationWithExpression(_ result: CalcResult) {
        guard let entry = calcHistory.record(result) else { return }
        paletteCoordinator.hidePalette(restoreFocus: false)
        let format = format
        Paster.copyPlainText(
            "\(format.localizedExpression(entry.expression)) = \(format.localized(entry.copyText))")
    }

    func copyHistoryEntry(_ entry: CalcHistoryEntry) {
        paletteCoordinator.hidePalette(restoreFocus: false)
        Paster.copyPlainText(format.localized(entry.copyText))
    }

    func copyHistoryExpression(_ entry: CalcHistoryEntry) {
        paletteCoordinator.hidePalette(restoreFocus: false)
        Paster.copyPlainText(format.localizedExpression(entry.expression))
    }
}

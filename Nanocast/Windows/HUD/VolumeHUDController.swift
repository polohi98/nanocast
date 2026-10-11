import AppKit
import SwiftUI

@MainActor
final class VolumeHUDController {
    private let settings: AppSettings
    private let presenter = HUDPresenter(
        anchor: .heightFraction(bottomFraction), dwell: Theme.Duration.volumeHUD,
        screen: { .underCursor })
    private let state = VolumeHUDState()

    init(settings: AppSettings) {
        self.settings = settings
    }

    func show(_ audio: SystemActionFeedback.Audio) {
        state.audio = audio
        if presenter.isShowing {
            presenter.extend()
        } else {
            let metrics = settings.interfaceSize.metrics
            presenter.show(
                VolumeHUDView(state: state).environment(\.metrics, metrics),
                size: CGSize(width: metrics.size.hudWidth, height: metrics.size.hudHeight))
        }
    }

    private static let bottomFraction: CGFloat = 0.12
}

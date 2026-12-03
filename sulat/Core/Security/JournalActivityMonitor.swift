import SwiftUI

/// Observes deliberate interaction across sheets in the same window without reading input contents.
struct JournalActivityMonitor: UIViewRepresentable {
    let journal: JournalSession
    func makeUIView(context: Context) -> ActivityView {
        let view = ActivityView(); view.journal = journal; view.isUserInteractionEnabled = false; return view
    }
    func updateUIView(_ view: ActivityView, context: Context) { view.journal = journal }
    static func dismantleUIView(_ view: ActivityView, coordinator: ()) { view.detach() }
    final class ActivityView: UIView, UIGestureRecognizerDelegate {
        weak var journal: JournalSession?
        private weak var observedWindow: UIWindow?
        private var monitors: [UIGestureRecognizer] = []
        override func didMoveToWindow() {
            super.didMoveToWindow(); detach()
            guard let window else { return }
            let tap = UITapGestureRecognizer(target: self, action: #selector(interaction))
            let pan = UIPanGestureRecognizer(target: self, action: #selector(interaction))
            for gesture in [tap, pan] {
                gesture.cancelsTouchesInView = false; gesture.delaysTouchesBegan = false; gesture.delaysTouchesEnded = false
                gesture.delegate = self; window.addGestureRecognizer(gesture)
            }
            monitors = [tap, pan]; observedWindow = window
        }
        func detach() {
            for gesture in monitors { observedWindow?.removeGestureRecognizer(gesture) }
            monitors = []; observedWindow = nil
        }
        @objc private func interaction() { journal?.noteInteraction() }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    }
}

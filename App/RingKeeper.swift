import DawnlineCore
import Foundation
import WidgetKit

/// Tells the widgets on the Home Screen what to show. Only when that has changed: iOS counts how often they are drawn.
@MainActor
final class RingKeeper {
    private var shown = RingStore.read()
    private var work: Task<Void, Never>?

    /// Several changes in a row are told at once, a moment later.
    func follow(_ data: AppData, calendar: Calendar) {
        work?.cancel()
        work = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { await tell(data, calendar: calendar) }
        }
    }

    /// Right now: a widget is drawn as soon as its button has done its work.
    func settle(_ data: AppData, calendar: Calendar) async {
        work?.cancel()
        await tell(data, calendar: calendar)
    }

    private func tell(_ data: AppData, calendar: Calendar) async {
        let now = Date.now, old = shown
        let new = await Task.detached(priority: .utility) { () -> Rings? in
            let rings = data.rings(from: now, calendar: calendar)
            if let old, old.shows(rings, at: now) { return nil }
            RingStore.write(rings)
            return rings
        }.value
        guard let new else { return }
        shown = new
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Someone has a widget, but it finds nothing: this copy of the app was signed in a way that lets them share nothing.
    static func isCutOff() async -> Bool {
        let count = await withCheckedContinuation { done in WidgetCenter.shared.getCurrentConfigurations { done.resume(returning: (try? $0.get())?.count ?? 0) } }
        return count > 0 && !RingStore.isConfirmed
    }
}

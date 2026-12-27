import SwiftUI

/// Only for tests, with "-stalls": when the screen stood still, how long, and whether the app was at work then or had to wait.
/// Much time at work means that Dawnline does too much. None, with many pages of memory fetched from the disk, means that the machine is short of memory.
@MainActor @Observable
final class StallMeter {
    static let shared = StallMeter()
    private(set) var text = "none"
    @ObservationIgnored private var all: [String] = []
    @ObservationIgnored private var last: (work: Double, fetched: Int)?

    func start() {
        guard last == nil else { return }
        last = Self.now
        Thread.detachNewThread {
            while true {
                let sent = Date.now, answer = DispatchSemaphore(value: 0)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { StallMeter.shared.arrived(after: Date.now.timeIntervalSince(sent)) }
                    answer.signal()
                }
                answer.wait()
                Thread.sleep(forTimeInterval: 0.05)
            }
        }
    }

    private func arrived(after wait: Double) {
        let now = Self.now, before = last ?? now
        last = now
        guard wait > 1 else { return }
        all.append(String(format: "%.1f s still, %.1f s at work, %d fetched", wait, now.work - before.work, now.fetched - before.fetched))
        text = all.suffix(12).joined(separator: "; ")
    }

    /// Of the main thread, and of the whole app.
    private static var now: (work: Double, fetched: Int) {
        var time = timespec(), usage = rusage()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
        getrusage(RUSAGE_SELF, &usage)
        return (Double(time.tv_sec) + Double(time.tv_nsec) / 1e9, Int(usage.ru_majflt))
    }
}

/// Where a test can read it.
struct StallLabel: View {
    var body: some View {
        Text(StallMeter.shared.text).font(.system(size: 2)).opacity(0.02).accessibilityIdentifier("stalls").allowsHitTesting(false).task { StallMeter.shared.start() }
    }
}

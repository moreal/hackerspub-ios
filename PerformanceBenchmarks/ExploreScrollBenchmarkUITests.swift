import XCTest

final class ExploreScrollBenchmarkUITests: XCTestCase {
    private enum Marker {
        static let ready = "hackerspub-explore-benchmark.ready"
        static let start = "hackerspub-explore-benchmark.start"
        static let done = "hackerspub-explore-benchmark.done"
    }

    private let warmupDuration: TimeInterval = 10
    private let scrollDuration: TimeInterval = 45
    // One coordinate drag takes about 3.75 seconds in XCTest. Twelve gestures
    // therefore fill the window without making faster/slower branches execute
    // a different amount of input work.
    private let gestureInterval: TimeInterval = 3.75

    override func setUpWithError() throws {
        continueAfterFailure = false
        try removeMarkers()
    }

    @MainActor
    func testExploreScrollBenchmark() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US"
        ]
        app.launch()

        let exploreTab = app.buttons["Explore"].firstMatch
        XCTAssertTrue(
            exploreTab.waitForExistence(timeout: 15),
            "Explore must be visible. The simulator needs an authenticated HackersPub session."
        )
        exploreTab.tap()
        XCTAssertTrue(app.navigationBars["Explore"].waitForExistence(timeout: 15))

        // Keep load, navigation, and the first lazy-row construction out of the
        // measured window. This matches the original profiling warmup.
        Thread.sleep(forTimeInterval: warmupDuration)

        try writeMarker(
            Marker.ready,
            contents: "warmup_seconds=10\nscroll_seconds=45\ngesture_interval_seconds=3.75\n"
        )

        let gestureMode = try waitForStartMarker(timeout: 30)
        let actualStart = ProcessInfo.processInfo.systemUptime
        let deadline = actualStart + scrollDuration
        var gestureCount = 0

        switch gestureMode {
        case "swipe-up":
            gestureCount = performScheduledGestures(until: deadline) {
                app.swipeUp()
            }
        default:
            // Resolve the application-relative coordinates once before the
            // measured loop. Reusing them avoids an accessibility snapshot per
            // gesture and leaves only XCUI's unavoidable event-injection cost.
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
            gestureCount = performScheduledGestures(until: deadline) {
                start.press(
                    forDuration: 0.03,
                    thenDragTo: end,
                    withVelocity: .fast,
                    thenHoldForDuration: 0
                )
            }
        }

        let remaining = deadline - ProcessInfo.processInfo.systemUptime
        if remaining > 0 {
            Thread.sleep(forTimeInterval: remaining)
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - actualStart
        try writeMarker(
            Marker.done,
            contents: [
                "gesture_mode=\(gestureMode)",
                "gesture_count=\(gestureCount)",
                "actual_scroll_seconds=\(String(format: "%.6f", elapsed))"
            ].joined(separator: "\n") + "\n"
        )
    }

    private func performScheduledGestures(
        until deadline: TimeInterval,
        gesture: () -> Void
    ) -> Int {
        let start = ProcessInfo.processInfo.systemUptime
        let scheduledCount = Int(scrollDuration / gestureInterval)
        var completed = 0

        for index in 0..<scheduledCount {
            let scheduledTime = start + (Double(index) * gestureInterval)
            let delay = scheduledTime - ProcessInfo.processInfo.systemUptime
            if delay > 0 {
                Thread.sleep(forTimeInterval: delay)
            }
            guard ProcessInfo.processInfo.systemUptime < deadline else { break }
            gesture()
            completed += 1
        }
        return completed
    }

    private func waitForStartMarker(timeout: TimeInterval) throws -> String {
        let url = markerURL(Marker.start)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let contents = try? String(contentsOf: url, encoding: .utf8) {
                let mode = contents.trimmingCharacters(in: .whitespacesAndNewlines)
                return mode.isEmpty ? "coordinate" : mode
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        throw XCTSkip("Benchmark coordinator did not provide the sample-start marker")
    }

    private func markerURL(_ name: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(name)
    }

    private func writeMarker(_ name: String, contents: String) throws {
        try Data(contents.utf8).write(to: markerURL(name), options: .atomic)
    }

    private func removeMarkers() throws {
        for name in [Marker.ready, Marker.start, Marker.done] {
            let url = markerURL(name)
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        }
    }
}

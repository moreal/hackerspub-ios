import Foundation
@testable import HackersPub
import Testing

struct DateFormatHelperPerformanceTests {
    private let timestamps = [
        "2025-01-01T11:59:00Z",
        "2025-01-01T11:59:00.500Z",
        "2024-02-29T20:00:00Z",
        "2025-03-09T19:00:00.125Z"
    ]

    /// Run with `-only-testing:HackersPubTests/DateFormatHelperPerformanceTests`.
    ///
    /// This deliberately reports instead of asserting a speedup so slower CI hosts do not
    /// turn a performance observation into a flaky correctness failure.
    @Test func reusedISO8601FormattersBenchmark() {
        let iterations = 400
        let rounds = 7

        for timestamp in timestamps {
            #expect(baselineParseISO8601(timestamp) == DateFormatHelper.parseISO8601(timestamp))
        }

        _ = measure(iterations: 20, parser: baselineParseISO8601)
        _ = measure(iterations: 20, parser: DateFormatHelper.parseISO8601)

        var baselineDurations: [TimeInterval] = []
        var optimizedDurations: [TimeInterval] = []
        var baselineChecksum = 0.0
        var optimizedChecksum = 0.0

        for round in 0..<rounds {
            if round.isMultiple(of: 2) {
                let baseline = measure(iterations: iterations, parser: baselineParseISO8601)
                let optimized = measure(iterations: iterations, parser: DateFormatHelper.parseISO8601)
                baselineDurations.append(baseline.duration)
                optimizedDurations.append(optimized.duration)
                baselineChecksum += baseline.checksum
                optimizedChecksum += optimized.checksum
            } else {
                let optimized = measure(iterations: iterations, parser: DateFormatHelper.parseISO8601)
                let baseline = measure(iterations: iterations, parser: baselineParseISO8601)
                optimizedDurations.append(optimized.duration)
                baselineDurations.append(baseline.duration)
                optimizedChecksum += optimized.checksum
                baselineChecksum += baseline.checksum
            }
        }

        let parseCount = Double(iterations * timestamps.count)
        let baselineMedian = median(baselineDurations)
        let optimizedMedian = median(optimizedDurations)
        let baselineNanoseconds = baselineMedian / parseCount * 1_000_000_000
        let optimizedNanoseconds = optimizedMedian / parseCount * 1_000_000_000

        #expect(baselineChecksum == optimizedChecksum)
        print(
            String(
                format: "DATE_FORMAT_BENCHMARK baseline_ns_per_parse=%.0f optimized_ns_per_parse=%.0f speedup=%.2fx parses_per_round=%d rounds=%d",
                baselineNanoseconds,
                optimizedNanoseconds,
                baselineMedian / optimizedMedian,
                Int(parseCount),
                rounds
            )
        )
    }

    private func measure(
        iterations: Int,
        parser: (String) -> Date?
    ) -> (duration: TimeInterval, checksum: TimeInterval) {
        var checksum = 0.0
        let start = ProcessInfo.processInfo.systemUptime
        for _ in 0..<iterations {
            for timestamp in timestamps {
                checksum += parser(timestamp)?.timeIntervalSinceReferenceDate ?? 0
            }
        }
        return (ProcessInfo.processInfo.systemUptime - start, checksum)
    }

    private func baselineParseISO8601(_ string: String) -> Date? {
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractionalFormatter.date(from: string) {
            return date
        }

        let wholeSecondFormatter = ISO8601DateFormatter()
        wholeSecondFormatter.formatOptions = [.withInternetDateTime]
        return wholeSecondFormatter.date(from: string)
    }

    private func median(_ values: [TimeInterval]) -> TimeInterval {
        let sortedValues = values.sorted()
        return sortedValues[sortedValues.count / 2]
    }
}

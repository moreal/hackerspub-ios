import Foundation

enum DateFormatHelper {
    private struct RelativeTimeUnit {
        let component: Calendar.Component
        let singularKey: String
        let pluralKey: String
    }

    private static let relativeTimeUnits = [
        RelativeTimeUnit(component: .year, singularKey: "date.yearAgo", pluralKey: "date.yearsAgo"),
        RelativeTimeUnit(component: .month, singularKey: "date.monthAgo", pluralKey: "date.monthsAgo"),
        RelativeTimeUnit(component: .weekOfYear, singularKey: "date.weekAgo", pluralKey: "date.weeksAgo"),
        RelativeTimeUnit(component: .day, singularKey: "date.dayAgo", pluralKey: "date.daysAgo"),
        RelativeTimeUnit(component: .hour, singularKey: "date.hourAgo", pluralKey: "date.hoursAgo"),
        RelativeTimeUnit(component: .minute, singularKey: "date.minuteAgo", pluralKey: "date.minutesAgo")
    ]

    private static let iso8601Parser = ISO8601Parser()
    private static let localizedBundleCache = LocalizedBundleCache()
    private static let fullDateFormatterCache = FullDateFormatterCache()

    /// Converts an ISO 8601 timestamp to localized relative time.
    static func relativeTime(
        from isoString: String,
        now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard let date = parseISO8601(isoString) else {
            return localizedString(for: "date.unavailable", locale: locale)
        }

        guard date <= now else {
            return localizedString(for: "date.lessThanMinute", locale: locale)
        }

        for unit in relativeTimeUnits {
            let count = completedUnits(of: unit.component, from: date, to: now, calendar: calendar)
            guard count > 0 else { continue }

            if count == 1 {
                return localizedString(for: unit.singularKey, locale: locale)
            }
            return String(
                format: localizedString(for: unit.pluralKey, locale: locale),
                locale: locale,
                count
            )
        }

        return localizedString(for: "date.lessThanMinute", locale: locale)
    }

    /// Converts an ISO 8601 timestamp to localized full date and time.
    static func fullDateTime(
        from isoString: String,
        calendar: Calendar = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard let date = parseISO8601(isoString) else {
            return localizedString(for: "date.unavailable", locale: locale)
        }

        return fullDateFormatterCache.string(from: date, calendar: calendar, locale: locale)
    }

    private static func completedUnits(
        of component: Calendar.Component,
        from date: Date,
        to now: Date,
        calendar: Calendar
    ) -> Int {
        var count = max(
            0,
            calendar.dateComponents([component], from: date, to: now).value(for: component) ?? 0
        )

        // swiftlint:disable opening_brace
        while let next = calendar.date(byAdding: component, value: count + 1, to: date),
              next <= now
        {
            count += 1
        }

        while count > 0,
              let candidate = calendar.date(byAdding: component, value: count, to: date),
              candidate > now
        {
            count -= 1
        }
        // swiftlint:enable opening_brace

        return count
    }

    private static func localizedString(for key: String, locale: Locale) -> String {
        let languageCode = locale.language.languageCode?.identifier
        let localizedBundle = languageCode.flatMap(localizedBundleCache.bundle(for:))
        let value = (localizedBundle ?? .main).localizedString(forKey: key, value: nil, table: nil)

        if value != key {
            return value
        }
        if key == "date.unavailable" {
            return "Date unavailable"
        }
        return key
    }

    static func parseISO8601(_ isoString: String) -> Date? {
        iso8601Parser.date(from: isoString)
    }
}

private final class ISO8601Parser: @unchecked Sendable {
    private let lock = NSLock()
    private let fractionalFormatter: ISO8601DateFormatter
    private let wholeSecondFormatter: ISO8601DateFormatter

    init() {
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.fractionalFormatter = fractionalFormatter

        let wholeSecondFormatter = ISO8601DateFormatter()
        wholeSecondFormatter.formatOptions = [.withInternetDateTime]
        self.wholeSecondFormatter = wholeSecondFormatter
    }

    func date(from string: String) -> Date? {
        lock.lock()
        defer { lock.unlock() }

        return fractionalFormatter.date(from: string) ?? wholeSecondFormatter.date(from: string)
    }
}

private final class LocalizedBundleCache: @unchecked Sendable {
    private let lock = NSLock()
    private var bundles: [String: Bundle] = [:]
    private var missingLanguages: Set<String> = []

    func bundle(for languageCode: String) -> Bundle? {
        lock.lock()
        defer { lock.unlock() }

        if let bundle = bundles[languageCode] {
            return bundle
        }
        guard !missingLanguages.contains(languageCode) else {
            return nil
        }
        guard let url = Bundle.main.url(forResource: languageCode, withExtension: "lproj"),
              let bundle = Bundle(url: url)
        else {
            missingLanguages.insert(languageCode)
            return nil
        }

        bundles[languageCode] = bundle
        return bundle
    }
}

private final class FullDateFormatterCache: @unchecked Sendable {
    private struct Key: Hashable {
        let calendar: Calendar
        let locale: Locale
    }

    private let lock = NSLock()
    private var formatters: [Key: DateFormatter] = [:]

    func string(from date: Date, calendar: Calendar, locale: Locale) -> String {
        lock.lock()
        defer { lock.unlock() }

        let key = Key(calendar: calendar, locale: locale)
        let formatter: DateFormatter
        if let cachedFormatter = formatters[key] {
            formatter = cachedFormatter
        } else {
            let newFormatter = DateFormatter()
            newFormatter.calendar = calendar
            newFormatter.locale = locale
            newFormatter.timeZone = calendar.timeZone
            newFormatter.dateStyle = .medium
            newFormatter.timeStyle = .short
            formatters[key] = newFormatter
            formatter = newFormatter
        }
        return formatter.string(from: date)
    }
}

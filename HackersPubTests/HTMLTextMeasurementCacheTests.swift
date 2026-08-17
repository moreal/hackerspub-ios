import CoreGraphics
import Foundation
@testable import HackersPub
import Testing
import UIKit

@MainActor
struct HTMLTextMeasurementCacheTests {
    @Test
    func repeatedMeasurementsUseOneAuthoritativeFittingPass() {
        HTMLTextMeasurementCache.shared.removeAll()
        let label = makeLabel(
            text: "A feed post long enough to wrap across several lines at the proposed width.",
            contentKey: "repeat"
        )

        let heights = (0 ..< 100).map { _ in label.measuredHeight(for: 240) }

        #expect(Set(heights).count == 1)
        #expect(label.uncachedMeasurementCount == 1)
    }

    @Test
    func renderedContentCacheIsSharedAcrossMaterializedLabels() {
        HTMLTextMeasurementCache.shared.removeAll()
        let first = makeLabel(text: "A post that is materialized more than once.", contentKey: "shared")
        let second = makeLabel(text: "A post that is materialized more than once.", contentKey: "shared")

        let firstHeight = first.measuredHeight(for: 220)
        let secondHeight = second.measuredHeight(for: 220)

        #expect(firstHeight == secondHeight)
        #expect(first.uncachedMeasurementCount == 1)
        #expect(second.uncachedMeasurementCount == 0)
    }

    @Test
    func widthContentAndFontChangesInvalidateMeasurements() {
        HTMLTextMeasurementCache.shared.removeAll()
        let label = makeLabel(
            text: "Enough text to demonstrate wrapping and dynamic font height changes in the feed.",
            contentKey: "body-17"
        )

        let wideHeight = label.measuredHeight(for: 300)
        let narrowHeight = label.measuredHeight(for: 140)
        label.applyRenderedAttributedText(
            attributedText(
                "Enough text to demonstrate wrapping and dynamic font height changes in the feed.",
                fontSize: 28
            ),
            contentKey: "body-28"
        )
        let accessibilityHeight = label.measuredHeight(for: 300)

        #expect(narrowHeight > wideHeight)
        #expect(accessibilityHeight > wideHeight)
        #expect(label.uncachedMeasurementCount == 3)
    }

    @Test
    func equalHeightReplacementStillReportsTheNewContentHeight() {
        HTMLTextMeasurementCache.shared.removeAll()
        let label = makeLabel(text: "first", contentKey: "first")
        label.frame = CGRect(x: 0, y: 0, width: 240, height: 100)
        var reportedHeights: [CGFloat] = []
        label.onHeightChange = { reportedHeights.append($0) }

        label.reportHeightIfNeeded()
        label.applyRenderedAttributedText(attributedText("other"), contentKey: "other")
        label.reportHeightIfNeeded()

        #expect(reportedHeights.count == 2)
        #expect(reportedHeights[0] == reportedHeights[1])
    }

    private func makeLabel(text: String, contentKey: String) -> SelfSizingHTMLLabel {
        let label = SelfSizingHTMLLabel()
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        label.applyRenderedAttributedText(attributedText(text), contentKey: contentKey)
        return label
    }

    private func attributedText(_ text: String, fontSize: CGFloat = 17) -> NSAttributedString {
        NSAttributedString(
            string: text,
            attributes: [
                .font: UIFont.systemFont(ofSize: fontSize),
                .foregroundColor: UIColor.label
            ]
        )
    }
}

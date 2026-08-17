@testable import HackersPub
import Testing
import UIKit

struct FeedScrollAnchorGeometryTests {
    @Test("idle publication builds an exact snapshot from the latest buffered geometry")
    func idlePublicationUsesLatestBufferedGeometry() throws {
        let snapshot = try #require(
            FeedScrollViewportSnapshotBuilder.build(
                rowFrames: [
                    "post-2": CGRect(x: 0, y: 377, width: 320, height: 113),
                    "post-3": CGRect(x: 0, y: 490, width: 320, height: 64),
                ],
                viewportFrame: CGRect(x: 0, y: 400, width: 320, height: 180),
                metrics: FeedScrollMetrics(
                    contentOffsetY: 95,
                    topInset: 24,
                    contentHeight: 1000,
                    viewportHeight: 180
                )
            )
        )

        #expect(snapshot.primaryAnchor?.id == "post-2")
        #expect(abs((snapshot.primaryAnchor?.offset ?? .infinity) + 23) < 0.001)
        #expect(!snapshot.isAtTop)
    }

    @Test("a deferred external snapshot is refined from exact buffered geometry before restoration")
    func scrollingRestorationUsesLatestBufferedAnchor() {
        let requested = FeedScrollAnchorPolicy<String>.Restoration(
            id: "stale-post",
            offset: -71,
            sequence: 8
        )
        let viewportFrame = CGRect(x: 0, y: 400, width: 320, height: 180)
        let refined = FeedScrollRestorationRefinement.refine(
            requested,
            whenViewportPublicationWasDeferred: true,
            rowFrames: [
                "post-2": CGRect(x: 0, y: 377, width: 320, height: 113),
                "post-3": CGRect(x: 0, y: 490, width: 320, height: 64),
            ],
            viewportFrame: viewportFrame
        )

        #expect(refined.id == "post-2")
        #expect(abs(refined.offset + 23) < 0.001)
        #expect(refined.sequence == requested.sequence)
    }

    @Test("an exact idle restoration is never rewritten from incidental buffered geometry")
    func idleRestorationPreservesRequestedAnchor() {
        let requested = FeedScrollAnchorPolicy<String>.Restoration(
            id: "post-2",
            offset: -23,
            sequence: 8
        )
        let refined = FeedScrollRestorationRefinement.refine(
            requested,
            whenViewportPublicationWasDeferred: false,
            rowFrames: [
                "post-1": CGRect(x: 0, y: 400, width: 320, height: 72),
                "post-2": CGRect(x: 0, y: 472, width: 320, height: 113),
            ],
            viewportFrame: CGRect(x: 0, y: 400, width: 320, height: 180)
        )

        #expect(refined == requested)
    }

    @Test("restoration refinement preserves its request until buffered geometry is ready")
    func scrollingRestorationFallsBackWithoutGeometry() {
        let requested = FeedScrollAnchorPolicy<String>.Restoration(
            id: "post-2",
            offset: -23,
            sequence: 8
        )

        #expect(
            FeedScrollRestorationRefinement.refine(
                requested,
                whenViewportPublicationWasDeferred: true,
                rowFrames: [:],
                viewportFrame: .zero
            ) == requested
        )
    }

    @Test("SOC-13: global frames preserve a partially visible nested-row offset with a top inset")
    func globalFrameOffsetsRemainTheMeasurementSourceOfTruth() {
        let viewportFrame = CGRect(x: 0, y: 400, width: 320, height: 180)
        let nestedRowFrame = CGRect(x: 12, y: 377, width: 296, height: 113)
        let capturedOffset = nestedRowFrame.minY - viewportFrame.minY
        let target = FeedScrollOffsetAdjustment.targetScrollPositionY(
            metrics: FeedScrollMetrics(
                contentOffsetY: 71,
                topInset: 24,
                contentHeight: 1000,
                viewportHeight: viewportFrame.height
            ),
            currentAnchorOffset: capturedOffset,
            desiredAnchorOffset: -23
        )

        #expect(abs(capturedOffset + 23) < 0.001)
        #expect(target == 95)
    }
}

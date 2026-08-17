@testable import HackersPub
import Testing

struct ExplorePostPresentationTests {
    @Test func projectionPreservesEveryPostViewInput() throws {
        let source = FixturePost()
        let presentation = ExplorePostPresentation(projecting: source)

        #expect(presentation.id == source.id)
        #expect(presentation.name == source.name)
        #expect(presentation.published == source.published)
        #expect(presentation.summary == source.summary)
        #expect(presentation.content == source.content)
        #expect(presentation.excerpt == source.excerpt)
        #expect(presentation.url == source.url)
        #expect(presentation.iri == source.iri)
        #expect(presentation.actor == ExploreActorPresentation(projecting: source.actor))
        #expect(presentation.media == source.media.map(ExploreMediaPresentation.init(projecting:)))
        #expect(
            presentation.engagementStats
                == ExploreEngagementStatsPresentation(projecting: source.engagementStats)
        )
        #expect(presentation.viewerHasShared == source.viewerHasShared)
        #expect(presentation.viewerHasBookmarked == source.viewerHasBookmarked)
        #expect(presentation.mentionedHandles == source.mentionedHandles)
        #expect(presentation.isArticle == source.isArticle)
        #expect(presentation.reactionGroupsSnapshot == source.reactionGroupsSnapshot)

        let sharedPost = try #require(presentation.sharedPost)
        #expect(sharedPost.id == source.sharedPost?.id)
        #expect(sharedPost.content == source.sharedPost?.content)
        #expect(sharedPost.actor.handle == source.sharedPost?.actor.handle)
        #expect(sharedPost.quotedPost?.content == source.sharedPost?.quotedPost?.content)

        let sourceQuotedPost = try #require(source.quotedPost)
        let quotedPost = try #require(presentation.quotedPost)
        #expect(quotedPost.id == sourceQuotedPost.id)
        #expect(quotedPost.actor == ExploreActorPresentation(projecting: sourceQuotedPost.actor))
        #expect(
            quotedPost.media == sourceQuotedPost.media.map(ExploreMediaPresentation.init(projecting:))
        )
    }

    @Test func everyServerVisibleChangeInvalidatesTheValueSnapshot() {
        let original = ExplorePostPresentation(projecting: FixturePost())

        #expect(original != ExplorePostPresentation(projecting: FixturePost(content: "changed content")))
        #expect(original != ExplorePostPresentation(projecting: FixturePost(actorName: "Changed Actor")))
        #expect(original != ExplorePostPresentation(projecting: FixturePost(mediaAlt: "changed alt")))
        #expect(original != ExplorePostPresentation(projecting: FixturePost(reactions: 99)))
        #expect(original != ExplorePostPresentation(projecting: FixturePost(reactionEmoji: "👀")))
        #expect(original != ExplorePostPresentation(projecting: FixturePost(sharedContent: "changed share")))
        #expect(original != ExplorePostPresentation(projecting: FixturePost(quotedContent: "changed quote")))
    }

    @Test func timelineIdentityTargetsTheDisplayedPostWithoutRetainingAnApolloEdge() {
        let post = ExplorePostPresentation(projecting: FixturePost())
        let row = ExploreTimelineRow(cursor: "cursor", added: "added", lastSharer: nil, post: post)

        #expect(row.timelineListID == "post-id")
        #expect(row.postContentListIdentity.rowID == "post-id")
        #expect(row.postContentListIdentity.postID == "post-id")
        #expect(row.postContentListIdentity.displayedPostID == "shared-id")
    }
}

private struct FixtureActor: ActorProtocol {
    let id: String
    let name: String?
    let handle: String
    let avatarUrl: String
}

private struct FixtureMedia: MediaProtocol {
    let url: String
    let thumbnailUrl: String?
    let alt: String?
    let width: Int?
    let height: Int?
}

private struct FixtureStats: EngagementStatsProtocol {
    let replies: Int
    let reactions: Int
    let shares: Int
    let quotes: Int
}

private struct FixtureQuote: QuotedPostProtocol {
    let id: String
    let name: String?
    let published: String
    let content: String
    let actor: FixtureActor
    let media: [FixtureMedia]
}

private struct FixtureSharedPost: PostProtocol {
    typealias SharedPostType = FixtureSharedPost
    typealias QuotedPostType = FixtureQuote
    typealias EngagementStatsType = FixtureStats

    let id = "shared-id"
    let name: String? = "Shared title"
    let published = "2026-08-16T00:00:00Z"
    let summary: String? = "Shared summary"
    let content: String
    let excerpt = "Shared excerpt"
    let url: String? = "https://example.com/shared"
    let iri = "https://example.com/shared-iri"
    let actor = FixtureActor(
        id: "shared-actor-id",
        name: "Shared Actor",
        handle: "@shared@example.com",
        avatarUrl: "https://example.com/shared-avatar.png"
    )
    let media = [
        FixtureMedia(
            url: "https://example.com/shared.png",
            thumbnailUrl: nil,
            alt: "shared alt",
            width: 320,
            height: 200
        )
    ]
    var sharedPost: FixtureSharedPost? { nil }
    let quotedPost: FixtureQuote?
    let engagementStats = FixtureStats(replies: 1, reactions: 2, shares: 3, quotes: 4)
    let viewerHasShared = false
    let viewerHasBookmarked = true
    let mentionedHandles = ["@shared-mention@example.com"]
    let isArticle = false
}

private struct FixturePost: PostProtocol, ReactionCapablePostProtocol {
    typealias SharedPostType = FixtureSharedPost
    typealias QuotedPostType = FixtureQuote
    typealias EngagementStatsType = FixtureStats

    let id = "post-id"
    let name: String? = "Post title"
    let published = "2026-08-17T00:00:00Z"
    let summary: String? = "Post summary"
    let content: String
    let excerpt = "Post excerpt"
    let url: String? = "https://example.com/post"
    let iri = "https://example.com/post-iri"
    let actor: FixtureActor
    let media: [FixtureMedia]
    let sharedPost: FixtureSharedPost?
    let quotedPost: FixtureQuote?
    let engagementStats: FixtureStats
    let viewerHasShared = true
    let viewerHasBookmarked = false
    let mentionedHandles = ["@mention@example.com"]
    let isArticle = false
    let reactionGroupsSnapshot: [ReactionGroupSnapshot]

    init(
        content: String = "Post content",
        actorName: String = "Post Actor",
        mediaAlt: String = "post alt",
        reactions: Int = 6,
        reactionEmoji: String = "🎉",
        sharedContent: String = "Shared content",
        quotedContent: String = "Quoted content"
    ) {
        self.content = content
        actor = FixtureActor(
            id: "actor-id",
            name: actorName,
            handle: "@actor@example.com",
            avatarUrl: "https://example.com/avatar.png"
        )
        media = [
            FixtureMedia(
                url: "https://example.com/post.png",
                thumbnailUrl: "https://example.com/post-thumbnail.png",
                alt: mediaAlt,
                width: 640,
                height: 480
            )
        ]
        let quote = FixtureQuote(
            id: "quote-id",
            name: "Quote title",
            published: "2026-08-15T00:00:00Z",
            content: quotedContent,
            actor: FixtureActor(
                id: "quote-actor-id",
                name: "Quote Actor",
                handle: "@quote@example.com",
                avatarUrl: "https://example.com/quote-avatar.png"
            ),
            media: []
        )
        quotedPost = quote
        sharedPost = FixtureSharedPost(content: sharedContent, quotedPost: quote)
        engagementStats = FixtureStats(replies: 5, reactions: reactions, shares: 7, quotes: 8)
        reactionGroupsSnapshot = [
            ReactionGroupSnapshot(
                id: "emoji:\(reactionEmoji)",
                emoji: reactionEmoji,
                customEmojiName: nil,
                customEmojiImageUrl: nil,
                totalCount: reactions,
                viewerHasReacted: true
            )
        ]
    }
}

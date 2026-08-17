import Foundation

/// A value-only presentation boundary between Apollo's generated timeline
/// selection sets and SwiftUI's row diffing.
///
/// Explore keeps these snapshots in its scope stores instead of retaining the
/// generated GraphQL values. Every field consumed by `PostView` is copied so
/// real server-side content changes continue to invalidate the row, while
/// ordinary view updates only compare small Swift values.
struct ExplorePostPresentation: PostProtocol, ReactionCapablePostProtocol, Equatable {
    typealias SharedPostType = ExploreSharedPostPresentation
    typealias QuotedPostType = ExploreQuotedPostPresentation
    typealias EngagementStatsType = ExploreEngagementStatsPresentation

    let id: String
    let name: String?
    let published: String
    let summary: String?
    let content: String
    let excerpt: String
    let url: String?
    let iri: String
    let actor: ExploreActorPresentation
    let media: [ExploreMediaPresentation]
    let sharedPost: ExploreSharedPostPresentation?
    let quotedPost: ExploreQuotedPostPresentation?
    let engagementStats: ExploreEngagementStatsPresentation
    let viewerHasShared: Bool
    let viewerHasBookmarked: Bool
    let mentionedHandles: [String]
    let isArticle: Bool
    let reactionGroupsSnapshot: [ReactionGroupSnapshot]

    init<Post: PostProtocol & ReactionCapablePostProtocol>(projecting post: Post) {
        id = post.id
        name = post.name
        published = post.published
        summary = post.summary
        content = post.content
        excerpt = post.excerpt
        url = post.url
        iri = post.iri
        actor = ExploreActorPresentation(projecting: post.actor)
        media = post.media.map(ExploreMediaPresentation.init(projecting:))
        sharedPost = post.sharedPost.map(ExploreSharedPostPresentation.init(projecting:))
        quotedPost = post.quotedPost.map(ExploreQuotedPostPresentation.init(projecting:))
        engagementStats = ExploreEngagementStatsPresentation(projecting: post.engagementStats)
        viewerHasShared = post.viewerHasShared
        viewerHasBookmarked = post.viewerHasBookmarked
        mentionedHandles = post.mentionedHandles
        isArticle = post.isArticle
        reactionGroupsSnapshot = post.reactionGroupsSnapshot
    }
}

final class ExploreSharedPostPresentation: PostProtocol, Equatable {
    typealias SharedPostType = ExploreSharedPostPresentation
    typealias QuotedPostType = ExploreQuotedPostPresentation
    typealias EngagementStatsType = ExploreEngagementStatsPresentation

    let id: String
    let name: String?
    let published: String
    let summary: String?
    let content: String
    let excerpt: String
    let url: String?
    let iri: String
    let actor: ExploreActorPresentation
    let media: [ExploreMediaPresentation]
    let quotedPost: ExploreQuotedPostPresentation?
    let engagementStats: ExploreEngagementStatsPresentation
    let viewerHasShared: Bool
    let viewerHasBookmarked: Bool
    let mentionedHandles: [String]
    let isArticle: Bool

    /// Explore's GraphQL shape only permits one share-wrapper level.
    var sharedPost: ExploreSharedPostPresentation? { nil }

    init<Post: PostProtocol>(projecting post: Post) {
        id = post.id
        name = post.name
        published = post.published
        summary = post.summary
        content = post.content
        excerpt = post.excerpt
        url = post.url
        iri = post.iri
        actor = ExploreActorPresentation(projecting: post.actor)
        media = post.media.map(ExploreMediaPresentation.init(projecting:))
        quotedPost = post.quotedPost.map(ExploreQuotedPostPresentation.init(projecting:))
        engagementStats = ExploreEngagementStatsPresentation(projecting: post.engagementStats)
        viewerHasShared = post.viewerHasShared
        viewerHasBookmarked = post.viewerHasBookmarked
        mentionedHandles = post.mentionedHandles
        isArticle = post.isArticle
    }

    static func == (lhs: ExploreSharedPostPresentation, rhs: ExploreSharedPostPresentation) -> Bool {
        lhs.id == rhs.id
            && lhs.name == rhs.name
            && lhs.published == rhs.published
            && lhs.summary == rhs.summary
            && lhs.content == rhs.content
            && lhs.excerpt == rhs.excerpt
            && lhs.url == rhs.url
            && lhs.iri == rhs.iri
            && lhs.actor == rhs.actor
            && lhs.media == rhs.media
            && lhs.quotedPost == rhs.quotedPost
            && lhs.engagementStats == rhs.engagementStats
            && lhs.viewerHasShared == rhs.viewerHasShared
            && lhs.viewerHasBookmarked == rhs.viewerHasBookmarked
            && lhs.mentionedHandles == rhs.mentionedHandles
            && lhs.isArticle == rhs.isArticle
    }
}

struct ExploreQuotedPostPresentation: QuotedPostProtocol, Equatable {
    let id: String
    let name: String?
    let published: String
    let content: String
    let actor: ExploreActorPresentation
    let media: [ExploreMediaPresentation]

    init<Post: QuotedPostProtocol>(projecting post: Post) {
        id = post.id
        name = post.name
        published = post.published
        content = post.content
        actor = ExploreActorPresentation(projecting: post.actor)
        media = post.media.map(ExploreMediaPresentation.init(projecting:))
    }
}

struct ExploreActorPresentation: ActorProtocol, Equatable {
    let id: String
    let name: String?
    let handle: String
    let avatarUrl: String

    init<Actor: ActorProtocol>(projecting actor: Actor) {
        id = actor.id
        name = actor.name
        handle = actor.handle
        avatarUrl = actor.avatarUrl
    }
}

struct ExploreMediaPresentation: MediaProtocol, Equatable {
    let url: String
    let thumbnailUrl: String?
    let alt: String?
    let width: Int?
    let height: Int?

    init<Media: MediaProtocol>(projecting media: Media) {
        url = media.url
        thumbnailUrl = media.thumbnailUrl
        alt = media.alt
        width = media.width
        height = media.height
    }
}

struct ExploreEngagementStatsPresentation: EngagementStatsProtocol, Equatable {
    let replies: Int
    let reactions: Int
    let shares: Int
    let quotes: Int

    init<Stats: EngagementStatsProtocol>(projecting stats: Stats) {
        replies = stats.replies
        reactions = stats.reactions
        shares = stats.shares
        quotes = stats.quotes
    }
}

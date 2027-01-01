import Foundation

/// Home "Important" section (25 Dec 2026), same rules as Android data/HomeImportant.kt.
/// Only Help, Blood and Demise posts can be marked Important. A marked, approved post shows in the
/// Important section on Home for 24 hours from the moment it became Important, and is kept out of
/// Home "Latest posts" during that time (it stays in its category listing). After 24 hours it leaves
/// the Important section and shows in Latest posts as normal.
enum HomeImportant {
    static let windowMs: Int64 = 24 * 60 * 60 * 1000

    /// The "Mark as Important" switch starts OFF for admins and members alike.
    static let toggleDefault = false

    static func eligible(_ cat: Cat) -> Bool { cat == .help || cat == .blood || cat == .demise }
    static func eligible(_ category: String) -> Bool { eligible(Cat.of(category)) }

    /// When the post became Important: importantAt, else approvedAt, else createdAt (older posts).
    static func since(_ p: Post) -> Int64 {
        if p.importantAt > 0 { return p.importantAt }
        if p.approvedAt > 0 { return p.approvedAt }
        return p.createdAt
    }

    /// True while the post is showing in the Home Important section.
    static func active(_ p: Post, now: Int64 = nowMs()) -> Bool {
        guard p.important, eligible(p.category), p.status == "approved", !p.closed else { return false }
        let t = since(p)
        guard t > 0 else { return false }
        return now - t < windowMs
    }

    /// Posts for the Home Important section, newest Important first. Empty = hide the section.
    static func activeList(_ posts: [Post], now: Int64 = nowMs()) -> [Post] {
        posts.filter { active($0, now: now) }.sorted { since($0) > since($1) }
    }

    /// Home "Latest posts" leaves out posts that are active in Important right now.
    static func latest(_ posts: [Post], now: Int64 = nowMs()) -> [Post] {
        posts.filter { !active($0, now: now) }
    }

    /// The switch value that may actually be saved: never ON outside Help, Blood and Demise.
    static func savedToggle(_ cat: Cat, _ toggleOn: Bool) -> Bool { toggleOn && eligible(cat) }

    /// A regular member who turns the switch ON sends the post to admin approval.
    static func memberRequestNeedsApproval(_ cat: Cat, _ toggleOn: Bool, isAdmin: Bool) -> Bool {
        savedToggle(cat, toggleOn) && !isAdmin
    }

    /// Admin approval queue: the member asked for this post to be Important.
    static func requestedImportant(_ p: Post) -> Bool {
        eligible(p.category) && (p.importantRequested || p.important)
    }
}

import Foundation

/// 3.1.0: up to 4 photos on a Classifieds post. Photo 1 is the post's own photo (older app versions show it);
/// photos 2 to 4 are saved like the extra car photos in postPhotos/{id}_2..4.
enum ClassifiedPhotos {
    static let max = 4

    /// The normal post form in Classifieds. Cars have their own form with up to 6.
    static func on(_ cat: Cat, itemType: String = "") -> Bool {
        cat == .classifieds && itemType != CarLogic.type
    }

    /// How many photos a saved post says it has. Posts from before 3.1.0 have no count: 1 when there is a photo, else 0.
    static func countOf(_ count: Any?, hasPhoto: Bool) -> Int {
        if let n = (count as? NSNumber)?.intValue { return min(Swift.max(n, 0), CarLogic.maxPhotos) }
        if let n = count as? Int { return min(Swift.max(n, 0), CarLogic.maxPhotos) }
        return hasPhoto ? 1 : 0
    }

    static func countOf(_ p: Post) -> Int {
        countOf(p.x["photoCount"], hasPhoto: p.inlinePhoto || !p.photoUrl.isBlank)
    }

    /// Adds the picked photos after the ones already there, never more than `max`.
    static func add<T>(_ now: [T], picked: [T], max: Int = ClassifiedPhotos.max) -> [T] {
        Array((now + picked).prefix(max))
    }

    /// Extra slots that an edit leaves behind: saved before, not used any more.
    static func leftover(saved: Int, before: Int) -> [Int] {
        let start = Swift.max(saved, 1) + 1
        guard start <= before else { return [] }
        return Array(start...before)
    }

    /// One saved photo of a post, `index` from 1. The first one may be an R2 link, the others are small documents.
    static func load(_ p: Post, index i: Int) async -> Data? {
        if i > 1 { return await Graph.posts.photoBytes(p.id + "_\(i)") }
        if !p.photoUrl.isBlank, let url = URL(string: p.photoUrl) {
            if let data = await V301.photoData(from: url) { return data }
        }
        return await Graph.posts.photoBytes(p.id)
    }

    /// Saves photos 2 and up, removes slots no longer used and returns how many photos the post really has.
    static func saveRest(id: String, pics: [Data], before: Int, owner: String?) async -> Int {
        var saved = pics.isEmpty ? 0 : 1
        for b in pics.dropFirst() {
            if (try? await Graph.posts.saveExtra(id, "\(saved + 1)", b, owner: owner)) != nil { saved += 1 }
        }
        for i in leftover(saved: saved, before: before) {
            _ = try? await Graph.posts.saveExtra(id, "\(i)", nil)
        }
        if saved != pics.count { _ = try? await Graph.posts.setPhotoCount(id, saved) }
        return saved
    }
}

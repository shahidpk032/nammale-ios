import SwiftUI
import UIKit

// 2.4.0 (5) #86 Compact Home feed: Home shows each post as a short summary card (same NtCard, TagChip, UrgentBadge, colours and fonts as PostCard).
// Category chip, title (2 lines), time ago and a small thumbnail when the post has a photo. Tap opens the full post inside its category page.
struct CompactHomeCard: View {
    let p: Post
    let onOpen: () -> Void
    @State private var thumb: UIImage? = nil
    var body: some View {
        // 2.5.1 #97: dimmed once opened, small unread dot on the left while unread (still tappable)
        ReadStateCard(postId: p.id) { card }
    }
    private var card: some View {
        NtCard(onClick: onOpen) {
            HStack(spacing: Compact.gap) {
                VStack(alignment: .leading, spacing: fit(6)) {
                    HStack(spacing: fit(6)) {
                        TagChip(tagLabel300(p), bg: pageOf(p.cat).color.opacity(0.45))
                        if p.isUrgent { UrgentBadge(p: p) }
                        Spacer()
                        Text(timeAgo(p.approvedAt > 0 ? p.approvedAt : p.createdAt)).font(.nt(size: 12)).foregroundColor(.muted)
                    }
                    Text(p.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink).lineLimit(2)
                    ReadStatusLabel308(postId: p.id)
                }
                if let t = thumb {
                    Image(uiImage: t).resizable().scaledToFill().frame(width: fit(56), height: fit(56))
                        .clipShape(RoundedRectangle(cornerRadius: fit(12))).background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.lavenderChip))
                }
            }
        }
        .task(id: PhotoStore.key(p)) {
            if p.photoUrl.isBlank && !p.inlinePhoto { return }
            if let i = await PhotoStore.load(p) { thumb = i }
        }
    }
}

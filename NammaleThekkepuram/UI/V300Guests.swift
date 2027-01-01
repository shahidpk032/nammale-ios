import SwiftUI

/// 3.0.0, admins only: the whole guest list of an event as an Excel file, made on the phone (nothing is uploaded).
struct GuestListExcel300: View {
    let post: Post?
    let list: [Registration]
    let members: [String: JoinedMember]
    /// uid -> (attended, paid)
    let attendance: [String: (Bool, Bool)]
    let askFood: Bool

    private var title: String { (post?.title ?? "").ifBlank("Event") }

    private func rows() -> [GuestRow] {
        // a husband and wife who both added the family are one family: the second reply shows 0 people, so the totals match the headcount
        var seen: [String: String] = [:]
        return list.sorted { $0.createdAt < $1.createdAt }.map { r in
            let m = members[r.uid]
            let name = r.name.ifBlank(m?.name ?? "Member")
            var first: String? = nil
            if r.attending && r.familyComing && !r.coupleKey.isBlank {
                first = seen[r.coupleKey]
                if first == nil { seen[r.coupleKey] = name }
            }
            let people = first != nil ? 0 : max(r.people, 1)
            let kids = first != nil ? 0 : min(max(r.kids, 0), people)
            let notes = [r.foodNotes, first.map { "Family counted with " + $0 } ?? ""].filter { !$0.isBlank }.joined(separator: " · ")
            return GuestRow(name: name, house: m?.tharavad ?? "", phone: m?.phone ?? "", attending: r.attending, adults: people - kids, kids: kids, people: people,
                            food: askFood ? Food.label(r.food) : "", foodNotes: notes, checkedIn: attendance[r.uid]?.0 == true, updated: fmtDateTime(r.updatedAt), number: r.regNumber, email: m?.email ?? "", emirate: emirateName(r.emirate).trimmed, whatsapp: r.whatsapp.ifBlank(m?.phone ?? ""), rate: post?.feeAmount ?? 0)
        }
    }

    private func file() -> Data {
        let parts = [EventCardPainter.niceDate(post?.xs("eventDate") ?? ""), post?.xs("venue") ?? "", "Made on " + fmtDateTime(nowMs())]
        return GuestBook.build(title: title, line: parts.filter { !$0.isBlank }.joined(separator: " · "), askFood: askFood, rows: rows())
    }

    var body: some View {
        NtCard {
            Heading("Export to Excel")
            Pill(text: "Download or share", icon: "square.and.arrow.up", filled: true, enabled: !list.isEmpty, expand: true) {
                ShareFile300.share(name: GuestBook.fileName(title), bytes: file())
            }
            Note("To keep it on this iPhone, choose Save to Files. Number, name, tharavad, WhatsApp, email, adults, kids, note and check-in, with totals. It also opens in Google Sheets. It has members' phone numbers, so share it only with the organisers.")
        }
    }
}

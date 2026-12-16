import Foundation

// 2.8.2 build 24: unit tests for the share-in helpers (run on the Mac runner with: swiftc NammaleShare/ShareStore.swift main.swift)
var failures = 0
var count = 0
func expect<T: Equatable>(_ got: T, _ want: T, _ name: String) {
    count += 1
    if got != want { failures += 1; print("FAIL \(name): got \(got), want \(want)") } else { print("ok   \(name)") }
}

expect(ShareStore.audioMime(forExtension: "opus"), "audio/ogg", "WhatsApp voice note (.opus)")
expect(ShareStore.audioMime(forExtension: "OGG"), "audio/ogg", "ogg upper case")
expect(ShareStore.audioMime(forExtension: "m4a"), "audio/mp4", "m4a")
expect(ShareStore.audioMime(forExtension: "mp3"), "audio/mpeg", "mp3")
expect(ShareStore.audioMime(forExtension: "wav"), "audio/wav", "wav")
expect(ShareStore.audioMime(forExtension: "jpg"), nil, "jpg is not audio")
expect(ShareStore.audioMime(forExtension: "pdf"), nil, "pdf is not audio")
expect(ShareStore.audioMime(forTypeIdentifier: "org.xiph.opus"), "audio/ogg", "opus type id")
expect(ShareStore.audioMime(forTypeIdentifier: "public.mpeg-4-audio"), "audio/mp4", "m4a type id")
expect(ShareStore.audioMime(forTypeIdentifier: "public.mp3"), "audio/mpeg", "mp3 type id")
expect(ShareStore.isImageExtension("JPEG"), true, "jpeg is an image")
expect(ShareStore.isImageExtension("heic"), true, "heic is an image")
expect(ShareStore.isImageExtension("opus"), false, "opus is not an image")
expect(ShareStore.joinText(["  Blood needed  ", "Blood needed", ""]), "Blood needed", "duplicate text dropped")
expect(ShareStore.joinText(["Blood needed", "Blood needed at Rashid Hospital"]), "Blood needed at Rashid Hospital", "shorter piece inside longer dropped")
expect(ShareStore.joinText(["Room for rent", "https://example.com/r"]), "Room for rent\nhttps://example.com/r", "text and link kept")
expect(ShareStore.joinText([String(repeating: "a", count: 5000)]).count, 4000, "text capped at 4000")
expect(SharedPayload(text: "  ", image: nil, audio: nil, audioMime: "", at: 0).isEmpty, true, "blank share is empty")
expect(SharedPayload(text: "", image: Data([1]), audio: nil, audioMime: "", at: 0).isEmpty, false, "photo only is not empty")

print("\(count - failures)/\(count) passed")
if failures > 0 { exit(1) }

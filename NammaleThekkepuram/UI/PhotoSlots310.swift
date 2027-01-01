import SwiftUI
import PhotosUI

/// 3.1.0 Classifieds form: 4 photo places in two rows. A free place opens the gallery (several photos at once); the cross removes one.
struct PhotoSlots310: View {
    let pics: [Data]
    @Binding var pickerItems: [PhotosPickerItem]
    let onRemove: (Int) -> Void

    var body: some View {
        let room = max(ClassifiedPhotos.max - pics.count, 1)
        NtCard {
            Heading("Photos (\(pics.count) of \(ClassifiedPhotos.max))")
            VStack(spacing: fit(8)) {
                ForEach([0, 2], id: \.self) { rowStart in
                    HStack(spacing: fit(8)) {
                        ForEach(rowStart..<(rowStart + 2), id: \.self) { i in
                            slot(i, room: room)
                        }
                    }
                }
            }
            Note("The first photo is the one in the list. You can choose several at once.")
        }
    }

    @ViewBuilder
    private func slot(_ i: Int, room: Int) -> some View {
        if i < pics.count, let img = UIImage(data: pics[i]) {
            ZStack {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: fit(112))
                    .clipped()
                if i == 0 {
                    VStack {
                        Spacer()
                        HStack {
                            Text("Main")
                                .font(.nt(size: Ts.caption, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, fit(8))
                                .padding(.vertical, fit(4))
                                .background(RoundedRectangle(cornerRadius: Corner.small).fill(Color.indigo))
                                .padding(fit(8))
                            Spacer()
                        }
                    }
                }
                VStack {
                    HStack {
                        Spacer()
                        Button { onRemove(i) } label: {
                            ZStack {
                                Circle().fill(Color.indigo).frame(width: fit(24), height: fit(24))
                                Image(systemName: "xmark")
                                    .font(.system(size: fit(11), weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .frame(width: fit(44), height: fit(44))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove photo \(i + 1)")
                    }
                    Spacer()
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: fit(112))
            .background(Color.lavenderChip)
            .clipShape(RoundedRectangle(cornerRadius: Corner.item, style: .continuous))
        } else {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: room, matching: .images) {
                VStack(spacing: fit(4)) {
                    Image(systemName: "plus")
                        .font(.system(size: fit(22), weight: .semibold))
                        .foregroundColor(.brandText)
                    Text("Add photo")
                        .font(.nt(size: Ts.caption, weight: .semibold))
                        .foregroundColor(.brandText)
                }
                .frame(maxWidth: .infinity)
                .frame(height: fit(112))
                .background(Color.lavenderChip)
                .overlay(RoundedRectangle(cornerRadius: Corner.item, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: Corner.item, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }
}

/// "4 photos" on the photo of a post in a list. The other photos load only when the post is opened.
struct PhotoCountChip310: View {
    let n: Int
    /// 3.0.9: "+3" on the small photo of a post card
    var small = false
    var body: some View {
        if n > 1 {
            Text(small ? "+\(n - 1)" : "\(n) photos")
                .font(.nt(size: Ts.caption, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, fit(8))
                .padding(.vertical, fit(small ? 2 : 4))
                .background(Capsule().fill(Color(argb: 0xFF14003F).opacity(0.72)))
                .padding(fit(small ? 4 : 8))
        }
    }
}

import SwiftUI

/// A page's clutter over where its recipe will be, with what it's doing and a way out.
struct ImportLoadingView: View {
    let title: String
    var subtitle: String?
    let play: ImportPlay
    var cancel: (() -> Void)?
    @Environment(\.isShortScreen) private var isShort

    var body: some View {
        let layout = isShort ? AnyLayout(HStackLayout(spacing: 32)) : AnyLayout(VStackLayout(spacing: 24))
        layout {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: isShort ? 200 : 270)
                .underPaper(play, height: isShort ? 200 : 270)
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).appFont(.title2, weight: .bold).fixedSize(horizontal: false, vertical: true)
                    if let subtitle { Text(subtitle).appFont(.subheadline).foregroundStyle(.secondary).lineLimit(2) }
                }
                .rises(once: "import.\(play.moment.opened).title")
                ImportStatus(play: play).rises(once: "import.\(play.moment.opened).status")
                if let cancel {
                    Button("Cancel", action: cancel).buttonStyle(PaperButtonStyle(prominent: false)).rises(once: "import.\(play.moment.opened).cancel")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: isShort ? 660 : 420)
        .padding(24)
        .follows(play)
    }
}

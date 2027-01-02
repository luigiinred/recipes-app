import SwiftUI

extension ImportProgressModel {
    /// "5 ingredients so far", while the on-device model is writing.
    var foundText: String? { isWriting && foundCount > 0 ? "\(foundCount) \(foundCount == 1 ? "ingredient" : "ingredients") so far" : nil }
}

/// What floats over a recipe while it's read: how far it has come, with a pot on top while the on-device model works.
struct ReadingStatus: View {
    @ObservedObject var model: ImportProgressModel
    @Environment(\.isShortScreen) private var isShort
    let isReading: Bool
    var hasFailed = false
    /// Starts as a few words, until there's more to say.
    var isBrief = false
    /// Offers the site itself when it takes a while.
    var openSite: (() -> Void)?
    /// Whether the pot is moving, so the page's placeholders can rest.
    @Binding var isStirring: Bool
    @State private var showsPot = false

    var body: some View {
        let layout = isShort ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        Group {
            if isReading, isBrief, !model.isWriting, !showsPot {
                ReadingPill(openSite: openSite)
            } else {
                layout {
                    Waiting(isWorking: isReading && model.isWriting, hasFailed: hasFailed, ending: PotMotion.closing) { since, ended in
                        PotScene(size: isShort ? 120 : 160, since: since, ended: ended, found: model.found)
                            .padding(isShort ? .leading : .vertical, isShort ? 14 : 8)
                            .onAppear { (showsPot, isStirring) = (true, true) }
                            .onDisappear { (showsPot, isStirring) = (false, false) }
                    }
                    if isReading {
                        VStack(alignment: .leading, spacing: 0) {
                            ImportProgressBar(model: model)
                            if let openSite {
                                Button("Open Site", action: openSite).appFont(.subheadline, weight: .semibold).frame(minHeight: 44).padding(.horizontal, 16)
                            }
                        }
                    }
                }
                .glassEffect(isReading || showsPot ? .regular : .identity, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                .frame(maxWidth: isShort ? showsPot ? 410 : 300 : 480)
                .padding(.horizontal, 20)
                .padding(.bottom, isReading || showsPot ? 12 : 0)
                .frame(maxWidth: .infinity, alignment: isShort ? .leading : .center)
            }
        }
        .animation(Motion.turn, value: isReading)
    }
}

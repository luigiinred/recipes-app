import SwiftUI

/// The pictures for the app's own pages. They aren't foods, so no recipe is ever given one.
enum PageIcon: String, CaseIterable {
    case groceries, discover, plan, recipes, drinks

    @MainActor private static var cutouts: [PageIcon: PaperCutout] = [:]

    @MainActor
    var cutout: PaperCutout {
        if let known = Self.cutouts[self] { return known }
        let cutout = PaperCutout(cuts)
        Self.cutouts[self] = cutout
        return cutout
    }
}

/// A page's picture without its paper. `size` is the drawing's box.
struct PageArt: View {
    let icon: PageIcon
    let size: CGFloat

    var body: some View { CutoutCanvas(cutout: icon.cutout).boxed(size) }
}

/// A page's picture in a circle of its paper.
struct PageDisc: View {
    let icon: PageIcon
    var size: CGFloat = 40

    var body: some View {
        Circle().fill(icon.paper.fill)
            .frame(width: size, height: size)
            .overlay { PageArt(icon: icon, size: size * 0.9) }
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

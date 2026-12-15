import SwiftUI

/// Lays its content out as designed when there is room for it, and lets it
/// scroll when there is not. The centred, spacer-based screens (the idle Scrub
/// screen, the tour pages) fit a phone held upright; on its side, or on the
/// short outer display of an iPhone Duo, the same content would be squeezed or
/// clipped, so it scrolls instead.
struct FitsOrScrolls<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
    }
}

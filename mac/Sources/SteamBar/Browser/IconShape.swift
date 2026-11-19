import SwiftUI

extension View {
    /// Square icon at `size` with Apple's continuous ("squircle") corners at 20% of the size,
    /// the same shape for the image and its loading placeholder.
    func iconFrame(_ size: CGFloat) -> some View {
        frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: size * 0.2, style: .continuous))
    }
}

import AppKit

/// Decoded images kept for the session, so artwork and achievement icons aren't decoded again each
/// time a view appears. NSCache drops entries when memory runs low.
@MainActor
enum ImageCache {
    private static let images = NSCache<NSString, NSImage>()

    static func cached(_ key: String) -> NSImage? {
        images.object(forKey: key as NSString)
    }

    /// The cached image for `key`, else `data` decoded and cached; nil if there's no data or it isn't an image.
    static func image(_ data: Data?, key: String) -> NSImage? {
        if let image = cached(key) { return image }
        guard let data, let image = NSImage(data: data) else { return nil }
        images.setObject(image, forKey: key as NSString)
        return image
    }
}

import Foundation

extension String {
    /// The translated text for this key from the app's Localizable.strings. The key is
    /// left as the English text, so English needs no table of its own: the literal is
    /// the fallback when a translation is missing.
    var localized: String { NSLocalizedString(self, comment: "") }
}

/// Internal layer names stay in English for documents, exports, and tests. Translate
/// generated defaults only at the point where the Layers panel presents them.
extension ImageLayer {
    var localizedDisplayName: String {
        if name == "Background" { return "Background".localized }
        let prefix = "Layer "
        if name.hasPrefix(prefix), let number = Int(name.dropFirst(prefix.count)) {
            return String.localizedStringWithFormat(NSLocalizedString("Layer %d", comment: ""), number)
        }
        return name
    }
}

import SwiftUI

public extension Font {
    /// Font sizes and weights conforming to Apple HIG with premium styling
    struct Theme {
        /// App major title font
        public static let appHeader = Font.system(size: 24, weight: .bold, design: .rounded)
        
        /// Section header font
        public static let sectionHeader = Font.system(size: 16, weight: .semibold, design: .default)
        
        /// Standard body readable font
        public static let bodyText = Font.system(size: 13, weight: .regular, design: .default)
        
        /// Minor detail/description font
        public static let captionText = Font.system(size: 11, weight: .medium, design: .monospaced)
        
        /// Primary button labeling font
        public static let buttonLabel = Font.system(size: 13, weight: .semibold, design: .rounded)
    }
}

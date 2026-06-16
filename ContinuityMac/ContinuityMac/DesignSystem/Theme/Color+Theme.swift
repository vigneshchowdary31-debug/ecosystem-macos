import SwiftUI

public extension Color {
    /// Curated dark-mode-first aesthetic palette matching modern Apple HIG
    struct Theme {
        /// Primary accent color (e.g. Glassmorphic/Indigo accent)
        public static let primaryAccent = Color("PrimaryAccent", bundle: .main)
        
        /// Secondary neutral color
        public static let secondaryAccent = Color("SecondaryAccent", bundle: .main)
        
        /// Background fill for main panels
        public static let panelBackground = Color("PanelBackground", bundle: .main)
        
        /// Border stroke color for card layouts
        public static let borderStroke = Color("BorderStroke", bundle: .main)
        
        /// Success state color (emerald green style)
        public static let success = Color("SuccessColor", bundle: .main)
        
        /// Warning state color (amber style)
        public static let warning = Color("WarningColor", bundle: .main)
        
        /// Destructive/Error state color (rose red style)
        public static let destructive = Color("DestructiveColor", bundle: .main)
    }
}

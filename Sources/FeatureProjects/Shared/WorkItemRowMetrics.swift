import PurlayTokens

/// The height of a work item row (D-436): compact 32, comfortable 40 (the default), spacious 48 on a desk or a tablet;
/// a phone's rows are 64 at every density.
public enum WorkItemRowMetrics {
    public static func minHeight(density: ProjectsViewModel.CardDensity, isPhoneWidth: Bool) -> Double {
        if isPhoneWidth {
            return Size.sizeRowPhone
        }
        switch density {
        case .compact: return Size.sizeRowCompact
        case .comfortable: return Size.sizeRowMedium
        case .spacious: return Size.sizeRowComfortable
        }
    }
}

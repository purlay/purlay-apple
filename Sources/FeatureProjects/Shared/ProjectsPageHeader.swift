import PurlayDesign
import PurlayTokens
import SwiftUI

/// Airy open page header rendered directly on `Brand.surface100` with title, optional badge/subtitle, and trailing actions.
struct ProjectsPageHeader<Trailing: View, Meta: View>: View {
    let title: LocalizedStringResource
    var count: Int?
    @ViewBuilder var meta: () -> Meta
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// At the accessibility text sizes the page's actions go under its title, so neither is broken a letter at a time.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.space2))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.space3))
    }

    private var titleStyle: TypeStyle {
        #if os(macOS)
        return Typography.pageTitle
        #else
        return horizontalSizeClass == .compact ? Typography.pageTitleNarrow : Typography.pageTitle
        #endif
    }

    init(
        title: LocalizedStringResource,
        count: Int? = nil,
        @ViewBuilder meta: @escaping () -> Meta = { EmptyView() },
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.count = count
        self.meta = meta
        self.trailing = trailing
    }

    var body: some View {
        layout {
            VStack(alignment: .leading, spacing: Spacing.space1_5) {
                HStack(alignment: .center, spacing: Spacing.space2) {
                    Text(title)
                        .purlayType(titleStyle)
                        .foregroundStyle(Brand.ink)

                    if let count {
                        PurlayBadge(Text(count, format: .number))
                    }
                }

                meta()
            }

            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: Spacing.space2)
            }

            trailing()
        }
    }
}

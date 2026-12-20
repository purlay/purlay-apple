import PurlayDesign
import SwiftUI

extension View {
    /// A Projects sheet's or inspector's grouped form: the groups are cards on the sheet's ground, so they read as groups in light as
    /// well as in dark (white cards on `surface000`; `surface100` is white in light, the same as the cards).
    func projectsGroupedForm() -> some View {
        formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Brand.surface000)
            .listRowBackground(Brand.workSurface)
    }
}

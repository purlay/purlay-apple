import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

extension WorkItemSortKey {
    var title: LocalizedStringResource {
        switch self {
        case .title: ProjectsWords.sortKeyItem
        case .status: ProjectsWords.statusLabel
        case .assignee: ProjectsWords.sortKeyAssignee
        case .start: ProjectsWords.sortKeyStart
        case .due: ProjectsWords.sortKeyDue
        case .priority: ProjectsWords.sortKeyPriority
        case .estimate: ProjectsWords.sortKeyEstimate
        case .created: ProjectsWords.sortKeyCreated
        case .edited: ProjectsWords.sortKeyEdited
        }
    }
}

extension WorkItemColumn {
    var title: LocalizedStringResource {
        switch self {
        case .assignee: ProjectsWords.assigneeLabel
        case .start: ProjectsWords.startDateLabel
        case .due: ProjectsWords.dueDateLabel
        case .priority: ProjectsWords.priorityLabel
        case .estimate: ProjectsWords.estimateLabel
        }
    }
}

/// The Sort menu of a List (D-432): Manual order, then each key with its direction and Remove. It is the only way to
/// sort on a phone; a desk also sorts by a click on a head.
struct WorkItemSortMenu: View {
    @Bindable var viewModel: ProjectsViewModel
    var minHeight: Double

    var body: some View {
        Menu {
            Button {
                viewModel.clearSort()
            } label: {
                Label {
                    Text(ProjectsWords.sortManualOrder)
                } icon: {
                    Image(systemName: viewModel.sortChain.isManual ? "checkmark" : "list.number")
                }
            }

            Divider()

            ForEach(WorkItemSortKey.allCases) { key in
                let choice = viewModel.sortChain.choice(for: key)
                let isFull = !viewModel.sortChain.canAddKey && choice == nil
                Menu {
                    Button {
                        viewModel.setSort(key, direction: .ascending)
                    } label: {
                        Label {
                            Text(ProjectsWords.sortAscending)
                        } icon: {
                            Image(systemName: choice?.direction == .ascending ? "checkmark" : "arrow.up")
                        }
                    }
                    .disabled(isFull)

                    Button {
                        viewModel.setSort(key, direction: .descending)
                    } label: {
                        Label {
                            Text(ProjectsWords.sortDescending)
                        } icon: {
                            Image(systemName: choice?.direction == .descending ? "checkmark" : "arrow.down")
                        }
                    }
                    .disabled(isFull)

                    if choice != nil {
                        Divider()

                        Button {
                            viewModel.setSort(key, direction: nil)
                        } label: {
                            Text(ProjectsWords.sortRemove)
                        }
                    }
                } label: {
                    if let position = viewModel.sortChain.position(of: key) {
                        Text("\(Text(key.title)) \(Text(position, format: .number))")
                    } else {
                        Text(key.title)
                    }
                }
            }
        } label: {
            ProjectsMenuChipLabel(isActive: !viewModel.sortChain.isManual, compact: true, minHeight: minHeight) {
                HStack(spacing: Spacing.space1) {
                    Image(systemName: "arrow.up.arrow.down")
                    Text(ProjectsWords.sortMenu)
                    if viewModel.sortChain.choices.count > 1 {
                        Text(viewModel.sortChain.choices.count, format: .number)
                            .monospacedDigit()
                    }
                }
            }
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(Text(ProjectsWords.sortMenu))
    }
}

/// The Fields menu of a List (D-433): which optional columns are drawn. Item is always there.
struct WorkItemFieldsMenu: View {
    @Bindable var viewModel: ProjectsViewModel
    var minHeight: Double

    var body: some View {
        Menu {
            ForEach(WorkItemColumn.standardOrder) { column in
                let isShown = viewModel.visibleColumns.contains(column)
                Button {
                    viewModel.toggleColumn(column)
                } label: {
                    Label {
                        Text(column.title)
                    } icon: {
                        Image(systemName: isShown ? "checkmark.square" : "square")
                    }
                }
            }

            Divider()

            Button {
                viewModel.resetColumns()
            } label: {
                Text(ProjectsWords.fieldsShowDefault)
            }
        } label: {
            ProjectsMenuChipLabel(isActive: false, compact: true, minHeight: minHeight) {
                HStack(spacing: Spacing.space1) {
                    Image(systemName: "rectangle.split.3x1")
                    Text(ProjectsWords.fieldsMenu)
                }
            }
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(Text(ProjectsWords.fieldsMenu))
    }
}

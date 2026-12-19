import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Done lately under My work's last bucket (D-413): what the person finished in the last seven days, newest first, ten
/// rows at most and the rest as a count. A record, not a section to work in: no box, no drag, no move; a row opens its item.
struct MyWorkDoneLatelySection: View {
    let model: AppModel
    @Bindable var viewModel: ProjectsViewModel
    let onInspect: (WorkItem) -> Void

    @State private var isFolded = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The record narrowed by the search alone: its rows are finished, so the open-work filters do not apply.
    private var matching: [WorkItem] {
        model.doneLatelyItems.filter { viewModel.matchesSearch($0, projects: model.projects) }
    }

    private var isPhone: Bool {
        horizontalSizeClass == .compact
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            if !isFolded {
                Rectangle()
                    .fill(Brand.workDivider)
                    .frame(height: Stroke.strokeHairline)

                content
                    .transition(.opacity)
            }
        }
        .background(Brand.workSurface)
        .clipShape(.rect(cornerRadius: Radius.radiusCard))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard)
                .strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline)
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isFolded)
        .task {
            // Opening My work already reads it (`reloadProjectsData`); only a section shown before that read asks.
            if model.doneLatelyStatus == .idle { await model.reloadDoneLately() }
        }
    }

    private var header: some View {
        Button {
            isFolded.toggle()
        } label: {
            HStack(spacing: Spacing.space2) {
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Brand.inkSubtle)
                    .rotationEffect(.degrees(isFolded ? -90 : 0))
                    .frame(width: 14)
                    .accessibilityHidden(true)

                Image(systemName: "checkmark.circle")
                    .purlayFont(Typography.heading, weight: .semibold)
                    .foregroundStyle(Brand.successText)
                    .accessibilityHidden(true)

                Text(ProjectsWords.doneLatelyTitle)
                    .purlayType(Typography.heading)
                    .foregroundStyle(Brand.ink)
                    .lineLimit(1)

                Text(matching.count, format: .number)
                    .purlayFont(Typography.fine, weight: .semibold)
                    .monospacedDigit()
                    .foregroundStyle(Brand.inkMuted)
                    .padding(.horizontal, Spacing.space2)
                    .padding(.vertical, 2.5)
                    .background(Brand.surface200, in: .capsule)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.space4)
            .frame(maxWidth: .infinity, minHeight: Size.sizeControlTouch, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(Text(isFolded ? ProjectsWords.foldCollapsed : ProjectsWords.foldExpanded))
    }

    @ViewBuilder
    private var content: some View {
        let page = DoneLatelyCap.split(matching)
        VStack(alignment: .leading, spacing: 0) {
            if model.doneLatelyStatus == .failed {
                HStack(spacing: Spacing.space3) {
                    Text(ProjectsWords.doneLatelyFailed)
                        .purlayFont(Typography.control, weight: .regular)
                        .foregroundStyle(Brand.dangerText)
                    Spacer(minLength: 0)
                    Button {
                        Task { await model.reloadDoneLately() }
                    } label: {
                        Text(EngineWords.tryAgain)
                    }
                    .purlayActionButton(.secondary, compact: true, shape: .capsule)
                }
                .padding(.horizontal, Spacing.space4)
                .padding(.vertical, Spacing.space2_5)
            } else if model.doneLatelyStatus == .loading && model.doneLatelyItems.isEmpty {
                ProgressView(ProjectsWords.loadingProjects)
                    .frame(maxWidth: .infinity)
                    .padding(Spacing.space4)
            } else if page.shown.isEmpty {
                Text(ProjectsWords.doneLatelyEmpty)
                    .purlayFont(Typography.control, weight: .regular)
                    .foregroundStyle(Brand.inkMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spacing.space4)
                    .padding(.vertical, Spacing.space2_5)
            }

            ForEach(Array(page.shown.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Rectangle()
                        .fill(Brand.workDivider)
                        .frame(height: Stroke.strokeHairline)
                }
                doneRow(item)
            }

            if page.more > 0 {
                Rectangle()
                    .fill(Brand.workDivider)
                    .frame(height: Stroke.strokeHairline)

                Text(ProjectsWords.doneLatelyMore(page.more))
                    .purlayFont(Typography.control, weight: .regular)
                    .foregroundStyle(Brand.inkMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spacing.space4)
                    .padding(.vertical, Spacing.space2_5)
            }
        }
    }

    /// At an accessibility text size the key sits above the title and the title takes the lines it needs (A11Y-02).
    private var doneRowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.space1))
            : AnyLayout(HStackLayout(spacing: Spacing.space2))
    }

    private func doneRow(_ item: WorkItem) -> some View {
        let itemKey = viewModel.formattedKey(for: item, projects: model.projects)
        return Button {
            onInspect(item)
        } label: {
            doneRowLayout {
                if let itemKey {
                    Text(itemKey)
                        .purlayFont(Typography.fine, weight: .semibold, design: .monospaced)
                        .foregroundStyle(Brand.inkMuted)
                        .padding(.horizontal, Spacing.space2)
                        .padding(.vertical, 2.5)
                        .background(Brand.surface200, in: .rect(cornerRadius: Radius.radiusChip))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.radiusChip)
                                .strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline)
                        }
                }

                Text(item.title)
                    .purlayFont(Typography.row, weight: .medium)
                    .foregroundStyle(Brand.inkSubtle)
                    .strikethrough()
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)

                if let blockedBy = model.myWorkBlocked[item.id.value] {
                    WorkItemBlockedChip(blockedBy: blockedBy)
                }

                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.space2 : 0)
            .frame(
                maxWidth: .infinity,
                minHeight: WorkItemRowMetrics.minHeight(density: viewModel.cardDensity, isPhoneWidth: isPhone),
                alignment: .leading
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .workItemActions(model: model, item: item, itemKey: itemKey, onOpen: { onInspect(item) })
    }
}

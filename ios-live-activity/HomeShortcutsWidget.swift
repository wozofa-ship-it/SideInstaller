import SwiftUI
import UIKit
import WidgetKit

struct HomeShortcutsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SideInstallerHomeShortcuts", provider: ShortcutsProvider()) { _ in
            HomeShortcutsView()
                .containerBackground(for: .widget) { Color(uiColor: .secondarySystemBackground) }
        }
        .configurationDisplayName("SideInstaller Shortcuts")
        .description("Open your apps, files, downloads and sources.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct ShortcutsEntry: TimelineEntry {
    let date: Date
}

private struct ShortcutsProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShortcutsEntry {
        ShortcutsEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (ShortcutsEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShortcutsEntry>) -> Void) {
        // The shortcuts have no data to reload.
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

private struct HomeShortcutsView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .systemSmall {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "SideInstaller")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Label {
                    Text(HomeWidgetDestination.apps.title)
                        .foregroundStyle(.primary)
                } icon: {
                    Image(systemName: HomeWidgetDestination.apps.symbol)
                        .foregroundStyle(.tint)
                }
                .font(.headline)
                .accessibilityAddTraits(.isLink)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .widgetURL(HomeWidgetDestination.apps.url)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: "SideInstaller")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(HomeWidgetDestination.allCases, id: \.rawValue) { destination in
                        Link(destination: destination.url) {
                            VStack(spacing: 6) {
                                Image(systemName: destination.symbol)
                                    .font(.title3.weight(.medium))
                                    .foregroundStyle(.tint)
                                Text(destination.title)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.primary)
                            }
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .padding(.horizontal, 3)
                            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
        }
    }
}

private extension HomeWidgetDestination {
    var title: LocalizedStringKey {
        switch self {
        case .apps: "Apps"
        case .files: "Files"
        case .downloads: "Downloads"
        case .sources: "Sources"
        }
    }

    var symbol: String {
        switch self {
        case .apps: "square.grid.2x2"
        case .files: "folder"
        case .downloads: "arrow.down.circle"
        case .sources: "storefront"
        }
    }
}

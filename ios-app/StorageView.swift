import Foundation
import SwiftUI

struct StorageView: View {
    @State private var usage: StorageUsage?
    @State private var scanning = false
    @State private var clearing = false
    @State private var confirmClearCache = false
    @State private var cleanupError: String?

    var body: some View {
        List {
            if let usage {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(L("Local storage"), systemImage: "internaldrive")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(CZFFormattedSize.size(usage.total))
                            .font(.title.bold())
                            .monospacedDigit()
                    }
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                } footer: {
                    Text(usage.partial
                         ? L("Some files could not be read. Sizes may be incomplete.")
                         : L("Includes documents, application support, caches and temporary files."))
                }

                Section {
                    ForEach(StorageUsage.Category.allCases) { category in
                        let files = usage.files[category, default: []]
                        let size = CZFFormattedSize.size(usage.sizes[category, default: 0])
                        if files.isEmpty {
                            LabeledContent(category.title, value: size)
                        } else {
                            NavigationLink {
                                details(category, files: files)
                            } label: {
                                LabeledContent(category.title, value: size)
                            }
                        }
                    }
                    .monospacedDigit()
                }
                Section {
                    Button(role: .destructive) { confirmClearCache = true } label: {
                        if clearing {
                            ProgressView(L("Clearing IPA information cache…"))
                        } else {
                            Label(L("Clear IPA information cache"), systemImage: "trash")
                        }
                    }
                    .disabled(scanning || clearing)
                }
            } else {
                ProgressView(L("Calculating storage usage…"))
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(L("Storage and maintenance"))
        .navigationBarTitleDisplayMode(.inline)
        .task { if usage == nil { await reload() } }
        .refreshable { if !clearing { await reload() } }
        .confirmationDialog(L("Clear IPA information cache"), isPresented: $confirmClearCache,
                            titleVisibility: .visible) {
            Button(L("Clear"), role: .destructive) { Task { await clearCache() } }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("The app can rebuild this cache from your IPA files."))
        }
        .alert(L("Could not clear the cache"), isPresented: Binding(
            get: { cleanupError != nil },
            set: { if !$0 { cleanupError = nil } }
        )) {
            Button(L("OK"), role: .cancel) { cleanupError = nil }
        } message: {
            Text(cleanupError ?? "")
        }
    }

    private func details(_ category: StorageUsage.Category, files: [StorageUsage.File]) -> some View {
        List(files) { file in
            VStack(alignment: .leading, spacing: 5) {
                LabeledContent {
                    Text(CZFFormattedSize.size(file.bytes)).monospacedDigit()
                } label: {
                    Text(file.name)
                }
                Text(file.directory)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .padding(.vertical, 3)
        }
        .listStyle(.insetGrouped)
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func clearCache() async {
        guard !scanning, !clearing else { return }
        clearing = true
        defer { clearing = false }
        do {
            try await Task.detached(priority: .utility) { try IPALibrary.clearAppInfoCache() }.value
            await reload()
        } catch {
            cleanupError = error.localizedDescription
        }
    }

    private func reload() async {
        guard !scanning else { return }
        scanning = true
        defer { scanning = false }
        let scan = Task.detached(priority: .utility) { StorageUsage.scan() }
        let result = await withTaskCancellationHandler {
            await scan.value
        } onCancel: {
            scan.cancel()
        }
        if !Task.isCancelled { usage = result }
    }
}

private struct StorageUsage: Sendable {
    enum Category: String, CaseIterable, Identifiable, Sendable {
        case ipa, signed, support, cache, temporary, other
        var id: Self { self }

        var title: String {
            switch self {
            case .ipa: L("IPA files")
            case .signed: L("Signed folder")
            case .support: L("Application support")
            case .cache: L("App caches")
            case .temporary: L("Temporary files")
            case .other: L("Other files")
            }
        }
    }

    struct File: Identifiable, Sendable {
        let id: String
        let name: String
        let directory: String
        let bytes: Int
    }

    private(set) var files: [Category: [File]] = [:]
    private(set) var sizes: [Category: Int] = [:]
    private(set) var partial = false
    var total: Int { sizes.values.reduce(0, +) }

    static func scan() -> Self {
        let manager = FileManager.default
        let roots: [(URL, String, Category?)] = [
            (URL.documentsDirectory, "Documents", nil),
            (URL.applicationSupportDirectory, "Library/Application Support", .support),
            (URL.cachesDirectory, "Library/Caches", .cache),
            (manager.temporaryDirectory, "tmp", .temporary)
        ]
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        var usage = Self()
        for (root, label, fixedCategory) in roots {
            let directory = root.standardizedFileURL
            guard manager.fileExists(atPath: directory.path) else { continue }
            var hadReadError = false
            guard let enumerator = manager.enumerator(
                at: directory,
                includingPropertiesForKeys: Array(keys),
                errorHandler: { _, _ in
                    hadReadError = true
                    return true
                }
            ) else {
                usage.partial = true
                continue
            }

            let prefix = directory.path + "/"
            for case let url as URL in enumerator {
                if Task.isCancelled { return usage }
                guard let values = try? url.resourceValues(forKeys: keys) else {
                    hadReadError = true
                    continue
                }
                if values.isSymbolicLink == true {
                    enumerator.skipDescendants()
                    continue
                }
                guard values.isRegularFile == true, let bytes = values.fileSize,
                      url.path.hasPrefix(prefix) else { continue }
                let path = String(url.path.dropFirst(prefix.count))
                let category = fixedCategory ?? documentCategory(path: path, url: url)
                let parent = (path as NSString).deletingLastPathComponent
                let displayDirectory = parent.isEmpty ? label : label + "/" + parent
                usage.files[category, default: []].append(
                    File(id: url.path, name: url.lastPathComponent, directory: displayDirectory, bytes: bytes)
                )
                usage.sizes[category, default: 0] += bytes
            }
            usage.partial = usage.partial || hadReadError
        }
        for category in Category.allCases {
            usage.files[category]?.sort {
                if $0.bytes == $1.bytes { return $0.id < $1.id }
                return $0.bytes > $1.bytes
            }
        }
        return usage
    }

    private static func documentCategory(path: String, url: URL) -> Category {
        if path.hasPrefix("Signed/") { return .signed }
        return url.pathExtension.lowercased() == "ipa" ? .ipa : .other
    }
}

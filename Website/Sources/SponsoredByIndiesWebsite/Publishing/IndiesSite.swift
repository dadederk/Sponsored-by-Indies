import Foundation
import Ignite

struct IndiesSite: Site {
    let preview: Bool
    let identity: SiteIdentity
    var url: URL
    let homePage: MarketingPage
    private let pages: [MarketingPage]
    private var assetVersion = DesignTokens.version
    var name: String { identity.name }
    var titleSuffix: String { " · " + identity.name }
    var description: String? { identity.summary }
    var useDefaultBootstrapURLs: BootstrapOptions = .localBootstrap
    var builtInIconsEnabled: BootstrapOptions = .localBootstrap
    var darkTheme: (any Theme)? = nil
    var lightTheme: (any Theme)? = IndiesTheme()
    var feedConfiguration: FeedConfiguration? = nil
    var searchIndex: SearchIndex { SearchIndex(pages: [homePage] + pages, siteURL: url) }
    var layout: MarketingLayout { MarketingLayout(preview: preview, identity: identity, searchIndex: searchIndex, assetVersion: assetVersion) }

    init(catalog: Catalog, preview: Bool, url: URL, publicationDate: Date = .now, identity: SiteIdentity = .sponsored) {
        self.preview = preview
        self.identity = identity
        self.url = url
        // Capture the catalogue and date once so rendering and indexing cannot
        // select different editions if a build crosses midnight.
        let registry = Pages(catalog: catalog, date: publicationDate, preview: preview)
        homePage = identity == .sponsored ? registry.home : registry.showcase(preview: preview)
        pages = identity == .sponsored ? registry.all : []
    }

    /// Keep all generated assets and indexing policy inside the staged publication.
    mutating func generate(sourceDirectory: URL, buildDirectory: URL) async throws {
        assetVersion = try AssetFingerprint.make(in: sourceDirectory)
        let files = FileManager.default
        let preparedSource = sourceDirectory.appending(path: ".build/image-source-\(UUID().uuidString)")
        try files.createDirectory(at: preparedSource, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: preparedSource) }
        try Self.prepareSource(from: sourceDirectory, at: preparedSource)
        try await publish(sourceDirectory: preparedSource, buildDirectory: buildDirectory)
        try await SocialPreview.install(in: buildDirectory, identity: identity,
                                       bundles: pages.compactMap(\.bundleArtwork))
        try ImageOptimization.compressPNGs(in: buildDirectory,
                                          cacheDirectory: sourceDirectory.appending(path: ".build/optimized-pngs"))
        try SocialPreview.installBrowserIcon(in: buildDirectory)
        try searchIndex.install(in: buildDirectory)
        if !preview && identity == .showcase {
            try ShowcasePublication.install(in: buildDirectory, url: url)
        }
    }

    /// Ignite looks for image variants while rendering, so the logo and card
    /// images must already be at their published paths in the staged assets.
    static func prepareSource(from sourceDirectory: URL, at preparedSource: URL) throws {
        let files = FileManager.default
        for folder in ["Assets", "Content", "Includes", "Fonts"] {
            let original = sourceDirectory.appending(path: folder)
            if files.fileExists(atPath: original.path) {
                try files.copyItem(at: original, to: preparedSource.appending(path: folder))
            }
        }
        let assets = preparedSource.appending(path: "Assets")
        try DesignTokens.install(in: assets)
        try ImageOptimization.prepare(in: assets)
    }

    var staticPages: [any StaticPage] {
        return pages.map { $0 as any StaticPage }
    }
}

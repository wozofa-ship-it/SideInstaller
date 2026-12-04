import AppIntents
import CoreLocation
import Foundation
import Testing
@testable import SideInstaller

/// The parts of the Shortcuts actions that don't need a device: what they
/// report, the values they hand on, and the files they're handed.
@Suite("Shortcuts actions")
@MainActor
struct ShortcutsTests {

    private func job(_ name: String, _ state: RefreshJob.State) -> RefreshJob {
        RefreshJob(bundleID: "com.example.\(name)", name: name,
                   ipa: URL(fileURLWithPath: "/tmp/\(name).ipa"),
                   // Fork's RefreshJob carries the SIDE-33 IPA snapshot
                   // (size + mtime); the report under test doesn't read it.
                   ipaSize: 0, ipaModified: 0,
                   teamID: nil, state: state)
    }

    /// The headline is translated, so only its line is counted.
    @Test("A refresh report counts what was refreshed and says why the rest wasn't")
    func report() throws {
        let outcome = SideloadedAppsManager.RefreshOutcome(jobs: [
            job("SideStore", .done),
            job("Feather", .failed("No route to host")),
            job("StikDebug", .done),
        ])
        #expect(outcome.refreshed == 2)
        let lines = try Shortcuts.report(outcome).components(separatedBy: "\n")
        #expect(lines.count == 2)
        #expect(lines.last == "Feather: No route to host")
    }

    @Test("A refresh that refreshed nothing stops the shortcut, saying why")
    func reportThrows() {
        let outcome = SideloadedAppsManager.RefreshOutcome(jobs: [
            job("SideStore", .failed("Signed by another team")),
        ])
        #expect(throws: ShortcutError.self) { try Shortcuts.report(outcome) }
        do {
            _ = try Shortcuts.report(outcome)
        } catch let error as ShortcutError {
            #expect(error.message.hasSuffix("SideStore: Signed by another team"))
        } catch {
            Issue.record("unexpected \(error)")
        }
    }

    @Test("A place handed on keeps its spot and its name")
    func placemark() throws {
        let spot = CLLocationCoordinate2D(latitude: 45.46421, longitude: 9.19)
        let placemark = CLPlacemark.at(spot, named: "Duomo")
        #expect(placemark.name == "Duomo")
        #expect(placemark.shortcutName == "Duomo")
        let coordinate = try placemark.requiredCoordinate()
        #expect(coordinate.latitude == spot.latitude)
        #expect(coordinate.longitude == spot.longitude)
    }

    @Test("Coordinates off the globe aren't set")
    func validity() {
        #expect(LocationManager.isValid(CLLocationCoordinate2D(latitude: 90, longitude: -180)))
        #expect(!LocationManager.isValid(CLLocationCoordinate2D(latitude: 90.1, longitude: 0)))
        #expect(!LocationManager.isValid(CLLocationCoordinate2D(latitude: 0, longitude: 180.5)))
        #expect(!LocationManager.isValid(CLLocationCoordinate2D(latitude: .nan, longitude: 0)))
    }

    @Test("A saved place reads the same as an entity")
    func savedPlace() {
        let place = SavedPlace(name: "Home", latitude: 41.9, longitude: 12.5)
        let entity = SavedPlaceEntity(place)
        #expect(entity.id == place.id)
        #expect(entity.name == "Home")
        #expect(entity.coordinate.latitude == 41.9)
        #expect(entity.coordinate.longitude == 12.5)
        #expect(entity.location?.name == "Home")
    }

    @Test("An app picked before the device was read stands in under its bundle ID")
    func placeholderApp() {
        let app = SideloadedAppEntity(placeholder: "com.example.app")
        #expect(app.id == "com.example.app")
        #expect(app.name == "com.example.app")
        #expect(app.canBeRefreshed == false)
    }

    @Test("Each option is the app's own value")
    func options() {
        #expect(RouteSpeedOption.allCases.map(\.speed) == [.recorded, .walk, .cycle, .drive])
        #expect(TravelModeOption.allCases.map(\.mode) == [.walk, .cycle, .drive])
        #expect(InstallableApp.allCases.map(\.source) == [.sideStore, .liveContainer, .madeira, .altStore])
        #expect(ReleaseTrack.allCases.map(\.channel) == [.stable, .nightly])
    }

    @Test("A file handed over is copied into a folder of its own, and goes with it")
    func temporaryCopy() throws {
        let contents = Data("<gpx/>".utf8)
        // A name with a path in it stays in the folder.
        let file = IntentFile(data: contents, filename: "../Walk.gpx")
        let copy = try Shortcuts.temporaryCopy(of: file, defaultName: "Route.gpx")
        #expect(copy.lastPathComponent == "Walk.gpx")
        #expect(copy.deletingLastPathComponent().lastPathComponent.hasPrefix("ShortcutsInput-"))
        #expect(try Data(contentsOf: copy) == contents)
        Shortcuts.discard(copy)
        #expect(!FileManager.default.fileExists(atPath: copy.deletingLastPathComponent().path))
    }
}

@Suite("Home Screen widget links")
struct HomeWidgetLinkTests {
    @Test("Every shortcut links to its own tab", arguments: HomeWidgetDestination.allCases)
    func widgetLinkRoundTrip(destination: HomeWidgetDestination) {
        #expect(HomeWidgetDestination(url: destination.url) == destination)
    }

    @Test("Other actions and malformed routes don't select a tab", arguments: [
        "sideinstaller://refresh-all",
        "sideinstaller://install?url=https://example.com/app.ipa",
        "sideinstaller://open/settings",
        "sideinstaller://open/apps/extra",
        "sideinstaller://open/apps?url=https://example.com/app.ipa",
        "https://open/apps"
    ])
    func otherLinks(value: String) throws {
        let url = try #require(URL(string: value))
        #expect(HomeWidgetDestination(url: url) == nil)
    }
}

@Suite("File versions")
@MainActor
struct FileVersionTests {
    @Test("Build numbers order packages with the same marketing version")
    func previewBuilds() {
        #expect(FilesTabView.compareVersions("0.9.231", build: "357",
                                             installed: "0.9.231", installedBuild: "356") == .orderedDescending)
        #expect(FilesTabView.compareVersions("0.9.231", build: "9",
                                             installed: "0.9.231", installedBuild: "10") == .orderedAscending)
        #expect(FilesTabView.compareVersions("0.9.231", build: "357",
                                             installed: "0.9.231", installedBuild: "357") == .orderedSame)
    }

    @Test("Marketing version takes priority and unknown builds preserve version matching")
    func marketingVersion() {
        #expect(FilesTabView.compareVersions("0.9.232", build: "1",
                                             installed: "0.9.231", installedBuild: "357") == .orderedDescending)
        #expect(FilesTabView.compareVersions("0.9.231", build: "358",
                                             installed: "0.9.231", installedBuild: nil) == .orderedSame)
    }
}

@Suite("Enterprise installation links")
struct EnterpriseInstallLinkTests {
    @Test("The complete HTTPS manifest URL survives the system handoff")
    func manifestQuery() throws {
        let manifest = try #require(URL(string: "https://example.org/My%20App.plist?token=a%2Bb&expiry=42"))
        let install = try #require(OTAInstallServer.publicInstallURL(manifestURL: manifest))
        let components = try #require(URLComponents(url: install, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "itms-services")
        #expect(components.queryItems == [
            URLQueryItem(name: "action", value: "download-manifest"),
            URLQueryItem(name: "url", value: manifest.absoluteString)
        ])
    }

    @Test("A generated enterprise manifest passes validation")
    func generatedManifest() throws {
        let manifest = try #require(OTAInstallServer.publicManifestData(
            ipaFileName: "My App.ipa", appName: "My App", bundleID: "org.example.app", version: "1.0"
        ))
        #expect(OTAInstallServer.isPublicInstallManifest(manifest))
        #expect(OTAInstallServer.isPublicInstallManifest(manifest, expectedBundleID: "org.example.app"))
        #expect(!OTAInstallServer.isPublicInstallManifest(manifest, expectedBundleID: "org.example.other"))
        #expect(!OTAInstallServer.isPublicInstallManifest(Data("<html>Not found</html>".utf8)))
    }

    @Test("A manifest without a direct HTTPS software package is rejected", arguments: [
        "http://example.org/app.ipa", "file:///app.ipa", "https://user@example.org/app.ipa", ""
    ])
    func invalidPackage(value: String) throws {
        let item: [String: Any] = [
            "metadata": ["kind": "software", "bundle-identifier": "org.example.app"],
            "assets": [["kind": "software-package", "url": value]]
        ]
        let plist = ["items": [item]]
        let manifest = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        #expect(!OTAInstallServer.isPublicInstallManifest(manifest))
    }

    @Test("The handoff refuses invalid or credential-bearing manifest links", arguments: [
        "http://example.org/app.plist",
        "file:///app.plist",
        "https://user:password@example.org/app.plist",
        "https://example.org/app.plist#fragment",
        "https:///app.plist"
    ])
    func invalidManifest(value: String) throws {
        let url = try #require(URL(string: value))
        #expect(OTAInstallServer.publicInstallURL(manifestURL: url) == nil)
    }
}

import Foundation

/// Reading the catalog file. Its shape:
///
/// ```json
/// { "version": 1,
///   "starters": [
///     { "id": "video", "name": "Video",
///       "sites": [ { "domain": "youtube.com", "extraDomains": ["youtu.be"] },
///                  { "domain": "vimeo.com" } ] } ] }
/// ```
///
/// Keys the reader does not know are ignored, so the file can carry an `"about"` note.
extension StarterCatalog {
    public static let supportedVersion = 1

    /// Reads and checks the file. Refuses the whole file on any mistake rather than
    /// skipping the bad part: it ships inside the app, and the tests read the real one.
    public init(data: Data) throws(StarterCatalogError) {
        let file: File
        do {
            file = try JSONDecoder().decode(File.self, from: data)
        } catch {
            throw .unreadable(reason: String(describing: error))
        }
        guard file.version == StarterCatalog.supportedVersion else {
            throw .unsupportedVersion(version: file.version)
        }
        guard !file.starters.isEmpty else {
            throw .noStarters
        }
        var seenIDs: Set<String> = []
        var seenNames: Set<String> = []
        var starters: [StarterList] = []
        for entry in file.starters {
            let starter = try StarterCatalog.starter(from: entry)
            guard seenIDs.insert(starter.id).inserted else {
                throw .repeatedStarterID(starterID: starter.id)
            }
            guard seenNames.insert(PolicyLimits.nameComparisonKey(starter.name)).inserted else {
                throw .repeatedName(starterID: starter.id)
            }
            starters.append(starter)
        }
        self.init(starters: starters)
    }

    private static func starter(from entry: File.Starter) throws(StarterCatalogError) -> StarterList {
        let id = entry.id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, id == entry.id else {
            throw .invalidStarterID(text: entry.id)
        }
        guard PolicyLimits.nameProblem(of: entry.name) == nil else {
            throw .invalidName(starterID: id)
        }
        guard !entry.sites.isEmpty else {
            throw .noSites(starterID: id)
        }
        var seenDomains: Set<Domain> = []
        var sites: [StarterSite] = []
        for siteEntry in entry.sites {
            let domain = try storedDomain(siteEntry.domain, starterID: id)
            var extras: [Domain] = []
            for text in siteEntry.extraDomains ?? [] {
                extras.append(try storedDomain(text, starterID: id))
            }
            for candidate in [domain] + extras {
                guard seenDomains.insert(candidate).inserted else {
                    throw .repeatedDomain(starterID: id, domain: candidate.name)
                }
            }
            sites.append(StarterSite(domain: domain, extraDomains: extras))
        }
        return StarterList(id: id, name: PolicyLimits.trimmedName(entry.name), sites: sites)
    }

    /// `text` as a domain, only if it is already written the way a rule stores it, so the
    /// file says exactly what is added.
    private static func storedDomain(_ text: String, starterID: String) throws(StarterCatalogError) -> Domain {
        guard let domain = Domain(host: text), domain.name == text, domain.withoutWWWPrefix == domain else {
            throw .invalidDomain(starterID: starterID, text: text)
        }
        return domain
    }

    /// The file as written. Only for reading: what the app uses is `StarterList`.
    private struct File: Decodable {
        struct Site: Decodable {
            let domain: String
            let extraDomains: [String]?
        }

        struct Starter: Decodable {
            let id: String
            let name: String
            let sites: [Site]
        }

        let version: Int
        let starters: [Starter]
    }
}

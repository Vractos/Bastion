#if DEBUG
    import BastionCore
    import BastionEngine
    import Foundation
    import OSLog

    /// Runs the real update code on a local release archive, into a scratch folder, as the
    /// user: `BastionDaemon --rehearse-update <archive> --root <folder> [--installed-version <v>]`.
    ///
    /// Everything after the download is what an installed daemon does: the staging folder,
    /// `ditto`, the signature and version checks, and the install steps, with every path under
    /// `<folder>` (`UpdateLayout(root:)`) and nothing given to root. Nothing is fetched,
    /// launchd is not touched, and the process ends with the outcome instead of restarting.
    /// The archive must be named as a release (`Bastion-<version>.zip`). `--installed-version`
    /// pretends another installed version, to get past "not newer" with a build of the current
    /// one.
    ///
    /// Debug builds only, like the development folder override.
    enum UpdateRehearsal {
        static let flag = "--rehearse-update"

        struct Options {
            let archive: URL
            let version: AppVersion
            let root: URL
            let installedVersion: AppVersion?
        }

        /// Runs the rehearsal when the arguments ask for one and returns the exit status;
        /// `nil` when they do not.
        static func runIfAsked(arguments: [String], logger: Logger) async -> Int32? {
            guard arguments.dropFirst().first == flag else {
                return nil
            }
            switch options(from: Array(arguments.dropFirst(2))) {
            case .failure(let problem):
                printError("\(problem)\nUsage: BastionDaemon \(flag) <Bastion-<version>.zip> --root <folder> "
                    + "[--installed-version <version>]")
                return 2
            case .success(let options):
                return await run(options, logger: logger)
            }
        }

        private struct UsageProblem: Error, CustomStringConvertible {
            let description: String
        }

        private static func options(from arguments: [String]) -> Result<Options, UsageProblem> {
            guard let archivePath = arguments.first, !archivePath.hasPrefix("--") else {
                return .failure(UsageProblem(description: "No archive given."))
            }
            var values: [String: String] = [:]
            var rest = arguments.dropFirst()
            while let name = rest.popFirst() {
                guard ["--root", "--installed-version"].contains(name), let value = rest.popFirst() else {
                    return .failure(UsageProblem(description: "Unexpected argument \(name)."))
                }
                values[name] = value
            }
            let archive = URL(filePath: archivePath).standardizedFileURL
            guard let version = version(ofArchiveNamed: archive.lastPathComponent) else {
                return .failure(UsageProblem(description: "The archive is not named Bastion-<version>.zip."))
            }
            guard let rootPath = values["--root"], rootPath.hasPrefix("/") else {
                return .failure(UsageProblem(description: "--root must be an absolute path."))
            }
            let root = URL(filePath: rootPath, directoryHint: .isDirectory).standardizedFileURL
            // Gotcha: the root of the disk would make this the real install.
            guard root.pathComponents.count > 1 else {
                return .failure(UsageProblem(description: "--root must not be the root of the disk."))
            }
            var installedVersion: AppVersion?
            if let text = values["--installed-version"] {
                guard let parsed = AppVersion(text) else {
                    return .failure(UsageProblem(description: "--installed-version is not a version."))
                }
                installedVersion = parsed
            }
            return .success(Options(archive: archive, version: version, root: root, installedVersion: installedVersion))
        }

        private static func version(ofArchiveNamed name: String) -> AppVersion? {
            let prefix = "Bastion-"
            let suffix = ".zip"
            guard name.hasPrefix(prefix), name.hasSuffix(suffix),
                  let version = AppVersion(String(name.dropFirst(prefix.count).dropLast(suffix.count))),
                  UpdateSource.archiveName(for: version) == name
            else {
                return nil
            }
            return version
        }

        private static func run(_ options: Options, logger: Logger) async -> Int32 {
            guard geteuid() != 0 else {
                printError("Rehearse as yourself, not as root.")
                return 2
            }
            guard let installed = options.installedVersion ?? BastionDaemon.ownVersion() else {
                printError("This build has no readable version; pass --installed-version.")
                return 2
            }
            let layout = UpdateLayout(root: options.root)
            let effects = SystemUpdateEffects(
                source: LocalReleaseSource(archive: options.archive, version: options.version),
                files: UpdateFiles(stagingDirectory: layout.stagingDirectory, handsFilesToRoot: false),
                logger: logger
            )
            print("Rehearsing the update from \(installed) to \(options.version) under \(options.root.path).")
            let outcome = await UpdateInstaller(effects: effects, layout: layout).install(
                options.version,
                over: installed,
                report: { print("status: \($0)") },
                onStep: { print("step: \($0.rawValue)") }
            )
            switch outcome {
            case .installed(let version):
                print("Installed \(version) under \(options.root.path). Nothing was restarted.")
                return 0
            case .failed(let reason, let step, let detail):
                print("Failed at \(step.rawValue): \(reason.rawValue). \(detail ?? "")")
                return 1
            }
        }

        private static func printError(_ text: String) {
            FileHandle.standardError.write(Data("\(text)\n".utf8))
        }
    }
#endif

import Foundation
import Security

/// Checks code on disk with the Security framework: what the daemon's updater does to the new
/// app and the new daemon before installing them (`UpdateEffects.checkSignature`), and reads
/// the version their signature covers.
///
/// Gotcha: the check reads the files as they are on disk now, so it means something only for
/// files no one else can change until they are installed. The updater checks them in its
/// staging folder, which only root can open (`UpdateLayout`).
public enum CodeSignatureVerifier {
    /// The key of the entitlement that makes a build debuggable.
    static let getTaskAllowEntitlement = "com.apple.security.get-task-allow"

    /// Strict validation, nested code (frameworks, helpers, plug-ins) and every architecture,
    /// as `codesign --verify --strict --deep` does in `scripts/install.sh`.
    static let validityFlags = SecCSFlags(
        rawValue: kSecCSStrictValidate | kSecCSCheckNestedCode | kSecCSCheckAllArchitectures
    )

    /// Whether `code` (an app bundle or a single tool) is validly signed and satisfies
    /// `requirement`, and whether it is a debuggable build.
    public static func check(_ code: URL, requirement: String) -> CodeSignatureCheck {
        guard let staticCode = staticCode(at: code),
              let compiled = compiledRequirement(requirement),
              SecStaticCodeCheckValidityWithErrors(staticCode, validityFlags, compiled, nil) == errSecSuccess
        else {
            return .notSatisfied
        }
        guard let information = signingInformation(of: staticCode) else {
            return .notSatisfied
        }
        // Gotcha: only the outer code's entitlements. The app carries no nested code today (no
        // frameworks, helpers or extensions); one added later needs its own debuggable check.
        let entitlements = information[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        if entitlements?[getTaskAllowEntitlement] as? Bool == true {
            return .debuggable
        }
        return .valid
    }

    /// `CFBundleShortVersionString` of the Info.plist bound into the signature of `code`: the
    /// bundle's own for an app, the one embedded in the binary for a tool
    /// (`CREATE_INFOPLIST_SECTION_IN_BINARY`). `nil` when there is none.
    ///
    /// Gotcha: read through the signature, not from the file, so the version compared is the
    /// one the signature vouches for. A tool's embedded property list is in the signature only
    /// because the signing binds it; a plain read of the bundle would trust an unsealed file.
    public static func signedVersion(of code: URL) -> String? {
        guard let staticCode = staticCode(at: code),
              let information = signingInformation(of: staticCode),
              let infoPlist = information[kSecCodeInfoPList as String] as? [String: Any]
        else {
            return nil
        }
        return infoPlist["CFBundleShortVersionString"] as? String
    }

    // MARK: - Security framework

    private static func staticCode(at url: URL) -> SecStaticCode? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess else {
            return nil
        }
        return code
    }

    private static func compiledRequirement(_ text: String) -> SecRequirement? {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess else {
            return nil
        }
        return requirement
    }

    private static func signingInformation(of code: SecStaticCode) -> [String: Any]? {
        var information: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation | kSecCSRequirementInformation)
        guard SecCodeCopySigningInformation(code, flags, &information) == errSecSuccess else {
            return nil
        }
        return information as? [String: Any]
    }
}

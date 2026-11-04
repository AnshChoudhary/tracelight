import Foundation

public enum DeletionLaw: String, CaseIterable {
    case ccpa, gdpr, pdpl

    public var name: String {
        switch self {
        case .ccpa: return "CCPA / CPRA (California)"
        case .gdpr: return "GDPR (EU / UK)"
        case .pdpl: return "UAE PDPL"
        }
    }
    public var reference: String {
        switch self {
        case .ccpa: return "the California Consumer Privacy Act (CCPA/CPRA)"
        case .gdpr: return "Article 17 of the General Data Protection Regulation (GDPR)"
        case .pdpl: return "the UAE Personal Data Protection Law (Federal Decree-Law 45/2021)"
        }
    }
    /// Shown above the letter. Honest about what the law can do today.
    public var note: String {
        switch self {
        case .pdpl: return "The PDPL’s Executive Regulations still weren’t issued as of Oct 2026, so there’s no practical way to enforce this yet. Companies may still honour it."
        default: return ""
        }
    }
    public var shortName: String {
        switch self {
        case .ccpa: return "CCPA"
        case .gdpr: return "GDPR"
        case .pdpl: return "UAE PDPL"
        }
    }
}

/// Ready-made data deletion request. Port of letter() in prototype/app.js (identical text).
public enum DeletionLetter {
    public static func text(appName: String, law: DeletionLaw) -> String {
        return """
        Subject: Request to delete my personal data (\(law.name))

        To the Data Protection team at \(appName),

        Under \(law.reference), I ask you to:

        1. Delete all personal data you hold about me, including data shared with advertising and analytics partners.
        2. Stop selling or sharing my personal data.
        3. Confirm in writing when this is done, and which third parties were told to delete it.

        Account email or phone: [add yours]

        If you need to verify my identity, tell me what you need.

        Thank you.
        """
    }
}

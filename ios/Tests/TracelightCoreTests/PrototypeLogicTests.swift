import Foundation
import XCTest
@testable import TracelightCore

/// Ports of the prototype's pure logic. The expected values below were produced by running the prototype's own JavaScript.
final class PrototypeLogicTests: XCTestCase {
    func testScamCheckMatchesPrototype() {
        let cases: [(String, ScamLevel, [String])] = [
            ("Emirates Post: your parcel is on hold. Pay AED 3.50 customs fee within 24 hours to release it: http://emiratespost-track.top/pay", .bad,
             ["The link isn’t encrypted (http).", "It pushes you to act fast or pay a small fee.", "It says it’s from Emirates Post, but the link isn’t emiratespost.ae."]),
            ("Hey, lunch tomorrow?", .ok, []),
            ("Your account is suspended, verify your account at https://bit.ly/abc123", .bad,
             ["A shortened link hides where it really goes.", "It pushes you to act fast or pay a small fee."]),
            ("See https://www.careem.com/en-ae/ for details", .ok, []),
            ("Visit http://192.168.4.5/login now", .bad, ["The link points to a bare IP address.", "The link isn’t encrypted (http)."]),
            ("Careem ride receipt: https://careem-pay.xyz/r/1", .bad, ["It says it’s from Careem, but the link isn’t careem.com."]),
            ("Check https://xn--pple-43d.com/id", .warn, ["The address uses look-alike characters."]),
            ("Congratulations, claim your prize at https://example.com", .warn, ["It pushes you to act fast or pay a small fee."]),
            ("", .ok, []),
        ]
        for (text, level, flags) in cases {
            let r = ScamCheck.check(text)
            XCTAssertEqual(r.level, level, text)
            XCTAssertEqual(r.flags, flags, text)
        }
    }

    func testDeletionLetterMatchesPrototype() {
        XCTAssertEqual(DeletionLetter.text(appName: "Careem", law: .ccpa), """
Subject: Request to delete my personal data (CCPA / CPRA (California))

To the Data Protection team at Careem,

Under the California Consumer Privacy Act (CCPA/CPRA), I ask you to:

1. Delete all personal data you hold about me, including data shared with advertising and analytics partners.
2. Stop selling or sharing my personal data.
3. Confirm in writing when this is done, and which third parties were told to delete it.

Account email or phone: [add yours]

If you need to verify my identity, tell me what you need.

Thank you.
""")
        let pdpl = DeletionLetter.text(appName: "Talabat", law: .pdpl)
        XCTAssertTrue(pdpl.hasPrefix("Subject: Request to delete my personal data (UAE PDPL)\n\nTo the Data Protection team at Talabat,"))
        XCTAssertTrue(pdpl.contains("Under the UAE Personal Data Protection Law (Federal Decree-Law 45/2021), I ask you to:"))
        XCTAssertEqual(pdpl, "Subject: Request to delete my personal data (UAE PDPL)\n\nTo the Data Protection team at Talabat,\n\nUnder the UAE Personal Data Protection Law (Federal Decree-Law 45/2021), I ask you to:\n\n1. Delete all personal data you hold about me, including data shared with advertising and analytics partners.\n2. Stop selling or sharing my personal data.\n3. Confirm in writing when this is done, and which third parties were told to delete it.\n\nAccount email or phone: [add yours]\n\nIf you need to verify my identity, tell me what you need.\n\nThank you.")
        XCTAssertEqual(DeletionLaw.pdpl.note, "The PDPL’s Executive Regulations still weren’t issued as of Oct 2026, so there’s no practical way to enforce this yet. Companies may still honour it.")
        XCTAssertEqual(DeletionLaw.ccpa.note, "")
        XCTAssertEqual(DeletionLaw.allCases.map { $0.shortName }, ["CCPA", "GDPR", "UAE PDPL"])
    }
}

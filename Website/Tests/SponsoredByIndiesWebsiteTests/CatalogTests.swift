import Foundation
import Testing

@testable import SponsoredByIndiesWebsite

struct CatalogTests {
    @Test(arguments: ["unsafe URL", "blank bio", "named people", "remote image", "too many links", "unsafe social"])
    func teamProfilesRequireSafeLinksAndCollectiveCredits(problem: String) throws {
        var catalog = CatalogFixture.make()
        catalog.indies[0].people = nil
        catalog.indies[0].team = IndieTeam(websiteURL: "https://example.org/team", bio: "A small creative team.")
        try catalog.validate()
        switch problem {
        case "unsafe URL": catalog.indies[0].team?.websiteURL = "javascript:alert(1)"
        case "blank bio": catalog.indies[0].team?.bio = " "
        case "remote image": catalog.indies[0].team?.portraitPath = "https://example.org/team.jpg"
        case "too many links": catalog.indies[0].team?.socials = (1...5).map {
            SocialLink(label: "Profile \($0)", url: "https://example.org/\($0)")
        }
        case "unsafe social": catalog.indies[0].team?.socials = [SocialLink(label: "Social", url: "javascript:alert(1)")]
        default: catalog.indies[0].people = [IndiePerson(name: "Contact", websiteURL: nil)]
        }
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["blank label", "unsafe URL", "invalid date"])
    func pressMentionRequiresALabelSafeLinkAndPublicationDate(problem: String) throws {
        var catalog = CatalogFixture.make()
        catalog.pressMention = PressMention(label: "Weekly · Issue 1", url: "https://example.org/issue/1", publishedOn: "2026-11-20")
        try catalog.validate()
        #expect(catalog.pressMention?.dateLabel == "20 November 2026")
        switch problem {
        case "blank label": catalog.pressMention?.label = " "
        case "unsafe URL": catalog.pressMention?.url = "javascript:alert(1)"
        default: catalog.pressMention?.publishedOn = "2026-02-30"
        }
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["blank quote", "missing author", "blank author", "missing quote"])
    func pressQuotesRequireTextAndAttribution(problem: String) throws {
        var catalog = CatalogFixture.make()
        catalog.pressMention = PressMention(label: "Weekly", url: "https://example.org/issue", publishedOn: "2026-11-20", quote: "A thoughtful idea.", author: "Sample writer")
        try catalog.validate()
        switch problem {
        case "blank quote": catalog.pressMention?.quote = " "
        case "missing author": catalog.pressMention?.author = nil
        case "blank author": catalog.pressMention?.author = " "
        default: catalog.pressMention?.quote = nil
        }
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["missing text", "repeated text", "unsafe URL", "blank text"])
    func descriptionLinksRequireOneMatchingLabelAndASafeURL(problem: String) throws {
        var catalog = CatalogFixture.make()
        catalog.conferences[0].description = "A conference at Venue."
        catalog.conferences[0].descriptionLink = .init(text: "Venue", url: "https://example.org/venue")
        try catalog.validate()
        switch problem {
        case "missing text": catalog.conferences[0].descriptionLink?.text = "Another venue"
        case "repeated text": catalog.conferences[0].description += " Return to Venue."
        case "unsafe URL": catalog.conferences[0].descriptionLink?.url = "javascript:alert(1)"
        default: catalog.conferences[0].descriptionLink?.text = " "
        }
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["missing quote", "blank quote", "blank author", "unsafe source"])
    func attributedQuotesRequireTextAuthorAndSafeSource(problem: String) throws {
        var catalog = CatalogFixture.make()
        catalog.participations[0].quoteAttribution = QuoteAttribution(name: "Sample maker", sourceURL: "https://example.org/quote")
        switch problem {
        case "missing quote": catalog.participations[0].quote = nil
        case "blank quote": catalog.participations[0].quote = " "
        case "blank author": catalog.participations[0].quoteAttribution?.name = " "
        default: catalog.participations[0].quoteAttribution?.sourceURL = "javascript:alert(1)"
        }
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["empty", "blank name", "blank credit", "blank disclosure", "unsafe URL", "duplicate URL"])
    func makerProfilesRequireValidDistinctLinks(problem: String) throws {
        var catalog = CatalogFixture.make()
        let person = IndiePerson(name: "Sample maker", websiteURL: "https://example.org/profile")
        switch problem {
        case "empty": catalog.indies[0].people = []
        case "blank name": catalog.indies[0].people = [IndiePerson(name: " ", websiteURL: person.websiteURL)]
        case "blank credit": catalog.indies[0].people = [IndiePerson(name: person.name, websiteURL: person.websiteURL, creditName: " ")]
        case "blank disclosure": catalog.indies[0].disclosure = " \n"
        case "unsafe URL": catalog.indies[0].people = [IndiePerson(name: person.name, websiteURL: "javascript:alert(1)")]
        default: catalog.indies[0].people = [person, person]
        }
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: [true, false])
    func builderLinkLimitIncludesTheOptionalWebsite(hasWebsite: Bool) throws {
        var catalog = CatalogFixture.make()
        let socials = (1...(hasWebsite ? 4 : 5)).map {
            SocialLink(label: "Profile \($0)", url: "https://example.org/profile/\($0)")
        }
        catalog.indies[0].people = [IndiePerson(
            name: "Sample maker", websiteURL: hasWebsite ? "https://example.org" : nil, socials: socials)]
        try catalog.validate()
        catalog.indies[0].people?[0].socials?.append(SocialLink(label: "Extra", url: "https://example.org/extra"))
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    private var directory: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Data")
    }

    @Test func curatedContentLoads() throws {
        let catalog = try Catalog.load(from: directory)
        #expect(!catalog.conferences.isEmpty)
        try catalog.validate()
    }

    @Test(arguments: ["date", "introduction", "sections", "heading", "paragraphs", "blank paragraph"])
    func rejectsIncompleteTerms(field: String) throws {
        var catalog = CatalogFixture.make()
        switch field {
        case "date": catalog.terms.updatedOn = "2026-02-30"
        case "introduction": catalog.terms.introduction = "  "
        case "sections": catalog.terms.sections = []
        case "heading": catalog.terms.sections[0].heading = "\n"
        case "paragraphs": catalog.terms.sections[0].paragraphs = []
        default: catalog.terms.sections[0].paragraphs = ["   "]
        }
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test func approvalDoesNotCarryBetweenEditions() throws {
        var catalog = CatalogFixture.make()
        var second = try #require(catalog.editions.first)
        second.id = "sample-2028"
        second.slug = "2028"
        catalog.editions.append(second)
        catalog.participations.append(
            Participation(
                editionID: second.id, indieID: "maker",
                connection: nil, quote: nil, publicationApproved: false))
        try catalog.validate()
        #expect(catalog.visibleParticipations(for: second).isEmpty)
        #expect(catalog.visibleOffers(for: second).isEmpty)
        #expect(catalog.visibleOffers(for: catalog.editions[0]).count == 1)
        catalog.participations[0].quote = nil
        catalog.participations[0].publicationApproved = false
        #expect(catalog.visibleOffers(for: catalog.editions[0]).isEmpty)
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: [[""], ["  "], ["2024", "2024"]])
    func rejectsInvalidConnectionEditions(labels: [String]) throws {
        var catalog = CatalogFixture.make()
        catalog.conferences[0].connectionEditions = labels
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["", "   ", "\n\t"])
    func rejectsBlankApprovedTerms(value: String) throws {
        var catalog = CatalogFixture.make()
        catalog.offers[0].terms = value
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test func rejectsBrokenReferencesAndDuplicateRoutes() throws {
        var catalog = CatalogFixture.make()
        catalog.editions[0].conferenceID = "missing"
        #expect(throws: CatalogError.self) { try catalog.validate() }
        catalog = CatalogFixture.make()
        catalog.conferences.append(catalog.conferences[0])
        #expect(throws: CatalogError.self) { try catalog.validate() }
        catalog = CatalogFixture.make()
        catalog.participations[0].indieID = "missing"
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["2027-02-30", "2027-2-02", "yesterday"])
    func rejectsInvalidDates(value: String) throws {
        var catalog = CatalogFixture.make()
        catalog.editions[0].startDate = value
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test func valueRequiresApprovedCompatibleOffersAndVerification() throws {
        var catalog = CatalogFixture.make()
        catalog.editions[0].valueSummary = ValueSummary(
            explanation: "One compatible saving.", offerIDs: ["tool"])
        try catalog.validate()
        catalog.editions[0].valueSummary?.offerIDs = ["unknown"]
        #expect(throws: CatalogError.self) { try catalog.validate() }
        catalog.editions[0].valueSummary?.offerIDs = ["tool"]
        catalog.offers[0].savingEstimate?.verifiedOn = "not a date"
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["javascript:alert(1)", "https:///", "https://user:password@example.org", "https://example.org/a b"])
    func rejectsUnsafeURLs(value: String) throws {
        var catalog = CatalogFixture.make()
        catalog.conferences[0].websiteURL = value
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["https://example.org/icon.png", "/app-icons/../secret.png", "/app-icons/a\".png"])
    func rejectsUnsafeIconPaths(path: String) throws {
        var catalog = CatalogFixture.make()
        catalog.offers[0].productIconPath = path
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["name", "description", "icon"])
    func alternativesMustShareProductDetails(field: String) throws {
        var catalog = CatalogFixture.make()
        var alternative = catalog.offers[0]
        alternative.id = "tool-alternative"
        switch field {
        case "name": alternative.productName = "A different product name"
        case "description": alternative.description = "A conflicting description."
        default: alternative.productIconPath = "/app-icons/different.png"
        }
        catalog.offers.append(alternative)
        #expect(throws: CatalogError.self) { try catalog.validate() }
        catalog.offers[1].publicationApproved = false
        try catalog.validate()
    }

    @Test func productDetailsCanEvolveBetweenEditions() throws {
        var catalog = CatalogFixture.make()
        var edition = catalog.editions[0]
        edition.id = "sample-2028"
        edition.slug = "2028"
        edition.label = "2028"
        edition.startDate = "2028-02-02"
        edition.endDate = "2028-02-04"
        catalog.editions.append(edition)
        var participation = catalog.participations[0]
        participation.editionID = edition.id
        catalog.participations.append(participation)
        var product = catalog.offers[0]
        product.id = "tool-2028"
        product.editionID = edition.id
        product.productName = "The renamed tool"
        product.description = "Updated for the new edition."
        catalog.offers.append(product)
        try catalog.validate()
        #expect(catalog.visibleProductContributions(for: catalog.editions[0])[0].product.productName == "Tool & <Kit>")
        #expect(catalog.visibleProductContributions(for: edition)[0].product.productName == "The renamed tool")
    }

    @Test func rejectsCSSInBranding() throws {
        var catalog = CatalogFixture.make()
        catalog.conferences[0].branding?.accent = "red; display:none"
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test func selectsByDateRatherThanSlugAndIncludesFinalDay() throws {
        var catalog = CatalogFixture.make()
        var later = catalog.editions[0]
        later.id = "sample-later"
        later.slug = "a-later-edition"
        later.startDate = "2027-05-01"
        later.endDate = "2027-05-02"
        catalog.editions.append(later)
        let conference = catalog.conferences[0]
        let finalDay = try Date("2027-02-04", strategy: Edition.dayStyle)
        #expect(catalog.nextEdition(on: finalDay)?.id == "sample-2027")
        #expect(catalog.featuredEdition(for: conference, on: finalDay)?.id == "sample-2027")
        let nextDay = try Date("2027-02-05", strategy: Edition.dayStyle)
        #expect(catalog.nextEdition(on: nextDay)?.id == later.id)
        let past = try Date("2028-01-01", strategy: Edition.dayStyle)
        #expect(catalog.nextEdition(on: past) == nil)
        #expect(catalog.featuredEdition(for: conference, on: past)?.id == later.id)
        #expect(catalog.editions(for: conference).first?.id == later.id)
    }

    @Test func multipleConferencesKeepTheirOwnContributions() throws {
        var catalog = CatalogFixture.make()
        var conference = catalog.conferences[0]
        conference.id = "another"
        conference.slug = "another"
        conference.branding = nil
        catalog.conferences.append(conference)
        var edition = catalog.editions[0]
        edition.id = "another-2027"
        edition.conferenceID = conference.id
        catalog.editions.append(edition)
        try catalog.validate()
        #expect(edition.path(in: catalog) == "/conferences/another/2027/")
        #expect(catalog.visibleOffers(for: edition).isEmpty)
        #expect(catalog.visibleParticipations(for: edition).isEmpty)
        #expect(catalog.editions(for: conference).count == 1)
        #expect(conference.identityStyle.isEmpty)
    }

    @Test func conferenceWebsiteThemeCanDifferFromArtworkBranding() {
        var conference = CatalogFixture.make().conferences[0]
        #expect(!conference.identityStyle.contains("--conference-text"))

        conference.branding?.websiteTheme = ConferenceWebsiteTheme(
            background: "#f9a970", foreground: "#133750", accent: "#b52e22",
            highlight: "#133750", detail: "#b52e22"
        )
        conference.branding?.artworkBackground = "#376584"
        #expect(conference.identityStyle.contains("--conference-text: #133750"))
        #expect(conference.branding?.colors.contains("#133750") == true)
        #expect(conference.branding?.colors.contains("#376584") == true)
        #expect(conference.branding?.background == "#183d35")
    }

    @Test func sameDayChoiceUsesStableUnicodeOrdering() throws {
        let today = try Date("2027-02-01", strategy: Edition.dayStyle)
        for (expected, other) in [("B", "a"), ("z", "é"), ("z", "e\u{0301}"), ("\u{E000}", "😀")] {
            for ids in [[other, expected], [expected, other]] {
                var catalog = CatalogFixture.make()
                let template = catalog.editions[0]
                catalog.editions = ids.enumerated().map { index, id in
                    var edition = template
                    edition.id = id
                    edition.slug = String(index)
                    return edition
                }
                catalog.offers = []
                catalog.participations = []
                try catalog.validate()
                #expect(catalog.nextEdition(on: today)?.id == expected)
                #expect(catalog.featuredEdition(for: catalog.conferences[0], on: today)?.id == expected)
            }
        }
    }

    @Test func productsRankByMaximumSavingRatherThanSumOrSubmissionOrder() throws {
        var catalog = CatalogFixture.make()
        let original = catalog.offers[0]
        func offer(_ id: String, product: String, saving: Decimal?) -> Offer {
            var result = original
            result.id = id
            result.productName = product
            result.productURL = "https://example.org/" + product.lowercased()
            result.savingEstimate = saving.map {
                CatalogFixture.saving(price: $0)
            }
            return result
        }
        catalog.offers = [
            offer("unknown", product: "Unknown", saving: nil),
            offer("b-one", product: "Beta", saving: 8),
            offer("b-two", product: "Beta", saving: 9),
            offer("z", product: "Zulu", saving: 10),
            offer("a", product: "Alpha", saving: 10)
        ]
        var draft = offer("draft", product: "Draft", saving: 1000)
        draft.publicationApproved = false
        catalog.offers.append(draft)
        try catalog.validate()
        for offers in [catalog.offers, catalog.offers.reversed().map { $0 }] {
            catalog.offers = offers
            let products = catalog.visibleProductContributions(for: catalog.editions[0])
            #expect(products.map(\.product.productName) == ["Alpha", "Zulu", "Beta", "Unknown"])
            #expect(products[2].offers.count == 2)
            #expect(products[2].maximumSavingUSD == 9)
        }
    }

    @Test(arguments: [Decimal(-1), Decimal.nan, Decimal(string: "10.001")!])
    func rejectsInvalidSavings(amount: Decimal) throws {
        var catalog = CatalogFixture.make()
        catalog.offers[0].savingEstimate = CatalogFixture.saving(price: amount)
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test func savingEstimatesNeedValidEvidence() throws {
        var catalog = CatalogFixture.make()
        catalog.offers[0].savingEstimate?.verifiedOn = "2026-02-30"
        #expect(throws: CatalogError.self) { try catalog.validate() }
        catalog.offers[0].savingEstimate?.verifiedOn = "2026-11-13"
        catalog.offers[0].savingEstimate?.sourceURL = "javascript:alert(1)"
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test func missingContentFailsInsteadOfPublishingEmptyPages() throws {
        #expect(throws: (any Error).self) {
            try Catalog.load(from: directory.appendingPathComponent("missing"))
        }
    }
}

import Foundation
import Testing

@testable import SponsoredByIndiesWebsite

struct SavingsTests {
    @Test(arguments: [("69.99", 30, "20.99"), ("29.99", 50, "14.99"), ("29.99", 100, "29.99"), ("0.01", 30, "0")])
    func savingsUseDecimalArithmeticAndConservativeCents(price: String, percent: Int, saving: String) throws {
        let evidence = CatalogFixture.saving(price: try #require(Decimal(string: price)), percent: percent)
        #expect(evidence.amountUSD == Decimal(string: saving))
        #expect(evidence.offerPriceUSD + evidence.amountUSD == evidence.regularPriceUSD)
    }

    @Test(arguments: [("29.99", 50, "15.00"), ("69.99", 30, "49.00"), ("29.99", 100, "0"), ("0.01", 30, "0.01")])
    func estimatedPaymentDoesNotOverstateTheDiscount(price: String, percent: Int, payment: String) throws {
        let evidence = CatalogFixture.saving(price: try #require(Decimal(string: price)), percent: percent)
        #expect(evidence.offerPriceUSD == Decimal(string: payment))
    }

    @Test func makerConfirmedPriceControlsPaymentSavingAndBundleValue() throws {
        var catalog = CatalogFixture.make()
        var evidence = CatalogFixture.saving(price: Decimal(string: "69.99")!, percent: 30)
        evidence.confirmedOfferPriceUSD = Decimal(string: "48.99")!
        catalog.offers[0].savingEstimate = evidence
        catalog.editions[0].valueSummary = ValueSummary(explanation: "Confirmed offer.", offerIDs: [catalog.offers[0].id])
        try catalog.validate()
        #expect(evidence.offerPriceUSD == Decimal(string: "48.99"))
        #expect(evidence.amountUSD == 21)
        #expect(catalog.bundleValue(for: catalog.editions[0])?.totalUSD == 21)
        #expect(evidence.calculationDescription.contains("US$69.99 − US$48.99"))
    }

    @Test(arguments: ["-1", "70", "48.991", "47.99", "NaN"])
    func rejectsInvalidOrInconsistentConfirmedPrices(price: String) throws {
        var catalog = CatalogFixture.make()
        var evidence = CatalogFixture.saving(price: Decimal(string: "69.99")!, percent: 30)
        if price == "NaN" {
            evidence.confirmedOfferPriceUSD = .nan
        } else {
            let confirmedPrice: Decimal = try #require(Decimal(string: price))
            evidence.confirmedOfferPriceUSD = confirmedPrice
        }
        catalog.offers[0].savingEstimate = evidence
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test(arguments: ["0", "0.01"])
    func confirmedFreeOffersCannotUseTheRoundingAllowance(price: String) throws {
        var catalog = CatalogFixture.make()
        var evidence = CatalogFixture.saving(price: Decimal(string: "0.01")!, percent: 100)
        let confirmedPrice: Decimal = try #require(Decimal(string: price))
        evidence.confirmedOfferPriceUSD = confirmedPrice
        catalog.offers[0].savingEstimate = evidence
        if price == "0" {
            try catalog.validate()
            #expect(evidence.offerPriceLabel == "Free for the first year")
        } else {
            #expect(throws: CatalogError.self) { try catalog.validate() }
        }
    }

    @Test func renewalUsesTheFutureRegularPriceUnlessAnOfferSpecifiesOtherwise() throws {
        var catalog = CatalogFixture.make()
        #expect(catalog.offers[0].renewalDescription == "After the first year, the regular price at renewal applies.")
        catalog.offers[0].renewalTerms = "The discount continues at renewal."
        try catalog.validate()
        #expect(catalog.offers[0].renewalDescription == "The discount continues at renewal.")
        catalog.offers[0].renewalTerms = " "
        #expect(throws: CatalogError.self) { try catalog.validate() }
        catalog.offers[0].renewalTerms = nil
        catalog.offers[0].savingEstimate?.period = .lifetime
        #expect(catalog.offers[0].renewalDescription == nil)
        catalog.offers[0].renewalTerms = "Renew next year."
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test func loadingPreservesAnOffersCustomRenewalTerms() throws {
        let files = FileManager.default
        let website = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let root = files.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        for folder in ["Data", "Assets"] {
            try files.copyItem(at: website.appending(path: folder), to: root.appending(path: folder))
        }
        let recordURL = root.appending(path: "Data/Conferences/arctic.json")
        let source = try String(contentsOf: recordURL, encoding: .utf8)
        let offerID = #""id": "xarra-yearly","#
        try #require(source.contains(offerID))
        let renewalTerms = "This offer does not renew automatically."
        let encodedTerms = String(decoding: try JSONEncoder().encode(renewalTerms), as: UTF8.self)
        // Preserve decimal price literals while adding the optional field.
        try source.replacingOccurrences(of: offerID, with: "\(offerID)\n      \"renewalTerms\": \(encodedTerms),")
            .write(to: recordURL, atomically: true, encoding: .utf8)

        let catalog = try Catalog.load(from: root.appending(path: "Data"))
        let offer = try #require(catalog.offers.first { $0.id == "xarra-yearly" })
        #expect(offer.renewalDescription == renewalTerms)
    }

    @Test func priceLabelsDistinguishAnnualLifetimeAndOneTimeOffers() throws {
        var estimate = CatalogFixture.saving(price: Decimal(string: "29.99")!, percent: 100)
        #expect(estimate.offerPriceLabel == "Free for the first year")
        estimate.period = .lifetime
        estimate.discountPercent = 50
        #expect(estimate.offerPriceLabel == "US$15.00 for lifetime access")
        estimate.period = .oneTime
        estimate.discountPercent = 100
        #expect(estimate.offerPriceLabel == "Free")
        estimate.discountPercent = 50
        #expect(estimate.offerPriceLabel == "US$15.00 one-time purchase")
    }

    @Test func bundleValueIsComputedAndCannotCountAlternativeOffersTwice() throws {
        var catalog = CatalogFixture.make()
        catalog.offers[0].savingEstimate = CatalogFixture.saving(price: Decimal(string: "29.99")!, percent: 50)
        var alternative = catalog.offers[0]
        alternative.id = "year"
        alternative.savingEstimate = CatalogFixture.saving(price: Decimal(string: "9.99")!)
        catalog.offers.append(alternative)
        catalog.editions[0].valueSummary = ValueSummary(explanation: "Compatible offers only.", offerIDs: ["tool"])
        try catalog.validate()
        #expect(catalog.bundleValue(for: catalog.editions[0])?.totalUSD == Decimal(string: "14.99"))
        #expect(catalog.bundleValue(for: catalog.editions[0])?.amountLabel == "US$14")
        catalog.editions[0].valueSummary?.offerIDs = ["tool", "year"]
        #expect(throws: CatalogError.self) { try catalog.validate() }
        catalog.editions[0].valueSummary?.offerIDs = ["year"]
        #expect(throws: CatalogError.self) { try catalog.validate() }
        catalog.editions[0].valueSummary?.offerIDs = ["tool"]
        catalog.offers[0].savingEstimate = nil
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test func ioskonfCountsCompatibleApprovedOffersWithoutOverlappingBooksAndCourse() throws {
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Data")
        let catalog = try Catalog.load(from: directory)
        let edition = try #require(catalog.editions.first { $0.id == "ioskonf-2027" })
        let products = catalog.visibleProductContributions(for: edition)
        #expect(products.map(\.product.projectID) == ["the-shed", "practical-bundle", "pocketshelf", "practical-swift-concurrency-course", "xarra", "didget", "editorscut-mysteries", "maxine", "art-of-flora", "retrorapid", "developing-inclusive-mobile-apps"])
        let value = try #require(catalog.bundleValue(for: edition))
        #expect(value.totalUSD == Decimal(string: "183.63"))
        #expect(value.amountLabel == "US$183")
        let mysteries = try #require(products.first { $0.product.projectID == "editorscut-mysteries" })
        #expect(mysteries.offers.count == 1)
        let mysteryOffer = try #require(mysteries.offers.first)
        #expect(mysteryOffer.savingEstimate?.discountPercent == 50)
        #expect(mysteryOffer.savingEstimate?.offerPriceUSD == 15)
        #expect(mysteryOffer.redemptionInstructions.contains("iOSKonf"))
        #expect(!mysteryOffer.redemptionInstructions.contains("28 February"))
        #expect(value.offers.filter { $0.projectID == "editorscut-mysteries" }.map(\.id) == ["ioskonf-2027-editorscut-mysteries"])
        let daniel = try #require(catalog.visibleParticipations(for: edition).first { $0.indieID == "daniel-steinberg" })
        #expect(daniel.connection == "Speaker iOSKonf 2024 & 2025")
        #expect(daniel.quote == "A first-class conference with diverse speakers and topics.")
        let shed = try #require(products.first { $0.product.projectID == "the-shed" })
        #expect(shed.offers.count == 2)
        let countedShed = value.offers.filter { $0.projectID == "the-shed" }
        #expect(countedShed.map(\.id) == ["ioskonf-2027-the-shed-yearly"])
        #expect(countedShed.first?.savingEstimate?.amountUSD == Decimal(string: "49.99"))
        let shedLifetime = try #require(shed.offers.first { $0.id == "ioskonf-2027-the-shed-lifetime" })
        #expect(shedLifetime.savingEstimate == nil)
        #expect(shedLifetime.benefit == "50% off lifetime Pro")
        let flora = try #require(value.offers.first { $0.projectID == "art-of-flora" })
        #expect(flora.benefit == "50% off Volume 1")
        #expect(flora.savingEstimate?.plan == "Bundle of 5 Sets: 100 Puzzles")
        #expect(flora.savingEstimate?.amountUSD == Decimal(string: "4.99"))
        let shedParticipation = try #require(catalog.visibleParticipations(for: edition).first { $0.indieID == "peter-kurzok" })
        #expect(shedParticipation.connection == "Attendee iOSKonf 2024, 2025 & 2026")
        #expect(shedParticipation.quoteAttribution?.sourceURL == "https://kind.social/@filmaniac/114500166594771750")
        let pocketShelf = try #require(products.first { $0.product.projectID == "pocketshelf" })
        #expect(pocketShelf.offers.count == 2)
        let countedPocketShelf = value.offers.filter { $0.projectID == "pocketshelf" }
        #expect(countedPocketShelf.count == 1)
        #expect(countedPocketShelf.first?.id == "ioskonf-2027-pocketshelf-lifetime")
        #expect(countedPocketShelf.first?.savingEstimate?.amountUSD == Decimal(string: "24.99"))
        let donnyOffers = products.filter { $0.product.indieID == "donny-wals" }.flatMap(\.offers)
        #expect(donnyOffers.count == 3)
        #expect(donnyOffers.allSatisfy { $0.savingEstimate?.discountPercent == 30 })
        #expect(Set(value.offers.filter { $0.indieID == "donny-wals" }.map(\.projectID)) == ["practical-bundle", "maxine"])
        // The course stays visible, but its saving is excluded until book overlap is clear.
        #expect(!value.offers.contains { $0.projectID == "practical-swift-concurrency-course" })
        let videoCourse = try #require(donnyOffers.first { $0.projectID == "practical-swift-concurrency-course" }?.savingEstimate)
        #expect(videoCourse.regularPriceUSD == 79)
        #expect(videoCourse.offerPriceUSD == Decimal(string: "55.30"))
        #expect(videoCourse.amountUSD == Decimal(string: "23.70"))
        let practicalBundle = try #require(donnyOffers.first { $0.projectID == "practical-bundle" }?.savingEstimate)
        #expect(practicalBundle.offerPriceUSD == Decimal(string: "69.30"))
        #expect(practicalBundle.amountUSD == Decimal(string: "29.70"))
        let maxine = try #require(donnyOffers.first { $0.projectID == "maxine" }?.savingEstimate)
        #expect(maxine.period == .lifetime)
        #expect(maxine.offerPriceUSD == 35)
        #expect(maxine.amountUSD == Decimal(string: "14.99"))
        for project in catalog.projects.filter({ $0.indieID == "donny-wals" }) {
            #expect(catalog.contributingEditions(for: project).map(\.id) == ["ioskonf-2027"])
        }
        #expect(value.offers.filter { $0.projectID == "didget" }.count == 1)
        let didget = try #require(products.first { $0.product.projectID == "didget" })
        #expect(didget.offers.count == 1)
        let estimate = try #require(didget.offers.first?.savingEstimate)
        #expect(estimate.period == .year)
        #expect(estimate.discountPercent == 100)
        #expect(estimate.regularPriceUSD == Decimal(string: "19.99"))
        #expect(estimate.amountUSD == Decimal(string: "19.99"))
        #expect(estimate.offerPriceUSD == 0)
        #expect(estimate.sourceFormat == .manual)
        let project = try #require(catalog.projects.first { $0.id == "didget" })
        #expect(catalog.contributingEditions(for: project).map(\.id) == ["ioskonf-2027"])
    }

    @Test func catalogueTotalsAndRankingUseTheSamePriceEvidence() throws {
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Data")
        let catalog = try Catalog.load(from: directory)
        let edition = try #require(catalog.editions.first { $0.id == "arctic-2027" })
        let products = catalog.visibleProductContributions(for: edition)
        #expect(products.map(\.product.productName) == ["Swift & SwiftUI books", "Structured", "Nunch", "The Shed", "AI Fundamentals", "App Icon Design Masterclass", "Passable", "The App Icon Books", "Dee: Muay Thai Coach", "Helm", "PocketShelf", "Whio", "Kickstart", "RocketSim for Xcode", "RocketTrace for Xcode", "Xarra!", "Lake Coloring", "SwiftData Architecture", "SwiftUI Architecture", "IconSwapper", "Edges & Swiftly Mysteries", "Laundry Lens", "Movie Buzz", "LookUp", "You Get A Code!", "Coca", "RetroRapid!", "Developing Inclusive Mobile Apps", "NutriSmart", "Tasks"])
        let value = try #require(catalog.bundleValue(for: edition))
        #expect(value.totalUSD == products.reduce(0) { $0 + ($1.maximumSavingUSD ?? 0) })
        #expect(value.totalUSD == Decimal(string: "743.37"))
        #expect(value.amountLabel == "US$743")
        let mysteries = try #require(products.first { $0.product.projectID == "editorscut-mysteries" })
        #expect(mysteries.offers.count == 1)
        let mysteryOffer = try #require(mysteries.offers.first)
        #expect(mysteryOffer.savingEstimate?.discountPercent == 50)
        #expect(mysteryOffer.savingEstimate?.regularPriceUSD == 30)
        #expect(mysteryOffer.savingEstimate?.offerPriceUSD == 15)
        #expect(mysteryOffer.savingEstimate?.sourceURL == "https://editorscut.gumroad.com/l/intents")
        #expect(value.offers.filter { $0.indieID == "daniel-steinberg" }.map(\.id) == ["arctic-2027-editorscut-mysteries"])
        let mysteryProject = try #require(catalog.projects.first { $0.id == "editorscut-mysteries" })
        #expect(catalog.contributingEditions(for: mysteryProject).map(\.id) == ["arctic-2027", "ioskonf-2027"])
        #expect(!catalog.projects.contains { $0.id == "editorscut-kickstart" })
        let codeApp = try #require(products.first { $0.product.projectID == "you-get-a-code" })
        let codeOffer = try #require(codeApp.offers.first)
        #expect(codeOffer.savingEstimate?.amountUSD == Decimal(string: "8.99"))
        #expect(codeOffer.savingEstimate?.offerPriceUSD == 0)
        #expect(codeOffer.terms.contains("For ARCtic 2027 attendees"))
        #expect(codeOffer.redemptionInstructions.contains("Individual, single-use codes"))
        #expect(codeOffer.redemptionInstructions.hasPrefix("Not open yet."))
        #expect(value.offers.filter { $0.projectID == "you-get-a-code" }.count == 1)
        let codeProject = try #require(catalog.projects.first { $0.id == "you-get-a-code" })
        #expect(catalog.contributingEditions(for: codeProject).map(\.id) == ["arctic-2027"])
        let laundry = try #require(products.first { $0.product.projectID == "laundry-lens" })
        let laundryOffer = try #require(laundry.offers.first)
        #expect(laundryOffer.savingEstimate?.offerPriceUSD == Decimal(string: "12.50"))
        #expect(laundryOffer.savingEstimate?.amountUSD == Decimal(string: "12.49"))
        #expect(laundryOffer.redemptionInstructions.contains("28 February 2027"))
        #expect(value.offers.filter { $0.projectID == "laundry-lens" }.count == 1)
        let laundryProject = try #require(catalog.projects.first { $0.id == "laundry-lens" })
        #expect(catalog.contributingEditions(for: laundryProject).map(\.id) == ["arctic-2027"])
        let lake = try #require(products.first { $0.product.projectID == "lake" })
        #expect(lake.offers.first?.savingEstimate?.amountUSD == Decimal(string: "19.99"))
        #expect(lake.offers.first?.terms.contains("new and returning subscribers") == true)
        let lakeTeam = catalog.indie(withID: lake.product.indieID)
        #expect(lakeTeam.name == "Lake")
        #expect(lakeTeam.people == nil)
        #expect(lakeTeam.team?.websiteURL == "https://www.lakecoloring.com/about/#our-team")
        let michaelOffers = value.offers.filter { $0.indieID == "michael-flarup" }
        #expect(Set(michaelOffers.map(\.id)) == ["arctic-2027-iconswapper-free", "arctic-2027-app-icon-masterclass-free", "arctic-2027-app-icon-books-hardcover"])
        #expect(michaelOffers.reduce(0) { $0 + ($1.savingEstimate?.amountUSD ?? 0) } == Decimal(string: "98.40"))
        let michaelBooks = try #require(products.first { $0.product.projectID == "app-icon-books" })
        #expect(michaelBooks.offers.count == 2)
        let michaelHardcover = try #require(michaelBooks.offers.first { $0.id == "arctic-2027-app-icon-books-hardcover" }?.savingEstimate)
        #expect(michaelHardcover.regularPriceUSD == 152)
        #expect(michaelHardcover.offerPriceUSD == Decimal(string: "121.60"))
        #expect(michaelHardcover.amountUSD == Decimal(string: "30.40"))
        let michaelDigital = try #require(michaelBooks.offers.first { $0.id == "arctic-2027-app-icon-books-digital" }?.savingEstimate)
        #expect(michaelDigital.regularPriceUSD == 86)
        #expect(michaelDigital.offerPriceUSD == Decimal(string: "68.80"))
        #expect(michaelDigital.amountUSD == Decimal(string: "17.20"))
        for project in catalog.projects.filter({ $0.indieID == "michael-flarup" }) {
            #expect(catalog.contributingEditions(for: project).map(\.id) == ["arctic-2027"])
        }
        let nutrition = try #require(products.first { $0.product.projectID == "nutrismart" })
        let month = try #require(nutrition.offers.first)
        #expect(nutrition.offers.count == 1)
        #expect(month.benefit == "1 month of Pro free")
        #expect(month.terms.contains("without automatic renewal"))
        #expect(month.terms.contains("500 redemptions"))
        #expect(month.renewalDescription == nil)
        #expect(month.redemptionInstructions.contains("14 February 2027"))
        #expect(!month.redemptionInstructions.contains("apps.apple.com/redeem"))
        #expect(!value.offers.contains { $0.projectID == "nutrismart" })
        let nutritionProject = try #require(catalog.projects.first { $0.id == "nutrismart" })
        #expect(catalog.contributingEditions(for: nutritionProject).map(\.id) == ["arctic-2027"])
        let tasks = try #require(products.first { $0.product.projectID == "tasks" })
        let tasksOffer = try #require(tasks.offers.first)
        // Keep the approved free year while the applicable US annual plan is unresolved.
        #expect(tasks.offers.count == 1)
        #expect(tasksOffer.benefit == "1 year of Tasks Plus free")
        #expect(tasksOffer.savingEstimate == nil)
        #expect(tasksOffer.terms.contains("the regular price at renewal applies"))
        #expect(!value.offers.contains { $0.projectID == "tasks" })
        let robBook = try #require(products.first { $0.product.projectID == "developing-inclusive-mobile-apps" })
        #expect(robBook.offers.count == 2)
        // The confirmed percentage is publishable; UK prices cannot establish a USD estimate.
        #expect(robBook.offers.allSatisfy { $0.savingEstimate == nil })
        #expect(!value.offers.contains { $0.projectID == "developing-inclusive-mobile-apps" })
        let structured = try #require(products.first { $0.product.projectID == "structured" })
        #expect(structured.offers.count == 2)
        #expect(value.offers.filter { $0.projectID == "structured" }.map(\.id) == ["structured-lifetime"])
        let structuredLifetime = try #require(structured.offers.first { $0.id == "structured-lifetime" }?.savingEstimate)
        #expect(structuredLifetime.discountPercent == 50)
        #expect(structuredLifetime.regularPriceUSD == Decimal(string: "129.99"))
        #expect(structuredLifetime.amountUSD == Decimal(string: "64.99"))
        #expect(structuredLifetime.offerPriceUSD == 65)
        let structuredYear = try #require(structured.offers.first { $0.id == "structured-yearly" })
        #expect(structuredYear.benefit == "1 year of Pro free")
        // An ambiguous yearly price must not replace the reviewed lifetime estimate.
        #expect(structuredYear.savingEstimate == nil)
        let azamBooks = value.offers.filter { $0.indieID == "mohammad-azam" }
        #expect(Set(azamBooks.compactMap(\.projectID)) == ["swiftui-architecture", "swiftdata-architecture"])
        #expect(azamBooks.reduce(0) { $0 + ($1.savingEstimate?.amountUSD ?? 0) } == 39)
        for book in azamBooks {
            let evidence = try #require(book.savingEstimate)
            #expect(evidence.regularPriceUSD == 39)
            #expect(evidence.discountPercent == 50)
            #expect(evidence.period == .oneTime)
            #expect(evidence.offerPriceUSD == Decimal(string: "19.50"))
            #expect(evidence.sourceFormat == .manual)
        }
        let lookup = try #require(value.offers.first { $0.projectID == "lookup" }?.savingEstimate)
        #expect(lookup.plan == "LookUp+ Yearly")
        #expect(lookup.period == .year)
        #expect(lookup.discountPercent == 30)
        #expect(lookup.amountUSD == Decimal(string: "8.99"))
        #expect(lookup.offerPriceUSD == 21)
        let movieBuzz = try #require(value.offers.first { $0.projectID == "movie-buzz" }?.savingEstimate)
        #expect(movieBuzz.plan == "Movie Buzz 70mm Annual")
        #expect(movieBuzz.period == .year)
        #expect(movieBuzz.discountPercent == 50)
        #expect(movieBuzz.amountUSD == Decimal(string: "9.99"))
        #expect(movieBuzz.offerPriceUSD == 10)
        #expect(!catalog.projects.contains { $0.id == "deck-man" })
        #expect(!catalog.offers.contains { $0.projectID == "deck-man" })
        let kickstart = try #require(value.offers.first { $0.projectID == "kickstart" }?.savingEstimate)
        #expect(kickstart.plan == "Kickstart Pro Yearly")
        #expect(kickstart.regularPriceUSD == Decimal(string: "69.99"))
        #expect(kickstart.discountPercent == 30)
        #expect(kickstart.period == .year)
        #expect(kickstart.discountedPeriods == 1)
        #expect(kickstart.confirmedOfferPriceUSD == Decimal(string: "48.99"))
        #expect(kickstart.amountUSD == 21)
        #expect(kickstart.offerPriceUSD == Decimal(string: "48.99"))
        let whio = try #require(products.first { $0.product.projectID == "whio" })
        #expect(whio.offers.count == 2)
        #expect(whio.maximumSavingUSD == Decimal(string: "24.99"))
        #expect(value.offers.filter { $0.projectID == "whio" }.map(\.id) == ["whio-lifetime"])
        let whioLifetime = try #require(whio.offers.first { $0.id == "whio-lifetime" }?.savingEstimate)
        #expect(whioLifetime.regularPriceUSD == Decimal(string: "49.99"))
        #expect(whioLifetime.offerPriceUSD == 25)
        let whioYear = try #require(whio.offers.first { $0.id == "whio-yearly" }?.savingEstimate)
        #expect(whioYear.regularPriceUSD == Decimal(string: "24.99"))
        #expect(whioYear.amountUSD == Decimal(string: "12.49"))
        #expect(whioYear.offerPriceUSD == Decimal(string: "12.50"))
        #expect(whioYear.discountPercent == 50 && whioYear.period == .year)
        #expect(whioYear.sourceFormat == .manual)
        let books = try #require(value.offers.first { $0.projectID == "nil-coalescing-books" }?.savingEstimate)
        #expect(books.regularPriceUSD == 155)
        #expect(books.amountUSD == Decimal(string: "77.50"))
        #expect(books.plan == "The Full Bundle")
        #expect(books.sourceFormat == .manual)
        let nunch = try #require(products.first { $0.product.projectID == "nunch" })
        #expect(nunch.offers.count == 2)
        #expect(nunch.maximumSavingUSD == Decimal(string: "49.99"))
        #expect(value.offers.filter { $0.projectID == "nunch" }.map(\.id) == ["nunch-lifetime"])
        let nunchLifetime = try #require(nunch.offers.first { $0.id == "nunch-lifetime" }?.savingEstimate)
        #expect(nunchLifetime.plan == "Nunch Lifetime")
        #expect(nunchLifetime.discountPercent == 50)
        #expect(nunchLifetime.offerPriceUSD == 50)
        let nunchYear = try #require(nunch.offers.first { $0.id == "nunch-yearly" }?.savingEstimate)
        #expect(nunchYear.discountPercent == 100)
        #expect(nunchYear.amountUSD == Decimal(string: "34.99"))
        #expect(nunchYear.offerPriceUSD == 0)
        let shed = try #require(products.first { $0.product.projectID == "the-shed" })
        #expect(shed.offers.count == 2)
        #expect(shed.maximumSavingUSD == Decimal(string: "49.99"))
        #expect(value.offers.filter { $0.projectID == "the-shed" }.map(\.id) == ["the-shed-yearly"])
        let shedLifetime = try #require(shed.offers.first { $0.id == "the-shed-lifetime" })
        #expect(shedLifetime.savingEstimate == nil)
        #expect(shedLifetime.benefit == "50% off lifetime Pro")
        let shedYear = try #require(shed.offers.first { $0.id == "the-shed-yearly" }?.savingEstimate)
        #expect(shedYear.plan == "The Shed Pro – Yearly")
        #expect(shedYear.amountUSD == Decimal(string: "49.99"))
        #expect(shedYear.offerPriceUSD == 0)
        let shelf = try #require(products.first { $0.product.projectID == "pocketshelf" })
        #expect(shelf.offers.count == 2)
        #expect(shelf.maximumSavingUSD == Decimal(string: "24.99"))
        #expect(value.offers.filter { $0.projectID == "pocketshelf" }.map(\.id) == ["pocketshelf-lifetime"])
        let passable = try #require(products.first { $0.product.projectID == "passable" })
        #expect(passable.offers.count == 2)
        #expect(passable.maximumSavingUSD == Decimal(string: "39.99"))
        #expect(value.offers.filter { $0.projectID == "passable" }.map(\.id) == ["passable-yearly"])
        #expect(value.offers.first { $0.projectID == "coca" }?.savingEstimate?.amountUSD == Decimal(string: "3.89"))
        let xarra = try #require(value.offers.first { $0.id == "xarra-lifetime" }?.savingEstimate)
        #expect(xarra.discountPercent == 70)
        #expect(xarra.amountUSD == Decimal(string: "20.99"))
        #expect(xarra.offerPriceUSD == 9)
        #expect(value.offers.first { $0.id == "rocketsim-yearly" }?.savingEstimate?.review == .provisional)
        let course = try #require(value.offers.first { $0.id == "ai-fundamentals-course" }?.savingEstimate)
        #expect(course.regularPriceUSD == 199)
        #expect(course.discountPercent == 25)
        #expect(course.period == .lifetime)
        #expect(course.sourceFormat == .schemaOrg)
        #expect(course.amountUSD == Decimal(string: "49.75"))
        let trace = try #require(value.offers.first { $0.id == "rockettrace-yearly" }?.savingEstimate)
        #expect(trace.discountPercent == 30)
        #expect(trace.period == .year)
        #expect(trace.amountUSD == Decimal(string: "20.99"))
        let helm = try #require(value.offers.first { $0.id == "helm-yearly" }?.savingEstimate)
        #expect(helm.regularPriceUSD == Decimal(string: "54.99"))
        #expect(helm.discountPercent == 50)
        #expect(helm.period == .year)
        #expect(helm.discountedPeriods == 1)
        #expect(helm.plan == "Helm Pro Year")
        #expect(helm.amountUSD == Decimal(string: "27.49"))
        #expect(helm.offerPriceUSD == Decimal(string: "27.50"))
        let maker = catalog.indie(withID: "anima-software")
        #expect(maker.name == "Hidde & Pol")
        #expect(maker.company == "Anima Software")
        #expect(maker.websiteURL == "https://helm-app.com/")
        #expect(maker.people?.map(\.name) == ["Hidde van der Ploeg", "Pol Piella"])
        #expect(maker.people?.map(\.websiteURL) == ["https://hidde.design/", "https://www.polpiella.dev/"])
        #expect(catalog.visibleParticipations(for: edition).first { $0.indieID == maker.id }?.connection == "Speakers ARCtic 2025")
    }

    @Test(arguments: ["currency", "storefront", "percentage zero", "percentage too large", "duration", "missing plan", "missing observations", "wrong selection", "duplicate observation", "unreviewed ambiguity", "foreign storefront link"])
    func rejectsInconsistentPriceEvidence(field: String) throws {
        var catalog = CatalogFixture.make()
        var evidence = try #require(catalog.offers[0].savingEstimate)
        switch field {
        case "currency": evidence.currency = "GBP"
        case "storefront": evidence.storefront = "GB"
        case "percentage zero": evidence.discountPercent = 0
        case "percentage too large": evidence.discountPercent = 101
        case "duration": evidence.discountedPeriods = 2
        case "missing plan": evidence.plan = " "
        case "missing observations": evidence.observedPricesUSD = []
        case "wrong selection": evidence.observedPricesUSD = [20]
        case "duplicate observation": evidence.observedPricesUSD = [10, 10]
        case "unreviewed ambiguity": evidence.observedPricesUSD = [10, 20]
        default: evidence.sourceURL = "https://apps.apple.com/gb/app/tool/id123"
        }
        catalog.offers[0].savingEstimate = evidence
        #expect(throws: CatalogError.self) { try catalog.validate() }
    }

    @Test func ambiguityIsRetainedWithoutGuessingItsMeaning() throws {
        var catalog = CatalogFixture.make()
        catalog.offers[0].savingEstimate?.observedPricesUSD = [10, 20]
        catalog.offers[0].savingEstimate?.review = .provisional
        try catalog.validate()
    }

    @Test func futureAndOldPricesFailWhileArchivedEditionsRetainTheirHistoricalEvidence() throws {
        var catalog = CatalogFixture.make()
        try catalog.validatePriceFreshness(on: Date("2026-12-13", strategy: Edition.dayStyle))
        #expect(throws: CatalogError.self) {
            try catalog.validatePriceFreshness(on: Date("2026-12-14", strategy: Edition.dayStyle))
        }
        #expect(throws: CatalogError.self) {
            try catalog.validatePriceFreshness(on: Date("2026-11-12", strategy: Edition.dayStyle))
        }
        catalog.editions[0].endDate = "2026-11-10"
        try catalog.validatePriceFreshness(on: Date("2027-01-01", strategy: Edition.dayStyle))
    }

    @Test func maintenanceWarnsAWeekBeforeExpiryWithoutChangingPublicationRules() throws {
        var catalog = CatalogFixture.make()
        let beforeNotice = try Date("2026-12-06", strategy: Edition.dayStyle)
        let notice = try Date("2026-12-07", strategy: Edition.dayStyle)
        try catalog.validatePriceFreshness(on: beforeNotice, daysNotice: 7)
        #expect(throws: CatalogError.self) { try catalog.validatePriceFreshness(on: notice, daysNotice: 7) }
        try catalog.validatePriceFreshness(on: notice)
        // A day is a UTC calendar day, independent of the build's time of day.
        let lastDay = try Date("2026-12-13T23:59:59Z", strategy: .iso8601)
        try catalog.validatePriceFreshness(on: lastDay)
        catalog.editions[0].endDate = "2026-12-06"
        try catalog.validatePriceFreshness(on: notice, daysNotice: 7)
    }

    @Test func sourceParsingDeduplicatesButPreservesConflictingPrices() throws {
        let html = """
        <div class="text-pair svelte-123"><span>RocketSim Yearly</span> <span>$69.99</span></div>
        <div class="text-pair svelte-123"><span>RocketSim Monthly</span> <span>$9.99</span></div>
        <div class="text-pair svelte-123"><span>RocketSim Yearly</span> <span>$69.99</span></div>
        <div class="text-pair svelte-123"><span>RocketSim Yearly</span> <span>$29.99</span></div>
        """
        #expect(try PriceVerification.listedPrices(in: html, plan: "RocketSim Yearly") == [Decimal(string: "29.99")!, Decimal(string: "69.99")!])
        #expect(throws: CatalogError.self) { try PriceVerification.listedPrices(in: html, plan: "Unknown") }
        #expect(throws: CatalogError.self) { try PriceVerification.listedPrices(in: html.replacingOccurrences(of: "$", with: "£"), plan: "RocketSim Yearly") }
    }

    @Test func structuredPricesMatchTheNamedUSDOfferWithoutUsingPromotionalText() throws {
        let html = #"""
        <p>Launch price $149. Team price $179.</p>
        <script type="application/ld+json">{"@graph":[
          {"@type":"Course","name":"Sample course","offers":[
            {"price":"199","priceCurrency":"USD"},
            {"price":199,"priceCurrency":"USD"},
            {"price":"99","priceCurrency":"EUR"}]},
          {"@type":"Course","name":"Other course","offers":{"price":"999","priceCurrency":"USD"}}
        ]}</script>
        """#
        #expect(try PriceVerification.structuredPrices(in: html, productName: "Sample course") == [199])
        #expect(throws: CatalogError.self) { try PriceVerification.structuredPrices(in: html, productName: "Missing course") }
        #expect(throws: CatalogError.self) { try PriceVerification.structuredPrices(in: html.replacingOccurrences(of: "USD", with: "GBP"), productName: "Sample course") }
        let conflicting = html.replacingOccurrences(of: #""price":199"#, with: #""price":249"#)
        #expect(try PriceVerification.structuredPrices(in: conflicting, productName: "Sample course") == [199, 249])
    }

    @Test(arguments: ["invalid", "199 USD", "-199", "199.999"])
    func structuredPricesRejectInvalidAmounts(price: String) throws {
        let html = "<script type=\"application/ld+json\">{\"name\":\"Sample course\",\"offers\":{\"price\":\"\(price)\",\"priceCurrency\":\"USD\"}}</script>"
        #expect(throws: CatalogError.self) { try PriceVerification.structuredPrices(in: html, productName: "Sample course") }
    }

    @Test(arguments: ["true", "false", "null", "[]", "{}"])
    func structuredPricesRejectNonPriceJSONValues(value: String) throws {
        let html = "<script type=\"application/ld+json\">{\"name\":\"Sample course\",\"offers\":{\"price\":\(value),\"priceCurrency\":\"USD\"}}</script>"
        #expect(throws: CatalogError.self) { try PriceVerification.structuredPrices(in: html, productName: "Sample course") }
    }

    @Test func structuredSourcesRequireAnExactProductName() throws {
        var catalog = CatalogFixture.make()
        catalog.offers[0].savingEstimate?.sourceFormat = .schemaOrg
        #expect(throws: CatalogError.self) { try catalog.validate() }
        catalog.offers[0].savingEstimate?.sourceProductName = "Sample course"
        try catalog.validate()
    }

    @Test @MainActor
    func manualPriceReferencesNeverReportAnAutomaticMatch() async throws {
        var catalog = CatalogFixture.make()
        catalog.offers[0].savingEstimate?.sourceFormat = .manual
        catalog.offers[0].savingEstimate?.sourceURL = "https://example.com/books"
        catalog.editions[0].valueSummary = ValueSummary(explanation: "Reviewed reference.", offerIDs: [catalog.offers[0].id])
        try catalog.validate()
        #expect(catalog.bundleValue(for: catalog.editions[0])?.totalUSD == 10)
        let report = try await PriceVerification.verify(catalog, on: Date("2026-11-13", strategy: Edition.dayStyle))
        #expect(report.entries.map(\.status) == [.manual])
        #expect(report.console.contains("no automatic match is available"))
    }

    @Test(arguments: [true, false])
    @MainActor
    func liveVerificationSkipsArchivedAndUnapprovedOffers(archived: Bool) async throws {
        var catalog = CatalogFixture.make()
        if archived {
            catalog.editions[0].startDate = "2025-02-02"
            catalog.editions[0].endDate = "2025-02-04"
        } else {
            catalog.offers[0].publicationApproved = false
        }
        try catalog.validate()
        // The fixture uses a non-App-Store URL. Checking it would fail before any request.
        try await PriceVerification.verify(catalog, on: Date("2026-11-13", strategy: Edition.dayStyle))
    }
}

import Foundation
import Testing
@testable import DeliveryApp

/// The order rules both backends share (in-memory and Firestore transactions).
struct OrderTransitionTests {
    private func placed() throws -> Order {
        try Order.new(id: "o1", customer: Fixture.customer, store: Fixture.store, items: Fixture.items,
                      deliveryAddress: Fixture.address, quote: Fixture.quote, now: Fixture.now)
    }

    @Test func acceptFillsCourierAndTime() throws {
        let later = Fixture.now.addingTimeInterval(60)
        let order = try placed().accepted(by: Fixture.courier, at: later)
        #expect(order.status == .accepted)
        #expect(order.courierID == Fixture.courier.id)
        #expect(order.courierName == Fixture.courier.name)
        #expect(order.courierPhone == Fixture.courier.phone)
        #expect(order.updatedAt == later)
        #expect(order.createdAt == Fixture.now)
    }

    @Test func acceptRejections() throws {
        #expect(throws: OrderError.notAllowed) { try placed().accepted(by: Fixture.customer, at: Fixture.now) }
        let taken = try placed().accepted(by: Fixture.courier, at: Fixture.now)
        #expect(throws: OrderError.alreadyTaken) { try taken.accepted(by: Fixture.otherCourier, at: Fixture.now) }
        let cancelled = try placed().moved(to: .cancelled, by: Fixture.customer, at: Fixture.now)
        #expect(throws: OrderError.noLongerAvailable) { try cancelled.accepted(by: Fixture.courier, at: Fixture.now) }
    }

    @Test func moveFollowsTheStatusTable() throws {
        let accepted = try placed().accepted(by: Fixture.courier, at: Fixture.now)
        let picked = try accepted.moved(to: .pickedUp, by: Fixture.courier, at: Fixture.now)
        #expect(picked.status == .pickedUp)
        #expect(throws: OrderError.invalidTransition(from: .accepted, to: .delivered)) {
            try accepted.moved(to: .delivered, by: Fixture.courier, at: Fixture.now)
        }
        #expect(throws: OrderError.notAllowed) {
            try accepted.moved(to: .pickedUp, by: Fixture.otherCourier, at: Fixture.now)
        }
        #expect(throws: OrderError.invalidTransition(from: .placed, to: .accepted)) {
            try placed().moved(to: .accepted, by: Fixture.customer, at: Fixture.now)
        }
    }
}

struct SignUpDetailsTests {
    @Test func trimsAndNormalizes() throws {
        let details = try SignUpDetails.validated(name: "  Dee ", phone: " 555 ", email: " Dee@Test.DEV ",
                                                  password: "password-1", role: .courier)
        #expect(details == SignUpDetails(name: "Dee", phone: "555", email: "dee@test.dev", password: "password-1", role: .courier))
    }

    @Test func rejectsMissingOrWeakInput() {
        #expect(throws: AuthError.missingField("name")) {
            try SignUpDetails.validated(name: " ", phone: "1", email: "a@b.c", password: "password-1", role: .customer)
        }
        #expect(throws: AuthError.missingField("phone number")) {
            try SignUpDetails.validated(name: "A", phone: "", email: "a@b.c", password: "password-1", role: .customer)
        }
        #expect(throws: AuthError.missingField("email")) {
            try SignUpDetails.validated(name: "A", phone: "1", email: "nope", password: "password-1", role: .customer)
        }
        #expect(throws: AuthError.weakPassword) {
            try SignUpDetails.validated(name: "A", phone: "1", email: "a@b.c", password: "short", role: .customer)
        }
    }
}

/// Models survive the trip to a Firestore document and back (no Firebase project needed).
struct FirestoreCodingTests {
    @Test func orderRoundTrip() throws {
        var order = try Order.new(id: "o1", customer: Fixture.customer, store: Fixture.store, items: Fixture.items,
                                  deliveryAddress: Address(line: "9 Home Rd", note: "Gate 2"), quote: Fixture.quote, now: Fixture.now)
        order = try order.accepted(by: Fixture.courier, at: Fixture.now.addingTimeInterval(120))

        let document = try FirestoreCoding.encode(order)
        #expect(document["status"] as? String == "accepted")
        #expect(document["customerID"] as? String == Fixture.customer.id)
        #expect(document["total"] as? Int == order.total)
        // Dates are stored as Firestore Timestamps so queries can sort on them.
        #expect(String(describing: type(of: document["createdAt"]!)).contains("Timestamp"))

        let decoded = try FirestoreCoding.decode(Order.self, from: document, id: "o1")
        #expect(decoded == order)
    }

    @Test func unassignedOrderOmitsCourierFields() throws {
        let order = try Order.new(id: "o2", customer: Fixture.customer, store: Fixture.store, items: Fixture.items,
                                  deliveryAddress: Fixture.address, quote: Fixture.quote, now: Fixture.now)
        let document = try FirestoreCoding.encode(order)
        // firestore.rules treats a missing courierID as "not yet accepted".
        #expect(document["courierID"] == nil)
    }

    @Test func documentIDWinsOverStoredID() throws {
        let document = try FirestoreCoding.encode(Fixture.store)
        let decoded = try FirestoreCoding.decode(Store.self, from: document, id: "renamed")
        #expect(decoded.id == "renamed")
        #expect(decoded.name == Fixture.store.name)
    }

    @Test func sampleDataRoundTrips() throws {
        for store in MockData.stores {
            #expect(try FirestoreCoding.decode(Store.self, from: FirestoreCoding.encode(store), id: store.id) == store)
        }
        for item in MockData.menuItems {
            #expect(try FirestoreCoding.decode(MenuItem.self, from: FirestoreCoding.encode(item), id: item.id) == item)
        }
        let user = MockData.courier
        #expect(try FirestoreCoding.decode(AppUser.self, from: FirestoreCoding.encode(user), id: user.id) == user)
    }

    @Test func menuItemsKeepMenuOrder() {
        let burger = MockData.menuItems.filter { $0.storeID == "store-burger" }
        #expect(burger.map(\.sortOrder) == Array(0..<burger.count))
    }
}

struct FirebaseAuthErrorTests {
    private func authError(_ code: Int) -> Error {
        NSError(domain: "FIRAuthErrorDomain", code: code)
    }

    @Test(arguments: [17009, 17004, 17011, 17008])
    func badCredentialsMapToOneMessage(code: Int) {
        #expect(FirebaseAuthRepository.appError(for: authError(code)) as? AuthError == .invalidCredentials)
    }

    @Test func otherAuthCodes() {
        #expect(FirebaseAuthRepository.appError(for: authError(17007)) as? AuthError == .emailInUse)
        #expect(FirebaseAuthRepository.appError(for: authError(17026)) as? AuthError == .weakPassword)
        #expect(FirebaseAuthRepository.appError(for: authError(17020)) as? AuthError == .network)
    }

    @Test func nonAuthErrorsPassThrough() {
        let other = NSError(domain: "Other", code: 17009)
        #expect((FirebaseAuthRepository.appError(for: other) as NSError).domain == "Other")
    }
}

/// Firestore failures become messages a user can act on, instead of a blank screen.
struct BackendErrorTests {
    private func firestoreError(_ code: Int, _ message: String = "") -> Error {
        NSError(domain: "FIRFirestoreErrorDomain", code: code, userInfo: [NSLocalizedDescriptionKey: message])
    }

    @Test func missingIndex() {
        let error = BackendError(firestoreError(9, "The query requires an index. You can create it here: https://console.firebase.google.com/..."))
        #expect(error == .missingIndex)
        #expect(error.localizedDescription.contains("index"))
        #expect(!error.localizedDescription.contains("https://"))
    }

    @Test func otherFailedPreconditionKeepsItsMessage() {
        #expect(BackendError(firestoreError(9, "Something else")) == .other("Something else"))
    }

    @Test func permissionAndOffline() {
        #expect(BackendError(firestoreError(7)) == .permissionDenied)
        #expect(BackendError(firestoreError(14)) == .offline)
    }

    @Test func nonFirestoreErrorsPassThrough() {
        let error = NSError(domain: "Other", code: 7, userInfo: [NSLocalizedDescriptionKey: "Boom"])
        #expect(BackendError(error) == .other("Boom"))
    }
}

import Testing

@testable import ZindariPostgres

@Suite struct DatabaseAddressTests {
    @Test func readsEveryPart() throws {
        let address = try DatabaseAddress("postgres://a%40b:p%2Fw%3A%25@db.example:6000/shop?sslmode=disable")
        #expect(address.user == "a@b" && address.password == "p/w:%")
        #expect(address.host == "db.example" && address.port == 6000 && address.database == "shop")
        #expect(!address.isEncrypted)
    }

    @Test(arguments: ["", "?sslmode=require", "?sslmode=verify-full"])
    func encryptsUnlessToldOtherwise(options: String) throws {
        let address = try DatabaseAddress("postgresql://a@db.example/shop" + options)
        #expect(address.isEncrypted && address.port == 5432 && address.password == nil)
    }

    @Test(arguments: [
        "", "mysql://a:secret@b/c", "postgres://b/c", "postgres://a:secret@/c", "postgres://a:secret@b",
        "postgres://a:secret@b/c/d", "postgres://a:secret@b/c?sslmode=prefer",
        "postgres://a:secret@b/c?sslmod=disable", "postgres://a:sec ret@b:x/c",
    ])
    func refusesUnclearAddressesWithoutShowingThem(text: String) {
        #expect {
            try DatabaseAddress(text)
        } throws: { error in
            !"\(error) \(String(reflecting: error))".contains("sec")
        }
    }
}

import Testing

@testable import ZindariServer

@Suite struct IPAddressTests {
    @Test(arguments: [
        ("192.0.2.1", "::ffff:192.0.2.1"), ("192.0.2.1", "::FFFF:c000:201"),
        ("192.0.2.1", "0:0:0:0:0:ffff:192.0.2.1"), ("2001:db8::1", "2001:0DB8:0000:0000:0000:0000:0000:0001"),
        ("::", "0:0:0:0:0:0:0:0"), ("1::", "1:0:0:0:0:0:0:0"), ("::1", "0:0:0:0:0:0:0:1"),
        ("1:2:3:4:5:6:7::", "1:2:3:4:5:6:7:0"), ("::2:3:4:5:6:7:8", "0:2:3:4:5:6:7:8"),
    ])
    func oneAddressCanBeWrittenInSeveralWays(first: String, second: String) throws {
        #expect(try #require(IPAddress(first)) == IPAddress(second))
    }

    @Test(arguments: [
        "", "localhost", "unknown", "1.2.3", "1.2.3.4.5", "1.2.3.256", "1.2.3.04", "1.2.3.+4", "1.2.3.4 ",
        " 1.2.3.4", "1..3.4", "1.2.3.4:80", "[::1]", "[::1]:80", "fe80::1%en0", ":", ":::", "1:::2",
        "1::2::3",
        "1:2:3:4:5:6:7", "1:2:3:4:5:6:7:8:9", "1:2:3:4:5:6:7::8", ":1:2:3:4:5:6:7", "12345::", "g::",
        "+1::", "-1::", "1.2.3.4::", "::1.2.3", "1:2:3:4:5:6:7:1.2.3.4",
    ])
    func otherTextIsNoAddress(text: String) {
        #expect(IPAddress(text) == nil)
    }

    @Test func oneIPv6NetworkIsOneClient() throws {
        let client = { (text: String) in try #require(IPAddress(text)).client }
        #expect(try client("2001:db8:1:2::1") == client("2001:db8:1:2:ffff:ffff:ffff:ffff"))
        #expect(try client("2001:db8:1:2::1") != client("2001:db8:1:3::1"))
        #expect(try client("192.0.2.1") != client("192.0.2.2"))
        // Addresses that carry an IPv4 address must not all fall into one network.
        #expect(try client("::ffff:192.0.2.1") != client("::ffff:192.0.2.2"))
    }
}

import Testing
import ZindariServer

@Suite struct EmailTests {
    @Test(arguments: [
        ("ada@example.com", "ada@example.com"),
        (" \tAda.Lovelace+x@Mail.Example.COM\r\n", "ada.lovelace+x@mail.example.com"),
        ("o'neil_1@a-b.co", "o'neil_1@a-b.co"), ("a@xn--bcher-kva.example", "a@xn--bcher-kva.example"),
    ])
    func addressesHaveOneForm(input: String, text: String) {
        #expect(EmailAddress(input)?.text == text)
    }

    @Test(arguments: [
        "", " ", "@", "ada", "ada@", "@example.com", "ada@localhost", "a@b@example.com", "a b@example.com",
        "ada@example.com\r\nBcc: eve@example.com", "ada\n@example.com", "ada@exam\u{0}ple.com",
        "ada@example.com,eve@example.com",
        "Ada <ada@example.com>", "\"a\"@example.com", "ada(x)@example.com", ".ada@example.com",
        "ada.@example.com",
        "a..b@example.com", "ada@.example.com", "ada@example.com.", "ada@-example.com", "ada@example-.com",
        "ada@127.0.0.1", "ada@[127.0.0.1]", "-oQ/tmp@example.com", "ada@ex_ample.com",
        // The Kelvin sign and a dotless i, which turn into ASCII letters when the case changes, and a Cyrillic a.
        "mi\u{212A}e@example.com", "m\u{131}ke@example.com", "\u{430}da@example.com", "ada@ex\u{430}mple.com",
        "e\u{301}@example.com",
    ])
    func everythingElseIsRefused(input: String) {
        #expect(EmailAddress(input) == nil)
    }

    @Test func lengthsAreLimited() {
        let label = String(repeating: "a", count: 63)
        #expect(EmailAddress(label + "a@example.com") != nil)
        #expect(EmailAddress(label + "aa@example.com") == nil)
        #expect(EmailAddress("a@\(label).com") != nil)
        #expect(EmailAddress("a@\(label)a.com") == nil)
        // 254 bytes, then 255.
        let domain = [label, label, label].joined(separator: ".")
        let rest = String(repeating: "b", count: 254 - 2 - domain.utf8.count - 1)
        #expect(EmailAddress("a@\(domain).\(rest)") != nil)
        #expect(EmailAddress("aa@\(domain).\(rest)") == nil)
        #expect(EmailAddress(String(repeating: " ", count: 100_000) + "a@example.com") == nil)
    }

    @Test func aSubjectIsOneLine() async throws {
        let ada = try #require(EmailAddress("ada@example.com"))
        let subject = "Hi é 👩‍👩‍👧\r\nBcc: eve@example.com\u{0}\u{85}\u{2028}\u{2029}\u{7F}."
        let message = EmailMessage(to: ada, subject: subject, text: "a\nb", html: "<p>a</p>")
        #expect(message.subject == "Hi é 👩‍👩‍👧  Bcc: eve@example.com     .")
        #expect(message.text == "a\nb" && message.html == "<p>a</p>")
        let sender = RecordingEmailSender()
        try await sender.send(message)
        #expect(await sender.messages == [message])
    }
}

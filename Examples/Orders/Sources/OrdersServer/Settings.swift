/// What differs between computers. It comes from the environment, so that secrets are never in the code.
struct Settings: Equatable {
    /// `0.0.0.0` in a container. Otherwise only this computer can connect.
    var host = "127.0.0.1"
    var port = 8080
    /// The folder with the web build.
    var files: String
    /// Without a database, everything is lost when the server stops.
    var database: String?
    /// Only for development. Cookies then also travel without encryption.
    var allowsHTTP = false
    var emailDelivery: EmailDelivery
    var loginLimits: LoginLimits

    /// A provider for real email becomes another case here.
    enum EmailDelivery {
        /// Only for development: whoever reads the log can log in as anybody.
        case log
    }

    /// Reads `HOST`, `PORT`, `WEB_FILES`, `DATABASE_URL`, `ALLOW_HTTP`, `EMAIL_DELIVERY` and those of `LoginLimits`. A wrong
    /// value stops the server at once.
    init(environment: [String: String]) throws {
        guard let files = environment["WEB_FILES"], !files.isEmpty else {
            throw SettingsError(description: "WEB_FILES must name the folder with the web build")
        }
        self.files = files
        guard environment["EMAIL_DELIVERY"] == "log" else {
            throw SettingsError(
                description:
                    "This example has no email provider, so nobody could log in. For development only, "
                    + "EMAIL_DELIVERY=log writes login codes to the server's log")
        }
        emailDelivery = .log
        loginLimits = try LoginLimits(environment: environment)
        if let host = environment["HOST"] { self.host = host }
        if let text = environment["PORT"] {
            guard let port = UInt16(text), port > 0 else {
                throw SettingsError(description: "PORT must be a number between 1 and 65535")
            }
            self.port = Int(port)
        }
        database = environment["DATABASE_URL"]
        switch environment["ALLOW_HTTP"] {
        case nil, "false": allowsHTTP = false
        case "true": allowsHTTP = true
        default: throw SettingsError(description: "ALLOW_HTTP must be true or false")
        }
    }
}

struct SettingsError: Error, Equatable, CustomStringConvertible {
    let description: String
}

import Foundation
import Security
import CryptoKit
import AuthenticationServices
import SwiftUI // WebAuthenticationSession lives in SwiftUI's overlay for AuthenticationServices

// MARK: - Sign in with Google
//
// Google is only a way to sign in: the semester itself syncs through the person's own iCloud either way (Sync,
// ICloudStore). This is OAuth 2.0 for an iOS client, in the system's web sign-in sheet (ASWebAuthenticationSession)
// with PKCE, with no Google SDK and no client secret. It asks only for "openid profile", to know which Google
// account it is and say "Signed in as …". Nothing from Google is kept but that account's ID and first name.
//
// The client ID comes from Info.plist (build setting GOOGLE_CLIENT_ID). Without one, Google sign-in isn't shown.

enum GoogleAuth {
    struct User { let id: String; let givenName: String? }

    enum Failure: LocalizedError {
        case cancelled, failed(String)
        var errorDescription: String? {
            switch self {
            case .cancelled: return nil
            case .failed(let message): return message
            }
        }
    }

    static var clientID: String? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String,
              id.hasSuffix(".apps.googleusercontent.com") else { return nil }
        return id
    }
    static var isConfigured: Bool { clientID != nil }

    private static let session = URLSession(configuration: .ephemeral)

    @MainActor
    static func signIn(with web: WebAuthenticationSession) async throws -> User {
        guard let clientID else { throw Failure.failed("Google sign-in isn't set up in this copy of the app.") }
        // the redirect Google allows an iOS client: its ID turned around, as a URL scheme
        let scheme = "com.googleusercontent.apps." + clientID.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
        let redirect = scheme + ":/oauth2redirect"
        let verifier = randomString()
        let challenge = base64url(Data(SHA256.hash(data: Data(verifier.utf8))))
        let state = randomString()
        let url = URL(string: "https://accounts.google.com/o/oauth2/v2/auth?" + formEncode([
            ("client_id", clientID), ("redirect_uri", redirect), ("response_type", "code"), ("scope", "openid profile"),
            ("code_challenge", challenge), ("code_challenge_method", "S256"), ("state", state), ("prompt", "select_account"),
        ]))!

        let callback: URL
        do {
            callback = try await web.authenticate(using: url, callbackURLScheme: scheme, preferredBrowserSession: .shared)
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            throw Failure.cancelled
        }
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func item(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard item("state") == state else { throw Failure.failed("That sign-in didn't match. Try again.") }
        if let error = item("error") {
            throw error == "access_denied" ? Failure.cancelled : Failure.failed("Google didn't sign you in (\(error)).")
        }
        guard let code = item("code") else { throw Failure.failed("Google didn't sign you in. Try again.") }

        // the code is swapped for an ID token, which says who signed in; the access tokens that come with it are dropped
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(formEncode([("code", code), ("client_id", clientID), ("redirect_uri", redirect),
                                            ("code_verifier", verifier), ("grant_type", "authorization_code")]).utf8)
        let data: Data
        do {
            (data, _) = try await session.data(for: request)
        } catch {
            throw Failure.failed("You're offline. Try again when you're back online.")
        }
        guard let token = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let idToken = token["id_token"] as? String, let claims = claims(idToken),
              let sub = claims["sub"] as? String, claims["aud"] as? String == clientID,
              ["accounts.google.com", "https://accounts.google.com"].contains(claims["iss"] as? String ?? "") else {
            throw Failure.failed("Google didn't sign you in. Try again.")
        }
        return User(id: sub, givenName: claims["given_name"] as? String)
    }

    /// The claims in an ID token. It came straight from Google's token endpoint over TLS, so its signature
    /// needn't be checked here (OpenID Connect Core 3.1.3.7).
    private static func claims(_ jwt: String) -> [String: Any]? {
        let parts = jwt.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var s = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        return Data(base64Encoded: s).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    /// `a=1&b=2`, with everything but letters, digits and -._~ percent-encoded.
    private static func formEncode(_ items: [(String, String)]) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        return items.map { enc($0.0) + "=" + enc($0.1) }.joined(separator: "&")
    }

    private static func randomString() -> String {
        var bytes = [UInt8](repeating: 0, count: 48)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64url(Data(bytes))
    }

    private static func base64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

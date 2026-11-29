import Foundation
import AuthenticationServices
import CryptoKit

@MainActor
@Observable
final class AuthViewModel {
    var email = ""
    var password = ""
    var confirmPassword = ""
    var isLoading = false
    var errorMessage: String?
    var isAuthenticated = false
    var currentSession: AuthSession?

    private var currentNonce: String?

    func checkSession() async {
        guard let stored = StorageService.shared.loadAuthSession() else { return }

        // The SDK keeps the tokens in the Keychain and refreshes them itself.
        // No session there means the user really has to log in again.
        guard SupabaseService.shared.hasStoredSession() else {
            StorageService.shared.clearAuthSession()
            return
        }

        // Older versions stored the tokens in UserDefaults too; rewrite without them.
        var session = stored
        session.accessToken = ""
        session.refreshToken = nil
        session.user.id = session.user.id.lowercased()
        StorageService.shared.saveAuthSession(session)

        currentSession = session
        isAuthenticated = true
    }

    func login() async {
        guard !email.isEmpty, !password.isEmpty else {
            errorMessage = "Fyll i alla fält"
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            let session = try await SupabaseService.shared.signIn(email: email, password: password)
            currentSession = session
            isAuthenticated = true
            password = ""
        } catch {
            errorMessage = Self.message(for: error)
        }

        isLoading = false
    }

    func register() async {
        guard !email.isEmpty, !password.isEmpty else {
            errorMessage = "Fyll i alla fält"
            return
        }
        guard password == confirmPassword else {
            errorMessage = "Lösenorden matchar inte"
            return
        }
        guard password.count >= 6 else {
            errorMessage = "Lösenordet måste vara minst 6 tecken"
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            let session = try await SupabaseService.shared.signUp(email: email, password: password)
            currentSession = session
            isAuthenticated = true
            password = ""
            confirmPassword = ""
        } catch {
            errorMessage = Self.message(for: error)
        }

        isLoading = false
    }

    func resetPassword() async {
        guard !email.isEmpty else {
            errorMessage = "Fyll i din e-postadress först"
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            try await SupabaseService.shared.client.auth.resetPasswordForEmail(
                email,
                redirectTo: URL(string: "oxidize://reset-password")
            )
            resetSent = true
        } catch {
            errorMessage = Self.message(for: error)
        }

        isLoading = false
    }

    func handleDeepLink(_ url: URL) async {
        guard url.scheme == "oxidize", url.host == "reset-password" else { return }

        isLoading = true
        errorMessage = nil

        do {
            let session = try await SupabaseService.shared.client.auth.session(from: url)
            currentSession = SupabaseService.shared.authSessionFromSupabase(session)
            StorageService.shared.saveAuthSession(currentSession!)
            isAuthenticated = true
            showResetPasswordView = true
        } catch {
            errorMessage = "Återställningslänken är ogiltig eller har gått ut"
        }

        isLoading = false
    }

    func updatePassword() async {
        guard !newPassword.isEmpty else {
            errorMessage = "Ange ett nytt lösenord"
            return
        }
        guard newPassword == confirmNewPassword else {
            errorMessage = "Lösenorden matchar inte"
            return
        }
        guard newPassword.count >= 6 else {
            errorMessage = "Lösenordet måste vara minst 6 tecken"
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            try await SupabaseService.shared.client.auth.update(user: .init(password: newPassword))
            newPassword = ""
            confirmNewPassword = ""
            showResetPasswordView = false
        } catch {
            errorMessage = Self.message(for: error)
        }

        isLoading = false
    }

    var resetSent = false
    var showResetPasswordView = false
    var newPassword = ""
    var confirmNewPassword = ""

    func logout() async {
        await SupabaseService.shared.signOut()
        currentSession = nil
        isAuthenticated = false
        email = ""
        password = ""
    }

    func deleteAccount() async throws {
        try await SupabaseService.shared.deleteAccount()
        currentSession = nil
        isAuthenticated = false
        email = ""
        password = ""
    }

    // MARK: - Sign in with Apple

    func configureAppleSignIn(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = randomNonceString()
        currentNonce = nonce
        request.requestedScopes = [.email]
        request.nonce = sha256(nonce)
    }

    func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) async {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let idToken = String(data: tokenData, encoding: .utf8),
                  let nonce = currentNonce
            else {
                errorMessage = "Kunde inte hämta Apple-inloggning"
                return
            }

            isLoading = true
            errorMessage = nil

            do {
                let session = try await SupabaseService.shared.signInWithApple(idToken: idToken, nonce: nonce)
                currentSession = session
                isAuthenticated = true
            } catch {
                errorMessage = Self.message(for: error)
            }

            isLoading = false

        case .failure(let error):
            if (error as NSError).code != ASAuthorizationError.canceled.rawValue {
                errorMessage = Self.message(for: error)
            }
        }
    }

    /// Swedish text for the errors users actually run into.
    static func message(for error: Error) -> String {
        if let oxidizeError = error as? OxidizeError {
            return oxidizeError.localizedDescription
        }
        if error is URLError {
            return "Ingen kontakt med servern. Kontrollera uppkopplingen och försök igen."
        }
        let text = error.localizedDescription.lowercased()
        if text.contains("invalid login credentials") {
            return "Fel e-post eller lösenord"
        }
        if text.contains("email not confirmed") {
            return "E-postadressen är inte bekräftad ännu"
        }
        if text.contains("already registered") || text.contains("already been registered") {
            return "Det finns redan ett konto med den e-postadressen"
        }
        if text.contains("rate limit") || text.contains("too many") {
            return "För många försök. Vänta en stund och försök igen."
        }
        if text.contains("offline") || text.contains("timed out") || text.contains("network")
            || text.contains("could not connect") || text.contains("503") || text.contains("540") {
            return "Servern svarar inte just nu. Försök igen om en stund."
        }
        return "Något gick fel: \(error.localizedDescription)"
    }

    private func randomNonceString(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remainingLength = length
        while remainingLength > 0 {
            var randoms = [UInt8](repeating: 0, count: 16)
            _ = SecRandomCopyBytes(kSecRandomDefault, randoms.count, &randoms)
            for random in randoms {
                guard remainingLength > 0 else { break }
                result.append(charset[Int(random) % charset.count])
                remainingLength -= 1
            }
        }
        return result
    }

    private func sha256(_ input: String) -> String {
        let data = Data(input.utf8)
        let hash = SHA256.hash(data: data)
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}

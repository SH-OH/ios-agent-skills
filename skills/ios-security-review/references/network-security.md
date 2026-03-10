# Network Security, Authentication & Payments

Comprehensive guide covering App Transport Security, SSL pinning, biometric authentication, OAuth, StoreKit 2 security, and Apple Pay compliance.

---

## App Transport Security (ATS)

ATS is enabled by default on iOS and enforces HTTPS connections with TLS 1.2+. Never disable it globally.

### Recommended Configuration (Default)

When ATS is fully enabled, no configuration is needed. Simply do not add `NSAppTransportSecurity` to `Info.plist`.

### Exception Configuration (When Required)

```xml
<!-- Info.plist - Only add exceptions when absolutely necessary -->
<key>NSAppTransportSecurity</key>
<dict>
    <!-- NEVER set NSAllowsArbitraryLoads to true in production -->

    <key>NSExceptionDomains</key>
    <dict>
        <!-- Legacy API that does not support HTTPS -->
        <key>legacy-api.example.com</key>
        <dict>
            <key>NSExceptionAllowsInsecureHTTPLoads</key>
            <true/>
            <key>NSExceptionMinimumTLSVersion</key>
            <string>TLSv1.2</string>
            <!-- Always document the reason for each exception -->
        </dict>
    </dict>
</dict>
```

### ATS Rules

1. **Never** set `NSAllowsArbitraryLoads` to `true` in production builds
2. **Always** document why each exception domain is needed
3. **Always** enforce TLS 1.2 minimum even in exceptions
4. **Review** exceptions regularly and remove them when backend upgrades to HTTPS
5. App Store review may reject apps with unjustified ATS exceptions

---

## SSL Pinning Implementation

Pin certificates for APIs handling sensitive data (authentication, financial, health).

### Certificate Pinning (iOS 15+ Compatible)

```swift
import CryptoKit
import Security

final class CertificatePinningDelegate: NSObject, URLSessionDelegate {
    private let pinnedHashes: Set<String>  // SHA-256 hashes of pinned certificates

    init(pinnedHashes: Set<String>) {
        self.pinnedHashes = pinnedHashes
        super.init()
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        // Extract server certificate (iOS 15+ API)
        let certificate: SecCertificate?
        if #available(iOS 15.0, *) {
            guard let certificates = SecTrustCopyCertificateChain(serverTrust) as? [SecCertificate] else {
                completionHandler(.cancelAuthenticationChallenge, nil)
                return
            }
            certificate = certificates.first
        } else {
            certificate = SecTrustGetCertificateAtIndex(serverTrust, 0)
        }

        guard let cert = certificate else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        // Compare certificate hash
        let serverCertData = SecCertificateCopyData(cert) as Data
        let serverHash = SHA256.hash(data: serverCertData)
            .map { String(format: "%02x", $0) }
            .joined()

        if pinnedHashes.contains(serverHash) {
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
        } else {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }
}

// Usage
let pinnedHashes: Set<String> = [
    "a1b2c3d4e5f6...",  // Primary certificate hash
    "f6e5d4c3b2a1..."   // Backup certificate hash (for rotation)
]

let delegate = CertificatePinningDelegate(pinnedHashes: pinnedHashes)
let session = URLSession(
    configuration: .default,
    delegate: delegate,
    delegateQueue: nil
)
```

### Async/Await Variant

```swift
final class AsyncCertificatePinningDelegate: NSObject, URLSessionDelegate {
    private let pinnedHashes: Set<String>

    init(pinnedHashes: Set<String>) {
        self.pinnedHashes = pinnedHashes
        super.init()
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust,
              let certificate = SecTrustCopyCertificateChain(serverTrust)?.first else {
            return (.cancelAuthenticationChallenge, nil)
        }

        let serverCertData = SecCertificateCopyData(certificate) as Data
        let serverHash = SHA256.hash(data: serverCertData)
            .map { String(format: "%02x", $0) }
            .joined()

        guard pinnedHashes.contains(serverHash) else {
            return (.cancelAuthenticationChallenge, nil)
        }

        return (.useCredential, URLCredential(trust: serverTrust))
    }
}
```

### Certificate Hash Extraction

```bash
# Extract SHA-256 hash from a .cer or .der certificate file
openssl x509 -inform DER -in certificate.cer -outform DER | \
    openssl dgst -sha256 -hex

# Extract from a server
openssl s_client -connect api.example.com:443 </dev/null 2>/dev/null | \
    openssl x509 -outform DER | \
    openssl dgst -sha256 -hex
```

---

## Ephemeral Sessions

Use ephemeral sessions for sensitive requests to prevent caching credentials or responses.

```swift
let ephemeralConfig = URLSessionConfiguration.ephemeral
ephemeralConfig.urlCache = nil
ephemeralConfig.httpCookieStorage = nil
ephemeralConfig.requestCachePolicy = .reloadIgnoringLocalCacheData
ephemeralConfig.tlsMinimumSupportedProtocolVersion = .TLSv12

let secureSession = URLSession(
    configuration: ephemeralConfig,
    delegate: certificatePinningDelegate,
    delegateQueue: nil
)

// Use for authentication, payment, or PII-related requests
let (data, response) = try await secureSession.data(for: sensitiveRequest)
```

---

## M5: Insecure Communication -- Checklist

- [ ] ATS enabled globally (no `NSAllowsArbitraryLoads`)
- [ ] All ATS exception domains documented with justification
- [ ] TLS 1.2+ enforced for all connections
- [ ] Certificate pinning implemented for sensitive APIs (auth, banking, health)
- [ ] Backup certificate pins configured for rotation
- [ ] No cleartext HTTP traffic in production
- [ ] Ephemeral sessions used for sensitive requests
- [ ] No credentials logged in network debug output
- [ ] URLCache disabled for sensitive endpoints
- [ ] Cookie storage disabled for sensitive sessions
- [ ] Response caching disabled for sensitive data
- [ ] WebSocket connections use WSS (not WS)

---

## OAuth with ASWebAuthenticationSession

Use `ASWebAuthenticationSession` for OAuth flows. Never implement OAuth in a WKWebView.

```swift
import AuthenticationServices

final class OAuthManager: NSObject, ASWebAuthenticationPresentationContextProviding {

    func signIn(
        authURL: URL,
        callbackScheme: String
    ) async throws -> String {
        return try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: callbackScheme
            ) { callbackURL, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let url = callbackURL,
                      let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                      let token = components.queryItems?
                          .first(where: { $0.name == "code" })?.value else {
                    continuation.resume(throwing: AuthError.invalidCallback)
                    return
                }

                continuation.resume(returning: token)
            }

            // Prevent session sharing -- each auth flow gets its own browser state
            session.prefersEphemeralWebBrowserSession = true
            session.presentationContextProvider = self
            session.start()
        }
    }

    // MARK: - ASWebAuthenticationPresentationContextProviding

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first else {
            return ASPresentationAnchor()
        }
        return window
    }
}
```

### OAuth Security Rules

1. **Always** use `ASWebAuthenticationSession` (not WKWebView or SFSafariViewController)
2. **Always** set `prefersEphemeralWebBrowserSession = true` to prevent credential leaking
3. **Always** use PKCE (Proof Key for Code Exchange) for authorization code flow
4. **Never** store OAuth client secrets in the app binary
5. **Always** validate the callback URL scheme and parameters

---

## Biometric Authentication (Full Implementation)

### Secure Biometric Authenticator with Domain State Validation

```swift
import LocalAuthentication

actor BiometricAuthenticator {
    private var savedDomainState: Data?

    enum BiometricError: Error, LocalizedError {
        case notAvailable
        case notEnrolled
        case biometricChanged
        case authenticationFailed
        case serverValidationFailed
        case unknown(Error)

        var errorDescription: String? {
            switch self {
            case .notAvailable: return "Biometric authentication is not available"
            case .notEnrolled: return "No biometric data enrolled"
            case .biometricChanged: return "Biometric data has changed. Please re-authenticate."
            case .authenticationFailed: return "Authentication failed"
            case .serverValidationFailed: return "Server validation failed"
            case .unknown(let error): return error.localizedDescription
            }
        }
    }

    /// Check if biometrics are available
    func canAuthenticate() -> Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            error: &error
        )
    }

    /// Get the type of biometric available
    var biometryType: LABiometryType {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType
    }

    /// Perform biometric authentication with domain state validation
    func authenticate(reason: String) async throws -> Bool {
        let context = LAContext()
        var error: NSError?

        // Step 1: Check biometric availability
        guard context.canEvaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            error: &error
        ) else {
            if let error = error {
                switch error.code {
                case LAError.biometryNotAvailable.rawValue:
                    throw BiometricError.notAvailable
                case LAError.biometryNotEnrolled.rawValue:
                    throw BiometricError.notEnrolled
                default:
                    throw BiometricError.unknown(error)
                }
            }
            throw BiometricError.notAvailable
        }

        // Step 2: Prevent reuse of previous authentication
        context.touchIDAuthenticationAllowableReuseDuration = 0

        // Step 3: iOS 16+ domain state validation
        // Detects if fingerprints/faces have been added or removed
        if let currentState = context.evaluatedPolicyDomainState,
           let saved = savedDomainState,
           currentState != saved {
            // Biometric enrollment changed -- require full re-authentication
            savedDomainState = nil
            throw BiometricError.biometricChanged
        }

        // Step 4: Perform biometric evaluation
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: reason
            )

            guard success else {
                throw BiometricError.authenticationFailed
            }

            // Step 5: Save domain state for future comparisons
            savedDomainState = context.evaluatedPolicyDomainState

            return true
        } catch let laError as LAError {
            switch laError.code {
            case .userCancel, .userFallback:
                throw BiometricError.authenticationFailed
            case .authenticationFailed:
                throw BiometricError.authenticationFailed
            default:
                throw BiometricError.unknown(laError)
            }
        }
    }

    /// Full authentication flow: biometric + server validation
    func authenticateAndValidate(
        reason: String,
        authService: AuthServiceProtocol
    ) async throws {
        // Local biometric
        let biometricSuccess = try await authenticate(reason: reason)
        guard biometricSuccess else { throw BiometricError.authenticationFailed }

        // Retrieve server token from Keychain (protected by Secure Enclave)
        let tokenData = try KeychainManager.shared.load(
            service: "com.app.auth",
            account: "serverToken"
        )
        guard let token = String(data: tokenData, encoding: .utf8) else {
            throw BiometricError.authenticationFailed
        }

        // Validate with server
        let validated = try await authService.validateToken(token)
        guard validated else {
            throw BiometricError.serverValidationFailed
        }
    }

    /// Reset saved domain state (call on logout)
    func resetDomainState() {
        savedDomainState = nil
    }
}
```

### Biometric Security Rules

1. **Never** rely on biometric authentication alone -- always validate with server
2. **Always** set `touchIDAuthenticationAllowableReuseDuration = 0` for sensitive operations
3. **Always** check `evaluatedPolicyDomainState` to detect biometric enrollment changes
4. **Always** provide a non-biometric fallback (passcode, password)
5. **Always** store the protected credential in Keychain, not in memory

---

## StoreKit 2 Security

StoreKit 2 (iOS 15+) provides built-in JWS (JSON Web Signature) verification for transaction integrity.

### Secure Purchase Flow

```swift
import StoreKit

actor PurchaseManager {
    enum PurchaseError: Error {
        case verificationFailed(Error)
        case serverValidationFailed
        case noProduct
    }

    func purchase(_ product: Product) async throws -> Transaction {
        let result = try await product.purchase()

        switch result {
        case .success(let verification):
            switch verification {
            case .verified(let transaction):
                // JWS signature verified by StoreKit
                // Still validate with your server for additional security
                try await verifyWithServer(transaction: transaction)
                await transaction.finish()
                return transaction

            case .unverified(_, let error):
                // Signature verification failed -- DO NOT grant access
                throw PurchaseError.verificationFailed(error)
            }

        case .pending:
            // Transaction requires action (e.g., Ask to Buy)
            throw PurchaseError.noProduct

        case .userCancelled:
            throw PurchaseError.noProduct

        @unknown default:
            throw PurchaseError.noProduct
        }
    }

    /// Verify transaction with your backend
    private func verifyWithServer(transaction: Transaction) async throws {
        // Send the transaction's signed JWS payload to your server
        // Your server calls Apple App Store Server API to verify
        let response = try await API.shared.verifyPurchase(
            transactionId: transaction.id,
            originalTransactionId: transaction.originalID
        )

        guard response.isValid else {
            throw PurchaseError.serverValidationFailed
        }
    }

    /// Listen for transaction updates (set up at app launch)
    func observeTransactionUpdates() -> Task<Void, Never> {
        Task.detached {
            for await result in Transaction.updates {
                switch result {
                case .verified(let transaction):
                    // Handle updated transaction (renewals, revocations)
                    try? await self.verifyWithServer(transaction: transaction)
                    await transaction.finish()
                case .unverified:
                    // Log but do not grant access
                    break
                }
            }
        }
    }
}
```

### StoreKit Security Checklist

- [ ] JWS verification result checked (`.verified` vs `.unverified`)
- [ ] Server-side validation via App Store Server API
- [ ] Transaction observer set up at app launch (`Transaction.updates`)
- [ ] No local-only purchase state stored in UserDefaults or files
- [ ] Pending transactions handled (Ask to Buy, interrupted purchases)
- [ ] Refunds handled via App Store Server Notifications
- [ ] Subscription status checked via `Product.SubscriptionInfo`
- [ ] `Transaction.currentEntitlements` used instead of local flags

---

## Apple Pay Security

### Apple Pay Security Checklist

- [ ] Payment token sent to server for processing -- never processed on-device
- [ ] Merchant identifier properly configured in Apple Developer portal
- [ ] `PKPaymentAuthorizationController` or `PKPaymentAuthorizationViewController` used
- [ ] Payment network restrictions applied if needed (`PKPaymentNetwork`)
- [ ] No payment data (card numbers, tokens) stored locally
- [ ] Payment sheet presented only after user confirmation
- [ ] Error handling does not expose payment details
- [ ] Sandbox testing completed before production

### Apple Pay Implementation Notes

```swift
import PassKit

// Check Apple Pay availability
func canMakePayments() -> Bool {
    PKPaymentAuthorizationController.canMakePayments(
        usingNetworks: [.visa, .masterCard, .amex],
        capabilities: .threeDSecure
    )
}

// CRITICAL: The payment token (PKPayment.token) must be sent to your
// payment processor server. Never attempt to decode or process the
// encrypted payment data on the device.
```

---

## Secure Network Client (Complete Example)

```swift
final class SecureNetworkClient {
    private let session: URLSession

    init(pinnedCertificateHashes: Set<String>? = nil) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil

        if let hashes = pinnedCertificateHashes {
            let delegate = CertificatePinningDelegate(pinnedHashes: hashes)
            self.session = URLSession(
                configuration: configuration,
                delegate: delegate,
                delegateQueue: nil
            )
        } else {
            self.session = URLSession(configuration: configuration)
        }
    }

    func secureRequest<T: Decodable>(
        url: URL,
        method: String = "GET",
        body: Data? = nil,
        token: String? = nil
    ) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let token = token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw NetworkError.serverError
        }

        return try JSONDecoder().decode(T.self, from: data)
    }
}
```

---

## References

- [App Transport Security (Apple)](https://developer.apple.com/documentation/bundleresources/information_property_list/nsapptransportsecurity)
- [URLSession Authentication Challenges](https://developer.apple.com/documentation/foundation/url_loading_system/handling_an_authentication_challenge)
- [ASWebAuthenticationSession](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession)
- [LocalAuthentication Framework](https://developer.apple.com/documentation/localauthentication)
- [StoreKit 2 Documentation](https://developer.apple.com/documentation/storekit/in-app_purchase)
- [Apple Pay Developer Guide](https://developer.apple.com/apple-pay/)
- [OWASP M5 - Insecure Communication](https://owasp.org/www-project-mobile-top-10/)

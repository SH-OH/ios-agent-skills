# Security Review Checklist

Complete security checklist for iOS/Swift code reviews. Every item marked CRITICAL must be resolved before merge.

## Data Storage

Verify that sensitive data is stored securely and never exposed through insecure channels.

- [ ] **No sensitive data in UserDefaults** -- UserDefaults is an unencrypted plist file. Tokens, passwords, PII, and session data must use Keychain with appropriate protection class.
- [ ] **No unencrypted files in Documents folder** -- Files in the Documents directory are accessible via iTunes file sharing and device backups. Encrypt sensitive files or store in the Application Support directory with `.isExcludedFromBackup = true`.
- [ ] **No hardcoded API keys, secrets, or credentials** -- Secrets must not appear in source code. Use environment variables, build configurations with `.xcconfig` files, or a secrets management service.
- [ ] **No sensitive data in logs or crash reports** -- Ensure `print()`, `os_log()`, and crash reporters do not capture tokens, passwords, or personal data. Use `OSLogPrivacy` with `.private` for redaction.
- [ ] **No sensitive configuration in plist files** -- Info.plist and custom plist files are readable in the app bundle. Do not store secrets or environment-specific credentials there.

```swift
// BAD: Token in UserDefaults
UserDefaults.standard.set(authToken, forKey: "token")

// GOOD: Token in Keychain
try KeychainService.shared.save(authToken, forKey: "token",
                                 accessibility: .whenUnlockedThisDeviceOnly)
```

## Network

Verify that all network communication is secure and validated.

- [ ] **No unjustified App Transport Security (ATS) exceptions** -- `NSAllowsArbitraryLoads` disables all transport security. Each exception must have a documented justification and be scoped to specific domains.
- [ ] **Certificate pinning implemented where required** -- Financial, health, and high-security apps should pin certificates or public keys to prevent man-in-the-middle attacks.
- [ ] **No insecure HTTP connections** -- All connections must use HTTPS. Any HTTP exception requires explicit ATS configuration and justification.
- [ ] **API responses validated** -- Never trust server responses blindly. Validate response structure, status codes, and content types before processing.
- [ ] **No man-in-the-middle vulnerability** -- Verify that custom `URLSessionDelegate` implementations do not blindly trust all server certificates.

```swift
// BAD: Trusting all certificates
func urlSession(_ session: URLSession,
                didReceive challenge: URLAuthenticationChallenge,
                completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
    completionHandler(.useCredential,
                      URLCredential(trust: challenge.protectionSpace.serverTrust!))
}

// GOOD: Proper certificate validation
func urlSession(_ session: URLSession,
                didReceive challenge: URLAuthenticationChallenge,
                completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
    guard let serverTrust = challenge.protectionSpace.serverTrust,
          SecTrustEvaluateWithError(serverTrust, nil),
          let serverCert = SecTrustGetCertificateAtIndex(serverTrust, 0) else {
        completionHandler(.cancelAuthenticationChallenge, nil)
        return
    }
    // Pin against known certificate
    let serverCertData = SecCertificateCopyData(serverCert) as Data
    if pinnedCertificates.contains(serverCertData) {
        completionHandler(.useCredential, URLCredential(trust: serverTrust))
    } else {
        completionHandler(.cancelAuthenticationChallenge, nil)
    }
}
```

## Authentication

Verify that authentication flows are secure and cannot be bypassed.

- [ ] **Biometric auth bypass not possible** -- Ensure that biometric authentication (Face ID / Touch ID) results are validated server-side or backed by Keychain access control, not just a local boolean flag.
- [ ] **Session tokens stored securely** -- Tokens must be in Keychain, not UserDefaults, files, or in-memory singletons that persist across app backgrounding.
- [ ] **Jailbreak detection implemented (when required)** -- High-security apps (banking, health) should detect jailbroken devices and limit functionality or warn users.
- [ ] **No clipboard exposure of sensitive data** -- Sensitive fields (passwords, tokens, OTPs) should use `UITextField.isSecureTextEntry` and disable pasteboard copying.
- [ ] **Biometric fallback does not weaken security** -- If Face ID / Touch ID fails, the fallback should be a strong passcode or re-authentication, not a simple device passcode.

```swift
// BAD: Biometric result stored as simple boolean
let context = LAContext()
context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, ...) { success, error in
    UserDefaults.standard.set(success, forKey: "isAuthenticated") // Easily tampered
}

// GOOD: Keychain with biometric access control
let accessControl = SecAccessControlCreateWithFlags(
    nil,
    kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
    .biometryCurrentSet,
    nil
)
// Store/retrieve credentials using this access control
```

## Code

Verify that no debug artifacts, vulnerable dependencies, or injection risks exist in production code.

- [ ] **No hardcoded URLs to staging/debug servers** -- Environment-specific URLs must come from build configurations, not string literals in source code.
- [ ] **Debug code guarded with `#if DEBUG`** -- All debug-only code, mock services, and test utilities must be wrapped in compilation conditions.
- [ ] **No excessive logging in release builds** -- Use `os_log` with appropriate log levels. Disable verbose logging in release configurations.
- [ ] **Third-party SDKs reviewed for known vulnerabilities** -- Check dependency versions against known CVEs. Use `swift package audit` or similar tools.
- [ ] **No WebView JavaScript injection risks** -- If using `WKWebView` with `evaluateJavaScript`, ensure input is sanitized. Disable JavaScript if not needed.

```swift
// BAD: Debug endpoint in production
let baseURL = "https://staging-api.example.com"

// GOOD: Environment-based configuration
#if DEBUG
let baseURL = "https://staging-api.example.com"
#else
let baseURL = "https://api.example.com"
#endif

// BETTER: Build configuration via xcconfig
let baseURL = Bundle.main.infoDictionary?["API_BASE_URL"] as? String ?? ""
```

## App Store Compliance

Verify that the app meets Apple's App Store Review Guidelines for privacy and account management.

- [ ] **Privacy manifest present** -- `PrivacyInfo.xcprivacy` must exist in the app bundle. This is required for apps submitted to the App Store.
- [ ] **Required Reason APIs declared** -- APIs that Apple considers privacy-sensitive (UserDefaults access, file timestamps, system boot time, disk space) must have declared reasons in the privacy manifest.
- [ ] **Sign in with Apple offered** -- If the app provides any third-party social login (Google, Facebook, etc.), Sign in with Apple must also be available per App Store guideline 4.8.
- [ ] **Account deletion option provided** -- Apps that allow account creation must offer a way to delete the account and associated data from within the app (App Store guideline 5.1.1(v)).
- [ ] **Tracking transparency implemented** -- If the app collects data for tracking across apps or websites owned by other companies, the App Tracking Transparency framework must be used to request permission.

## iOS Version Compatibility

Verify that new APIs are properly guarded for the minimum deployment target.

- [ ] **`@available` annotations present for newer APIs** -- Any API introduced after the minimum deployment target must be wrapped with `@available` or `if #available` checks.
- [ ] **Fallback behavior provided** -- When using newer APIs conditionally, ensure the fallback path provides equivalent (or gracefully degraded) functionality.
- [ ] **Minimum supported iOS version tested** -- Changes must be verified on the oldest supported iOS version, not just the latest.

```swift
// GOOD: Proper availability check with fallback
if #available(iOS 17, *) {
    ContentUnavailableView("No Results", systemImage: "magnifyingglass")
} else {
    Text("No Results")
        .font(.headline)
        .foregroundStyle(.secondary)
}
```

## Device Compatibility

- [ ] **iPad layout considered** -- Views must adapt to larger screen sizes. Check for hardcoded dimensions that break on iPad.
- [ ] **Different screen sizes tested** -- Verify layout on smallest (iPhone SE) and largest (iPhone Pro Max / iPad) screen sizes.
- [ ] **Orientation changes handled** -- If the app supports multiple orientations, verify that layout adapts correctly on rotation.

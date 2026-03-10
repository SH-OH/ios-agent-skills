# Security Review Checklist

Complete OWASP Mobile Top 10 (2024) checklist, UI security, app integrity, privacy compliance, and incident response protocol.

---

## OWASP Mobile Top 10 (2024) -- Full Checklist

### M1: Improper Credential Usage (CRITICAL)

**Description:** Hardcoded credentials, secrets stored insecurely, or credentials exposed through logs and backups.

**Checklist:**
- [ ] No hardcoded API keys, passwords, or tokens in source code
- [ ] No credentials stored in UserDefaults
- [ ] No credentials in Info.plist or other property lists
- [ ] No credentials logged via print, NSLog, or os_log
- [ ] No credentials in crash reports
- [ ] Keychain used with appropriate accessibility level
- [ ] Keychain items use `ThisDeviceOnly` variants
- [ ] Build-time secrets use `.xcconfig` files excluded from version control
- [ ] `.gitignore` includes secret configuration files
- [ ] Server-side proxy used for third-party API keys when possible

**Detection Commands:**
```bash
grep -rn "api[_-]\?key\|password\|secret\|token" --include="*.swift" .
grep -rn "sk-\|pk_\|Bearer " --include="*.swift" .
grep -rn "UserDefaults.*set.*token\|UserDefaults.*set.*key" --include="*.swift" .
```

---

### M2: Inadequate Supply Chain Security (HIGH)

**Description:** Vulnerable third-party dependencies, unverified packages, or malicious SDKs.

**Checklist:**
- [ ] All SPM packages sourced from trusted, verified publishers
- [ ] Package versions pinned to specific versions (not `main` branch or `latest`)
- [ ] `Package.resolved` committed to version control
- [ ] No known CVEs in any dependency (check NVD, GitHub Security Advisories)
- [ ] Binary frameworks verified with checksums
- [ ] Third-party SDKs reviewed for data collection practices
- [ ] SDK privacy manifests reviewed and included
- [ ] Dependency update cadence established (monthly review)
- [ ] CocoaPods `Podfile.lock` committed if using CocoaPods

**Detection Commands:**
```bash
# Review SPM dependency versions
cat Package.resolved | grep -A2 "repositoryURL"

# Check for outdated CocoaPods
pod outdated
```

---

### M3: Insecure Authentication/Authorization (CRITICAL)

**Description:** Authentication bypasses, missing server-side validation, or weak session management.

**Checklist:**
- [ ] Biometric authentication validated server-side (not local-only)
- [ ] Token refresh mechanism implemented
- [ ] Session timeout enforced (server and client)
- [ ] Proper logout: token invalidated on server, Keychain items deleted
- [ ] No authentication bypass paths in the code
- [ ] Password/PIN not stored locally (use tokens)
- [ ] Re-authentication required for sensitive operations (payment, profile change)
- [ ] Domain state validation for biometric changes (iOS 16+)
- [ ] Account lockout after repeated failed attempts
- [ ] OAuth uses PKCE and ASWebAuthenticationSession

---

### M4: Insufficient Input/Output Validation (HIGH)

**Description:** Injection attacks via deep links, WebView, clipboard, or malformed data.

**Checklist:**
- [ ] Deep link parameters validated and sanitized
- [ ] URL scheme callbacks verify source
- [ ] Universal Links preferred over custom URL schemes
- [ ] WebView JavaScript inputs sanitized (use `WKScriptMessageHandler`, not string interpolation)
- [ ] `javaScriptEnabled` set to `false` unless required
- [ ] `limitsNavigationsToAppBoundDomains` set (iOS 14+)
- [ ] Pasteboard data validated before use
- [ ] File paths validated (no path traversal)
- [ ] JSON/XML parsing handles malformed data gracefully
- [ ] User input length limits enforced
- [ ] HTML/script tags stripped from user input before display

**Deep Link Validation Example:**
```swift
func application(_ app: UIApplication, open url: URL, ...) -> Bool {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
          let idParam = components.queryItems?.first(where: { $0.name == "id" })?.value,
          let id = UUID(uuidString: idParam) else {
        return false // Reject malformed input
    }
    guard authService.canAccess(id: id) else {
        return false // Reject unauthorized access
    }
    return true
}
```

---

### M5: Insecure Communication (CRITICAL)

**Description:** Cleartext traffic, missing certificate pinning, or disabled ATS.

**Checklist:**
- [ ] ATS enabled (no `NSAllowsArbitraryLoads`)
- [ ] ATS exceptions documented and justified
- [ ] TLS 1.2+ required for all connections
- [ ] Certificate pinning for sensitive APIs (auth, banking, health)
- [ ] Backup certificate pins configured for rotation
- [ ] No cleartext HTTP traffic
- [ ] Ephemeral sessions for sensitive requests
- [ ] WebSocket connections use WSS
- [ ] No sensitive data in URL query parameters (use POST body or headers)

**Detection Commands:**
```bash
grep -rn "NSAllowsArbitraryLoads\|NSExceptionDomains" --include="*.plist" .
grep -rn "http://" --include="*.swift" . | grep -v "https://"
```

---

### M6: Inadequate Privacy Controls (HIGH)

**Description:** Excessive data collection, missing consent, or privacy manifest gaps.

**Checklist:**
- [ ] Privacy manifest (`PrivacyInfo.xcprivacy`) present and complete
- [ ] All Required Reason APIs documented with valid reason codes
- [ ] ATT prompt shown before IDFA access
- [ ] Minimum necessary data collected (data minimization)
- [ ] Privacy policy URL valid and accessible
- [ ] Data deletion option provided (App Store requirement since 2022)
- [ ] User data encrypted in transit and at rest
- [ ] Third-party SDK data collection disclosed
- [ ] Location data used only when necessary (appropriate precision)
- [ ] No PII sent to analytics services without consent

**Required Reason API Categories (iOS 17+):**
- UserDefaults
- File timestamp
- System boot time
- Disk space
- Active keyboard

---

### M7: Insufficient Binary Protections (MEDIUM)

**Description:** Debug symbols in release, debug logging, or missing tamper detection.

**Checklist:**
- [ ] Debug symbols stripped in release builds
- [ ] No `print()` or `NSLog()` in production code (use `#if DEBUG`)
- [ ] `os_log` with `.debug` level for development-only messages
- [ ] Jailbreak detection implemented (if handling sensitive data)
- [ ] Code obfuscation considered (for high-value apps)
- [ ] Anti-debugging measures (if handling financial/health data)
- [ ] App binary not easily decompilable to reveal business logic

**Conditional Logging:**
```swift
#if DEBUG
print("Debug: \(debugInfo)")
#endif

// Or use os_log (debug level stripped from release builds)
import os
private let logger = Logger(subsystem: "com.app", category: "auth")
logger.debug("Auth flow started") // Not in release logs
```

---

### M8: Security Misconfiguration (HIGH)

**Description:** Debug URLs in production, unprotected backups, or exposed URL schemes.

**Checklist:**
- [ ] No staging/debug URLs in production builds
- [ ] Sensitive files excluded from backup (`isExcludedFromBackup = true`)
- [ ] URL schemes validated (no hijacking possible)
- [ ] Keychain sharing only with trusted apps (check Keychain Access Groups)
- [ ] App Groups configured securely
- [ ] Entitlements minimal and appropriate
- [ ] No debug entitlements in release builds
- [ ] Build configurations separated (Debug/Release/Staging)

**Detection Commands:**
```bash
grep -rn "staging\|dev-api\|localhost\|127.0.0.1" --include="*.swift" .
grep -rn "isExcludedFromBackup" --include="*.swift" .
codesign -d --entitlements - MyApp.app 2>&1
```

---

### M9: Insecure Data Storage (CRITICAL)

**Description:** Sensitive data in UserDefaults, unprotected files, or unencrypted databases.

**Checklist:**
- [ ] No sensitive data in UserDefaults
- [ ] No sensitive data in plain files
- [ ] Keychain used for all credentials and tokens
- [ ] File protection class set for sensitive files (`.completeFileProtection`)
- [ ] Core Data store has file protection configured
- [ ] SwiftData models encrypt sensitive fields
- [ ] Temporary files with sensitive data deleted after use
- [ ] Backup excluded for sensitive data
- [ ] Crash reports do not contain sensitive data
- [ ] Pasteboard does not retain sensitive data

> Full details: see `keychain.md` reference

---

### M10: Insufficient Cryptography (HIGH)

**Description:** Weak algorithms, hardcoded keys, or improper key management.

**Checklist:**
- [ ] No MD5 or SHA1 for security purposes
- [ ] SHA-256+ used for hashing
- [ ] AES-GCM or ChaCha20-Poly1305 used for encryption
- [ ] Keys generated securely (CryptoKit `SymmetricKey`)
- [ ] Keys stored in Keychain or Secure Enclave (never hardcoded)
- [ ] No hardcoded encryption keys or IVs
- [ ] CryptoKit used instead of CommonCrypto where possible
- [ ] Random values generated with `SecRandomCopyBytes` or CryptoKit
- [ ] Secure Enclave used for signing keys on supported devices

**Correct Usage:**
```swift
import CryptoKit

// Key generation
let key = SymmetricKey(size: .bits256)

// Encryption (AES-GCM)
let sealedBox = try AES.GCM.seal(plaintext, using: key)

// Hashing (SHA-256)
let digest = SHA256.hash(data: data)
```

---

## Financial Security

### StoreKit / In-App Purchase Checklist

- [ ] JWS signature verified (StoreKit 2: `.verified` vs `.unverified`)
- [ ] Server-side receipt/transaction validation (App Store Server API)
- [ ] Transaction observer set up at app launch (`Transaction.updates`)
- [ ] No local-only purchase state (no `UserDefaults.set(true, forKey: "isPremium")`)
- [ ] Pending transactions handled (Ask to Buy, interrupted purchases)
- [ ] Refunds handled via App Store Server Notifications
- [ ] Subscription status validated via `Product.SubscriptionInfo`
- [ ] `Transaction.currentEntitlements` used for entitlement checks
- [ ] Grace periods and billing retry handled
- [ ] Family Sharing entitlements verified if supported

### Apple Pay Checklist

- [ ] Payment token sent to server for processing (never on-device)
- [ ] Merchant identifier configured in Apple Developer portal
- [ ] Payment network restrictions applied if needed
- [ ] No payment data stored locally
- [ ] Payment sheet shown only after user confirmation
- [ ] Error messages do not expose payment details
- [ ] Sandbox testing completed before production deployment

---

## Privacy Compliance

### Privacy Manifest (iOS 17+)

**Required File:** `PrivacyInfo.xcprivacy`

**Mandatory Sections:**
1. `NSPrivacyTracking` -- Does the app track users?
2. `NSPrivacyTrackingDomains` -- Domains used for tracking
3. `NSPrivacyCollectedDataTypes` -- Data types collected and their purposes
4. `NSPrivacyAccessedAPITypes` -- Required Reason APIs with reason codes

**Common Required Reason API Categories:**

| API Category | Example Reason Code | Description |
|-------------|-------------------|-------------|
| UserDefaults | CA92.1 | Access user preferences |
| File Timestamp | C617.1 | Access file modification dates |
| System Boot Time | 35F9.1 | Calculate relative timestamps |
| Disk Space | E174.1 | Check available storage |

**Checklist:**
- [ ] `PrivacyInfo.xcprivacy` exists in the main app target
- [ ] All Required Reason APIs documented with valid reason codes
- [ ] Third-party SDK privacy manifests included
- [ ] Collected data types accurately declared
- [ ] Tracking domains listed if tracking is enabled
- [ ] Privacy manifest updated when adding new APIs or data collection

### App Tracking Transparency (ATT)

- [ ] ATT prompt shown before accessing IDFA
- [ ] `ATTrackingManager.requestTrackingAuthorization()` called
- [ ] App functions correctly when tracking is denied
- [ ] `NSUserTrackingUsageDescription` set in Info.plist
- [ ] No tracking fingerprinting as ATT workaround

---

## UI Security

### Screenshot Protection

- [ ] Sensitive screens protected from screenshots and screen recording
- [ ] `UITextField.isSecureTextEntry` technique used for overlay protection
- [ ] Financial data, health records, and credentials hidden in screenshots
- [ ] Notification content hidden on lock screen for sensitive notifications

### Background Snapshot Protection

- [ ] Privacy overlay shown when app enters background (`sceneWillResignActive`)
- [ ] Overlay removed when app returns to foreground (`sceneDidBecomeActive`)
- [ ] Blur effect or splash screen used (not just a blank view)
- [ ] Sensitive data not visible in app switcher

```swift
// SceneDelegate implementation
func sceneWillResignActive(_ scene: UIScene) {
    let blurEffect = UIBlurEffect(style: .light)
    let blurView = UIVisualEffectView(effect: blurEffect)
    blurView.tag = 999
    blurView.frame = window?.bounds ?? .zero
    window?.addSubview(blurView)
}

func sceneDidBecomeActive(_ scene: UIScene) {
    window?.viewWithTag(999)?.removeFromSuperview()
}
```

### Clipboard Security

- [ ] Sensitive data copied with expiration (`UIPasteboard.setItems` with `.expirationDate`)
- [ ] `localOnly: true` set to prevent cross-device clipboard sharing
- [ ] Clipboard cleared when app backgrounds (if containing sensitive data)
- [ ] Custom paste controls for sensitive fields

---

## App Integrity

### Jailbreak Detection

Implement for apps handling financial, health, or enterprise data.

- [ ] Check for known jailbreak file paths (`/Applications/Cydia.app`, `/bin/bash`, etc.)
- [ ] Check for write access outside sandbox
- [ ] Check for jailbreak URL schemes (`cydia://`)
- [ ] Simulator excluded from checks (`#if targetEnvironment(simulator)`)
- [ ] App behavior defined for compromised devices (warn, restrict, or exit)

### App Attest (iOS 14+)

- [ ] `DCAppAttestService.shared` used for key generation
- [ ] Key attestation sent to server for verification
- [ ] Assertions generated for sensitive API requests
- [ ] Server validates attestation against Apple servers
- [ ] Fallback behavior defined for unsupported devices

```swift
import DeviceCheck

actor AppAttestService {
    private var keyId: String?

    func generateKey() async throws -> String {
        guard DCAppAttestService.shared.isSupported else {
            throw AppAttestError.notSupported
        }
        let keyId = try await DCAppAttestService.shared.generateKey()
        self.keyId = keyId
        return keyId
    }

    func attestKey(challenge: Data) async throws -> Data {
        guard let keyId = keyId else { throw AppAttestError.keyNotGenerated }
        return try await DCAppAttestService.shared.attestKey(
            keyId, clientDataHash: challenge
        )
    }

    func generateAssertion(for requestData: Data) async throws -> Data {
        guard let keyId = keyId else { throw AppAttestError.keyNotGenerated }
        let hash = Data(SHA256.hash(data: requestData))
        return try await DCAppAttestService.shared.generateAssertion(
            keyId, clientDataHash: hash
        )
    }
}
```

### Debugger Detection

- [ ] `sysctl` check for attached debugger (optional, for high-security apps)
- [ ] `ptrace` deny-attach (optional, for financial/enterprise apps)
- [ ] Detection response defined (log, restrict, or exit)

---

## Security Response Protocol

### Severity Assessment Flow

```
Security Issue Found
        |
        v
   +-----------+
   |   STOP    |  <-- Stop work immediately
   +-----------+
        |
        v
   +--------------------+
   | Assess Severity    |
   | (CRITICAL / HIGH / |
   |  MEDIUM / LOW)     |
   +--------------------+
        |
        +--- CRITICAL --> Fix before ANY commit
        |                 (Data exposure, credential leak,
        |                  disabled ATS, plaintext secrets)
        |
        +--- HIGH ------> Fix before release
        |                 (Missing encryption, insecure storage,
        |                  no server validation)
        |
        +--- MEDIUM ----> Fix in next sprint
        |                 (Missing pinning, weak validation,
        |                  verbose logging)
        |
        +--- LOW -------> Add to backlog
                          (Missing obfuscation, best practice gaps)
```

### Emergency Response Steps

**If a CRITICAL vulnerability is found:**

1. **Document** -- Create a detailed security report using the report format
2. **Assess Impact** -- Determine if user data was or could be exposed
3. **Notify** -- Alert project owner and security team immediately
4. **Remediate** -- Provide and apply the secure code fix
5. **Rotate Secrets** -- If any credentials were exposed, rotate immediately:
   - Revoke compromised API keys
   - Invalidate affected user sessions
   - Generate new secrets for all environments
6. **Update** -- Patch the app and submit expedited review to App Store
7. **Monitor** -- Watch for exploitation attempts in server logs
8. **Post-mortem** -- Document root cause and prevention measures

### If Credentials Are Exposed

1. **Rotate immediately** -- All API keys, tokens, certificates
2. **Revoke sessions** -- Force logout all affected users
3. **Audit logs** -- Check for unauthorized access during exposure window
4. **Notify team** -- File security incident report
5. **Review codebase** -- Search for similar issues across the project
6. **Update secrets** -- All environments (development, staging, production)
7. **Enable monitoring** -- Set up alerts for anomalous API usage

---

## When to Run Security Reviews

### Always Review When:

- Authentication or authorization code is changed
- Keychain or data storage code is modified
- Network layer or API calls are updated
- Payment or StoreKit code is changed
- Deep link handling is added or modified
- WebView functionality is added
- Third-party SDK is integrated or updated
- User data model is changed
- Encryption or hashing code is modified
- File I/O operations are added

### Immediately Review When:

- Security incident or vulnerability is reported
- A dependency has a known CVE
- App Store rejection for privacy or security
- Before any App Store submission
- After a penetration test report
- When handling new categories of sensitive data

### Periodic Reviews:

- **Monthly:** Dependency vulnerability scan
- **Quarterly:** Full OWASP M1-M10 checklist review
- **Before major releases:** Complete security audit
- **Annually:** Third-party security assessment (for high-value apps)

---

## References

- [OWASP Mobile Top 10 (2024)](https://owasp.org/www-project-mobile-top-10/)
- [OWASP Mobile Security Testing Guide](https://owasp.org/www-project-mobile-security-testing-guide/)
- [Apple Security Documentation](https://developer.apple.com/documentation/security)
- [Apple Privacy Documentation](https://developer.apple.com/documentation/bundleresources/privacy_manifest_files)
- [App Store Review Guidelines - Safety](https://developer.apple.com/app-store/review/guidelines/#safety)
- [DeviceCheck / App Attest](https://developer.apple.com/documentation/devicecheck)
- [NVD - National Vulnerability Database](https://nvd.nist.gov/)

# Keychain & Data Storage Security

Comprehensive guide to secure data storage on iOS, covering Keychain Services, Data Protection API, encrypted persistence, and build-time secret management.

---

## Keychain Implementation

The Keychain is the only appropriate storage for sensitive data such as tokens, passwords, API keys, and encryption keys. Never use UserDefaults, plists, or plain files for credentials.

### Full KeychainManager

```swift
import Security

enum KeychainError: Error {
    case saveFailed(OSStatus)
    case loadFailed(OSStatus)
    case deleteFailed(OSStatus)
    case duplicateEntry
    case itemNotFound
    case dataConversionFailed
    case unknown(OSStatus)
}

final class KeychainManager {
    static let shared = KeychainManager()
    private init() {}

    // MARK: - Save

    func save(
        _ data: Data,
        service: String,
        account: String,
        accessibility: CFString = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    ) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: accessibility
        ]

        // Delete existing item first to avoid errSecDuplicateItem
        SecItemDelete(query as CFDictionary)

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.saveFailed(status)
        }
    }

    /// Convenience: save a String value
    func save(
        _ string: String,
        service: String,
        account: String,
        accessibility: CFString = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    ) throws {
        guard let data = string.data(using: .utf8) else {
            throw KeychainError.dataConversionFailed
        }
        try save(data, service: service, account: account, accessibility: accessibility)
    }

    // MARK: - Load

    func load(service: String, account: String) throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess, let data = result as? Data else {
            throw KeychainError.loadFailed(status)
        }
        return data
    }

    /// Convenience: load as String
    func loadString(service: String, account: String) throws -> String {
        let data = try load(service: service, account: account)
        guard let string = String(data: data, encoding: .utf8) else {
            throw KeychainError.dataConversionFailed
        }
        return string
    }

    // MARK: - Delete

    func delete(service: String, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.deleteFailed(status)
        }
    }

    // MARK: - Update

    func update(
        _ data: Data,
        service: String,
        account: String
    ) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        guard status == errSecSuccess else {
            throw KeychainError.unknown(status)
        }
    }

    // MARK: - Delete All (for logout)

    func deleteAll() {
        let secClasses = [
            kSecClassGenericPassword,
            kSecClassInternetPassword,
            kSecClassCertificate,
            kSecClassKey,
            kSecClassIdentity
        ]
        for secClass in secClasses {
            let query: [String: Any] = [kSecClass as String: secClass]
            SecItemDelete(query as CFDictionary)
        }
    }
}
```

### Usage Examples

```swift
// Save an auth token
try KeychainManager.shared.save(
    "eyJhbGciOiJIUzI1NiIs...",
    service: "com.myapp.auth",
    account: "accessToken"
)

// Load an auth token
let token = try KeychainManager.shared.loadString(
    service: "com.myapp.auth",
    account: "accessToken"
)

// Delete on logout
try KeychainManager.shared.delete(
    service: "com.myapp.auth",
    account: "accessToken"
)
```

---

## Keychain Accessibility Levels

Choose the most restrictive level that meets your needs:

| Level | When Accessible | Survives Backup | Use Case |
|-------|----------------|-----------------|----------|
| `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` | Device unlocked | No | **Recommended default** for tokens, passwords |
| `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly` | Passcode set + unlocked | No | Highest security; item deleted if passcode removed |
| `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` | After first unlock | No | Background access needed (push notifications) |
| `kSecAttrAccessibleWhenUnlocked` | Device unlocked | Yes | Shared across devices via backup |
| `kSecAttrAccessibleAfterFirstUnlock` | After first unlock | Yes | Background access + backup restoration |

**Guidelines:**
- Always use `ThisDeviceOnly` variants unless backup/restore of credentials is explicitly required
- Use `WhenPasscodeSet` for the most sensitive data (financial apps, health data)
- Use `AfterFirstUnlock` only when the app must access data in the background (e.g., push notification decryption)

---

## Data Protection API

iOS encrypts files at rest using Data Protection. Set the appropriate protection class when writing sensitive files.

### File Protection

```swift
// Write with complete file protection (most secure)
try sensitiveData.write(to: fileURL, options: [.atomic, .completeFileProtection])

// Set protection via FileManager
try FileManager.default.setAttributes(
    [.protectionKey: FileProtectionType.complete],
    ofItemAtPath: filePath
)

// Verify file protection level
func verifyFileProtection(at url: URL) -> Bool {
    do {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let protection = attributes[.protectionKey] as? FileProtectionType
        return protection == .complete || protection == .completeUnlessOpen
    } catch {
        return false
    }
}

// Exclude sensitive files from iCloud/iTunes backup
var resourceValues = URLResourceValues()
resourceValues.isExcludedFromBackup = true
try fileURL.setResourceValues(resourceValues)
```

### Data Protection Classes

| Protection Class | When Available | Use Case |
|-----------------|----------------|----------|
| `.complete` | Only when device is unlocked | Highly sensitive data (credentials, health records) |
| `.completeUnlessOpen` | Open file handles persist while locked | Large files that need writes while locked |
| `.completeUntilFirstUserAuthentication` | After first unlock until reboot (default) | Most app data |
| `.none` | Always accessible | Public/non-sensitive data only |

---

## In-Memory Data Clearing

Sensitive data should not linger in memory longer than necessary.

```swift
// Clear sensitive data from memory using defer
func processCredentials(_ rawCredential: String) {
    var sensitiveData = Data(rawCredential.utf8)
    defer {
        sensitiveData.resetBytes(in: 0..<sensitiveData.count)
    }

    // Process the data
    authenticateWith(sensitiveData)
    // sensitiveData is automatically zeroed out when scope exits
}

// Clear sensitive strings (note: Swift String immutability limits this)
// For true security-critical data, always work with Data or [UInt8]
func clearSensitiveBuffer(_ buffer: inout [UInt8]) {
    for i in buffer.indices {
        buffer[i] = 0
    }
}
```

---

## Core Data / SwiftData Encryption

### Core Data with File Protection

```swift
// Apply file protection to the Core Data SQLite store
let container = NSPersistentContainer(name: "SecureModel")

if let description = container.persistentStoreDescriptions.first {
    description.setOption(
        FileProtectionType.complete as NSObject,
        forKey: NSPersistentStoreFileProtectionKey
    )
}

container.loadPersistentStores { description, error in
    if let error = error {
        fatalError("Core Data store failed to load: \(error)")
    }
}
```

### SwiftData (iOS 17+) with Protection

```swift
import SwiftData

// SwiftData uses completeUntilFirstUserAuthentication by default
// For stronger protection, combine with field-level encryption

@Model
class SensitiveRecord {
    var id: UUID
    var name: String
    var encryptedPayload: Data  // Encrypt sensitive fields before storing

    init(id: UUID = UUID(), name: String, payload: Data) {
        self.id = id
        self.name = name
        // Encrypt with CryptoKit before storing
        self.encryptedPayload = try! AES.GCM.seal(payload, using: encryptionKey).combined!
    }
}

// Note: SwiftData relies on iOS Data Protection.
// Ensure device has a passcode set for full protection.
// For maximum security, encrypt sensitive fields at the application level
// using CryptoKit before saving to SwiftData.
```

### Field-Level Encryption with CryptoKit

```swift
import CryptoKit

enum FieldEncryption {
    /// Encrypt data with a Keychain-stored symmetric key
    static func encrypt(_ plaintext: Data, using key: SymmetricKey) throws -> Data {
        let sealedBox = try AES.GCM.seal(plaintext, using: key)
        guard let combined = sealedBox.combined else {
            throw EncryptionError.sealFailed
        }
        return combined
    }

    /// Decrypt data
    static func decrypt(_ ciphertext: Data, using key: SymmetricKey) throws -> Data {
        let sealedBox = try AES.GCM.SealedBox(combined: ciphertext)
        return try AES.GCM.open(sealedBox, using: key)
    }

    /// Generate and persist a new encryption key
    static func getOrCreateKey(service: String = "com.app.encryption") throws -> SymmetricKey {
        let account = "fieldEncryptionKey"
        do {
            let keyData = try KeychainManager.shared.load(service: service, account: account)
            return SymmetricKey(data: keyData)
        } catch {
            // Generate new key
            let key = SymmetricKey(size: .bits256)
            let keyData = key.withUnsafeBytes { Data($0) }
            try KeychainManager.shared.save(keyData, service: service, account: account)
            return key
        }
    }
}
```

---

## Build-Time Secrets (xcconfig)

For API keys that must be embedded at build time, use `.xcconfig` files excluded from version control.

### Setup

```
# Secrets.xcconfig (add to .gitignore)
API_KEY = your_api_key_here
API_SECRET = your_secret_here
ANALYTICS_KEY = your_analytics_key_here
```

### Info.plist Reference

```xml
<key>APIKey</key>
<string>$(API_KEY)</string>
<key>APISecret</key>
<string>$(API_SECRET)</string>
```

### Code Access

```swift
enum BuildConfig {
    static var apiKey: String {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "APIKey") as? String,
              !key.isEmpty else {
            fatalError("APIKey not configured in xcconfig")
        }
        return key
    }

    static var apiSecret: String {
        guard let secret = Bundle.main.object(forInfoDictionaryKey: "APISecret") as? String,
              !secret.isEmpty else {
            fatalError("APISecret not configured in xcconfig")
        }
        return secret
    }
}
```

### .gitignore Entry

```
# Secret configuration
*.xcconfig
!Shared.xcconfig  # Keep non-secret configs tracked
```

**Important:** Even with xcconfig, keys compiled into the binary can be extracted. For true secret protection, use server-side proxying where the server holds the API key and your app communicates only with your server.

---

## M9: Insecure Data Storage -- Full Checklist

### Storage Type Assessment

| Data Type | Correct Storage | Never Store In |
|-----------|----------------|----------------|
| Auth tokens | Keychain (`WhenUnlockedThisDeviceOnly`) | UserDefaults, files |
| Passwords | Keychain (`WhenPasscodeSetThisDeviceOnly`) | Anywhere (use tokens instead) |
| API keys (runtime) | Keychain | Source code, UserDefaults |
| API keys (build-time) | xcconfig + Info.plist | Source code |
| Encryption keys | Keychain or Secure Enclave | Source code, files |
| User PII | Encrypted Core Data / SwiftData | Plain files, UserDefaults |
| Financial data | Encrypted storage + server-side | Local-only storage |
| Session data | Keychain | UserDefaults |
| Preferences (non-sensitive) | UserDefaults | N/A (appropriate) |
| Cache (non-sensitive) | URLCache / files | N/A (appropriate) |

### Verification Checklist

- [ ] No sensitive data stored in `UserDefaults`
- [ ] No sensitive data in plain files (`.txt`, `.json`, `.plist`)
- [ ] No sensitive data in app bundle
- [ ] Keychain items use `ThisDeviceOnly` variants
- [ ] Keychain items cleaned on logout (`deleteAll`)
- [ ] Sensitive files use `.completeFileProtection`
- [ ] Sensitive files excluded from backup (`isExcludedFromBackup`)
- [ ] Core Data stores have file protection set
- [ ] SwiftData models encrypt sensitive fields
- [ ] Temporary files containing sensitive data are deleted after use
- [ ] Pasteboard does not contain lingering sensitive data
- [ ] No sensitive data in screenshots or background snapshots
- [ ] Crash reports do not contain sensitive data
- [ ] Log files do not contain sensitive data

### Analysis Commands

```bash
# Find UserDefaults usage for potential sensitive data storage
grep -rn "UserDefaults" --include="*.swift" .

# Find hardcoded secrets
grep -rn "api[_-]\?key\|password\|secret\|token" --include="*.swift" .

# Find unprotected file writes
grep -rn "write(to:\|write(toFile:" --include="*.swift" . | grep -v "completeFileProtection"

# Check for sensitive logging
grep -rn "print(\|NSLog(\|os_log(" --include="*.swift" . | grep -i "token\|password\|key\|secret"
```

---

## References

- [Apple Keychain Services](https://developer.apple.com/documentation/security/keychain_services)
- [Apple Data Protection](https://support.apple.com/guide/security/data-protection-overview-secf6276da8a/web)
- [CryptoKit Documentation](https://developer.apple.com/documentation/cryptokit)
- [OWASP M9 - Insecure Data Storage](https://owasp.org/www-project-mobile-top-10/)

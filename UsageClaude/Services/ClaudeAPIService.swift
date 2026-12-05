import Foundation
import Security
import SQLite3

/// Fetches usage data directly from claude.ai API
/// Decrypts sessionKey from Claude Desktop app's cookie store
final class ClaudeAPIService: Sendable {
    private let orgId: String
    private let sessionKey: String

    /// Eski düz dosya önbelleği. Artık kullanılmıyor: açılışta Keychain'e taşınıp silinir.
    private static let legacyCachePath = NSHomeDirectory() + "/.claude/usage-tracker/credentials_cache.json"
    /// Keychain'deki kaydımız. Kaydı `/usr/bin/security` aracı oluşturup okuduğu için
    /// macOS her derlemeden sonra izin sormaz (uygulamanın imzası her derlemede değişiyor).
    private static let keychainService = "com.barisozturk.UsageClaude"
    private static let keychainAccount = "claude-session"

    init?() {
        // Önce kendi Keychain kaydımız: Claude'un şifreli çerezini her seferinde çözmeyelim.
        if let (key, org) = Self.loadCachedCredentials() {
            self.sessionKey = key
            self.orgId = org
            return
        }
        guard let (key, org) = Self.extractCredentials() else {
            return nil
        }
        Self.cacheCredentials(sessionKey: key, orgId: org)
        self.sessionKey = key
        self.orgId = org
    }

    private static func loadCachedCredentials() -> (sessionKey: String, orgId: String)? {
        migrateLegacyCacheIfNeeded()
        guard let text = readKeychainViaCLI(service: keychainService, account: keychainAccount) else { return nil }
        return decodeCredentials(Data(text.utf8))
    }

    private static func decodeCredentials(_ data: Data) -> (sessionKey: String, orgId: String)? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let key = obj["sessionKey"], let org = obj["orgId"],
              !key.isEmpty, !org.isEmpty else { return nil }
        return (key, org)
    }

    /// Eski sürüm anahtarı düz bir JSON dosyasında tutuyordu. Varsa Keychain'e taşı, dosyayı sil.
    private static func migrateLegacyCacheIfNeeded() {
        guard let data = FileManager.default.contents(atPath: legacyCachePath) else { return }
        if let (key, org) = decodeCredentials(data) {
            guard cacheCredentials(sessionKey: key, orgId: org) else { return }  // yazılamadıysa dosyayı silme
        }
        try? FileManager.default.removeItem(atPath: legacyCachePath)
    }

    @discardableResult
    private static func cacheCredentials(sessionKey: String, orgId: String) -> Bool {
        let obj: [String: String] = ["sessionKey": sessionKey, "orgId": orgId]
        guard let data = try? JSONSerialization.data(withJSONObject: obj) else { return false }
        // Değer komut satırında görünmesin diye `security -i` ile standart girdiden veriyoruz;
        // -X: değer onaltılık (hex) olarak, böylece tırnak/boşluk sorunu da olmaz.
        let hex = data.map { String(format: "%02x", $0) }.joined()
        let command = "add-generic-password -U -s \(keychainService) -a \(keychainAccount) -X \(hex)\n"
        runSecurity(arguments: ["-i"], input: command)
        // `security -i` hata olsa da 0 dönebiliyor; yazıldığını geri okuyarak doğrula.
        guard let text = readKeychainViaCLI(service: keychainService, account: keychainAccount),
              let saved = decodeCredentials(Data(text.utf8)) else { return false }
        return saved.sessionKey == sessionKey && saved.orgId == orgId
    }

    static func clearCache() {
        runSecurity(arguments: ["delete-generic-password", "-s", keychainService, "-a", keychainAccount], input: nil)
        try? FileManager.default.removeItem(atPath: legacyCachePath)
    }

    @discardableResult
    private static func runSecurity(arguments: [String], input: String?) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        let stdin = Pipe()
        process.standardInput = stdin
        do { try process.run() } catch { return -1 }
        if let input { stdin.fileHandleForWriting.write(Data(input.utf8)) }
        try? stdin.fileHandleForWriting.close()
        process.waitUntilExit()
        return process.terminationStatus
    }

    func fetchUsage() async throws -> UsageSnapshot {
        let url = URL(string: "https://claude.ai/api/organizations/\(orgId)/usage")!
        var request = URLRequest(url: url)
        request.setValue("sessionKey=\(sessionKey)", forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36", forHTTPHeaderField: "User-Agent")
        request.setValue("https://claude.ai/settings", forHTTPHeaderField: "Referer")
        request.setValue("https://claude.ai", forHTTPHeaderField: "Origin")
        request.setValue("web", forHTTPHeaderField: "anthropic-client-platform")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 || code == 403 {
                Self.clearCache() // Force fresh credential extraction next time
            }
            throw APIError.httpError(code)
        }

        // Son ham cevabı sakla: biçim bir gün yine değişirse teşhis dakikalar sürer.
        // (Kimlik bilgisi içermez; yalnız kullanım verisi.)
        try? FileManager.default.createDirectory(atPath: AppConstants.historyDirectoryPath, withIntermediateDirectories: true)
        try? data.write(to: URL(fileURLWithPath: AppConstants.lastResponsePath))

        return try UsageParser.parse(data)
    }

    // MARK: - Credential Extraction

    private static func extractCredentials() -> (sessionKey: String, orgId: String)? {
        // Use `security` CLI — always trusted, no dialog per-build
        guard let safeStorageKey = readKeychainViaCLI(service: "Claude Safe Storage", account: "Claude") else {
            return nil
        }

        let derivedKey = pbkdf2(password: safeStorageKey, salt: "saltysalt", iterations: 1003, keyLength: 16)

        let cookiePath = NSHomeDirectory() + "/Library/Application Support/Claude/Cookies"
        guard let db = try? SQLiteDB(path: cookiePath) else { return nil }

        guard let sessionKey = db.decryptCookie(name: "sessionKey", host: ".claude.ai", key: derivedKey),
              let orgRaw = db.decryptCookie(name: "lastActiveOrg", host: ".claude.ai", key: derivedKey) else {
            return nil
        }

        guard let skRange = sessionKey.range(of: "sk-ant-") else { return nil }
        let token = String(sessionKey[skRange.lowerBound...])

        let uuidPattern = try! NSRegularExpression(pattern: "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")
        guard let match = uuidPattern.firstMatch(in: orgRaw, range: NSRange(orgRaw.startIndex..., in: orgRaw)) else {
            return nil
        }
        let orgId = String(orgRaw[Range(match.range, in: orgRaw)!])

        return (token, orgId)
    }

    /// Runs `/usr/bin/security find-generic-password` as a subprocess.
    /// This binary has stable identity so its keychain authorization persists across app builds.
    private static func readKeychainViaCLI(service: String, account: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", service, "-a", account, "-w"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe() // suppress stderr
        do {
            try process.run()
            process.waitUntilExit()
        } catch { return nil }
        guard process.terminationStatus == 0 else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func pbkdf2(password: String, salt: String, iterations: Int, keyLength: Int) -> [UInt8] {
        var derivedKey = [UInt8](repeating: 0, count: keyLength)
        let passwordData = password.data(using: .utf8)!
        let saltData = salt.data(using: .utf8)!

        passwordData.withUnsafeBytes { pwBytes in
            saltData.withUnsafeBytes { saltBytes in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    pwBytes.baseAddress?.assumingMemoryBound(to: Int8.self),
                    pwBytes.count,
                    saltBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                    saltBytes.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1),
                    UInt32(iterations),
                    &derivedKey,
                    keyLength
                )
            }
        }
        return derivedKey
    }

    enum APIError: Error {
        case httpError(Int)
        case noCredentials
    }
}

// MARK: - Minimal SQLite wrapper for cookie reading

private class SQLiteDB {
    private var db: OpaquePointer?

    init(path: String) throws {
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw NSError(domain: "SQLite", code: -1)
        }
    }

    deinit {
        sqlite3_close(db)
    }

    func decryptCookie(name: String, host: String, key: [UInt8]) -> String? {
        var stmt: OpaquePointer?
        let sql = "SELECT encrypted_value FROM cookies WHERE name=? AND host_key=?"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }

        let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, name, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(stmt, 2, host, -1, SQLITE_TRANSIENT)

        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }

        let blobPtr = sqlite3_column_blob(stmt, 0)
        let blobLen = sqlite3_column_bytes(stmt, 0)
        guard let ptr = blobPtr, blobLen > 3 else { return nil }

        let encrypted = Data(bytes: ptr, count: Int(blobLen))

        // v10 prefix (3 bytes), then AES-CBC encrypted data
        guard encrypted.prefix(3) == Data("v10".utf8) else { return nil }

        let ciphertext = [UInt8](encrypted.dropFirst(3))
        let iv = [UInt8](repeating: 0x20, count: 16) // space character

        var decrypted = [UInt8](repeating: 0, count: ciphertext.count + 16)
        var decryptedLen: Int = 0

        var cryptor: CCCryptorRef?
        CCCryptorCreate(
            CCOperation(kCCDecrypt),
            CCAlgorithm(kCCAlgorithmAES),
            CCOptions(0), // no padding option - we handle PKCS7 manually
            key, key.count,
            iv,
            &cryptor
        )

        var updateLen: Int = 0
        CCCryptorUpdate(cryptor, ciphertext, ciphertext.count, &decrypted, decrypted.count, &updateLen)
        decryptedLen += updateLen

        var finalLen: Int = 0
        decrypted.withUnsafeMutableBufferPointer { buf in
            CCCryptorFinal(cryptor, buf.baseAddress! + decryptedLen, buf.count - decryptedLen, &finalLen)
        }
        decryptedLen += finalLen

        CCCryptorRelease(cryptor)

        // Remove PKCS7 padding
        if decryptedLen > 0 {
            let padLen = Int(decrypted[decryptedLen - 1])
            if padLen >= 1 && padLen <= 16 && decryptedLen >= padLen {
                decryptedLen -= padLen
            }
        }

        return String(bytes: decrypted.prefix(decryptedLen), encoding: .utf8)
            ?? String(bytes: decrypted.prefix(decryptedLen), encoding: .isoLatin1)
    }
}

// CommonCrypto bridge
import CommonCrypto

import Foundation

struct JerkgramTdataAccount {
    let index: Int
    let userId: Int64
    let datacenterId: Int32
    let authKey: Data
    let additionalKeys: [Int32: Data]
    let dataName: String

    var keyId: Int64 {
        return JerkgramTdataCrypto.keyId(for: self.authKey)
    }
}

enum JerkgramTdataError: Error, Equatable {
    case notTdata
    case corruptedFile(String)
    case noKeyFile
    case passcodeProtected
    case unsupportedPasscodeWrap
    case noAccounts
    case missingAuthorization

    var jerkgramDescription: String {
        switch self {
        case .notTdata:
            return "TDF$"
        case let .corruptedFile(name):
            return name
        case .noKeyFile:
            return "key_datas"
        case .passcodeProtected, .unsupportedPasscodeWrap:
            return "passcode"
        case .noAccounts:
            return "accounts"
        case .missingAuthorization:
            return "authorization"
        }
    }
}

/// Reads the account list from a Telegram Desktop `tdata` directory.
/// See `docs/jerkgram-tdata-format.md` for the format description.
enum JerkgramTdataReader {
    static func readAccounts(directory: URL) throws -> [JerkgramTdataAccount] {
        let keyFileURL = try self.locateKeyFile(directory: directory)
        let keyFilePayload = try self.containerPayload(keyFileURL)
        var keyReader = JerkgramTdataByteReader(keyFilePayload)

        let salt = try keyReader.readQByteArray() ?? Data()
        let keyEncrypted = try keyReader.readQByteArray() ?? Data()
        let infoEncrypted = try keyReader.readQByteArray() ?? Data()
        var trailer = Data()
        if keyReader.remaining > 0 {
            trailer = try keyReader.readQByteArray() ?? Data()
        }
        guard salt.count >= 8 else {
            throw JerkgramTdataError.corruptedFile("key_datas")
        }

        let localKey = try self.unwrapLocalKey(salt: salt, keyEncrypted: keyEncrypted, trailer: trailer)

        var infoReader = JerkgramTdataByteReader(try self.decryptLocalOrThrow(infoEncrypted, key: localKey, file: "key_datas"))
        let count = Int(try infoReader.readInt32BE())
        guard count > 0, count <= 6 else {
            throw JerkgramTdataError.noAccounts
        }
        var indices: [Int] = []
        for _ in 0 ..< count {
            indices.append(Int(try infoReader.readInt32BE()))
        }

        var accounts: [JerkgramTdataAccount] = []
        for index in indices {
            let dataName = index == 0 ? "data" : "data#\(index + 1)"
            guard let accountURL = self.accountFileURL(directory: directory, dataName: dataName) else {
                continue
            }
            let payload = try self.containerPayload(accountURL)
            var reader = JerkgramTdataByteReader(payload)
            guard let blob = try reader.readQByteArray() else {
                continue
            }
            let plaintext = try self.decryptLocalOrThrow(blob, key: localKey, file: accountURL.lastPathComponent)
            if let account = self.parseAuthorization(plaintext, index: index, dataName: dataName) {
                accounts.append(account)
            }
        }
        guard !accounts.isEmpty else {
            throw JerkgramTdataError.missingAuthorization
        }
        return accounts
    }

    // MARK: - Files

    private static func locateKeyFile(directory: URL) throws -> URL {
        let manager = FileManager.default
        let standard = directory.appendingPathComponent("key_datas")
        if manager.fileExists(atPath: standard.path) {
            return standard
        }
        let contents = (try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        var candidates: [(url: URL, date: Date)] = []
        for url in contents {
            let name = url.lastPathComponent
            guard name.hasPrefix("key_"), name.count > 5 else {
                continue
            }
            let last = name.last
            guard last == "s" || last == "0" || last == "1" else {
                continue
            }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
            candidates.append((url, date))
        }
        guard let best = candidates.sorted(by: { $0.date > $1.date }).first else {
            throw JerkgramTdataError.noKeyFile
        }
        return best.url
    }

    private static func accountFileURL(directory: URL, dataName: String) -> URL? {
        let hash = JerkgramTdataCrypto.md5(Data(dataName.utf8))
        let part = self.filePart(hash)
        let manager = FileManager.default
        for postfix in ["s", "0", "1"] {
            let url = directory.appendingPathComponent(part + postfix)
            if manager.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    private static func filePart(_ data: Data) -> String {
        let digits = Array("0123456789ABCDEF".utf8)
        var result = [UInt8]()
        for byte in data.prefix(8) {
            result.append(digits[Int(byte & 0x0F)])
            result.append(digits[Int(byte >> 4)])
        }
        return String(bytes: result, encoding: .utf8) ?? ""
    }

    // MARK: - Container

    private static func containerPayload(_ url: URL) throws -> Data {
        let raw = try Data(contentsOf: url, options: .mappedIfSafe)
        guard raw.count >= 8 + 16 else {
            throw JerkgramTdataError.notTdata
        }
        guard raw.prefix(4) == Data("TDF$".utf8) else {
            throw JerkgramTdataError.notTdata
        }
        let versionBytes = [UInt8](raw.subdata(in: 4 ..< 8))
        let version = Int32(bitPattern: UInt32(versionBytes[0]) | (UInt32(versionBytes[1]) << 8) | (UInt32(versionBytes[2]) << 16) | (UInt32(versionBytes[3]) << 24))
        let payload = raw.subdata(in: 8 ..< (raw.count - 16))
        var check = payload
        check.append(self.littleEndian(Int32(payload.count)))
        check.append(self.littleEndian(version))
        check.append(Data("TDF$".utf8))
        guard JerkgramTdataCrypto.md5(check) == raw.suffix(16) else {
            throw JerkgramTdataError.corruptedFile(url.lastPathComponent)
        }
        return payload
    }

    private static func littleEndian(_ value: Int32) -> Data {
        let bits = UInt32(bitPattern: value)
        return Data([
            UInt8(bits & 0xFF),
            UInt8((bits >> 8) & 0xFF),
            UInt8((bits >> 16) & 0xFF),
            UInt8((bits >> 24) & 0xFF)
        ])
    }

    // MARK: - Local key

    private struct PasscodeWrap {
        let kind: UInt32
        let salt: Data
        let keyEncrypted: Data
    }

    private static func unwrapLocalKey(salt: Data, keyEncrypted: Data, trailer: Data) throws -> Data {
        var candidates: [Data] = []
        var protectedRecords: [Data] = []

        if !keyEncrypted.isEmpty {
            if let key = self.strongKey(salt: salt, passcode: Data(), iterations: 1) {
                candidates.append(key)
            }
            if let key = JerkgramTdataCrypto.pbkdf2SHA1(password: Data(), salt: salt, iterations: 4, keyLength: 256) {
                candidates.append(key)
            }
            protectedRecords.append(keyEncrypted)
        }

        let wraps = self.parseTrailer(trailer)
        for wrap in wraps where wrap.kind == 0 {
            if let key = self.strongKey(salt: wrap.salt, passcode: Data(), iterations: 1) {
                candidates.append(key)
            }
            protectedRecords.append(wrap.keyEncrypted)
        }

        for key in candidates {
            for record in protectedRecords {
                if let localKey = JerkgramTdataCrypto.decryptLocal(record: record, key: key), localKey.count == 256 {
                    return localKey
                }
            }
        }
        if wraps.contains(where: { $0.kind == 1 || $0.kind == 2 }) {
            throw JerkgramTdataError.unsupportedPasscodeWrap
        }
        throw JerkgramTdataError.passcodeProtected
    }

    private static func strongKey(salt: Data, passcode: Data, iterations: Int) -> Data? {
        let seed = JerkgramTdataCrypto.sha512(salt + passcode + salt)
        return JerkgramTdataCrypto.pbkdf2SHA512(password: seed, salt: salt, iterations: iterations, keyLength: 256)
    }

    private static func parseTrailer(_ trailer: Data) -> [PasscodeWrap] {
        guard trailer.count > 4 else {
            return []
        }
        var reader = JerkgramTdataByteReader(trailer)
        guard let magic = try? reader.readUInt32BE(), magic == 0x4B443200 else {
            return []
        }
        guard let _ = try? reader.readUInt32BE() else {
            return []
        }
        guard let committed = try? reader.readUInt32BE() else {
            return []
        }
        guard let wrapCount = try? reader.readUInt32BE(), wrapCount <= 2 else {
            return []
        }
        var wraps: [PasscodeWrap] = []
        for _ in 0 ..< Int(wrapCount) {
            guard let kind = try? reader.readUInt32BE(), let generation = try? reader.readUInt32BE() else {
                break
            }
            guard let _ = try? reader.readUInt32BE(), let _ = try? reader.readUInt32BE(), let _ = try? reader.readUInt32BE() else {
                break
            }
            guard let salt = try? reader.readQByteArray(), let keyEncrypted = try? reader.readQByteArray() else {
                break
            }
            if generation == committed {
                wraps.append(PasscodeWrap(kind: kind, salt: salt, keyEncrypted: keyEncrypted))
            }
        }
        return wraps
    }

    // MARK: - Authorization

    private static func decryptLocalOrThrow(_ record: Data, key: Data, file: String) throws -> Data {
        guard let plaintext = JerkgramTdataCrypto.decryptLocal(record: record, key: key) else {
            throw JerkgramTdataError.corruptedFile(file)
        }
        return plaintext
    }

    private static func parseAuthorization(_ plaintext: Data, index: Int, dataName: String) -> JerkgramTdataAccount? {
        var reader = JerkgramTdataByteReader(plaintext)
        var legacyUserId: Int64?
        var legacyDatacenterId: Int32?
        var legacyKeys: [Int32: Data] = [:]

        while reader.remaining >= 4 {
            guard let blockId = try? reader.readUInt32BE() else {
                break
            }
            switch blockId {
            case 0x4B: // dbiMtpAuthorization
                guard let blob = try? reader.readQByteArray() else {
                    return nil
                }
                if let account = self.parseMtpAuthorization(blob, index: index, dataName: dataName) {
                    return account
                }
            case 0x00: // dbiKey
                guard let datacenterId = try? reader.readInt32BE(), let key = try? reader.readBytes(256) else {
                    return nil
                }
                legacyKeys[datacenterId] = key
            case 0x01: // dbiUser
                guard let userId = try? reader.readInt32BE(), let datacenterId = try? reader.readUInt32BE() else {
                    return nil
                }
                legacyUserId = Int64(userId)
                legacyDatacenterId = Int32(bitPattern: datacenterId)
            default:
                break
            }
        }

        if let userId = legacyUserId, let datacenterId = legacyDatacenterId, let key = legacyKeys[datacenterId] {
            var additional: [Int32: Data] = [:]
            for (dc, value) in legacyKeys where dc != datacenterId {
                additional[dc] = value
            }
            return JerkgramTdataAccount(index: index, userId: userId, datacenterId: datacenterId, authKey: key, additionalKeys: additional, dataName: dataName)
        }
        return nil
    }

    private static func parseMtpAuthorization(_ data: Data, index: Int, dataName: String) -> JerkgramTdataAccount? {
        var reader = JerkgramTdataByteReader(data)
        guard let low = try? reader.readUInt32BE(), let high = try? reader.readUInt32BE() else {
            return nil
        }
        let userId: Int64
        let mainDatacenterId: Int32
        if low == 0xFFFF_FFFF, high == 0xFFFF_FFFF {
            guard let wideUserId = try? reader.readUInt64BE(), let datacenterId = try? reader.readInt32BE() else {
                return nil
            }
            userId = Int64(bitPattern: wideUserId)
            mainDatacenterId = datacenterId
        } else {
            userId = Int64(low)
            mainDatacenterId = Int32(bitPattern: high)
        }
        guard let keysCount = try? reader.readInt32BE(), keysCount >= 0, keysCount <= 16 else {
            return nil
        }
        var keys: [Int32: Data] = [:]
        for _ in 0 ..< Int(keysCount) {
            guard let datacenterId = try? reader.readInt32BE(), let key = try? reader.readBytes(256) else {
                return nil
            }
            keys[datacenterId] = key
        }
        if let destroyCount = try? reader.readInt32BE(), destroyCount >= 0, destroyCount <= 16 {
            for _ in 0 ..< Int(destroyCount) {
                guard let _ = try? reader.readInt32BE(), let _ = try? reader.readBytes(256) else {
                    return nil
                }
            }
        }
        guard let mainKey = keys[mainDatacenterId] else {
            return nil
        }
        var additional: [Int32: Data] = [:]
        for (dc, value) in keys where dc != mainDatacenterId {
            additional[dc] = value
        }
        return JerkgramTdataAccount(index: index, userId: userId, datacenterId: mainDatacenterId, authKey: mainKey, additionalKeys: additional, dataName: dataName)
    }
}

/// Big-endian QDataStream reader (the `tdata` writer uses the Qt 5.1 default byte order).
private struct JerkgramTdataByteReader {
    private let data: [UInt8]
    private(set) var offset: Int = 0

    init(_ data: Data) {
        self.data = [UInt8](data)
    }

    var remaining: Int {
        return self.data.count - self.offset
    }

    mutating func readBytes(_ count: Int) throws -> Data {
        guard count >= 0, self.offset + count <= self.data.count else {
            throw JerkgramTdataError.corruptedFile("stream")
        }
        let result = Data(self.data[self.offset ..< (self.offset + count)])
        self.offset += count
        return result
    }

    mutating func readUInt32BE() throws -> UInt32 {
        let bytes = try self.readBytes(4)
        var value: UInt32 = 0
        for byte in bytes {
            value = (value << 8) | UInt32(byte)
        }
        return value
    }

    mutating func readInt32BE() throws -> Int32 {
        return Int32(bitPattern: try self.readUInt32BE())
    }

    mutating func readUInt64BE() throws -> UInt64 {
        let high = try self.readUInt32BE()
        let low = try self.readUInt32BE()
        return (UInt64(high) << 32) | UInt64(low)
    }

    mutating func readQByteArray() throws -> Data? {
        let length = try self.readUInt32BE()
        if length == 0xFFFF_FFFF {
            return nil
        }
        guard length < 0x7FFF_FFFF else {
            throw JerkgramTdataError.corruptedFile("stream")
        }
        return try self.readBytes(Int(length))
    }
}

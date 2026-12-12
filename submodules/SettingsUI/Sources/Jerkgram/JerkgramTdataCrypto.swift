import Foundation
import CryptoKit
import CommonCrypto

/// Crypto primitives needed to read a Telegram Desktop `tdata` directory.
///
/// The on-disk format is documented in `docs/jerkgram-tdata-format.md`:
/// AES-256-IGE records whose key/IV are derived with the MTProto
/// "oldmtp" 4xSHA1 expansion, and local keys derived with PBKDF2.
enum JerkgramTdataCrypto {
    static func md5(_ data: Data) -> Data {
        return Data(Insecure.MD5.hash(data: data))
    }

    static func sha1(_ data: Data) -> Data {
        return Data(Insecure.SHA1.hash(data: data))
    }

    static func sha512(_ data: Data) -> Data {
        return Data(SHA512.hash(data: data))
    }

    static func pbkdf2SHA512(password: Data, salt: Data, iterations: Int, keyLength: Int) -> Data? {
        return pbkdf2(password: password, salt: salt, iterations: iterations, keyLength: keyLength, prf: CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512))
    }

    static func pbkdf2SHA1(password: Data, salt: Data, iterations: Int, keyLength: Int) -> Data? {
        return pbkdf2(password: password, salt: salt, iterations: iterations, keyLength: keyLength, prf: CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1))
    }

    private static func pbkdf2(password: Data, salt: Data, iterations: Int, keyLength: Int, prf: CCPseudoRandomAlgorithm) -> Data? {
        guard iterations > 0, keyLength > 0 else {
            return nil
        }
        // CCKeyDerivationPBKDF does not accept a null password pointer, which is
        // what an empty Data would give us for passcode-less tdata.
        let passwordBytes = password.isEmpty ? Data([0]) : password
        var derived = Data(count: keyLength)
        let status = derived.withUnsafeMutableBytes { derivedBytes -> Int32 in
            guard let derivedPointer = derivedBytes.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                return Int32(kCCParamError)
            }
            return passwordBytes.withUnsafeBytes { passwordRaw -> Int32 in
                guard let passwordPointer = passwordRaw.baseAddress?.assumingMemoryBound(to: Int8.self) else {
                    return Int32(kCCParamError)
                }
                return salt.withUnsafeBytes { saltRaw -> Int32 in
                    guard let saltPointer = saltRaw.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                        return Int32(kCCParamError)
                    }
                    return CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordPointer, password.count,
                        saltPointer, salt.count,
                        prf, UInt32(iterations),
                        derivedPointer, keyLength
                    )
                }
            }
        }
        guard status == Int32(kCCSuccess) else {
            return nil
        }
        return derived
    }

    static func aesECBBlock(_ block: Data, key: Data, encrypt: Bool) -> Data? {
        guard block.count == 16, key.count == 32 else {
            return nil
        }
        var output = Data(count: block.count)
        var moved = 0
        let status = output.withUnsafeMutableBytes { outputRaw -> CCCryptorStatus in
            guard let outputPointer = outputRaw.baseAddress else {
                return CCCryptorStatus(kCCParamError)
            }
            return block.withUnsafeBytes { blockRaw -> CCCryptorStatus in
                guard let inputPointer = blockRaw.baseAddress else {
                    return CCCryptorStatus(kCCParamError)
                }
                return key.withUnsafeBytes { keyRaw -> CCCryptorStatus in
                    guard let keyPointer = keyRaw.baseAddress else {
                        return CCCryptorStatus(kCCParamError)
                    }
                    return CCCrypt(
                        CCOperation(encrypt ? kCCEncrypt : kCCDecrypt),
                        CCAlgorithm(kCCAlgorithmAES),
                        CCOptions(kCCOptionECBMode),
                        keyPointer, key.count,
                        nil,
                        inputPointer, block.count,
                        outputPointer, block.count,
                        &moved
                    )
                }
            }
        }
        guard status == CCCryptorStatus(kCCSuccess) else {
            return nil
        }
        return output
    }

    static func igeDecrypt(_ data: Data, key: Data, iv: Data) -> Data? {
        guard data.count % 16 == 0, key.count == 32, iv.count == 32 else {
            return nil
        }
        let cipher = [UInt8](data)
        let ivBytes = [UInt8](iv)
        var previousCipher: [UInt8] = Array(ivBytes[0 ..< 16])
        var previousPlain: [UInt8] = Array(ivBytes[16 ..< 32])
        var output = [UInt8]()
        output.reserveCapacity(cipher.count)

        var offset = 0
        while offset < cipher.count {
            var block = [UInt8](repeating: 0, count: 16)
            for index in 0 ..< 16 {
                block[index] = cipher[offset + index] ^ previousPlain[index]
            }
            guard let decrypted = aesECBBlock(Data(block), key: key, encrypt: false) else {
                return nil
            }
            let decryptedBytes = [UInt8](decrypted)
            var plain = [UInt8](repeating: 0, count: 16)
            for index in 0 ..< 16 {
                plain[index] = decryptedBytes[index] ^ previousCipher[index]
            }
            output.append(contentsOf: plain)
            previousCipher = Array(cipher[offset ..< offset + 16])
            previousPlain = plain
            offset += 16
        }
        return Data(output)
    }

    /// MTProto `AuthKey::prepareAES_oldmtp` with `send = false` (x = 8).
    static func prepareAESOldMTP(key: Data, msgKey: Data) -> (key: Data, iv: Data)? {
        guard key.count >= 136, msgKey.count == 16 else {
            return nil
        }
        let keyBytes = [UInt8](key)
        let a = sha1(msgKey + Data(keyBytes[8 ..< 40]))
        let b = sha1(Data(keyBytes[40 ..< 56]) + msgKey + Data(keyBytes[56 ..< 72]))
        let c = sha1(Data(keyBytes[72 ..< 104]) + msgKey)
        let d = sha1(msgKey + Data(keyBytes[104 ..< 136]))

        let aBytes = [UInt8](a)
        let bBytes = [UInt8](b)
        let cBytes = [UInt8](c)
        let dBytes = [UInt8](d)
        guard aBytes.count == 20, bBytes.count == 20, cBytes.count == 20, dBytes.count == 20 else {
            return nil
        }
        let aesKey = Data(Array(aBytes[0 ..< 8]) + Array(bBytes[8 ..< 20]) + Array(cBytes[4 ..< 16]))
        let aesIV = Data(Array(aBytes[8 ..< 20]) + Array(bBytes[0 ..< 8]) + Array(cBytes[16 ..< 20]) + Array(dBytes[0 ..< 8]))
        return (aesKey, aesIV)
    }

    /// Decrypts one `Storage::details::DecryptLocal` record:
    /// `msgKey[16] || AES-IGE(le32(length) || payload || randomPadding)`.
    static func decryptLocal(record: Data, key: Data) -> Data? {
        guard record.count > 16, (record.count - 16) % 16 == 0 else {
            return nil
        }
        let msgKey = record.subdata(in: 0 ..< 16)
        let ciphertext = record.subdata(in: 16 ..< record.count)
        guard let prepared = prepareAESOldMTP(key: key, msgKey: msgKey), let plaintext = igeDecrypt(ciphertext, key: prepared.key, iv: prepared.iv) else {
            return nil
        }
        guard sha1(plaintext).prefix(16) == msgKey else {
            return nil
        }
        let lengthBytes = [UInt8](plaintext.prefix(4))
        guard lengthBytes.count == 4 else {
            return nil
        }
        let length = Int(lengthBytes[0]) | (Int(lengthBytes[1]) << 8) | (Int(lengthBytes[2]) << 16) | (Int(lengthBytes[3]) << 24)
        guard length >= 4, length <= plaintext.count else {
            return nil
        }
        return plaintext.subdata(in: 4 ..< length)
    }

    /// MTProto `auth_key_id`: bytes 12..<20 of SHA1(key) read as a little-endian value.
    static func keyId(for key: Data) -> Int64 {
        let hash = [UInt8](sha1(key))
        guard hash.count >= 20 else {
            return 0
        }
        var value: UInt64 = 0
        for index in 0 ..< 8 {
            value |= UInt64(hash[12 + index]) << (UInt64(index) * 8)
        }
        return Int64(bitPattern: value)
    }
}

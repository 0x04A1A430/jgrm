# Telegram Desktop `tdata` — on-disk format, reimplementation spec

Target: read a Telegram Desktop `tdata` directory with Swift + CommonCrypto/CryptoKit only.
Every statement below is marked **[V]** (verified from tdesktop C++ source and/or from a real
`tdata` fixture decrypted during this investigation) or **[I]** (inferred / not verified).

Reference implementation used for the worked example: the official client source
(`telegramdesktop/tdesktop`, tags `v7.5.3` and `dev`, Dec 2026), cross-checked against the
maintained Python converter `thedemons/opentele` and one of its committed `tdata` fixtures.

---

## 0. TL;DR — the 12 constants that matter

| # | Fact | Value |
|---|------|-------|
| 1 | Container magic | `54 44 46 24` = `"TDF$"` |
| 2 | Container header | `magic[4]` + `int32 LE appVersion` |
| 3 | Container trailer | `MD5(fileData ‖ int32LE(len) ‖ int32LE(version) ‖ magic)[16]` |
| 4 | Cipher | AES-256-**IGE**, 32-byte key, 32-byte IV, no padding inside IGE |
| 5 | Encrypted record | `msgKey[16] ‖ AES-IGE(plaintext)` where `msgKey = SHA1(plaintext)[0..16)` |
| 6 | IGE subkey derivation | MTProto "oldmtp" 4×SHA1 expansion with `x = 8` (send=false) |
| 7 | Open/passcode KDF (v3.0+) | `PBKDF2-HMAC-SHA512(SHA512(salt‖pass‖salt), salt, iter, 256B)`, iter = **1** if no passcode else **100000** |
| 8 | Legacy KDF (pre-2021; still used for `settingss`) | `PBKDF2-HMAC-SHA1(pass, salt, iter, 256B)`, iter = **4** if empty else **4000** |
| 9 | Salt size | 32 bytes |
| 10 | Key file | `tdata/key_<dataName>` + postfix → `key_datas` for the default data dir |
| 11 | Account folder | `ToFilePart(MD5(dataName)[0..8] as LE u64)` → `D877F783D5D3EF8C` for `"data"` |
| 12 | Auth key record | `qint32 dcId` + raw 256 bytes, and the main DC id is stored next to the user id |

---

## 1. Directory layout

`dataName` is the client's data-directory name; the stock value is `"data"`
(`config.h`: `static const QString res(u"data"_q); return res;`). Additional accounts get
`"data#2"`, `"data#3"`, … (`Main::Account::ComposeDataString`: `result += '#' + QString::number(index + 1)`). **[V]**

Stock single-account `tdata/` (account 0, `dataName = "data"`):

```
tdata/
├── key_datas                     ← accounts container (base name "key_data" + 's')
├── key_data0 / key_data1         ← only if a write was interrupted (fallback copies)
├── settingss                     ← global client settings (base "settings" + 's')
├── settings0 / settings1         ← same fallback rule
├── prefix                        ← updater prefix, plain text, not encrypted
├── D877F783D5D3EF8Cs             ← MTProto authorization for account 0 (base = account HEX, + 's')
├── D877F783D5D3EF8C/             ← account 0 storage directory
│   ├── maps                      ← account map (base "map" + 's'); map0/map1 fallback
│   ├── configs                   ← cached MTP config (base "config" + 's')
│   ├── CA214E1F71572B91s         ← per-account settings, file name = random FileKey from map
│   └── … (drafts, stickers, locations, …) all named by random FileKey from map
├── user_data/                    ← account 0 database: "user_" + dataName
├── user_data#2/                  ← account 1 database ("user_data#2")
├── working/, dumps/, tdld/, shortcuts-default.json, update-manifest   ← caches/misc
```

Facts behind the names **[V]**:

```cpp
// storage/storage_account.cpp
QString BaseGlobalPath() { return cWorkingDir() + u"tdata/"_q; }
return BaseGlobalPath() + "user_" + dataName + '/';            // ComputeDatabasePath
_basePath = BaseGlobalPath() + ToFilePart(_dataNameKey) + QChar('/');   // account dir

// storage/storage_domain.cpp
QString ComputeKeyName(const QString &dataName) { return "key_" + dataName; }
```

All fixed-name files are written through `Storage::details::FileWriteDescriptor`, which
appends a **postfix**: `'s'` (new/committed file), `'0'`/`'1'` (legacy two-slot scheme).
That is why the file is literally `key_datas` / `settingss` / `maps` — the base name is
`key_data` / `settings` / `map`. **[V]**

Reader postfix resolution (`ReadFile`) **[V]**:
1. if `<base>s` exists → use it;
2. else use `<base>0` and `<base>1`, picking the newer `lastModified()` (if only one exists, use it).

Reading a file is harmless: after a successful read the stale slot is deleted by the client,
so a converter must only *read*.

`dataName` is also the input to the account-folder hash. `ToFilePart` prints the low nibble
first, so the folder string is the byte-reversed hex of `MD5(dataName)[0..8]`:

```cpp
FileKey ComputeDataNameKey(const QString &dataName) {          // storage_account.cpp
    FileKey dataNameHash[2] = { 0 };
    hashMd5(dataNameUtf8.constData(), dataNameUtf8.size(), dataNameHash);
    return dataNameHash[0];   // first 8 bytes of MD5, host (=little-endian) order
}
QString ToFilePart(FileKey val) {                              // storage_file_utilities.cpp
    for (int32 i = 0; i < 0x10; ++i) { uchar v = (val & 0x0F); /* '0'-'9','A'-'F' */ val >>= 4; }
}
```

`MD5("data") = 8D777F385D3DFEC8815D20F7496026DC` → `D877F783D5D3EF8C`. **[V]**

For a user-chosen data directory (`-workdir`, portable builds) the name differs and
`key_datas` becomes `key_<dataName>s`; the fixture used `key_opentele#thedemons!s`. **[V]**

---

## 2. Container file format (`TDF$`)

All `tdata` files share one container. Layout **[V]**:

```
offset  size  content
0       4     magic  "TDF$"
4       4     int32 LE  appVersion   (e.g. 3004000 = 3.4.0)
8       N     payload = one or more QDataStream-serialized QByteArray blobs
8+N     16    MD5(payload ‖ int32LE(N) ‖ int32LE(appVersion) ‖ "TDF$")
```

Writer (`FileWriteDescriptor::writeData` / `finish`, `storage_file_utilities.cpp`):

```cpp
_stream << data;                     // QByteArray: quint32 BE length + bytes
quint32 len = data.isNull() ? 0xffffffff : data.size();   // fed to md5 byte-swapped (BE on disk)
_md5.feed(&len, 4); _md5.feed(data);  _fullSize += 4 + data.size();
_md5.feed(&_fullSize, 4); _md5.feed(&version, 4); _md5.feed(TdfMagic, 4);
```

So the MD5 covers the payload bytes exactly as written, then the total payload length, the
version and the magic — all little-endian `int32` (host order, LE machines). **[V]**

Reader validation (`ReadFile`) **[V]**: magic must match, `version <= own version`, then
recompute the MD5 and compare the last 16 bytes. A null `QByteArray` is written as length
`0xFFFFFFFF` and must be read back as "absent" (this is how `maps` stores its two unused
legacy blobs).

### 2.1 QDataStream primitives (important — everything is big-endian!)

The client sets `setVersion(QDataStream::Qt_5_1)` and uses the default (big-endian) byte order. **[V]**

| Type | Encoding |
|------|----------|
| `qint32`, `quint32`, `quint64`, `qint64` | big-endian, fixed width |
| `QByteArray` | `quint32 BE` length, then raw bytes (`0xFFFFFFFF` = null) |
| `QString` | `quint32 BE` byte length, then UTF-16**BE** (`0xFFFFFFFF` = null) |
| `QByteArray` inside the MD5 | the same 4-byte **BE** length as written |
| **encrypted payload length** | `uint32` **little-endian** (written with a raw pointer cast) |

That last row is the classic trap: the 4-byte length that prefixes an *encrypted* plaintext is
little-endian, while every length written by `QDataStream` is big-endian. **[V]**

> **Debunking a common claim.** Several write-ups describe a "WriteMap / mtp-serialized"
> format with 4/8/16/32/64/128/256-byte length chunks. There is **no such encoding anywhere**
> in tdesktop's storage code (`grep -r "0xFE\|254\|253"` over `storage/`, `mtproto/` finds
> nothing relevant). `map`, `key_data`, `settings`, `config`, drafts and the MTProto
> authorization are all plain `QDataStream` streams as described above. Treat that claim as
> false.

### 2.2 Swift

```swift
struct TDataFile { let version: Int32; let payload: Data }

func readTDataFile(_ url: URL) throws -> TDataFile {
    let raw = try Data(contentsOf: url)
    guard raw.count >= 8 + 16, raw[0..<4] == Data("TDF$".utf8) else { throw Err.magic }
    let version = raw.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: Int32.self) }
    let payload = raw.subdata(in: 8..<(raw.count - 16))
    var md5Input = payload
    var n = Int32(payload.count).littleEndian
    var v = version.littleEndian
    withUnsafeBytes(of: &n) { md5Input.append(contentsOf: $0) }
    withUnsafeBytes(of: &v) { md5Input.append(contentsOf: $0) }
    md5Input.append(contentsOf: Data("TDF$".utf8))
    guard Insecure.MD5.hash(data: md5Input).withUnsafeBytes({ Data($0) })
            == raw.suffix(16) else { throw Err.md5 }
    return TDataFile(version: version, payload: payload)
}
```

---

## 3. Encryption layer — AES-256-IGE with MTProto key expansion

Each encrypted value in the payload is a self-contained record **[V]**:

```
record = msgKey[16] ‖ ciphertext[n*16]
ciphertext = AES_256_IGE(plaintext_padded, key=K, iv=V)
plaintext_padded = int32LE(plainLen) ‖ payload ‖ randomPadding   (padded up to 16-byte multiple)
msgKey = SHA1(plaintext_padded)[0..16]
```

`payload` occupies `plainLen - 4` bytes — the stored length **includes itself**. **[V]**

### 3.1 Writer (`PrepareEncrypted`) **[V]**

```cpp
uint32 size = toEncrypt.size(), fullSize = size;          // toEncrypt = 4-byte len + payload
if (fullSize & 0x0F) { pad with random; }
*(uint32*)toEncrypt.data() = size;                        // LE length of the unpadded buffer
hashSha1(toEncrypt, encrypted.data());                    // first 16 bytes of the record
aesEncryptLocal(toEncrypt, encrypted.data() + 16, fullSize, key, encrypted.data());
```

### 3.2 Reader (`DecryptLocal`) **[V]**

```cpp
uint32 fullLen = encrypted.size() - 16;        // ciphertext length, multiple of 16
aesDecryptLocal(encrypted + 16, decrypted, fullLen, key, encrypted /*msgKey*/);
if (SHA1(decrypted)[0..16] != msgKey) -> wrong key;
uint32 dataLen = *(const uint32*)decrypted;    // LE, includes the 4 bytes
if (dataLen > decrypted.size() || dataLen < 4) -> reject;
payload = decrypted[4 ..< dataLen];            // viewer starts reading at offset 4
```

### 3.3 IGE subkeys (`AuthKey::prepareAES_oldmtp`, send = **false**) **[V]**

`key` here is the 256-byte *local key* (or any 256-byte key), `msgKey` is the record's first 16 bytes,
`x = 8` because `send == false`:

```cpp
a = SHA1(msgKey ‖ key[x ..< x+32]);
b = SHA1(key[x+32 ..< x+48] ‖ msgKey ‖ key[x+48 ..< x+64]);
c = SHA1(key[x+64 ..< x+96] ‖ msgKey);
d = SHA1(msgKey ‖ key[x+96 ..< x+128]);

aesKey = a[0..<8]  ‖ b[8..<20] ‖ c[4..<16]      // 32 bytes
aesIV  = a[8..<20] ‖ b[0..<8]  ‖ c[16..<20] ‖ d[0..<8]   // 32 bytes
```

Only 128 bytes of the 256-byte key are ever touched. **[V]**

### 3.4 IGE definition

Standard IGE, `(c₋₁, p₋₁) = (IV[0..<16], IV[16..<32])`:

```
encrypt: c_i = E(p_i ⊕ c_{i-1}) ⊕ p_{i-1}
decrypt: p_i = D(c_i ⊕ p_{i-1}) ⊕ c_{i-1}
```

The on-disk convention was verified by decrypting a real client/fixture file with exactly this
formula, and tdesktop's serializer is `aesIgeEncryptRaw` / `AES_ige_encrypt` + the CBC trick in
`EncryptIgeBlocks` (`mtproto_auth_key.cpp`), with decryption implemented block-serially as
`p_i = D(c_i ⊕ p_{i-1}) ⊕ c_{i-1}`. **[V]**

CommonCrypto has no IGE mode; use single-block AES-ECB (`CCCrypt(kCCModeECB, no padding)`) and XOR:

```swift
func igeDecrypt(_ data: Data, key: Data, iv: Data) -> Data {
    var out = Data(capacity: data.count)
    var cPrev = iv[0..<16], pPrev = iv[16..<32]
    for i in stride(from: 0, to: data.count, by: 16) {
        let c = data[i..<i+16]
        let x = xor(c, pPrev)
        let p = aesECBDecryptBlock(x, key)      // E/D^-1, no padding
        let block = xor(p, cPrev)
        out.append(block); cPrev = c; pPrev = block
    }
    return out
}
```
(`igeEncrypt` is the mirror image with `E()`.)

Cost note: PBKDF2-SHA512 with 100000 iterations and a 256-byte output is ~800k SHA-512
compressions — run it off the main actor (a few hundred ms on an iPhone).

---

## 4. Key derivation — four schemes, in detection order

`salt` is always the first blob of `key_datas` (32 bytes). `pass` is the user passcode encoded
as **UTF-8** (`passcode.toUtf8()` in `passcode_box.cpp`) or empty when the app has no passcode. **[V]**

```
A) CURRENT (tdesktop ≥ v3.0, incl. v7.5.x), no passcode
   seed = SHA512(salt ‖ pass ‖ salt)                       // 64 bytes, pass empty
   key  = PBKDF2-HMAC-SHA512(password: seed, salt: salt, iterations: 1, dkLen: 32*8)

B) CURRENT, with passcode
   same, iterations: 100000                                // kStrongIterationsCount

C) LEGACY (pre-2021 clients; STILL used by tdata/settingss today), no passcode
   key = PBKDF2-HMAC-SHA1(password: pass, salt: salt, iterations: 4, dkLen: 256)

D) LEGACY, with passcode
   same, iterations: 4000                                  // LocalEncryptIterCount
```

Source of A/B **[V]** (`storage/details/storage_file_utilities.cpp`):

```cpp
constexpr auto kStrongIterationsCount = 100'000;
const auto hash = openssl::Sha512(salt, passcode, salt);
const auto iterationsCount = passcode.isEmpty() ? 1 : kStrongIterationsCount;
PKCS5_PBKDF2_HMAC(hash.data(), hash.size(), salt, salt.size(),
                  iterationsCount, EVP_sha512(), key.size(), key.data());   // key.size() == 256
```

Source of C/D **[V]** (`config.h` + `CreateLegacyLocalKey`, which uses `PKCS5_PBKDF2_HMAC_SHA1`
with `LocalEncryptNoPwdIterCount = 4` / `LocalEncryptIterCount = 4000`, `LocalEncryptSaltSize = 32`).

### 4.1 Passcode wraps of tdesktop v7.4+ (Argon2id / scrypt) **[V]**

v7.4/v7.5 added a trailer to `key_datas`; when a passcode is set, a *wrap record* (not scheme B)
protects the local key. Constants from `storage_file_utilities.cpp`:

| KDF | `kind` | Parameters written into the wrap |
|-----|--------|---------------------------------|
| Argon2id | 1 | `memory = 65536` KiB, `time = 8` (Windows x86: `4`), `parallel = 1` (lanes; threads = 1) |
| scrypt | 2 | `N = 131072` (Windows x86: `65536`), `r = 8`, `p = 1`, maxmem 192 MiB |

Read ceilings: Argon2 memory ≤ 262144 KiB, time ≤ 64, lanes ≤ 16; scrypt `memory` must be a
power of two ≥ 2; salt ≥ 8 bytes. Default selection is Argon2id if OpenSSL ≥ 3.2, else scrypt.

*This is the only place a "no external libraries" policy bites: Argon2id must be vendored as
source (reference C or a small Swift port). If the target user has no passcode — the normal
case for a converter — scheme A is enough and Argon2id is never needed. Detect and report
"passcode-protected tdata not supported" rather than shipping a wrong unlock.*

### 4.2 Detection algorithm (recommended)

```
1. parse key_datas -> salt, keyEncrypted, infoEncrypted, [trailer]
2. candidates in order:
     passcode empty : A(iter=1), C(iter=4)
     passcode given : if trailer has a live wrap -> argon2id/scrypt(wrap.salt)
                      else B(iter=100000), D(iter=4000), then C
3. for each candidate: if DecryptLocal(keyEncrypted, k) succeeds (SHA-1 check passes
   and 256-byte key results) -> that k is the local key.
4. never trust "first success" without the SHA-1 check — collisions are effectively
   impossible, so the check is the discriminator.
```

Wrap record layout (inside the trailer blob) is in §5.3.

---

## 5. `key_datas` — accounts container

Base name `key_` + `dataName` → `tdata/key_datas`. Payload is 3 blobs (v6.x…v7.3), plus an
optional 4th blob (v7.4+) **[V]**:

```
blob 1  QByteArray  openSalt          — 32 random bytes
blob 2  QByteArray  openKeyEncrypted  — encrypted record of the 256-byte LOCAL KEY
blob 3  QByteArray  infoEncrypted     — encrypted record of the ACCOUNTS INFO
blob 4  QByteArray  trailer           — optional, v7.4+ (magic 0x4B443200)
```

The local key record decrypts to a 256-byte payload (exactly `MTP::AuthKey::kSize`), written by
`AuthKey::write` = raw 256 bytes, i.e. `plainLen = 4 + 256 = 260`, padded to 272. **[V]**

### 5.1 Accounts info payload **[V]**

```
qint32  count                         // 1 … 6 (kMaxAccounts = 3, kPremiumMaxAccounts = 6)
qint32  index[count]                  // account indices, 0 … 5
qint32  activeIndex                   // OPTIONAL, present only if bytes remain
```

A missing `activeIndex` means account 0. Each `index` i maps to the account data directory
`dataName = "data"` for i == 0, else `"data#(i+1)"`. **[V]**

### 5.2 Access path

1. `localKey` = DecryptLocal(blob2, KDF-key).
2. `info` = DecryptLocal(blob3, localKey) → indices.
3. For each index: read `tdata/<HEX>s` with the **same** `localKey` (§6).

If the app lock is on and the user typed a passcode, `blob2` is *empty* and the key comes from
the passcode wrap in the trailer (§4.1). A v7.4+ client with lock off stores `blob2` wrapped
with scheme A. **[V]**

### 5.3 Trailer blob (v7.4+) **[V]**

```cpp
constexpr auto kKeyDataMagic = quint32(0x4B443200);
constexpr auto kKeyDataFormatVersion = quint32(2);
constexpr auto kMaxWrapCount = quint32(2);

// trailer payload (QDataStream, big-endian):
quint32 magic; quint32 formatVersion; quint32 committed; quint32 wrapCount;
for each wrap:
    quint32 kind;        // 0 = "legacy" SHA-512 scheme (A/B)
                         // 1 = Argon2id, 2 = scrypt
    quint32 generation;
    quint32 memory;      // Argon2 KiB / scrypt N
    quint32 time;        // Argon2 passes / scrypt r
    quint32 parallel;    // Argon2 lanes / scrypt p
    QByteArray salt;
    QByteArray keyEncrypted;   // encrypted 256-byte local key
```

Only wraps whose `generation == committed` are live. `kind == 0` means "derive with scheme A/B
using this salt". Older clients (v6.x … v7.3) write exactly the 3 blobs and the stream simply
ends there (`stream.atEnd()` is how the modern client itself branches). **[V]**

---

## 6. Per-account MTProto authorization

### 6.1 File

`tdata/<HEX>s` where `<HEX> = ToFilePart(MD5(dataName)[0..8])` — note this is a **file in the
tdata root**, not inside the account directory (the account directory `tdata/<HEX>/` holds
`maps`, `configs`, settings). Written by **[V]**:

```cpp
FileWriteDescriptor mtp(ToFilePart(_dataNameKey), BaseGlobalPath());   // storage_account.cpp
EncryptedDescriptor data(size);
data.stream << quint32(dbiMtpAuthorization) << serialized;
mtp.writeEncrypted(data, _localKey);
```

Decrypt the single blob of that file with the local key. The plaintext is a **block stream**
(`blockId` `quint32` BE, then the block body), the same scheme the legacy single-account files
used; a robust reader loops to the end and picks what it needs **[V]**:

| blockId | body |
|---------|------|
| `0x01` `dbiUser` (legacy) | `qint32 userId`, `quint32 dcId` → legacy main fields |
| `0x00` `dbiKey` (legacy) | `qint32 dcId`, 256 raw key bytes |
| `0x4B` `dbiMtpAuthorization` (modern) | `QByteArray` serialized authorization |

### 6.2 Authorization payload (`Account::serializeMtpAuthorization`) **[V]**

```
quint64 wideTag          // 0xFFFFFFFFFFFFFFFF  (== ~uint64(0), "kWideIdsTag")
quint64 userId
qint32  mainDcId
qint32  keysCount                        // number of live keys (typically 1..5)
  repeat: qint32 dcId; byte key[256]
qint32  keysToDestroyCount               // always write/read it, ignore contents
  repeat: qint32 dcId; byte key[256]
```

Legacy variant (pre-"wide ids", still parsed): the first two `qint32` are `userId` and `mainDcId`;
if their concatenation equals the wide tag the same code re-reads the wide form — i.e. the
discriminator is literally "first 8 bytes are all 0xFF". **[V]**

```cpp
if (((uint64(legacyUserId) << 32) | uint64(legacyMainDcId)) == kWideIdsTag) {
    userId = read<quint64>(); mainDcId = read<qint32>();
} else { userId = legacyUserId; mainDcId = legacyMainDcId; }
```

### 6.3 Which DC is "the" DC

`mainDcId` identifies the account's home DC; the usable session key is the entry with
`dcId == mainDcId`. Keys for other DCs are export/import keys and media-only keys; ignore them
for a fresh login. `dcId` is the plain production DC number (1…5); no shifting is applied in
this serialization. **[V]**

Secondary identifiers **[V]**:
* `keyId` = `SHA1(key[256])[12..<20]` read as a **little-endian** `uint64` (used in MTProto
  `auth_key_id`); `AuthKey::countKeyId` does exactly `qFromUnaligned<KeyId>(hash + 12)`.
* user id is the full 64-bit `userId` from the payload (do not truncate to 32 bits).

### 6.4 Phone number

Not present in `key_datas` or in the authorization payload. It lives in the account's `map`
(`lskSelfSerialized = 0x15`, a serialized `User` including the phone string — see
`storage/serialize_peer.cpp::writePeer`) and in the `user_data/` cache. **[I]** — the exact
serialized-peer layout was not exercised here; the reliable route is to connect with the auth
key and call `users.getFullUser(self)`, or treat the phone as optional metadata.

---

## 7. Other files (context only)

* `settingss` — global client settings, **still legacy scheme C** (`CreateLegacyLocalKey(QByteArray(), salt)`,
  4 SHA-1 iterations) with `salt` + one encrypted record. Not needed for account extraction. **[V]**
* `tdata/<HEX>/maps` — two empty blobs (`0xFFFFFFFF`, `0xFFFFFFFF`) then one record encrypted
  with the local key; the payload is a sequence of `quint32 keyType` + body. Useful keys:
  `0x15 lskSelfSerialized`, `0x1E lskPrefs`, `0x09 lskUserSettings` (→ file key of the account
  settings file inside the same directory), `0x01/0x02 lskDraft/lskDraftPosition`,
  `0x1D lskBotStorages`, `0x21 lskWalletEngineStorages`. **[V]**
* `tdata/<HEX>/configs` — `MTP::Config` cache, one record, local key. Not needed. **[V]**
* `user_data/`, `user_data#2/` — account databases (custom cache, not part of auth). **[V]**

---

## 8. End-to-end Swift pseudocode

```swift
struct TDataAccount { let index: Int; let userId: UInt64; let mainDc: Int32
                      let authKey: Data; let dataName: String }

func importTData(dir: URL, passcode: String) throws -> [TDataAccount] {
    let pwd = Data(passcode.utf8)
    let keyFile = try readTDataFile(dir.appendingPathComponent("key_datas"))
    var r = Reader(keyFile.payload)                       // big-endian QDataStream reader
    let salt = try r.qbyteArray()!                        // 32 bytes
    let keyEnc = try r.qbyteArray()!
    let infoEnc = try r.qbyteArray()!
    let trailer = r.remaining > 0 ? try r.qbyteArray() : nil

    let localKey = try unwrapLocalKey(salt: salt, keyEnc: keyEnc,
                                      trailer: trailer, passcode: pwd)

    let info = try decryptLocal(infoEnc, key: localKey)
    var ir = Reader(info)
    let count = Int(try ir.int32())
    let indices = try (0..<count).map { _ in Int(try ir.int32()) }
    _ = ir.remaining > 0 ? try ir.int32() : 0              // active index (optional)

    return try indices.map { idx in
        let name = idx == 0 ? "data" : "data#\(idx + 1)"
        let hex = toFilePart(md5(Data(name.utf8)).prefix(8))   // "D877F783D5D3EF8C"
        let f = try readTDataFile(dir.appendingPathComponent(hex + "s"))
        let plain = try decryptLocal(Reader(f.payload).qbyteArray()!, key: localKey)
        return try parseAuthorization(plain, index: idx, dataName: name)
    }
}

func parseAuthorization(_ plain: Data, index: Int, dataName: String) throws -> TDataAccount {
    var r = Reader(plain)
    while r.remaining >= 4 {
        switch try r.uint32() {
        case 0x4B:                                       // dbiMtpAuthorization
            let ser = try r.qbyteArray()!
            var s = Reader(ser)
            let tagLo = try s.int32(), tagHi = try s.int32()
            let userId: UInt64, mainDc: Int32
            if UInt32(bitPattern: tagLo) == 0xFFFF_FFFF, UInt32(bitPattern: tagHi) == 0xFFFF_FFFF {
                userId = try s.uint64(); mainDc = try s.int32()
            } else { userId = UInt64(UInt32(bitPattern: tagLo)); mainDc = tagHi }
            let n = Int(try s.int32()); var keys: [Int32: Data] = [:]
            for _ in 0..<n { let dc = try s.int32(); keys[dc] = try s.bytes(256) }
            let m = Int(try s.int32()); for _ in 0..<m { _ = try s.int32(); _ = try s.bytes(256) }
            guard let key = keys[mainDc] else { throw Err.noMainKey }
            return TDataAccount(index: index, userId: userId, mainDc: mainDc,
                                authKey: key, dataName: dataName)
        default:
            throw Err.unknownBlock                           // legacy 0x00/0x01 handled similarly
        }
    }
    throw Err.noAuthorization
}
```

`unwrapLocalKey`:

```
for k in candidates(salt, pwd, trailer):
    if let lk = try? decryptLocal(keyEnc, key: k), lk.count == 256 { return lk }
throw Err.passcode
```

`decryptLocal(record, key)`:

```
msgKey = record[0..<16]; ct = record[16...]
(K, IV) = prepareAESOldMTP(key, msgKey, send: false)   // x = 8
pt = igeDecrypt(ct, K, IV)
guard SHA1(pt)[0..<16] == msgKey
len = LE32(pt[0..<4]); guard 4 <= len <= pt.count
return pt[4..<len]
```

Crypto primitives on Apple platforms:
`CCKeyDerivationPBKDF(kCCPBKDF2, …, kCCPRFHmacAlgSHA512, …)` for PBKDF2,
`CC_SHA1`, `CC_SHA512` for hashes, `CCCrypt(kCCAlgorithmAES, kCCOptionECBMode, …)` per block for IGE.

---

## 9. Worked example (real fixture, fully verified)

Fixture: `thedemons/opentele`, `tests/test_profile3.8/` — a genuine `tdata` written by a client:
`dataName = "opentele#thedemons!"`, passcode `!thedemons#opentele`.

```
key file   tdata/key_opentele#thedemons!s   388 bytes on disk (8 header + 364 payload + 16 md5)
           payload:
             00000020 1a73b87e3aecde023741cb0b5cb8d1cecb061293c8d62a1c360dab77611d59f7
                       ^ salt = 1a73b87e…1d59f7 (32 B)
             00000120 39a9c9f4…(288 B record)
             00000020 b9127530…(32 B record)
account folder  FAC6C2D89AFB5816   = ToFilePart(MD5("opentele#thedemons!")[0..8])
mtp file   tdata/FAC6C2D89AFB5816s  324-byte payload
map file   tdata/FAC6C2D89AFB5816/maps  44-byte payload
```

Step 1 — local key (scheme B: passcode non-empty, 100000 iterations):

```
seed = SHA512(salt ‖ "!thedemons#opentele" ‖ salt)
K    = PBKDF2-HMAC-SHA512(seed, salt, 100000, 256 B)
lk   = DecryptLocal(keyEnc, K)
     = 29992a26…cdc6d7 (256 bytes)          SHA1(lk) = ce38a20dcc425221ecff7e426bafbfccf74f598e
```

Step 2 — accounts info: `DecryptLocal(infoEnc, lk)` = `00 00 00 01 | 00 00 00 00 | ff ff ff ff`

```
count = 1, index[0] = 0, active = -1 (0xFFFFFFFF, written but ignored)
```

Step 3 — authorization (`FAC6C2D89AFB5816s`, single record, local key):

```
plaintext (after stripping the 4-byte LE length) = block stream:
  00 00 00 4b                     dbiMtpAuthorization
  00 00 01 20                     QByteArray length 288
serialized (288 B):
  ffffffff ffffffff            wide tag
  00000000 5b148afb            userId = 1528072955
  00000005                     mainDcId = 5
  00000001                     keysCount = 1
    00000005                   dcId = 5
    a9117bf8 … (256 B)         auth key, SHA1[12..20] LE = 12367904110897080348
  00000000                     keysToDestroyCount = 0
```

Step 4 — map (`maps`, local key): plaintext `00000009 | 19b27517f1e412ac` →
`lskUserSettings`, file key `0x19B27517F1E412AC` → `ToFilePart` = `CA214E1F71572B91`,
i.e. the account settings file is `tdata/FAC6C2D89AFB5816/CA214E1F71572B91s`.

Step 5 — no-passcode branch sanity check: re-wrapping the same `lk` with scheme A
(`iterations = 1`) and re-reading it reproduces `lk` byte-for-byte, and re-encrypting the info
blob round-trips through `DecryptLocal`. Both KDF branches are therefore exercised. **[V]**

Apple-side self-test you can ship: for the fixture above assert
`userId == 1528072955`, `mainDc == 5`, `SHA1(authKey)[12..<20]` == `12367904110897080348`.

---

## 10. Verified vs inferred

| Item | Status |
|------|--------|
| `TDF$` header/trailer, LE version, MD5 construction | **[V]** code + fixture md5 passes |
| Big-endian QDataStream, `0xFFFFFFFF` null QByteArray | **[V]** code + fixture parse |
| LE length inside encrypted payload | **[V]** code + decrypted fixture |
| AES-256-IGE, standard IGE definition, 32-byte IV | **[V]** code + real-file decrypt |
| `prepareAES_oldmtp`, x = 8, 4×SHA1 expansion | **[V]** code + real-file decrypt |
| KDF A/B (SHA512 prehash, 1 / 100000), C/D (SHA1, 4 / 4000) | **[V]** code + B executed on fixture |
| `key_datas` 3/4-blob layout, trailer magic/format/fields | **[V]** v7.5.3 source |
| Argon2id (m=65536,t=8,p=1) / scrypt (N=131072,r=8,p=1) | **[V]** source, not executed here |
| Accounts info payload, optional active index | **[V]** source + fixture (`-1` active) |
| Auth payload layout, wide tag, main DC rule | **[V]** source + fixture |
| Folder/file naming (`ToFilePart`, postfixes) | **[V]** source + fixture |
| `settingss` uses legacy SHA-1 KDF | **[V]** source |
| Phone number location (`map` self record) | **[I]** not exercised; prefer server fetch |
| "WriteMap / 4-8-16-32-64-128-256 chunk" serialization | **false** — no such code in tdesktop |
| Old single-account layout (`tdata/map` in root, `dbiUser`/`dbiKey` blocks) | **[V]** source (legacy path), not exercised |

---

## 11. Sources

tdesktop (official), `dev` / `v7.5.3` (identical for these files):
* `Telegram/SourceFiles/storage/details/storage_file_utilities.{h,cpp}` — magic, MD5 trailer, postfixes, `CreateLocalKey`, `CreateLegacyLocalKey`, `PrepareEncrypted`, `DecryptLocal`, `ReadFile` — https://github.com/telegramdesktop/tdesktop/blob/dev/Telegram/SourceFiles/storage/details/storage_file_utilities.cpp
* `Telegram/SourceFiles/config.h` — `LocalEncryptIterCount = 4000`, `LocalEncryptNoPwdIterCount = 4`, `LocalEncryptSaltSize = 32` — https://github.com/telegramdesktop/tdesktop/blob/dev/Telegram/SourceFiles/config.h
* `Telegram/SourceFiles/mtproto/mtproto_auth_key.{h,cpp}` — `aesEncryptLocal`, `prepareAES_oldmtp`, IGE, `countKeyId`, `kSize = 256` — https://github.com/telegramdesktop/tdesktop/blob/dev/Telegram/SourceFiles/mtproto/mtproto_auth_key.cpp
* `Telegram/SourceFiles/storage/storage_domain.cpp` — `ComputeKeyName`, 3-blob read, trailer v2 (`kKeyDataMagic`), passcode wraps, KDF selection — https://github.com/telegramdesktop/tdesktop/blob/dev/Telegram/SourceFiles/storage/storage_domain.cpp
* `Telegram/SourceFiles/storage/storage_account.cpp` — `ComputeDataNameKey`, `ToFilePart`, account dir, `writeMtpData`/`readMtpData`, map, `lsk*` ids — https://github.com/telegramdesktop/tdesktop/blob/dev/Telegram/SourceFiles/storage/storage_account.cpp
* `Telegram/SourceFiles/storage/localstorage.cpp` — global `settings` file via legacy KDF — https://github.com/telegramdesktop/tdesktop/blob/dev/Telegram/SourceFiles/storage/localstorage.cpp
* `Telegram/SourceFiles/storage/details/storage_settings_scheme.{h,cpp}` — `dbiMtpAuthorization = 0x4b`, `dbiUser`, `dbiKey` — https://github.com/telegramdesktop/tdesktop/blob/dev/Telegram/SourceFiles/storage/details/storage_settings_scheme.h
* `Telegram/SourceFiles/main/main_account.cpp` — `serializeMtpAuthorization` / `setMtpAuthorization` — https://github.com/telegramdesktop/tdesktop/blob/dev/Telegram/SourceFiles/main/main_account.cpp
* `Telegram/SourceFiles/main/main_domain.h` — `kMaxAccounts = 3`, `kPremiumMaxAccounts = 6`
* `Telegram/SourceFiles/boxes/passcode_box.cpp` — passcode bytes = `toUtf8()`

Converter (independent reimplementation, used for cross-check and fixture):
* `thedemons/opentele` — `src/td/storage.py`, `src/td/tdesktop.py`, `src/td/account.py`, `src/td/auth.py`
  — https://github.com/thedemons/opentele
* fixture: `tests/test_profile3.8/{key_opentele#thedemons!s, FAC6C2D89AFB5816s, FAC6C2D89AFB5816/maps}`
  (note: opentele's `CreateLegacyLocalKey` uses SHA-512/100000 and is **wrong** for real legacy
  files; do not copy it — the SHA-1/4-4000 version in §4 is the tdesktop behaviour.)

---

## 12. What Jerkgram actually needs to ship

1. `tdata/key_datas` → try scheme A (no passcode) then C; with passcode: trailer wrap (Argon2id/
   scrypt, if present) → B → D.
2. `infoEnc` → account indices.
3. `tdata/<HEX>s` → `dbiMtpAuthorization` 0x4B → `userId`, `mainDcId`, 256-byte key.
4. Import that key as an existing MTProto authorization (no login flow), then optionally
   `users.getFullUser(self)` for phone/name and `auth.exportAuthorization`-free multi-DC setup.
5. Refuse cleanly (with a clear message) on: passcode-protected data when Argon2id is
   unavailable, unknown KDF versions > 2, and `dbiMtpAuthorization` blocks whose key list has no
   entry for `mainDcId`.

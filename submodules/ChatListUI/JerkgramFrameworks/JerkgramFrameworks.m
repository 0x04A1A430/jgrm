// Nothing functional: this library's part is its BUILD's `sdk_frameworks` (CryptoKit, LocalAuthentication), which link
// the frameworks the Swift folder lock imports. The anchor keeps the translation unit non-empty.
int jerkgramFolderLockFrameworksAnchor(void) {
    return 0;
}

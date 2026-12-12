#ifndef JGRM_NATIVE_KEY_FILE_H
#define JGRM_NATIVE_KEY_FILE_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/* Preserves Telegram's native key+salt file format. No new crypto or keychain
 * scope. The owner provides its existing secure random generator. */
typedef bool (*JgrmNativeKeyRandom)(uint8_t *bytes, size_t count);
bool JgrmLoadNativeKeyFile(const char *root, uint8_t output[48], JgrmNativeKeyRandom randomBytes);
#ifdef __cplusplus
}
#endif
#endif

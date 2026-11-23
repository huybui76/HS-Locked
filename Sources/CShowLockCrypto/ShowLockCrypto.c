#include "ShowLockCrypto.h"

bool sl_equal(const uint8_t *left, const uint8_t *right, size_t count) {
    // Visit every byte. Volatile keeps the optimizer from replacing this with
    // a comparison that returns early when it finds the first differing byte.
    volatile uint8_t difference = 0;
    for (size_t i = 0; i < count; ++i) {
        difference |= left[i] ^ right[i];
    }
    return difference == 0;
}

#include <arm_neon.h>
#include <stddef.h>
int test_neon(uint8x8_t a, uint8x8_t b) { return vadd_u8(a, b)[0]; }

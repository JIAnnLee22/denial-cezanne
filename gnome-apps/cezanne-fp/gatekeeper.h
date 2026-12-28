// SPDX-License-Identifier: GPL-2.0-only
#ifndef CEZANNE_GATEKEEPER_H
#define CEZANNE_GATEKEEPER_H

#include <stdint.h>

int gk_tee_version(unsigned *ver);
int gk_open_uuid_hex(const char *hex, uint32_t *ret, uint32_t *origin, uint32_t *session);
int gk_call(uint8_t *buf4096);
int gk_enroll(uint32_t uid, const uint8_t *pw, uint32_t pwlen,
	      uint8_t *handle, uint32_t *handle_len);
int gk_verify(uint32_t uid, uint64_t challenge,
	      const uint8_t *handle, uint32_t handle_len,
	      const uint8_t *pw, uint32_t pwlen,
	      uint8_t *hat, uint32_t *hat_len, int *reenroll);

#endif

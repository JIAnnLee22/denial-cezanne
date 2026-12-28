// SPDX-License-Identifier: GPL-2.0-only
#include "gatekeeper.h"

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

#define TEE_IOC_MAGIC 0xa4
#define TEE_IOC_BASE 0

struct tee_ioctl_version_data {
	uint32_t impl_id;
	uint32_t impl_caps;
	uint32_t gen_caps;
};

struct tee_ioctl_shm_alloc_data {
	uint64_t size;
	uint32_t flags;
	int32_t id;
};

struct tee_ioctl_buf_data {
	uint64_t buf_ptr;
	uint64_t buf_len;
};

struct tee_ioctl_param {
	uint64_t attr;
	uint64_t a;
	uint64_t b;
	int64_t c;
};

struct tee_ioctl_open_session_arg {
	uint8_t uuid[16];
	uint8_t clnt_uuid[16];
	uint32_t clnt_login;
	uint32_t cancel_id;
	uint32_t session;
	uint32_t ret;
	uint32_t ret_origin;
	uint32_t num_params;
};

struct tee_ioctl_invoke_arg {
	uint32_t func;
	uint32_t session;
	uint32_t cancel_id;
	uint32_t ret;
	uint32_t ret_origin;
	uint32_t num_params;
};

struct tee_ioctl_close_session_arg {
	uint32_t session;
};

#define TEE_IOC_VERSION \
	_IOR(TEE_IOC_MAGIC, TEE_IOC_BASE + 0, struct tee_ioctl_version_data)
#define TEE_IOC_SHM_ALLOC \
	_IOWR(TEE_IOC_MAGIC, TEE_IOC_BASE + 1, struct tee_ioctl_shm_alloc_data)
#define TEE_IOC_OPEN_SESSION \
	_IOR(TEE_IOC_MAGIC, TEE_IOC_BASE + 2, struct tee_ioctl_buf_data)
#define TEE_IOC_INVOKE \
	_IOR(TEE_IOC_MAGIC, TEE_IOC_BASE + 3, struct tee_ioctl_buf_data)
#define TEE_IOC_CLOSE_SESSION \
	_IOR(TEE_IOC_MAGIC, TEE_IOC_BASE + 5, struct tee_ioctl_close_session_arg)
#define TEE_IOC_SET_HOSTNAME \
	_IOR(TEE_IOC_MAGIC, TEE_IOC_BASE + 8, struct tee_ioctl_set_hostname_arg)

struct tee_ioctl_set_hostname_arg {
	uint8_t hostname[16];
};

static int tee_open(void)
{
	int fd;
	struct tee_ioctl_set_hostname_arg h;

	fd = open("/dev/isee_tee0", O_RDWR | O_CLOEXEC);
	if (fd < 0) {
		perror("open /dev/isee_tee0");
		return -1;
	}
	memset(&h, 0, sizeof(h));
	memcpy(h.hostname, "bta_loader", 11);
	if (ioctl(fd, TEE_IOC_SET_HOSTNAME, &h) < 0) {
		perror("TEE_IOC_SET_HOSTNAME");
		close(fd);
		return -1;
	}
	return fd;
}

#define TEE_IOCTL_PARAM_ATTR_TYPE_MEMREF_INOUT 7
#define SHM_SIZE 0x1000

static const uint8_t gk_uuid[16] = {
	0xc1, 0x88, 0x2f, 0x2d, 0x88, 0x5e, 0x4e, 0x13,
	0xa8, 0xc8, 0xe2, 0x62, 0x24, 0x61, 0xb2, 0xfa
};

static uint32_t rd32le(const uint8_t *p)
{
	uint32_t v = 0;

	memcpy(&v, p, 4);
	return v;
}

static void wr32le(uint8_t *p, uint32_t v)
{
	memcpy(p, &v, 4);
}

static void wr64le(uint8_t *p, uint64_t v)
{
	memcpy(p, &v, 8);
}

int gk_tee_version(unsigned *ver)
{
	int fd, rc;
	struct tee_ioctl_version_data v;

	memset(&v, 0, sizeof(v));
	fd = open("/dev/isee_tee0", O_RDWR | O_CLOEXEC);
	if (fd < 0) {
		perror("open /dev/isee_tee0");
		return -1;
	}
	rc = ioctl(fd, TEE_IOC_VERSION, &v);
	if (rc < 0)
		perror("TEE_IOC_VERSION");
	else if (ver)
		*ver = v.impl_id;
	close(fd);
	return rc < 0 ? -1 : 0;
}

static int hexval(int c)
{
	if (c >= '0' && c <= '9') return c - '0';
	if (c >= 'a' && c <= 'f') return c - 'a' + 10;
	if (c >= 'A' && c <= 'F') return c - 'A' + 10;
	return -1;
}

int gk_open_uuid_hex(const char *hex, uint32_t *ret, uint32_t *origin, uint32_t *session)
{
	int fd, i;
	struct tee_ioctl_open_session_arg oa;
	struct tee_ioctl_buf_data bd;

	if (strlen(hex) < 32)
		return -1;
	memset(&oa, 0, sizeof(oa));
	for (i = 0; i < 16; i++) {
		int hi = hexval(hex[2 * i]), lo = hexval(hex[2 * i + 1]);
		if (hi < 0 || lo < 0) return -1;
		oa.uuid[i] = (uint8_t)((hi << 4) | lo);
	}
	fd = tee_open();
	if (fd < 0)
		return -1;
	oa.clnt_login = 0;
	oa.num_params = 0;
	memset(&bd, 0, sizeof(bd));
	bd.buf_ptr = (uint64_t)(uintptr_t)&oa;
	bd.buf_len = sizeof(oa);
	if (ioctl(fd, TEE_IOC_OPEN_SESSION, &bd) < 0) {
		perror("open session ioctl");
		close(fd);
		return -1;
	}
	close(fd);
	if (ret) *ret = oa.ret;
	if (origin) *origin = oa.ret_origin;
	if (session) *session = oa.session;
	return 0;
}

int gk_call(uint8_t *buf4096)
{
	int tfd = -1, shmfd = -1, rc = -1;
	struct tee_ioctl_shm_alloc_data sa;
	void *shm = MAP_FAILED;
	struct tee_ioctl_buf_data bd;
	struct tee_ioctl_open_session_arg oa;
	uint8_t ibuf[sizeof(struct tee_ioctl_invoke_arg) + sizeof(struct tee_ioctl_param)];
	struct tee_ioctl_invoke_arg *ia = (struct tee_ioctl_invoke_arg *)ibuf;
	struct tee_ioctl_param *param = (struct tee_ioctl_param *)(ibuf + sizeof(*ia));
	struct tee_ioctl_close_session_arg ca;

	tfd = tee_open();
	if (tfd < 0) {
		return -1;
	}

	memset(&sa, 0, sizeof(sa));
	sa.size = SHM_SIZE;
	sa.flags = 0;
	sa.id = -1;
	shmfd = ioctl(tfd, TEE_IOC_SHM_ALLOC, &sa);
	if (shmfd < 0) {
		perror("TEE_IOC_SHM_ALLOC");
		goto out;
	}
	shm = mmap(NULL, SHM_SIZE, PROT_READ | PROT_WRITE, MAP_SHARED, shmfd, 0);
	if (shm == MAP_FAILED) {
		perror("mmap tee shm");
		goto out;
	}
	memcpy(shm, buf4096, SHM_SIZE);

	memset(&oa, 0, sizeof(oa));
	memcpy(oa.uuid, gk_uuid, 16);
	oa.clnt_login = 0;
	oa.num_params = 0;
	memset(&bd, 0, sizeof(bd));
	bd.buf_ptr = (uint64_t)(uintptr_t)&oa;
	bd.buf_len = sizeof(oa);
	if (ioctl(tfd, TEE_IOC_OPEN_SESSION, &bd) < 0) {
		perror("TEE_IOC_OPEN_SESSION");
		goto out;
	}
	fprintf(stderr, "gk open: session=%u ret=0x%x origin=0x%x\n",
		oa.session, oa.ret, oa.ret_origin);
	if (oa.ret != 0) {
		rc = -1;
		goto open_out;
	}

	memset(ibuf, 0, sizeof(ibuf));
	ia->func = 0x51;
	ia->session = oa.session;
	ia->cancel_id = 0;
	ia->num_params = 1;
	param->attr = TEE_IOCTL_PARAM_ATTR_TYPE_MEMREF_INOUT;
	param->a = 0;
	param->b = SHM_SIZE;
	param->c = sa.id;
	memset(&bd, 0, sizeof(bd));
	bd.buf_ptr = (uint64_t)(uintptr_t)ibuf;
	bd.buf_len = sizeof(ibuf);
	if (ioctl(tfd, TEE_IOC_INVOKE, &bd) < 0) {
		perror("TEE_IOC_INVOKE");
		goto open_out;
	}
	fprintf(stderr, "gk invoke: ret=0x%x origin=0x%x p_b=0x%llx\n",
		ia->ret, ia->ret_origin, (unsigned long long)param->b);
	if (ia->ret != 0) {
		rc = -1;
		goto open_out;
	}
	memcpy(buf4096, shm, SHM_SIZE);
	rc = 0;

open_out:
	memset(&ca, 0, sizeof(ca));
	ca.session = oa.session;
	ioctl(tfd, TEE_IOC_CLOSE_SESSION, &ca);
out:
	if (shm != MAP_FAILED)
		munmap(shm, SHM_SIZE);
	if (shmfd >= 0)
		close(shmfd);
	close(tfd);
	return rc;
}

int gk_enroll(uint32_t uid, const uint8_t *pw, uint32_t pwlen,
	      uint8_t *handle, uint32_t *handle_len)
{
	uint8_t buf[SHM_SIZE];
	uint32_t status, len;
	int rc;

	if (pwlen == 0 || pwlen >= 100 || handle == NULL || handle_len == NULL)
		return -1;
	memset(buf, 0, sizeof(buf));
	buf[0] = 1;			/* enroll */
	wr32le(buf + 1, uid);
	wr32le(buf + 5, 0);		/* no current handle */
	wr32le(buf + 9, 0);		/* no current password */
	wr32le(buf + 0xd, pwlen);
	memcpy(buf + 0x15, pw, pwlen);
	rc = gk_call(buf);
	if (rc)
		return rc;
	status = rd32le(buf);
	len = rd32le(buf + 4);
	fprintf(stderr, "gk enroll resp: status=%u len=%u first=%02x%02x%02x%02x\n",
		status, len, buf[0], buf[1], buf[2], buf[3]);
	if (status != 0 || len > 128 || len < 1) {
		return -1;
	}
	memcpy(handle, buf + 0xc, len);
	*handle_len = len;
	return 0;
}

int gk_verify(uint32_t uid, uint64_t challenge,
	      const uint8_t *handle, uint32_t handle_len,
	      const uint8_t *pw, uint32_t pwlen,
	      uint8_t *hat, uint32_t *hat_len, int *reenroll)
{
	uint8_t buf[SHM_SIZE];
	uint32_t status, len;
	int rc;

	if (handle == NULL || handle_len != 0x3a || pw == NULL || pwlen == 0 ||
	    pwlen >= 100 || hat == NULL || hat_len == NULL)
		return -1;
	memset(buf, 0, sizeof(buf));
	buf[0] = 2;			/* verify */
	wr32le(buf + 1, uid);
	wr64le(buf + 5, challenge);
	wr32le(buf + 0xd, handle_len);
	wr32le(buf + 0x11, pwlen);
	memcpy(buf + 0x15, handle, handle_len);
	memcpy(buf + 0x15 + handle_len, pw, pwlen);
	rc = gk_call(buf);
	if (rc)
		return rc;
	status = rd32le(buf);
	len = rd32le(buf + 4);
	if (reenroll)
		*reenroll = buf[8];
	fprintf(stderr, "gk verify resp: status=%u len=%u reenroll=%u first=%02x%02x%02x%02x\n",
		status, len, buf[8], buf[0], buf[1], buf[2], buf[3]);
	if (status != 0 || len > 256) {
		/* dump a bit to debug layout */
		fprintf(stderr, "  raw:");
		for (int i = 0; i < 48; i++)
			fprintf(stderr, "%s%02x", i % 16 ? " " : "\n   ", buf[i]);
		fprintf(stderr, "\n");
		return -1;
	}
	/* Verify response: token starts at +0xd per beanpod disassembly. */
	memcpy(hat, buf + 0xd, len);
	*hat_len = len;
	return 0;
}

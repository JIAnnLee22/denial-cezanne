// SPDX-License-Identifier: GPL-2.0-only
/*
 * fod-present: privileged optical fingerprint presentation helper for cezanne.
 * Talks denial_fingerprint_v1 to the running Denial compositor, supplies the
 * white acquisition circle as a DMA-BUF and delegates the panel's
 * /dev/fp_illumination descriptor.  Line protocol on stdin/stdout:
 *   <- ARMED
 *   -> present <serial>
 *   <- READY <serial>
 *   -> withdraw <serial>
 *   <- STOPPED <serial> <reason>
 *   -> quit
 * No biometric data is presented or logged here.
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/dma-buf.h>
#include <linux/dma-heap.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>

#include "denial-fingerprint-client-protocol.h"
#include "linux-dmabuf-client-protocol.h"

#define ARGB8888 0x34325241u

static struct wl_display *display;
static struct zwp_linux_dmabuf_v1 *dmabuf;
static struct denial_fingerprint_manager_v1 *manager;
static struct denial_fingerprint_session_v1 *session;
static struct wl_buffer *buffer;
static uint32_t width, height;
static int32_t x, y;
static bool configured, linear_argb;
static uint32_t active_serial, last_serial;
static bool active, lost;

static void configure(void *data, struct denial_fingerprint_session_v1 *object,
		      const char *output, uint32_t pw, uint32_t ph,
		      int32_t px, int32_t py, uint32_t w, uint32_t h,
		      uint32_t duration)
{
	(void)data;
	(void)object;
	if (!*output || !w || !h || w > 1024 || h > 1024 ||
	    px < 0 || py < 0 ||
	    (uint64_t)px + w > pw || (uint64_t)py + h > ph ||
	    duration < 100 || duration > 30000) {
		fprintf(stderr, "fod-present: bad configured geometry\n");
		lost = true;
		return;
	}
	x = px;
	y = py;
	width = w;
	height = h;
	configured = true;
}

static void presentation_ready(void *data, struct denial_fingerprint_session_v1 *object,
			       uint32_t serial)
{
	(void)data;
	(void)object;
	if (!active || serial != active_serial)
		return;
	printf("READY %u\n", serial);
	fflush(stdout);
}

static void presentation_stopped(void *data, struct denial_fingerprint_session_v1 *object,
				 uint32_t serial, uint32_t reason)
{
	(void)data;
	(void)object;
	if (active && serial == active_serial)
		active = false;
	printf("STOPPED %u %u\n", serial, reason);
	fflush(stdout);
}

static const struct denial_fingerprint_session_v1_listener session_listener = {
	.configured = configure,
	.ready = presentation_ready,
	.stopped = presentation_stopped,
};

static void buffer_release(void *data, struct wl_buffer *object)
{
	(void)data;
	(void)object;
}

static const struct wl_buffer_listener buffer_listener = {
	.release = buffer_release,
};

static void advertised_format(void *data, struct zwp_linux_dmabuf_v1 *object,
			      uint32_t format)
{
	(void)data;
	(void)object;
	(void)format;
}

static void advertised_modifier(void *data, struct zwp_linux_dmabuf_v1 *object,
				uint32_t format, uint32_t high, uint32_t low)
{
	(void)data;
	(void)object;
	if (format == ARGB8888 && high == 0 && low == 0)
		linear_argb = true;
}

static const struct zwp_linux_dmabuf_v1_listener dmabuf_listener = {
	.format = advertised_format,
	.modifier = advertised_modifier,
};

static void global(void *data, struct wl_registry *registry, uint32_t name,
		   const char *interface, uint32_t version)
{
	(void)data;
	if (!strcmp(interface, "denial_fingerprint_manager_v1") && version >= 2)
		manager = wl_registry_bind(registry, name,
					   &denial_fingerprint_manager_v1_interface, 2);
	if (!strcmp(interface, "zwp_linux_dmabuf_v1") && version >= 3) {
		dmabuf = wl_registry_bind(registry, name,
					  &zwp_linux_dmabuf_v1_interface, 3);
		zwp_linux_dmabuf_v1_add_listener(dmabuf, &dmabuf_listener, NULL);
	}
}

static void global_remove(void *data, struct wl_registry *registry, uint32_t name)
{
	(void)data;
	(void)registry;
	(void)name;
}

static const struct wl_registry_listener registry_listener = {
	global,
	global_remove,
};

static int make_image(void)
{
	uint32_t stride = (width * 4 + 63) & ~63u;
	size_t size = ((size_t)stride * ((height + 15) & ~15u) + 4095) &
		      ~(size_t)4095;
	struct dma_heap_allocation_data allocation = {
		.len = size,
		.fd_flags = O_RDWR | O_CLOEXEC,
	};
	struct dma_buf_sync sync = {
		.flags = DMA_BUF_SYNC_START | DMA_BUF_SYNC_WRITE,
	};
	int heap, fd, rc;
	uint8_t *pixels;

	heap = open("/dev/dma_heap/system", O_RDWR | O_CLOEXEC);
	if (heap < 0) {
		perror("fod-present: open /dev/dma_heap/system");
		return -1;
	}
	rc = ioctl(heap, DMA_HEAP_IOCTL_ALLOC, &allocation);
	close(heap);
	if (rc < 0) {
		perror("fod-present: DMA_HEAP_IOCTL_ALLOC");
		return -1;
	}
	fd = (int)allocation.fd;
	pixels = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	if (pixels == MAP_FAILED) {
		perror("fod-present: mmap dmabuf");
		close(fd);
		return -1;
	}
	rc = ioctl(fd, DMA_BUF_IOCTL_SYNC, &sync);
	if (!rc) {
		for (uint32_t row = 0; row < height; row++) {
			uint32_t *line = (uint32_t *)(pixels + row * stride);
			for (uint32_t col = 0; col < width; col++) {
				int dx = 2 * (int)col + 1 - (int)width;
				int dy = 2 * (int)row + 1 - (int)height;
				line[col] = dx * dx + dy * dy <=
					    (int)(width * width) ?
					    0xffffffffu : 0x00000000u;
			}
		}
		sync.flags = DMA_BUF_SYNC_END | DMA_BUF_SYNC_WRITE;
		rc = ioctl(fd, DMA_BUF_IOCTL_SYNC, &sync);
	}
	munmap(pixels, size);
	if (!rc) {
		struct zwp_linux_buffer_params_v1 *params;

		params = zwp_linux_dmabuf_v1_create_params(dmabuf);
		zwp_linux_buffer_params_v1_add(params, fd, 0, 0, stride, 0, 0);
		buffer = zwp_linux_buffer_params_v1_create_immed(params,
								 (int32_t)width,
								 (int32_t)height,
								 ARGB8888, 0);
		zwp_linux_buffer_params_v1_destroy(params);
		wl_buffer_add_listener(buffer, &buffer_listener, NULL);
	}
	close(fd);
	return rc;
}

static int command_present(const char *line)
{
	unsigned serial;

	if (sscanf(line, "present %u", &serial) != 1 || !serial ||
	    serial <= last_serial || active || lost) {
		fprintf(stderr, "fod-present: invalid present command: %s\n", line);
		return -1;
	}
	active_serial = last_serial = serial;
	active = true;
	denial_fingerprint_session_v1_present(session, serial, buffer,
					      x, y, width, height);
	return 0;
}

static int command_withdraw(const char *line)
{
	unsigned serial;

	if (sscanf(line, "withdraw %u", &serial) != 1) {
		fprintf(stderr, "fod-present: invalid withdraw command: %s\n", line);
		return -1;
	}
	if (active && serial == active_serial)
		denial_fingerprint_session_v1_withdraw(session, serial);
	return 0;
}

static void cleanup(void)
{
	if (session) {
		denial_fingerprint_session_v1_destroy(session);
		session = NULL;
	}
	if (buffer) {
		wl_buffer_destroy(buffer);
		buffer = NULL;
	}
	if (display) {
		wl_display_flush(display);
		wl_display_disconnect(display);
		display = NULL;
	}
}

int main(int argc, char **argv)
{
	const char *sensor, *lighting;
	struct wl_registry *registry;
	char inbuf[512];
	size_t inlen = 0;
	int illumination, running = 1;

	setvbuf(stdout, NULL, _IOLBF, 0);
	if (argc != 3) {
		fprintf(stderr, "usage: %s <sensor> <illumination-device>\n", argv[0]);
		return 2;
	}
	sensor = argv[1];
	lighting = argv[2];
	if (!getenv("XDG_RUNTIME_DIR"))
		setenv("XDG_RUNTIME_DIR", "/run/user/1000", 0);
	if (!getenv("WAYLAND_DISPLAY"))
		setenv("WAYLAND_DISPLAY", "wayland-1", 0);

	display = wl_display_connect(NULL);
	if (!display) {
		perror("fod-present: wl_display_connect");
		return 3;
	}
	registry = wl_display_get_registry(display);
	wl_registry_add_listener(registry, &registry_listener, NULL);
	if (wl_display_roundtrip(display) < 0 || !manager || !dmabuf) {
		fprintf(stderr, "fod-present: required Wayland globals missing\n");
		cleanup();
		return 3;
	}
	session = denial_fingerprint_manager_v1_get_session(manager, sensor);
	denial_fingerprint_session_v1_add_listener(session, &session_listener, NULL);
	illumination = open(lighting, O_RDWR | O_CLOEXEC | O_NOFOLLOW);
	if (illumination < 0) {
		perror("fod-present: open illumination");
		cleanup();
		return 3;
	}
	denial_fingerprint_session_v1_set_illumination_fd(session, illumination);
	close(illumination);
	if (wl_display_roundtrip(display) < 0 || !configured || !linear_argb ||
	    lost || make_image()) {
		fprintf(stderr, "fod-present: session setup failed\n");
		cleanup();
		return 3;
	}
	if (wl_display_roundtrip(display) < 0) {
		fprintf(stderr, "fod-present: buffer import failed\n");
		cleanup();
		return 3;
	}
	printf("ARMED\n");
	fflush(stdout);

	while (running) {
		struct pollfd fds[2];
		int flushed, n;

		while (wl_display_prepare_read(display) != 0) {
			if (wl_display_dispatch_pending(display) < 0)
				goto out;
		}
		flushed = wl_display_flush(display);
		if (flushed < 0 && errno != EAGAIN) {
			wl_display_cancel_read(display);
			goto out;
		}
		fds[0].fd = wl_display_get_fd(display);
		fds[0].events = POLLIN | (flushed < 0 ? POLLOUT : 0);
		fds[0].revents = 0;
		fds[1].fd = STDIN_FILENO;
		fds[1].events = POLLIN;
		fds[1].revents = 0;
		n = poll(fds, 2, -1);
		if (n < 0 && errno == EINTR) {
			wl_display_cancel_read(display);
			continue;
		}
		if (n < 0) {
			wl_display_cancel_read(display);
			goto out;
		}
		if (fds[0].revents & POLLIN) {
			if (wl_display_read_events(display) < 0)
				goto out;
		} else {
			wl_display_cancel_read(display);
		}
		if (wl_display_dispatch_pending(display) < 0)
			goto out;
		if (!(fds[1].revents & (POLLIN | POLLHUP)))
			continue;
		{
			ssize_t got = read(STDIN_FILENO, inbuf + inlen,
					   sizeof(inbuf) - 1 - inlen);
			char *nl;

			if (got <= 0) {
				running = 0;
				break;
			}
			inlen += (size_t)got;
			inbuf[inlen] = '\0';
			while ((nl = memchr(inbuf, '\n', inlen))) {
				*nl = '\0';
				if (!strcmp(inbuf, "quit")) {
					running = 0;
					break;
				}
				if (!strncmp(inbuf, "present ", 8))
					command_present(inbuf);
				else if (!strncmp(inbuf, "withdraw ", 9))
					command_withdraw(inbuf);
				else
					fprintf(stderr, "fod-present: unknown command: %s\n", inbuf);
				{
					size_t used = (size_t)(nl - inbuf) + 1;
					memmove(inbuf, inbuf + used, inlen - used);
					inlen -= used;
				}
			}
			if (inlen == sizeof(inbuf) - 1)
				inlen = 0;
		}
	}
out:
	cleanup();
	return 0;
}

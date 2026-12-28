// SPDX-License-Identifier: GPL-2.0-only
/*
 * fpdbus: small fprintd D-Bus test client for cezanne-fpd.
 * Claims the device, starts enrollment, prints EnrollStatus signals, and
 * stops/releases on completion, timeout, or SIGINT.
 */
#define _GNU_SOURCE
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <gio/gio.h>

#define BUS_NAME "net.reactivated.Fprint"
#define DEVICE_PATH "/net/reactivated/Fprint/Device/0"
#define DEVICE_IFACE "net.reactivated.Fprint.Device"

static GDBusConnection *conn;
static GMainLoop *loop;
static gboolean busy;
static int timeout_s = 60;

static void finish(void)
{
	GError *err = NULL;
	GVariant *r;

	if (!busy)
		return;
	busy = FALSE;
	r = g_dbus_connection_call_sync(conn, BUS_NAME, DEVICE_PATH, DEVICE_IFACE,
					"EnrollStop", NULL, NULL,
					G_DBUS_CALL_FLAGS_NONE, 5000, NULL, &err);
	if (!r)
		printf("EnrollStop: %s\n", err->message);
	else
		g_variant_unref(r);
	g_clear_error(&err);
	r = g_dbus_connection_call_sync(conn, BUS_NAME, DEVICE_PATH, DEVICE_IFACE,
					"Release", NULL, NULL,
					G_DBUS_CALL_FLAGS_NONE, 5000, NULL, &err);
	if (!r)
		printf("Release: %s\n", err->message);
	else
		g_variant_unref(r);
	g_clear_error(&err);
	g_main_loop_quit(loop);
}

static gboolean on_timeout(gpointer data)
{
	printf("timeout, stopping\n");
	finish();
	return G_SOURCE_REMOVE;
}

static void on_signal(GDBusConnection *c, const char *sender, const char *path,
		      const char *iface, const char *signal, GVariant *params,
		      gpointer data)
{
	const char *result;
	gboolean done;

	g_variant_get(params, "(&sb)", &result, &done);
	printf("SIGNAL %s %s done=%d\n", signal, result, done);
	fflush(stdout);
	if (done && !strcmp(result, "enroll-completed"))
		finish();
}

static void on_term(int sig)
{
	finish();
}

int main(int argc, char **argv)
{
	const char *user = "alarm";
	const char *finger = "left-index-finger";
	GError *err = NULL;
	GVariant *r;
	guint sub;

	if (argc > 1)
		finger = argv[1];
	if (argc > 2)
		timeout_s = atoi(argv[2]);
	if (argc > 3)
		user = argv[3];

	signal(SIGINT, on_term);
	signal(SIGTERM, on_term);
	conn = g_bus_get_sync(G_BUS_TYPE_SYSTEM, NULL, &err);
	if (!conn) {
		fprintf(stderr, "bus: %s\n", err->message);
		return 1;
	}
	sub = g_dbus_connection_signal_subscribe(conn, NULL, DEVICE_IFACE,
						 "EnrollStatus", DEVICE_PATH, NULL,
						 G_DBUS_SIGNAL_FLAGS_NONE,
						 on_signal, NULL, NULL);

	r = g_dbus_connection_call_sync(conn, BUS_NAME, DEVICE_PATH, DEVICE_IFACE,
					"Claim", g_variant_new("(s)", user), NULL,
					G_DBUS_CALL_FLAGS_NONE, 10000, NULL, &err);
	if (!r) {
		fprintf(stderr, "Claim: %s\n", err->message);
		return 1;
	}
	g_variant_unref(r);
	busy = TRUE;
	r = g_dbus_connection_call_sync(conn, BUS_NAME, DEVICE_PATH, DEVICE_IFACE,
					"EnrollStart", g_variant_new("(s)", finger), NULL,
					G_DBUS_CALL_FLAGS_NONE, 10000, NULL, &err);
	if (!r) {
		fprintf(stderr, "EnrollStart: %s\n", err->message);
		finish();
		return 1;
	}
	g_variant_unref(r);
	printf("EnrollStart ok; touch the fingerprint spot (timeout %ds)\n", timeout_s);
	fflush(stdout);
	loop = g_main_loop_new(NULL, FALSE);
	g_timeout_add_seconds(timeout_s, on_timeout, NULL);
	g_main_loop_run(loop);
	g_dbus_connection_signal_unsubscribe(conn, sub);
	g_object_unref(conn);
	g_main_loop_unref(loop);
	return 0;
}

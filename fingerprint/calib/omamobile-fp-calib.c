// SPDX-License-Identifier: MIT
/*
 * omamobile-fp-calib: ask a fingerprint HAL's Google extension to run its
 * pre-enroll calibration, and print what its callback reports
 * (device/komodo/FINGERPRINT-PLAN.md F5d).
 *
 * On stock, the settings app calls IFingerprintExt.onPreEnroll(callback)
 * before the first enrollment, and the HAL answers on an
 * ICalibrationCallback (started, finished, error). Komodo's Qualcomm daemon
 * builds its own calibration there (the BG-E images and vfs_calib.dat),
 * which no backup of the phone holds.
 *
 * The extension is the IFingerprint service's binder extension
 * (AIBinder_getExtension). Its AIDL is not public, so the descriptors and
 * the transaction number come from the command line; read them from the
 * phone's own fingerprint-ext NDK library (the descriptor strings, and the
 * code BpFingerprintExt::onPreEnroll passes to AIBinder_transact):
 *
 *   omamobile-fp-calib --code N [--ext DESCRIPTOR] [--callback DESCRIPTOR]
 *                      [--version V] [--hash HASH] [--timeout S]
 *                      [--service INSTANCE] [--probe]
 *
 * --probe only gets the extension and prints its descriptor, version and
 * hash (no calibration). Every callback transaction is printed with its
 * number and first int; the program exits 0 after the callback's
 * "finished" (by default the second method, 2), 1 after "error" (3), 2 on
 * timeout or a refused call.
 *
 * Built like omamobile-fp-bridge (fingerprint/Makefile): plain C on the
 * chroot's libbinder_ndk, its own _start.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

/* --- bionic start-up (as the bridge) --- */

typedef struct {
	void (**preinit_array)(void);
	void (**init_array)(void);
	void (**fini_array)(void);
	size_t preinit_array_count;
	size_t init_array_count;
	size_t fini_array_count;
} structors_array_t;

extern void __libc_init(void *raw_args, void (*onexit)(void),
			int (*slingshot)(int, char **, char **),
			structors_array_t const *const structors)
	__attribute__((noreturn));
int main(int argc, char **argv, char **envp);

static const structors_array_t structors;

__attribute__((used, noreturn)) void omamobile_start_main(void *raw_args)
{
	__libc_init(raw_args, NULL, main, &structors);
}

__asm__(".text\n"
	".global _start\n"
	".type _start, %function\n"
	"_start:\n"
	"	mov x0, sp\n"
	"	b omamobile_start_main\n");

/* --- libbinder_ndk --- */

typedef struct AIBinder AIBinder;
typedef struct AIBinder_Class AIBinder_Class;
typedef struct AParcel AParcel;
typedef struct AStatus AStatus;
typedef int32_t binder_status_t;
typedef uint32_t transaction_code_t;

AIBinder_Class *AIBinder_Class_define(const char *descriptor,
				      void *(*on_create)(void *),
				      void (*on_destroy)(void *),
				      binder_status_t (*on_transact)(AIBinder *, transaction_code_t,
								     const AParcel *, AParcel *));
AIBinder *AIBinder_new(const AIBinder_Class *clazz, void *args);
bool AIBinder_associateClass(AIBinder *binder, const AIBinder_Class *clazz);
void AIBinder_markVintfStability(AIBinder *binder);
binder_status_t AIBinder_getExtension(AIBinder *binder, AIBinder **out_ext);
binder_status_t AIBinder_prepareTransaction(AIBinder *binder, AParcel **in);
binder_status_t AIBinder_transact(AIBinder *binder, transaction_code_t code, AParcel **in,
				  AParcel **out, uint32_t flags);
AIBinder *AServiceManager_waitForService(const char *instance);
void ABinderProcess_startThreadPool(void);
bool ABinderProcess_setThreadPoolMaxThreadCount(uint32_t threads);
void AParcel_delete(AParcel *parcel);
binder_status_t AParcel_readStatusHeader(const AParcel *parcel, AStatus **status);
binder_status_t AParcel_writeStatusHeader(AParcel *parcel, const AStatus *status);
int32_t AParcel_getDataSize(const AParcel *parcel);
AStatus *AStatus_newOk(void);
bool AStatus_isOk(const AStatus *status);
const char *AStatus_getDescription(const AStatus *status);
void AStatus_deleteDescription(const char *description);
void AStatus_delete(AStatus *status);
binder_status_t AParcel_writeInt32(AParcel *parcel, int32_t value);
binder_status_t AParcel_writeString(AParcel *parcel, const char *string, int32_t length);
binder_status_t AParcel_writeStrongBinder(AParcel *parcel, AIBinder *binder);
binder_status_t AParcel_readInt32(const AParcel *parcel, int32_t *value);
binder_status_t AParcel_readString(const AParcel *parcel, void *string_data,
				   bool (*allocator)(void *string_data, int32_t length,
						     char **buffer));

#define STATUS_OK		0
#define STATUS_UNKNOWN_TRANSACTION (-74)
#define GET_INTERFACE_VERSION	0x00ffffffu
#define GET_INTERFACE_HASH	0x00fffffeu
#define GET_DESCRIPTOR		0x5f4e5446u	/* '_NTF': INTERFACE_TRANSACTION */

/* --- options --- */

static const char *service = "android.hardware.biometrics.fingerprint.IFingerprint/default";
static const char *ext_descriptor = "com.google.hardware.biometrics.fingerprint.IFingerprintExt";
static const char *cb_descriptor = "com.google.hardware.biometrics.fingerprint.ICalibrationCallback";
static int32_t cb_version = 3;
static const char *cb_hash = "";
static long code = -1;
static int timeout_s = 180;
static bool probe_only;
/* ICalibrationCallback, in the order its strings list the methods */
static long cb_started = 1, cb_finished = 2, cb_error = 3;

static void say(const char *format, ...)
{
	char line[512];
	va_list args;
	int n;

	va_start(args, format);
	n = vsnprintf(line, sizeof(line) - 1, format, args);
	va_end(args);
	if (n < 0)
		return;
	if (n > (int)sizeof(line) - 2)
		n = sizeof(line) - 2;
	line[n++] = '\n';
	(void)!write(2, line, n);
}

/* --- the callback --- */

static volatile int outcome = -1;	/* 0 finished, 1 error */

static void *no_data(void *args)
{
	return args;
}

static void no_destroy(void *data)
{
	(void)data;
}

static binder_status_t not_local(AIBinder *binder, transaction_code_t c,
				 const AParcel *in, AParcel *out)
{
	(void)binder, (void)c, (void)in, (void)out;
	return STATUS_UNKNOWN_TRANSACTION;
}

static binder_status_t calibration_callback(AIBinder *binder, transaction_code_t c,
					    const AParcel *in, AParcel *out)
{
	AStatus *ok = AStatus_newOk();
	int32_t value = 0;
	bool has_value;

	(void)binder;
	AParcel_writeStatusHeader(out, ok);
	AStatus_delete(ok);
	if (c == GET_INTERFACE_VERSION) {
		AParcel_writeInt32(out, cb_version);
		return STATUS_OK;
	}
	if (c == GET_INTERFACE_HASH) {
		AParcel_writeString(out, cb_hash, (int32_t)strlen(cb_hash));
		return STATUS_OK;
	}
	has_value = AParcel_readInt32(in, &value) == STATUS_OK;
	if (c == (transaction_code_t)cb_started)
		say("callback %u (started): %d", c, value);
	else if (c == (transaction_code_t)cb_finished)
		say("callback %u (finished): %d", c, value);
	else if (c == (transaction_code_t)cb_error)
		say("callback %u (error): %d", c, value);
	else
		say("callback %u: %s%d", c, has_value ? "" : "no int ", value);
	if (c == (transaction_code_t)cb_finished)
		outcome = 0;
	else if (c == (transaction_code_t)cb_error)
		outcome = 1;
	return STATUS_OK;
}

/* --- calls --- */

struct text {
	char data[256];
};

static bool text_allocator(void *string_data, int32_t length, char **buffer)
{
	struct text *t = string_data;

	if (length < 0) {
		*buffer = NULL;
		return true;
	}
	if (length > (int32_t)sizeof(t->data))
		return false;
	*buffer = t->data;
	return true;
}

/* Two-way call; a reply with no status (a oneway method answered as
 * two-way) counts as accepted. */
static AParcel *call(AIBinder *binder, transaction_code_t c, AParcel *in, const char *what)
{
	AParcel *out = NULL;
	AStatus *status = NULL;
	binder_status_t result;

	result = AIBinder_transact(binder, c, &in, &out, 0);
	if (result != STATUS_OK) {
		say("%s: transaction %u failed (%d)", what, c, result);
		return NULL;
	}
	if (AParcel_getDataSize(out) == 0) {
		say("%s: accepted (empty reply)", what);
		return out;
	}
	result = AParcel_readStatusHeader(out, &status);
	if (result != STATUS_OK || !AStatus_isOk(status)) {
		const char *t = status ? AStatus_getDescription(status) : NULL;

		say("%s: %s (%d)", what, t ? t : "bad reply", result);
		if (t)
			AStatus_deleteDescription(t);
		if (status)
			AStatus_delete(status);
		AParcel_delete(out);
		return NULL;
	}
	AStatus_delete(status);
	return out;
}

static AParcel *begin(AIBinder *binder)
{
	AParcel *in = NULL;

	if (AIBinder_prepareTransaction(binder, &in) != STATUS_OK) {
		say("prepareTransaction failed");
		exit(2);
	}
	return in;
}

static void describe(AIBinder *ext)
{
	AParcel *out;
	int32_t version = -1;
	struct text hash = { "" };

	out = call(ext, GET_INTERFACE_VERSION, begin(ext), "getInterfaceVersion");
	if (out) {
		AParcel_readInt32(out, &version);
		AParcel_delete(out);
	}
	out = call(ext, GET_INTERFACE_HASH, begin(ext), "getInterfaceHash");
	if (out) {
		AParcel_readString(out, &hash, text_allocator);
		AParcel_delete(out);
	}
	say("extension %s: version %d, hash %s", ext_descriptor, version,
	    hash.data[0] ? hash.data : "(none)");
}

static long number(const char *s, const char *what)
{
	char *end;
	long v;

	errno = 0;
	v = strtol(s, &end, 0);
	if (errno || !*s || *end) {
		say("bad %s: %s", what, s);
		exit(2);
	}
	return v;
}

static void usage(void)
{
	say("usage: omamobile-fp-calib --code N [--ext DESCRIPTOR] [--callback DESCRIPTOR]\n"
	    "         [--version V] [--hash HASH] [--started N] [--finished N] [--error N]\n"
	    "         [--timeout S] [--service INSTANCE] | --probe");
	exit(2);
}

int main(int argc, char **argv, char **envp)
{
	AIBinder_Class *ext_class, *cb_class;
	AIBinder *fp, *ext = NULL, *cb;
	AParcel *in, *out;
	time_t deadline;

	(void)envp;
	for (int i = 1; i < argc; i++) {
		const char *a = argv[i], *v = i + 1 < argc ? argv[i + 1] : NULL;

		if (!strcmp(a, "--probe")) {
			probe_only = true;
			continue;
		}
		if (!v)
			usage();
		i++;
		if (!strcmp(a, "--code"))
			code = number(v, "code");
		else if (!strcmp(a, "--ext"))
			ext_descriptor = v;
		else if (!strcmp(a, "--callback"))
			cb_descriptor = v;
		else if (!strcmp(a, "--version"))
			cb_version = (int32_t)number(v, "version");
		else if (!strcmp(a, "--hash"))
			cb_hash = v;
		else if (!strcmp(a, "--started"))
			cb_started = number(v, "started");
		else if (!strcmp(a, "--finished"))
			cb_finished = number(v, "finished");
		else if (!strcmp(a, "--error"))
			cb_error = number(v, "error");
		else if (!strcmp(a, "--timeout"))
			timeout_s = (int)number(v, "timeout");
		else if (!strcmp(a, "--service"))
			service = v;
		else
			usage();
	}
	if (!probe_only && code < 1)
		usage();

	ABinderProcess_setThreadPoolMaxThreadCount(2);
	ABinderProcess_startThreadPool();

	fp = AServiceManager_waitForService(service);
	if (!fp) {
		say("no %s", service);
		return 2;
	}
	if (AIBinder_getExtension(fp, &ext) != STATUS_OK || !ext) {
		say("%s has no extension", service);
		return 2;
	}
	ext_class = AIBinder_Class_define(ext_descriptor, no_data, no_destroy, not_local);
	if (!AIBinder_associateClass(ext, ext_class)) {
		say("the extension is not %s (wrong descriptor?)", ext_descriptor);
		return 2;
	}
	describe(ext);
	if (probe_only)
		return 0;

	cb_class = AIBinder_Class_define(cb_descriptor, no_data, no_destroy,
					 calibration_callback);
	cb = AIBinder_new(cb_class, NULL);
	AIBinder_markVintfStability(cb);

	in = begin(ext);
	AParcel_writeStrongBinder(in, cb);
	say("onPreEnroll (transaction %ld)", code);
	out = call(ext, (transaction_code_t)code, in, "onPreEnroll");
	if (!out)
		return 2;
	AParcel_delete(out);

	deadline = time(NULL) + timeout_s;
	while (outcome < 0 && time(NULL) < deadline)
		usleep(100 * 1000);
	if (outcome < 0) {
		say("no finished or error callback in %d s", timeout_s);
		return 2;
	}
	return outcome;
}

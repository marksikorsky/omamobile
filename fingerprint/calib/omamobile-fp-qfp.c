// SPDX-License-Identifier: MIT
/*
 * omamobile-fp-qfp: a small client of Qualcomm's extended fingerprint
 * service (vendor.qti.hardware.fingerprint.IQfpExtendedFingerprint), for
 * komodo's calibration (device/komodo/FINGERPRINT-PLAN.md F5i).
 *
 * qfp-daemon's qfp_init only hands the calibration files to the TA; the one
 * path that makes them is IQfpExtendedSession.calibTest(byte[]), whose
 * first int32 picks the test. This client opens a session and runs the
 * steps given on the command line in order, printing each reply in hex and
 * every callback:
 *
 *   omamobile-fp-qfp [--service INSTANCE] [--flags F] STEP...
 *     get KEY            getConfigValue(KEY)
 *     set KEY VALUE      setConfigValue(KEY, VALUE)
 *     open | close       openFramework() / closeFramework()
 *     calib HEX          calibTest(bytes)   (HEX: the whole input, e.g.
 *     calib32 N [HEX]    calibTest(int32 N little-endian, then HEX)
 *     process HEX        processRequest(bytes)
 *     wait S             sleep S seconds, printing callbacks
 *
 * Transaction numbers are those of the AIDL V1 the phone's vendor NDK
 * library was built from (hash d8891d240f958148e01ead89690025d6066e0bdc),
 * read from it on the owner's computer; the stub calls carry
 * FLAG_PRIVATE_VENDOR (0x10000000), as the vendor library does.
 *
 * Built like omamobile-fp-bridge (fingerprint/Makefile).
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
binder_status_t AParcel_readStrongBinder(const AParcel *parcel, AIBinder **binder);
binder_status_t AParcel_writeByteArray(AParcel *parcel, const int8_t *array, int32_t length);
binder_status_t AParcel_readByteArray(const AParcel *parcel, void *data,
				      bool (*allocator)(void *data, int32_t length, int8_t **buffer));
binder_status_t AParcel_readInt32(const AParcel *parcel, int32_t *value);
binder_status_t AParcel_readString(const AParcel *parcel, void *string_data,
				   bool (*allocator)(void *string_data, int32_t length,
						     char **buffer));

#define STATUS_OK		0
#define STATUS_UNKNOWN_TRANSACTION (-74)
#define GET_INTERFACE_VERSION	0x00ffffffu
#define GET_INTERFACE_HASH	0x00fffffeu

#define QFP_HASH	"d8891d240f958148e01ead89690025d6066e0bdc"
#define QFP_VERSION	1
#define FINGERPRINT	"vendor.qti.hardware.fingerprint.IQfpExtendedFingerprint"
#define SESSION		"vendor.qti.hardware.fingerprint.IQfpExtendedSession"
#define CALLBACK	"vendor.qti.hardware.fingerprint.IQfpExtendedSessionCallback"

enum { F_CREATE_SESSION = 1 };
enum {	/* IQfpExtendedSession */
	S_GET_CONFIG = 1, S_SET_CONFIG = 2, S_PROCESS_REQUEST = 4,
	S_OPEN_FRAMEWORK = 8, S_CLOSE_FRAMEWORK = 9, S_CALIB_TEST = 12,
};
static const char *const callback_names[] = {
	"?", "onCaptureImage", "onCaptureDebugData", "onError", "onStatus",
	"onAirImageCapture", "onHrmCapture", "onTieUntie", "onEnumerateTieList",
	"onQfsSetting", "onForceSense", "onStylus",
};

static const char *service = FINGERPRINT "/default";
static uint32_t call_flags = 0x10000000;

static void say(const char *format, ...)
{
	char line[1024];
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

/* --- byte arrays --- */

struct bytes {
	int32_t length;		/* -1: null */
	int8_t *data;
};

static bool bytes_allocator(void *data, int32_t length, int8_t **buffer)
{
	struct bytes *b = data;

	b->length = length;
	if (length <= 0) {
		*buffer = NULL;
		return true;
	}
	b->data = malloc(length);
	*buffer = b->data;
	return b->data != NULL;
}

static void print_bytes(const char *what, const struct bytes *b)
{
	char line[3 * 64 + 1];
	int32_t i, n;

	if (b->length < 0) {
		say("%s: null", what);
		return;
	}
	say("%s: %d bytes", what, b->length);
	for (i = 0; i < b->length; i += 32) {
		n = 0;
		for (int32_t j = i; j < b->length && j < i + 32; j++)
			n += snprintf(line + n, sizeof(line) - n, "%02x",
				      (uint8_t)b->data[j]);
		say("  %04x %s", i, line);
		if (i >= 32 * 64) {
			say("  ...");
			break;
		}
	}
}

static int hex_value(char c)
{
	if (c >= '0' && c <= '9')
		return c - '0';
	if (c >= 'a' && c <= 'f')
		return c - 'a' + 10;
	if (c >= 'A' && c <= 'F')
		return c - 'A' + 10;
	return -1;
}

/* Appends HEX to *b (allocated as needed). */
static void parse_hex(const char *hex, struct bytes *b)
{
	size_t len = strlen(hex);

	if (len % 2) {
		say("odd hex: %s", hex);
		exit(2);
	}
	b->data = realloc(b->data, b->length + len / 2 + 1);
	for (size_t i = 0; i < len; i += 2) {
		int hi = hex_value(hex[i]), lo = hex_value(hex[i + 1]);

		if (hi < 0 || lo < 0) {
			say("bad hex: %s", hex);
			exit(2);
		}
		b->data[b->length++] = (int8_t)(hi << 4 | lo);
	}
}

/* --- the session callback --- */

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

static binder_status_t session_callback(AIBinder *binder, transaction_code_t c,
					const AParcel *in, AParcel *out)
{
	AStatus *ok = AStatus_newOk();
	const char *name = c < sizeof(callback_names) / sizeof(*callback_names) ?
		callback_names[c] : "?";
	int32_t value = 0;
	struct bytes b = { -1, NULL };

	(void)binder;
	AParcel_writeStatusHeader(out, ok);
	AStatus_delete(ok);
	if (c == GET_INTERFACE_VERSION) {
		AParcel_writeInt32(out, QFP_VERSION);
		return STATUS_OK;
	}
	if (c == GET_INTERFACE_HASH) {
		AParcel_writeString(out, QFP_HASH, sizeof(QFP_HASH) - 1);
		return STATUS_OK;
	}
	if (c == 3) {		/* onError(int) */
		AParcel_readInt32(in, &value);
		say("callback onError: %d", value);
	} else if (c == 4) {	/* onStatus(int, byte[]) */
		AParcel_readInt32(in, &value);
		AParcel_readByteArray(in, &b, bytes_allocator);
		say("callback onStatus: %d", value);
		print_bytes("  data", &b);
		free(b.data);
	} else {
		say("callback %u (%s)", c, name);
	}
	return STATUS_OK;
}

/* --- calls --- */

static AParcel *begin(AIBinder *binder)
{
	AParcel *in = NULL;

	if (AIBinder_prepareTransaction(binder, &in) != STATUS_OK) {
		say("prepareTransaction failed");
		exit(2);
	}
	return in;
}

static AParcel *call(AIBinder *binder, transaction_code_t c, AParcel *in, const char *what)
{
	AParcel *out = NULL;
	AStatus *status = NULL;
	binder_status_t result;

	result = AIBinder_transact(binder, c, &in, &out, call_flags);
	if (result != STATUS_OK) {
		say("%s: transaction %u failed (%d)", what, c, result);
		return NULL;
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

static void call_bytes(AIBinder *s, transaction_code_t c, const struct bytes *arg,
		       const char *what)
{
	AParcel *in = begin(s), *out;
	struct bytes reply = { -1, NULL };

	if (arg)
		AParcel_writeByteArray(in, arg->data, arg->length);
	out = call(s, c, in, what);
	if (!out)
		return;
	AParcel_readByteArray(out, &reply, bytes_allocator);
	print_bytes(what, &reply);
	free(reply.data);
	AParcel_delete(out);
}

struct text {
	char data[1024];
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

static void usage(void)
{
	say("usage: omamobile-fp-qfp [--service INSTANCE] [--flags F] STEP...\n"
	    "  get KEY | set KEY VALUE | open | close | calib HEX | calib32 N [HEX]\n"
	    "  | process HEX | wait S");
	exit(2);
}

int main(int argc, char **argv, char **envp)
{
	AIBinder_Class *fp_class, *session_class, *cb_class;
	AIBinder *fp, *session = NULL, *cb;
	AParcel *in, *out;
	int i = 1;

	(void)envp;
	for (; i < argc && !strncmp(argv[i], "--", 2); i += 2) {
		if (i + 1 >= argc)
			usage();
		if (!strcmp(argv[i], "--service"))
			service = argv[i + 1];
		else if (!strcmp(argv[i], "--flags"))
			call_flags = (uint32_t)strtoul(argv[i + 1], NULL, 0);
		else
			usage();
	}
	if (i >= argc)
		usage();

	ABinderProcess_setThreadPoolMaxThreadCount(2);
	ABinderProcess_startThreadPool();

	fp = AServiceManager_waitForService(service);
	if (!fp) {
		say("no %s", service);
		return 2;
	}
	fp_class = AIBinder_Class_define(FINGERPRINT, no_data, no_destroy, not_local);
	session_class = AIBinder_Class_define(SESSION, no_data, no_destroy, not_local);
	cb_class = AIBinder_Class_define(CALLBACK, no_data, no_destroy, session_callback);
	if (!AIBinder_associateClass(fp, fp_class)) {
		say("%s is not %s", service, FINGERPRINT);
		return 2;
	}
	cb = AIBinder_new(cb_class, NULL);
	AIBinder_markVintfStability(cb);

	in = begin(fp);
	AParcel_writeStrongBinder(in, cb);
	out = call(fp, F_CREATE_SESSION, in, "createSession");
	if (!out)
		return 2;
	AParcel_readStrongBinder(out, &session);
	AParcel_delete(out);
	if (!session || !AIBinder_associateClass(session, session_class)) {
		say("createSession returned no session");
		return 2;
	}
	say("session open");

	while (i < argc) {
		const char *step = argv[i++];
		struct bytes arg = { 0, NULL };

		if (!strcmp(step, "get") && i < argc) {
			struct text value = { "" };

			in = begin(session);
			AParcel_writeString(in, argv[i], (int32_t)strlen(argv[i]));
			out = call(session, S_GET_CONFIG, in, "getConfigValue");
			if (out) {
				AParcel_readString(out, &value, text_allocator);
				say("getConfigValue %s: \"%s\"", argv[i], value.data);
				AParcel_delete(out);
			}
			i++;
		} else if (!strcmp(step, "set") && i + 1 < argc) {
			in = begin(session);
			AParcel_writeString(in, argv[i], (int32_t)strlen(argv[i]));
			AParcel_writeString(in, argv[i + 1], (int32_t)strlen(argv[i + 1]));
			out = call(session, S_SET_CONFIG, in, "setConfigValue");
			if (out) {
				say("setConfigValue %s: ok", argv[i]);
				AParcel_delete(out);
			}
			i += 2;
		} else if (!strcmp(step, "open")) {
			call_bytes(session, S_OPEN_FRAMEWORK, NULL, "openFramework");
		} else if (!strcmp(step, "close")) {
			out = call(session, S_CLOSE_FRAMEWORK, begin(session), "closeFramework");
			if (out) {
				say("closeFramework: ok");
				AParcel_delete(out);
			}
		} else if (!strcmp(step, "calib") && i < argc) {
			parse_hex(argv[i++], &arg);
			call_bytes(session, S_CALIB_TEST, &arg, "calibTest");
		} else if (!strcmp(step, "calib32") && i < argc) {
			uint32_t n = (uint32_t)strtoul(argv[i++], NULL, 0);
			char hex[9];

			snprintf(hex, sizeof(hex), "%02x%02x%02x%02x", n & 0xff,
				 (n >> 8) & 0xff, (n >> 16) & 0xff, n >> 24);
			parse_hex(hex, &arg);
			if (i < argc && hex_value(argv[i][0]) >= 0 && strlen(argv[i]) % 2 == 0 &&
			    strcmp(argv[i], "wait"))
				parse_hex(argv[i++], &arg);
			say("calibTest command %u", n);
			call_bytes(session, S_CALIB_TEST, &arg, "calibTest");
		} else if (!strcmp(step, "process") && i < argc) {
			parse_hex(argv[i++], &arg);
			call_bytes(session, S_PROCESS_REQUEST, &arg, "processRequest");
		} else if (!strcmp(step, "wait") && i < argc) {
			sleep((unsigned)atoi(argv[i++]));
		} else {
			usage();
		}
		free(arg.data);
	}
	return 0;
}

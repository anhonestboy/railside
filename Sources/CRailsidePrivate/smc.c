#ifdef __APPLE__ // swift-linux-port: Apple-only C code, empty on Linux
#include "CRailsidePrivate.h"

#include <IOKit/IOKitLib.h>
#include <mach/mach.h>
#include <string.h>

// AppleSMC user client protocol (same layout used by smcFanControl, Stats, iStats).
// The struct must be exactly 80 bytes.
typedef struct { unsigned char major, minor, build, reserved; unsigned short release; } SNSMCVersion;
typedef struct { unsigned short version, length; unsigned int cpuPLimit, gpuPLimit, memPLimit; } SNSMCPLimit;
typedef struct { unsigned int dataSize; unsigned int dataType; unsigned char dataAttributes; } SNSMCKeyInfo;
typedef struct {
    unsigned int key;
    SNSMCVersion vers;
    SNSMCPLimit pLimitData;
    SNSMCKeyInfo keyInfo;
    unsigned char result;
    unsigned char status;
    unsigned char data8;
    unsigned int data32;
    unsigned char bytes[32];
} SNSMCParam;

_Static_assert(sizeof(SNSMCParam) == 80, "SMC param struct must be 80 bytes");

#define SN_SMC_SELECTOR 2
#define SN_SMC_READ_BYTES 5
#define SN_SMC_READ_KEYINFO 9

static io_connect_t sn_smc_connection = 0;

static int sn_smc_open(void) {
    if (sn_smc_connection) return 1;
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return 0;
    kern_return_t result = IOServiceOpen(service, mach_task_self(), 0, &sn_smc_connection);
    IOObjectRelease(service);
    if (result != KERN_SUCCESS) { sn_smc_connection = 0; return 0; }
    return 1;
}

static unsigned int sn_fourcc(const char *s) {
    return ((unsigned int)(unsigned char)s[0] << 24) | ((unsigned int)(unsigned char)s[1] << 16) |
           ((unsigned int)(unsigned char)s[2] << 8) | (unsigned int)(unsigned char)s[3];
}

static int sn_smc_call(SNSMCParam *input, SNSMCParam *output) {
    size_t outputSize = sizeof(SNSMCParam);
    kern_return_t result = IOConnectCallStructMethod(sn_smc_connection, SN_SMC_SELECTOR,
                                                     input, sizeof(SNSMCParam), output, &outputSize);
    return (result == KERN_SUCCESS && output->result == 0) ? 0 : -1;
}

int sn_smc_read(const char *key, double *value) {
    if (!key || strlen(key) != 4 || !value) return -1;
    if (!sn_smc_open()) return -2;

    SNSMCParam input, output;
    memset(&input, 0, sizeof input);
    memset(&output, 0, sizeof output);
    input.key = sn_fourcc(key);
    input.data8 = SN_SMC_READ_KEYINFO;
    if (sn_smc_call(&input, &output) != 0) return -3;

    unsigned int size = output.keyInfo.dataSize;
    unsigned int type = output.keyInfo.dataType;
    if (size == 0 || size > 32) return -4;

    memset(&input, 0, sizeof input);
    memset(&output, 0, sizeof output);
    input.key = sn_fourcc(key);
    input.keyInfo.dataSize = size;
    input.data8 = SN_SMC_READ_BYTES;
    if (sn_smc_call(&input, &output) != 0) return -5;

    const unsigned char *b = output.bytes;
    if (type == sn_fourcc("flt ") && size == 4) {
        float f;
        memcpy(&f, b, 4); // little endian on both arm64 and x86_64
        *value = f;
    } else if (type == sn_fourcc("fpe2") && size == 2) {
        *value = (double)((b[0] << 8) | b[1]) / 4.0;
    } else if (type == sn_fourcc("sp78") && size == 2) {
        *value = (double)(short)((b[0] << 8) | b[1]) / 256.0;
    } else if (type == sn_fourcc("fp88") && size == 2) {
        *value = (double)((b[0] << 8) | b[1]) / 256.0;
    } else if (type == sn_fourcc("ui8 ") || type == sn_fourcc("si8 ")) {
        *value = type == sn_fourcc("si8 ") ? (double)(signed char)b[0] : (double)b[0];
    } else if (type == sn_fourcc("ui16") || type == sn_fourcc("si16")) {
        unsigned short v = (unsigned short)((b[0] << 8) | b[1]);
        *value = type == sn_fourcc("si16") ? (double)(short)v : (double)v;
    } else if (type == sn_fourcc("ui32")) {
        *value = (double)(((unsigned int)b[0] << 24) | ((unsigned int)b[1] << 16) | ((unsigned int)b[2] << 8) | b[3]);
    } else {
        return -6;
    }
    return 0;
}
#endif /* __APPLE__ */

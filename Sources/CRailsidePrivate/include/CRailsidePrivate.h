#ifdef __APPLE__ // swift-linux-port: Apple-only C code, empty on Linux
#ifndef CRAILSIDE_PRIVATE_H
#define CRAILSIDE_PRIVATE_H

#include <stdint.h>

typedef struct {
    char name[64];
    double celsius;
} SNTemperatureReading;

/// Reads every HID temperature sensor exposed by the SoC (Apple Silicon).
/// Writes at most `maxCount` readings into `out`.
/// Returns the number of readings written, or -1 if the HID event system is unavailable.
int sn_read_hid_temperatures(SNTemperatureReading *out, int maxCount);

/// Reads a numeric SMC key (e.g. "F0Ac" fan RPM, "PSTR" system power, "TC0P" Intel CPU temp).
/// Decodes flt, fpe2, sp78, fp88, ui8/16/32 and si8/16. Returns 0 on success.
int sn_smc_read(const char *key, double *value);

#endif
#endif /* __APPLE__ */

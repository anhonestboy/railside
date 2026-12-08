#ifdef __APPLE__ // swift-linux-port: Apple-only C code, empty on Linux
#include "CRailsidePrivate.h"

#include <CoreFoundation/CoreFoundation.h>
#include <string.h>

// Private IOKit HID event system API. Stable since macOS 10.x and used by most
// open source monitors (Stats, eul, iStats...). Not allowed on the Mac App Store,
// which is one of the reasons Railside ships via Homebrew instead.
typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;

extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator);
extern int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client, CFDictionaryRef match);
extern CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef client);
extern IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef service, int64_t type, int32_t options, int64_t timestamp);
extern CFTypeRef IOHIDServiceClientCopyProperty(IOHIDServiceClientRef service, CFStringRef property);
extern double IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);

#define SN_HID_EVENT_TYPE_TEMPERATURE 15
#define SN_HID_EVENT_FIELD_BASE(type) ((type) << 16)

static IOHIDEventSystemClientRef sn_temperature_client(void) {
    static IOHIDEventSystemClientRef client = NULL;
    if (client) return client;

    client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
    if (!client) return NULL;

    // Usage page 0xff00 / usage 5 = AppleVendor temperature sensors.
    int page = 0xff00, usage = 5;
    CFNumberRef pageRef = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &page);
    CFNumberRef usageRef = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &usage);
    const void *keys[] = { CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage") };
    const void *values[] = { pageRef, usageRef };
    CFDictionaryRef match = CFDictionaryCreate(kCFAllocatorDefault, keys, values, 2,
                                               &kCFTypeDictionaryKeyCallBacks,
                                               &kCFTypeDictionaryValueCallBacks);
    IOHIDEventSystemClientSetMatching(client, match);
    CFRelease(match);
    CFRelease(pageRef);
    CFRelease(usageRef);
    return client;
}

int sn_read_hid_temperatures(SNTemperatureReading *out, int maxCount) {
    IOHIDEventSystemClientRef client = sn_temperature_client();
    if (!client) return -1;

    CFArrayRef services = IOHIDEventSystemClientCopyServices(client);
    if (!services) return 0;

    int written = 0;
    CFIndex count = CFArrayGetCount(services);
    for (CFIndex i = 0; i < count && written < maxCount; i++) {
        IOHIDServiceClientRef service = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(services, i);
        if (!service) continue;

        IOHIDEventRef event = IOHIDServiceClientCopyEvent(service, SN_HID_EVENT_TYPE_TEMPERATURE, 0, 0);
        if (!event) continue;
        double celsius = IOHIDEventGetFloatValue(event, SN_HID_EVENT_FIELD_BASE(SN_HID_EVENT_TYPE_TEMPERATURE));
        CFRelease((CFTypeRef)event);
        if (celsius <= 0 || celsius > 150) continue;

        SNTemperatureReading *reading = &out[written];
        memset(reading->name, 0, sizeof(reading->name));
        CFTypeRef product = IOHIDServiceClientCopyProperty(service, CFSTR("Product"));
        if (product) {
            if (CFGetTypeID(product) == CFStringGetTypeID()) {
                CFStringGetCString((CFStringRef)product, reading->name, sizeof(reading->name), kCFStringEncodingUTF8);
            }
            CFRelease(product);
        }
        reading->celsius = celsius;
        written++;
    }
    CFRelease(services);
    return written;
}
#endif /* __APPLE__ */

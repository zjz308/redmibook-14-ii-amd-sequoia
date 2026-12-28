#include "RegistryProbe.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>

enum { kVendor = 0x0cb5, kProduct = 0xc547, kLocation = 0x60400000 };

static CFMutableDictionaryRef CopyProperties(io_registry_entry_t entry) {
    CFMutableDictionaryRef properties = NULL;
    if (IORegistryEntryCreateCFProperties(entry, &properties, kCFAllocatorDefault, 0)
            != KERN_SUCCESS) {
        if (properties) CFRelease(properties);
        return NULL;
    }
    return properties;
}

static bool ReadUnsigned(CFTypeRef value, uint32_t *out) {
    int64_t number = 0;
    if (value == NULL || CFGetTypeID(value) != CFNumberGetTypeID() ||
        CFNumberIsFloatType((CFNumberRef)value) ||
        !CFNumberGetValue((CFNumberRef)value, kCFNumberSInt64Type, &number) ||
        number < 0 || number > UINT32_MAX) {
        return false;
    }
    *out = (uint32_t)number;
    return true;
}

static bool IsNumber(CFDictionaryRef properties, CFStringRef key, uint32_t expected) {
    uint32_t value;
    return ReadUnsigned(CFDictionaryGetValue(properties, key), &value) && value == expected;
}

static bool IsTrue(CFDictionaryRef properties, CFStringRef key) {
    return CFDictionaryGetValue(properties, key) == kCFBooleanTrue;
}

// IOServiceGetMatchingServices consumes the top-level dictionary even on error.
static io_iterator_t FindCandidateDevices(void) {
    CFMutableDictionaryRef match = IOServiceMatching("IOUSBHostDevice");
    if (!match) return IO_OBJECT_NULL;
    const int32_t vendor = kVendor, product = kProduct, location = kLocation;
    CFNumberRef v = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &vendor);
    CFNumberRef p = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &product);
    CFNumberRef loc = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &location);
    io_iterator_t devices = IO_OBJECT_NULL;
    if (v && p && loc) {
        const void *keys[] = {CFSTR("idVendor"), CFSTR("idProduct"), CFSTR("locationID")};
        const void *values[] = {v, p, loc};
        CFDictionaryRef filter = CFDictionaryCreate(kCFAllocatorDefault, keys, values, 3,
                &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        if (filter) {
            CFDictionarySetValue(match, CFSTR(kIOPropertyMatchKey), filter);
            CFRelease(filter);
            kern_return_t result = IOServiceGetMatchingServices(kIOMainPortDefault, match, &devices);
            match = NULL;
            if (result != KERN_SUCCESS && devices != IO_OBJECT_NULL) {
                IOObjectRelease(devices);
                devices = IO_OBJECT_NULL;
            }
        }
    }
    if (v) CFRelease(v);
    if (p) CFRelease(p);
    if (loc) CFRelease(loc);
    if (match) CFRelease(match);
    return devices;
}

static bool QuietDevice(io_service_t service) {
    uint32_t busy = 0;
    return IOServiceGetBusyState(service, &busy) == KERN_SUCCESS && busy == 0;
}

static bool DriverReady(io_registry_entry_t device) {
    CFMutableDictionaryRef properties = CopyProperties(device);
    if (!properties) return false;

    CFTypeRef firmware = CFDictionaryGetValue(properties, CFSTR("fw_name"));
    bool ready = IsNumber(properties, CFSTR("idVendor"), kVendor) &&
                 IsNumber(properties, CFSTR("idProduct"), kProduct) &&
                 IsNumber(properties, CFSTR("locationID"), kLocation) &&
                 IsTrue(properties, CFSTR("Built-In")) &&
                 IsTrue(properties, CFSTR("FirmwareLoaded")) &&
                 IsTrue(properties, CFSTR("RealtekFirmwareLoaded")) &&
                 IsNumber(properties, CFSTR("kUSBCurrentConfiguration"), 1) &&
                 firmware && CFGetTypeID(firmware) == CFStringGetTypeID() &&
                 CFStringCompare((CFStringRef)firmware, CFSTR("rtl8822cu_fw.bin"), 0) == kCFCompareEqualTo;
    CFRelease(properties);
    return ready;
}

static unsigned BluetoothdOwner(io_registry_entry_t entry) {
    io_name_t name;
    if (IORegistryEntryGetNameInPlane(entry, kIOServicePlane, name) != KERN_SUCCESS ||
        strcmp(name, "bluetoothd") != 0) return 0;

    CFTypeRef owner = IORegistryEntryCreateCFProperty(entry, CFSTR("IOUserClientCreator"),
                                                    kCFAllocatorDefault, 0);
    char text[80];
    bool hasOwnerString = owner && CFGetTypeID(owner) == CFStringGetTypeID() &&
                          CFStringGetCString((CFStringRef)owner, text, sizeof(text),
                                             kCFStringEncodingASCII);
    if (owner) CFRelease(owner);
    if (!hasOwnerString || strncmp(text, "pid ", 4) != 0 || text[4] < '1' || text[4] > '9')
        return 0;

    char *end;
    unsigned long pid = strtoul(text + 4, &end, 10);
    return pid > 0 && pid <= INT_MAX && strcmp(end, ", bluetoothd") == 0 ? (unsigned)pid : 0;
}

static bool RecordOwner(unsigned pid, unsigned *previous) {
    if (!pid || (*previous && *previous != pid)) return false;
    *previous = pid;
    return true;
}

static bool ReadInterface(io_registry_entry_t interface, RB14RegistryState *state,
                          unsigned *interfaceMask, unsigned *bluetoothdPid) {
    CFMutableDictionaryRef properties = CopyProperties(interface);
    if (!properties) return false;
    uint32_t number;
    bool numberKnown = ReadUnsigned(CFDictionaryGetValue(properties, CFSTR("bInterfaceNumber")),
                                    &number);
    bool idlePolicy = CFDictionaryContainsKey(properties, CFSTR("IdlePolicyMs"));
    CFRelease(properties);
    if (!numberKnown || number > 1 || (*interfaceMask & (1u << number))) return false;

    io_iterator_t children = IO_OBJECT_NULL;
    if (IORegistryEntryGetChildIterator(interface, kIOServicePlane, &children) != KERN_SUCCESS ||
        children == IO_OBJECT_NULL) return false;

    bool valid = true;
    bool claimed = false;
    bool owned = false;
    io_registry_entry_t client;
    while ((client = IOIteratorNext(children)) != IO_OBJECT_NULL) {
        io_name_t type;
        if (IOObjectGetClass(client, type) != KERN_SUCCESS) {
            valid = false;
        } else if (strcmp(type, "AppleUSBHostInterfaceUserClient") == 0) {
            unsigned pid = BluetoothdOwner(client);
            if (pid) {
                if (owned || !RecordOwner(pid, bluetoothdPid)) valid = false;
                owned = true;
            } else {
                claimed = true;
            }
        } else {
            claimed = true;
        }
        IOObjectRelease(client);
        if (!valid) break;
    }
    valid = valid && IOIteratorIsValid(children);
    IOObjectRelease(children);
    if (!valid) return false;

    *interfaceMask |= 1u << number;
    ++state->interfaces;
    if (idlePolicy) ++state->idlePolicyInterfaces;
    if (owned) ++state->clients;
    if (claimed) ++state->claimedInterfaces;
    return true;
}

static RB14RegistryState ReadDevice(io_registry_entry_t device) {
    RB14RegistryState state = {0};
    if (IORegistryEntryGetRegistryEntryID(device, &state.entry) != KERN_SUCCESS ||
        !state.entry || !DriverReady(device) || !QuietDevice(device)) {
        return (RB14RegistryState){0};
    }

    io_iterator_t children = IO_OBJECT_NULL;
    if (IORegistryEntryGetChildIterator(device, kIOServicePlane, &children) != KERN_SUCCESS ||
        children == IO_OBJECT_NULL) return (RB14RegistryState){0};

    bool valid = true;
    unsigned interfaceOwner = 0, deviceOwner = 0, interfaceMask = 0;
    io_registry_entry_t child;
    while ((child = IOIteratorNext(children)) != IO_OBJECT_NULL) {
        io_name_t type;
        if (IOObjectGetClass(child, type) != KERN_SUCCESS) {
            valid = false;
        } else if (IOObjectConformsTo(child, "IOUSBHostInterface")) {
            // macOS can expose these as IOUSBInterface via IOClassNameOverride.
            valid = ReadInterface(child, &state, &interfaceMask, &interfaceOwner);
        } else if (strcmp(type, "AppleUSBHostDeviceUserClient") == 0) {
            unsigned pid = BluetoothdOwner(child);
            if (pid) valid = RecordOwner(pid, &deviceOwner);
        }
        IOObjectRelease(child);
        if (!valid) break;
    }

    valid = valid && IOIteratorIsValid(children) && interfaceMask == 3 &&
            (!interfaceOwner || !deviceOwner || interfaceOwner == deviceOwner);
    IOObjectRelease(children);
    if (!valid || !QuietDevice(device)) return (RB14RegistryState){0};
    state.ready = true;
    state.seenByBluetoothd = deviceOwner != 0;
    return state;
}

RB14RegistryState RB14ReadBluetoothRegistry(void) {
    io_iterator_t devices = FindCandidateDevices();
    if (devices == IO_OBJECT_NULL) return (RB14RegistryState){0};

    RB14RegistryState state = {0};
    io_registry_entry_t device = IOIteratorNext(devices);
    if (device != IO_OBJECT_NULL) {
        // Multiple matches are ambiguous while an old registry object is being removed.
        io_registry_entry_t duplicate = IOIteratorNext(devices);
        if (duplicate != IO_OBJECT_NULL) {
            IOObjectRelease(duplicate);
        } else {
            state = ReadDevice(device);
        }
        IOObjectRelease(device);
    }
    bool valid = IOIteratorIsValid(devices);
    IOObjectRelease(devices);
    return valid ? state : (RB14RegistryState){0};
}

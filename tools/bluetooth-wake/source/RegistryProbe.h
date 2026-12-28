#pragma once
#include <stdbool.h>
#include <stdint.h>

typedef struct {
    uint64_t entry;
    unsigned interfaces;
    unsigned clients;
    unsigned idlePolicyInterfaces;
    unsigned claimedInterfaces;
    bool ready;
    bool seenByBluetoothd;
} RB14RegistryState;

// When ready is false, counts and the entry do not authorize recovery.
RB14RegistryState RB14ReadBluetoothRegistry(void);

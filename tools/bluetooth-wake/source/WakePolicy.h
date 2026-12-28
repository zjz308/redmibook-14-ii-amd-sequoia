#pragma once
#include <stdbool.h>
#include <stdint.h>
#include "RegistryProbe.h"

typedef struct {
    uint64_t lastWake;
    uint64_t generation;
    bool sleeping;
    bool armed;
} RB14WakeState;

static inline void RB14BeginSleep(RB14WakeState *state, bool wasOn) {
    if (state->sleeping) return;
    state->generation++;
    state->sleeping = true;
    state->armed = wasOn;
}

static inline bool RB14BeginWake(RB14WakeState *state, uint64_t wake) {
    if (!wake || wake == state->lastWake) return false;
    state->lastWake = wake;
    bool shouldCheck = state->sleeping && state->armed;
    state->sleeping = false;
    state->armed = false;
    return shouldCheck;
}

static inline bool RB14IsCurrentWake(RB14WakeState state, uint64_t generation,
                                    uint64_t wake, bool console, bool enabled) {
    return !state.sleeping && generation == state.generation && wake &&
           wake == state.lastWake && console && enabled;
}

static inline bool RB14ShouldRecover(RB14RegistryState state, bool powerOn, bool controllerOn) {
    return powerOn && controllerOn && state.entry && state.ready &&
           state.seenByBluetoothd && state.interfaces == 2 && state.clients == 0 &&
           state.claimedInterfaces == 0 && state.idlePolicyInterfaces == 0;
}

static inline bool RB14Healthy(RB14RegistryState state, bool powerOn, bool controllerOn) {
    return powerOn && controllerOn && state.entry && state.ready &&
           state.seenByBluetoothd && state.interfaces == 2 && state.clients == 2;
}

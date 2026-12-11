#include "BrimProbeHooks.h"

// Read by the trampolines in Trampolines.S.
uintptr_t brim_probe_originals[BRIM_PROBE_SLOTS];
uintptr_t brim_probe_throws[BRIM_PROBE_SLOTS];
brim_probe_create_callback brim_probe_on_create;

extern void brim_probe_trampoline_0(void);
extern void brim_probe_trampoline_1(void);
extern void brim_probe_trampoline_2(void);
extern void brim_probe_trampoline_3(void);
extern void brim_probe_trampoline_4(void);
extern void brim_probe_trampoline_5(void);
extern void brim_probe_trampoline_6(void);
extern void brim_probe_trampoline_7(void);

static void (*const trampolines[BRIM_PROBE_SLOTS])(void) = {
    brim_probe_trampoline_0, brim_probe_trampoline_1, brim_probe_trampoline_2, brim_probe_trampoline_3,
    brim_probe_trampoline_4, brim_probe_trampoline_5, brim_probe_trampoline_6, brim_probe_trampoline_7,
};

void brim_probe_set_create_callback(brim_probe_create_callback callback) {
    __atomic_store_n(&brim_probe_on_create, callback, __ATOMIC_RELEASE);
}

uintptr_t brim_probe_route(long slot, uintptr_t original, int throws) {
    if (slot < 0 || slot >= BRIM_PROBE_SLOTS) return 0;
    brim_probe_throws[slot] = throws ? 1 : 0;
    __atomic_store_n(&brim_probe_originals[slot], original, __ATOMIC_RELEASE);
    return (uintptr_t)trampolines[slot];
}

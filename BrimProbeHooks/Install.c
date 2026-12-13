#include "BrimProbeHooks.h"

#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <stdlib.h>
#include <string.h>

static brim_probe_rebinder process_rebinder;
static const char *app_bundle;
static const char *own_image;
static int installed;

brim_probe_rebinder *brim_probe_process_rebinder(void) {
    return &process_rebinder;
}

int brim_probe_hook(brim_probe_rebinder *rebinder, const char *symbol, long slot, int throws) {
    // Once installed, images already patched wouldn't get a new slot.
    if (rebinder == NULL || (rebinder == &process_rebinder && __atomic_load_n(&installed, __ATOMIC_ACQUIRE))) return -1;
    // Checked before routing, so a taken slot keeps the original it was routed to.
    if (slot < 0 || slot >= BRIM_PROBE_SLOTS || rebinder->targets[slot] != 0) return -1;
    uintptr_t original = symbol == NULL ? 0 : (uintptr_t)dlsym(RTLD_DEFAULT, symbol);
    if (original == 0) return -2;
    return brim_probe_prepare_target(rebinder, original, slot, brim_probe_route(slot, original, throws));
}

static void patch_if_app_image(const struct mach_header *header, intptr_t slide) {
    Dl_info info;
    if (dladdr(header, &info) == 0 || !brim_probe_is_app_image(info.dli_fname, app_bundle, own_image)) return;
    brim_probe_patch_image(&process_rebinder, (const struct mach_header_64 *)header, slide);
}

int brim_probe_install(const char *bundle) {
    if (bundle == NULL || __atomic_exchange_n(&installed, 1, __ATOMIC_ACQ_REL)) return -1;
    app_bundle = strdup(bundle);
    if (app_bundle == NULL) return -1;
    Dl_info own;
    if (dladdr((const void *)brim_probe_install, &own) != 0) own_image = own.dli_fname;
    // dyld calls back at once for every image already loaded, then for each one loaded later.
    _dyld_register_func_for_add_image(patch_if_app_image);
    return 0;
}

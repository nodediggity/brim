#ifndef BRIM_PROBE_HOOKS_H
#define BRIM_PROBE_HOOKS_H

#include <mach-o/loader.h>
#include <stdint.h>

/// How many functions the probe can rebind: one trampoline each.
#define BRIM_PROBE_SLOTS 8

/// The functions a rebinder redirects, slot by slot, and how many pointers it has rewritten for each.
typedef struct {
    uintptr_t targets[BRIM_PROBE_SLOTS];
    uintptr_t replacements[BRIM_PROBE_SLOTS];
    long patched[BRIM_PROBE_SLOTS];
} brim_probe_rebinder;

/// Resolves `symbol` with `dlsym` and redirects it to `replacement` in `slot`.
/// Returns 0, or -1 for a slot out of range or already taken, or a symbol not found.
int brim_probe_prepare(brim_probe_rebinder *rebinder, const char *symbol, long slot, uintptr_t replacement);

/// Whether the image at `path` is the app's: under `bundle` followed by `/`, and not `own`, the probe's.
int brim_probe_is_app_image(const char *path, const char *bundle, const char *own);

/// Rewrites the image's imported-symbol pointers to the prepared targets, re-checking each just before
/// writing it, and leaves `__DATA_CONST` read-only again.
void brim_probe_patch_image(brim_probe_rebinder *rebinder, const struct mach_header_64 *header, intptr_t slide);

/// Pointers rewritten for `slot` so far.
long brim_probe_patched(const brim_probe_rebinder *rebinder, long slot);

#endif

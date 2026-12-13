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

/// Redirects `target` to `replacement` in `slot`.
/// Returns 0, or -1 for a slot out of range or already taken, or no target.
int brim_probe_prepare_target(brim_probe_rebinder *rebinder, uintptr_t target, long slot, uintptr_t replacement);

/// Whether the image at `path` is the app's: under `bundle` followed by `/`, and not `own`, the probe's.
int brim_probe_is_app_image(const char *path, const char *bundle, const char *own);

/// Rewrites the image's imported-symbol pointers to the prepared targets, re-checking each just before
/// writing it, and leaves `__DATA_CONST` read-only again.
void brim_probe_patch_image(brim_probe_rebinder *rebinder, const struct mach_header_64 *header, intptr_t slide);

/// Pointers rewritten for `slot` so far.
long brim_probe_patched(const brim_probe_rebinder *rebinder, long slot);

/// Called by a trampoline, on the thread that called its function, with what the function returned and
/// the trampoline's slot; not called when a throwing function threw.
typedef void (*brim_probe_create_callback)(void *object, long slot);

/// Sets the trampolines' callback; set it before any function is routed through them.
void brim_probe_set_create_callback(brim_probe_create_callback callback);

/// Routes `slot`'s trampoline to `original`, a function that throws Swift errors when `throws` is set.
/// Returns the trampoline's address, or 0 for a slot out of range.
uintptr_t brim_probe_route(long slot, uintptr_t original, int throws);

/// The rebinder `brim_probe_install` patches the app's images with.
brim_probe_rebinder *brim_probe_process_rebinder(void);

/// Prepares `rebinder` to route `symbol` through `slot`'s trampoline, a function that throws Swift errors
/// when `throws` is set. Returns 0; -2 for a symbol not found, leaving the trampoline as it was; or -1 for
/// a slot out of range or already taken, or the process's rebinder once installed.
int brim_probe_hook(brim_probe_rebinder *rebinder, const char *symbol, long slot, int throws);

/// Patches the app's images under `bundle` with the process's rebinder: those loaded now, before it
/// returns, and any loaded later, on whichever thread loads them. Never the probe's own image.
/// Returns 0, or -1 when it was already installed or `bundle` is missing.
int brim_probe_install(const char *bundle);

/// Called at every untyped Swift throw, on the throwing thread, with the error's box, before it unwinds.
typedef void (*brim_probe_throw_callback)(void *error);

/// The Swift runtime's variable holding its throw handler, or NULL when it has none.
void *brim_probe_swift_throw_hook(void);

/// Sets the error hook's callback; it isn't called for a NULL error.
void brim_probe_set_throw_callback(brim_probe_throw_callback callback);

/// Puts the error hook in `hook`, a variable holding a throw handler, chaining to the handler already there,
/// which is called first. Once per process. Returns 0, or -1 when `hook` is NULL, it was already installed,
/// or the handler changed while it was being installed.
int brim_probe_install_throw_hook(void *hook);

#endif

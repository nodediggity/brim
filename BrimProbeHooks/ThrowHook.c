#include "BrimProbeHooks.h"

#include <dlfcn.h>
#include <stdatomic.h>

typedef void (*throw_handler)(void *error);

static throw_handler previous_handler;
static _Atomic(brim_probe_throw_callback) throw_callback;
static atomic_int installed;

static void will_throw(void *error) {
    if (previous_handler != NULL) previous_handler(error);
    brim_probe_throw_callback callback = atomic_load_explicit(&throw_callback, memory_order_acquire);
    if (error != NULL && callback != NULL) callback(error);
}

void *brim_probe_swift_throw_hook(void) {
    return dlsym(RTLD_DEFAULT, "_swift_willThrow");
}

void brim_probe_set_throw_callback(brim_probe_throw_callback callback) {
    atomic_store_explicit(&throw_callback, callback, memory_order_release);
}

int brim_probe_install_throw_hook(void *hook) {
    if (hook == NULL || atomic_exchange(&installed, 1)) return -1;
    // The runtime's is a lock-free atomic function pointer, so it has a pointer's layout.
    _Atomic(throw_handler) *handler = hook;
    // Read before publishing the hook, so a concurrent throw never chains to a stale handler.
    previous_handler = atomic_load_explicit(handler, memory_order_acquire);
    throw_handler expected = previous_handler;
    return atomic_compare_exchange_strong_explicit(handler, &expected, will_throw, memory_order_acq_rel, memory_order_acquire) ? 0 : -1;
}

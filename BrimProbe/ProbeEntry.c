extern void brim_probe_start(void);

// dyld runs this on the main thread before the app's own code.
__attribute__((constructor)) static void brim_probe_entry(void) {
    brim_probe_start();
}

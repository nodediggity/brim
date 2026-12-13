#include "BrimProbeHooks.h"

#include <dlfcn.h>
#include <mach/mach.h>
#include <string.h>

int brim_probe_prepare(brim_probe_rebinder *rebinder, const char *symbol, long slot, uintptr_t replacement) {
    if (symbol == NULL) return -1;
    return brim_probe_prepare_target(rebinder, (uintptr_t)dlsym(RTLD_DEFAULT, symbol), slot, replacement);
}

int brim_probe_prepare_target(brim_probe_rebinder *rebinder, uintptr_t target, long slot, uintptr_t replacement) {
    if (rebinder == NULL || target == 0 || slot < 0 || slot >= BRIM_PROBE_SLOTS || rebinder->targets[slot] != 0) {
        return -1;
    }
    rebinder->targets[slot] = target;
    rebinder->replacements[slot] = replacement;
    return 0;
}

int brim_probe_is_app_image(const char *path, const char *bundle, const char *own) {
    if (path == NULL || bundle == NULL) return 0;
    size_t length = strlen(bundle);
    // Followed by `/`, so a sibling such as `App.app2` doesn't match.
    if (strncmp(path, bundle, length) != 0 || path[length] != '/') return 0;
    return own == NULL || strcmp(path, own) != 0;
}

long brim_probe_patched(const brim_probe_rebinder *rebinder, long slot) {
    if (rebinder == NULL || slot < 0 || slot >= BRIM_PROBE_SLOTS) return 0;
    return __atomic_load_n(&rebinder->patched[slot], __ATOMIC_RELAXED);
}

static int is_pointer_section(const struct section_64 *section) {
    return strncmp(section->sectname, "__got", 16) == 0
        || strncmp(section->sectname, "__auth_got", 16) == 0
        || strncmp(section->sectname, "__la_symbol_ptr", 16) == 0;
}

static long slot_for(const brim_probe_rebinder *rebinder, uintptr_t value) {
    if (value == 0) return -1;
    for (long slot = 0; slot < BRIM_PROBE_SLOTS; slot++) {
        if (rebinder->targets[slot] == value) return slot;
    }
    return -1;
}

static void patch_section(brim_probe_rebinder *rebinder, int is_const, const struct section_64 *section, intptr_t slide) {
    uintptr_t *pointers = (uintptr_t *)(section->addr + (uintptr_t)slide);
    size_t count = section->size / sizeof(uintptr_t);
    for (size_t i = 0; i < count; i++) {
        long slot = slot_for(rebinder, pointers[i]);
        if (slot < 0) continue;
        vm_address_t address = (vm_address_t)&pointers[i];
        if (vm_protect(mach_task_self(), address, sizeof(uintptr_t), 0, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) != KERN_SUCCESS) {
            continue;
        }
        // Another thread may have rewritten it since it was read.
        if (pointers[i] == rebinder->targets[slot]) {
            pointers[i] = rebinder->replacements[slot];
            __atomic_fetch_add(&rebinder->patched[slot], 1, __ATOMIC_RELAXED);
        }
        if (is_const) {
            vm_protect(mach_task_self(), address, sizeof(uintptr_t), 0, VM_PROT_READ);
        }
    }
}

void brim_probe_patch_image(brim_probe_rebinder *rebinder, const struct mach_header_64 *header, intptr_t slide) {
    if (rebinder == NULL || header == NULL || header->magic != MH_MAGIC_64) return;
    const struct load_command *command = (const struct load_command *)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; i++) {
        if (command->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *segment = (const struct segment_command_64 *)command;
            int is_const = strncmp(segment->segname, "__DATA_CONST", 16) == 0;
            if (is_const || strncmp(segment->segname, "__DATA", 16) == 0) {
                const struct section_64 *section = (const struct section_64 *)(segment + 1);
                for (uint32_t s = 0; s < segment->nsects; s++, section++) {
                    if (is_pointer_section(section)) patch_section(rebinder, is_const, section, slide);
                }
            }
        }
        command = (const struct load_command *)((const char *)command + command->cmdsize);
    }
}

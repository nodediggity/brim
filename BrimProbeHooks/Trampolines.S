// One trampoline per slot. Each calls its slot's original with every argument register untouched: x0 to x7,
// x8 (the indirect result), x20 (Swift's self: the metatype, for an allocating initialiser) and x21 (Swift's
// error). So one trampoline serves any signature whose arguments fit in registers; its frame moves sp, so a
// function passing arguments on the stack must never be routed here. After the call it hands x0 and the
// slot to the callback, unless the slot throws and x21 says it threw, and returns the original's result:
// x0, or what it wrote through x8. The callback may change x1 to x7, so a function returning more in
// registers must never be routed here either.

#if !defined(__arm64__)
#error "The trampolines are arm64 only."
#endif

    .text

.macro TRAMPOLINE index
    .globl _brim_probe_trampoline_\index
    .p2align 2
_brim_probe_trampoline_\index:
    stp     x29, x30, [sp, #-32]!
    mov     x29, sp
    str     x19, [sp, #16]
    adrp    x16, _brim_probe_originals@PAGE
    add     x16, x16, _brim_probe_originals@PAGEOFF
    ldr     x16, [x16, #(\index * 8)]
    blr     x16
    adrp    x9, _brim_probe_throws@PAGE
    add     x9, x9, _brim_probe_throws@PAGEOFF
    ldr     x9, [x9, #(\index * 8)]
    cbz     x9, 1f
    cbnz    x21, 2f
1:
    adrp    x9, _brim_probe_on_create@PAGE
    ldr     x9, [x9, _brim_probe_on_create@PAGEOFF]
    cbz     x9, 2f
    mov     x19, x0
    mov     x1, #\index
    blr     x9
    mov     x0, x19
2:
    ldr     x19, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret
.endm

    TRAMPOLINE 0
    TRAMPOLINE 1
    TRAMPOLINE 2
    TRAMPOLINE 3
    TRAMPOLINE 4
    TRAMPOLINE 5
    TRAMPOLINE 6
    TRAMPOLINE 7

// A call whose registers the tests choose and read, since Swift can't set or read x8, x20 or x21.
// A record is x0 to x8, then x20, then x21: 11 words.

    .text

// brim_test_call(function, in, out): calls `function` with the registers in `in`, and stores the x0 and
// x21 it returns with in `out`.
    .globl _brim_test_call
    .p2align 2
_brim_test_call:
    stp     x29, x30, [sp, #-48]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    mov     x16, x0
    mov     x19, x1
    mov     x22, x2
    ldp     x0, x1, [x19, #0]
    ldp     x2, x3, [x19, #16]
    ldp     x4, x5, [x19, #32]
    ldp     x6, x7, [x19, #48]
    ldr     x8, [x19, #64]
    ldr     x20, [x19, #72]
    ldr     x21, [x19, #80]
    blr     x16
    str     x0, [x22, #0]
    str     x21, [x22, #80]
    ldp     x21, x22, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret

// brim_test_call_keeping(function, out): calls `function` with x19 and x22 to x28 holding 0x1919, 0x2222 to
// 0x2828, and stores in `out` what they hold after it, then x29 and sp after it and before it: 12 words.
    .globl _brim_test_call_keeping
    .p2align 2
_brim_test_call_keeping:
    stp     x29, x30, [sp, #-96]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    stp     x25, x26, [sp, #64]
    stp     x27, x28, [sp, #80]
    stp     x1, xzr, [sp, #-16]!
    mov     x9, sp
    stp     x29, x9, [x1, #80]
    mov     x16, x0
    mov     x19, #0x1919
    mov     x22, #0x2222
    mov     x23, #0x2323
    mov     x24, #0x2424
    mov     x25, #0x2525
    mov     x26, #0x2626
    mov     x27, #0x2727
    mov     x28, #0x2828
    mov     x21, xzr
    blr     x16
    // Through the frame, as sp is what's being checked.
    ldur    x9, [x29, #-16]
    stp     x19, x22, [x9, #0]
    stp     x23, x24, [x9, #16]
    stp     x25, x26, [x9, #32]
    stp     x27, x28, [x9, #48]
    mov     x10, sp
    stp     x29, x10, [x9, #64]
    mov     sp, x29
    ldp     x27, x28, [sp, #80]
    ldp     x25, x26, [sp, #64]
    ldp     x23, x24, [sp, #48]
    ldp     x21, x22, [sp, #32]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #96
    ret

// brim_test_original: records the registers it was called with in brim_test_seen, then returns
// brim_test_result in x0 and brim_test_error in x21.
    .globl _brim_test_original
    .p2align 2
_brim_test_original:
    adrp    x9, _brim_test_seen@PAGE
    add     x9, x9, _brim_test_seen@PAGEOFF
    stp     x0, x1, [x9, #0]
    stp     x2, x3, [x9, #16]
    stp     x4, x5, [x9, #32]
    stp     x6, x7, [x9, #48]
    str     x8, [x9, #64]
    stp     x20, x21, [x9, #72]
    adrp    x9, _brim_test_result@PAGE
    ldr     x0, [x9, _brim_test_result@PAGEOFF]
    adrp    x9, _brim_test_error@PAGE
    ldr     x21, [x9, _brim_test_error@PAGEOFF]
    ret

    .section __DATA,__data
    .p2align 3
    .globl _brim_test_seen
_brim_test_seen:
    .space 88
    .globl _brim_test_result
_brim_test_result:
    .quad 0
    .globl _brim_test_error
_brim_test_error:
    .quad 0

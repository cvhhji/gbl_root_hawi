.section .text.entry,"ax"
.global hawi_entry
.global hawi_original_pac
.global hawi_fallback_branch
hawi_entry:
    stp x29, x30, [sp, #-48]!
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    bl hawi_override
    cmn w0, #1
    b.eq hawi_fallback
    ldp x29, x30, [sp], #48
    ret
hawi_fallback:
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
hawi_original_pac:
    .word 0xd503237f
hawi_fallback_branch:
    b hawi_fallback_branch

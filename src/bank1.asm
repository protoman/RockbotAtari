; ==============================================================================
; Bank 1 - gameplay kernel
;
; 22 half-rows of 8 lines, 2-line resolution (88 pairs, Y = 87..0). Each
; half-row pulls its row id with PLA (SP points into RowIds) and shows that
; row's 40 pixel asymmetric playfield. Line A of a pair writes GRP0, line B
; GRP1; the value for the next line is left in A across WSYNC.
;
; The spare slot of each line:
;   pair   line A                line B
;    0     row change            ENAM1 (enemy shot)
;    1     ENAM0                 ENABL = ladder on
;    2     ENAM0                 COLUPF (colour bands)
;    3     ENAM0                 ENABL off (the gap gives the ladder rungs)
; Cycle counts are exact: change them only with tools/emu.py --timing.
; ==============================================================================
    BANK 1

    MAC PFWRITE         ; PFWRITE reg, table
        lda {2},x
        sta {1}
    ENDM

    MAC PFLEFT
        PFWRITE PF0, RowPF0L
        PFWRITE PF1, RowPF1L
        PFWRITE PF2, RowPF2L
    ENDM

    MAC PFFULL_A        ; right half needs 2 + 4 cycles of padding
        PFLEFT
        PFWRITE PF0, RowPF0R
        nop
        PFWRITE PF1, RowPF1R
        nop
        nop
        PFWRITE PF2, RowPF2R
    ENDM

    MAC PFFULL_B        ; same, the first padding steps to the next pair
        PFLEFT
        PFWRITE PF0, RowPF0R
        dey
        PFWRITE PF1, RowPF1R
        nop
        nop
        PFWRITE PF2, RowPF2R
    ENDM

    MAC OBJ             ; OBJ gfxPtr, maskPtr -> A
        lda ({1}),y
        and ({2}),y
    ENDM

    MAC MISSILE         ; MISSILE reg, maskPtr
        lda ({2}),y
        sta {1}
    ENDM

GameKernel subroutine
    tsx
    stx spSave
    ldx #<(RowIds-1)
    txs
    ldy #87
    lda #0
    sta COLUBK
    lda (colPtr),y
    sta COLUPF
    ldx #0
    sta WSYNC
    stx VBLANK
    OBJ p0g, p0m
    sta WSYNC
    jmp .row

.row
    ; ---- pair 0, line A
    sta GRP0
    pla
    tax
    PFLEFT
    PFWRITE PF0, RowPF0R
    PFWRITE PF1, RowPF1R
    PFWRITE PF2, RowPF2R
    txa                     ; row id 0 ends the picture
    bne .go
    jmp KernelEnd
.go
    OBJ p1g, p1m
    sta WSYNC
    ; ---- pair 0, line B
    sta GRP1
    PFFULL_B
    MISSILE ENAM1, m1m
    OBJ p0g, p0m
    sta WSYNC
    ; ---- pair 1, line A
    sta GRP0
    PFFULL_A
    MISSILE ENAM0, m0m
    OBJ p1g, p1m
    sta WSYNC
    ; ---- pair 1, line B
    sta GRP1
    PFFULL_B
    PFWRITE ENABL, RowBL
    OBJ p0g, p0m
    sta WSYNC
    ; ---- pair 2, line A
    sta GRP0
    PFFULL_A
    MISSILE ENAM0, m0m
    OBJ p1g, p1m
    sta WSYNC
    ; ---- pair 2, line B
    sta GRP1
    PFFULL_B
    lda (colPtr),y
    sta COLUPF
    OBJ p0g, p0m
    sta WSYNC
    ; ---- pair 3, line A
    sta GRP0
    PFFULL_A
    MISSILE ENAM0, m0m
    OBJ p1g, p1m
    sta WSYNC
    ; ---- pair 3, line B
    sta GRP1
    PFFULL_B
    lda #0
    sta ENABL
    OBJ p0g, p0m
    sta WSYNC
    jmp .row

; ------------------------------------------------------------------ HUD
; 15 lines: player bar on the left, boss bar on the right (score mode colours)
KernelEnd subroutine
    ldx spSave
    txs
    lda #0
    sta WSYNC
    sta GRP0
    sta GRP1
    sta ENAM0
    sta ENAM1
    sta ENABL
    sta PF0
    sta PF1
    sta PF2
    sta REFP0
    lda #$02                ; score mode: left = COLUP0, right = COLUP1
    sta CTRLPF
    lda #$44
    sta COLUP1
    sta WSYNC
    sta WSYNC
    sta WSYNC
    ldy #8
.bar
    sta WSYNC
    lda hud
    sta PF1
    lda hud+1
    sta PF2
    ldx #4
.wait
    dex
    bne .wait
    nop
    nop
    nop
    lda hud+2
    sta PF1
    lda hud+3
    nop
    sta PF2
    dey
    bne .bar
    sta WSYNC
    lda #0
    sta PF1
    sta PF2
    sta WSYNC
    sta WSYNC
    rts

; ------------------------------------------------------------------ data
    include "../gen/rows_kernel.inc"

; sprite masks: $FF in a window at index 88, zero elsewhere. Each page starts
; with 88 zeroes, which also covers the reads that run past the previous one.
    align 256
MaskP:
    ds 88, 0
    ds 8, $FF
    ds 160, 0
MaskM0:
    ds 88, 0
    ds 2, $FF
    ds 166, 0
MaskM1:
    ds 88, 0
    ds 4, $FF
    ds 164, 0

; playfield colour per line pair, index 0 = bottom. The bands change on the
; empty lower half of a map row. THEME bottom, middle, top
    MAC THEME
        ds 28, {1}
        ds 32, {2}
        ds 28, {3}
    ENDM

    align 256
Theme0:
    THEME $44, $26, $1A
    align 128
Theme1:
    THEME $84, $B4, $C8
    align 128
Theme2:
    THEME $62, $94, $A8
    align 128
Theme3:
    THEME $34, $54, $1C

    include "../gen/sprites.inc"

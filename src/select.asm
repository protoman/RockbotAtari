; ==============================================================================
; Bank 5 - the stage select screen: a 3x3 grid of boss portraits, the castle in
; the middle. Same tricks as the title: text is the 48 pixel two-player row, the
; portraits are the playfield rewritten twice a line (like the logo), with the
; colour changed between the three of them.
; ==============================================================================

; scratch: nothing else runs on this screen
sRow    = enRec         ; grid row being drawn
cA      = enRec+1       ; colours of the three portraits of a row
cB      = enRec+2
cC      = enRec+3
sLim    = enRec+4       ; end of the row's ten table lines
sSel    = enRec+5       ; level the text describes

    MAC SELTEXT         ; SELTEXT label
        lda #<{1}
        ldy #>{1}
        jsr SelSetText
    ENDM

    MAC SELLINE         ; one scanline of a portrait row, X = table line
        sta WSYNC               ; cycle 0
        lda cA
        sta COLUPF              ; first portrait's colour, still in blank
        lda SelPF0L,x
        sta PF0
        lda SelPF1L,x
        sta PF1
        lda SelPF2L,x
        sta PF2
        lda SelPF0R,x           ; the right half, once the left one is drawn
        sta PF0
        lda cB                  ; between portraits 1 and 2 (pixels 48-60)
        sta COLUPF
        lda SelPF1R,x
        sta PF1
        lda SelPF2R,x
        sta PF2
        sty COLUPF              ; between portraits 2 and 3 (pixels 100-112)
    ENDM

SelectKernel subroutine
    lda #227                ; expires mid-line, never on a line boundary
    sta TIM64T
    lda #0
    sta COLUBK
    sta GRP0
    sta GRP1
    sta ENAM0
    sta ENAM1
    sta ENABL
    sta REFP0
    sta REFP1
    sta PF0
    sta PF1
    sta PF2
    sta CTRLPF
    sta VBLANK              ; picture on
    ldx #8
    jsr SelBlank
    jsr SelSetupText
    lda #C_0E
    jsr SelTextColor
    lda timer               ; game over: the banner stays a while
    beq .head
    SELTEXT SxOver
    jmp .headDraw
.head
    SELTEXT SxSelect
.headDraw
    jsr SelDraw2x
    ldx #8
    jsr SelBlank

    ; ---- the grid, three rows of ten lines of three scanlines
    lda #0
    sta sRow
.grid
    ldx level               ; cursor: 0..8, row by row
    lda SelRowOf,x
    cmp sRow
    bne .away
    lda SelColOf,x
    clc
    adc #1                  ; the cursor is in this row: variant 1..3
    jmp .variant
.away
    lda #0
.variant
    ldx sRow
    clc
    adc SelBase,x
    cpx #1
    bne .block
    sta tmp                 ; the middle row shows a lock until all 8 are beaten
    jsr SelOpen
    tax
    lda tmp
    cpx #0
    bne .block
    clc
    adc #4
.block
    tax
    lda SelX,x
    sta tmp                 ; first line of this block
    clc
    adc #10
    sta sLim
    lda sRow                ; the three colours
    asl
    clc
    adc sRow
    tax
    lda SelGrid,x
    jsr SelColor
    sta cA
    lda SelGrid+1,x
    jsr SelColor
    sta cB
    lda SelGrid+2,x
    jsr SelColor
    sta cC
    ldx tmp
    ldy cC
.sub
    SELLINE
    SELLINE
    SELLINE
    inx
    cpx sLim
    beq .rowDone
    jmp .sub
.rowDone
    sta WSYNC
    lda #0
    sta PF0
    sta PF1
    sta PF2
    inc sRow
    lda sRow
    cmp #3
    beq .text
    ldx #4
    jsr SelBlank
    jmp .grid

    ; ---- what the cursor is on
.text
    ldx #9
    jsr SelBlank
    jsr SelSetupText
    ldx level
    lda SelGrid,x
    cmp #9
    bne .level
    lda room                ; the castle: the stage it would start (logic.asm)
.level
    sta sSel
    tax
    cpx #9
    bcc .normal
    jsr SelOpen
    bne .normal
    lda #C_06               ; the castle waits for all eight
    jsr SelTextColor
    SELTEXT SxLocked
    jsr SelDraw2x
    ldx #6
    jsr SelBlank
    lda #C_1C
    jsr SelTextColor
    SELTEXT SxBeat
    jsr SelDraw1x
    jmp SelDone
.normal
    cpx #9
    bcc .color
    ldx #9
.color
    lda SelColors,x
    jsr SelTextColor
    ldx sSel
    lda SelNameLo,x
    ldy SelNameHi,x
    jsr SelSetText
    jsr SelDraw2x
    ldx #6
    jsr SelBlank
    lda #C_1C
    jsr SelTextColor
    ldx sSel
    cpx #9
    bcs .sub2
    txa
    tay
    jsr SelBeaten
    beq .sub2
    SELTEXT SxDone
    jmp .small
.sub2
    lda SelSubLo,x
    ldy SelSubHi,x
    jsr SelSetText
.small
    jsr SelDraw1x
    ; falls into SelDone

SelDone subroutine
.wait
    lda INTIM
    bne .wait
    sta WSYNC
    sta WSYNC
    rts

; A = level -> A = the portrait's colour: its weapon's, dull when beaten (or
; for the castle while locked). X is kept.
SelColor subroutine
    tay
    cpy #9
    beq .castle
    jsr SelBeaten
    bne .dim
    lda SelColors,y
    rts
.castle
    jsr SelOpen
    beq .dim
    lda #C_0E
    rts
.dim
    lda #C_06
    rts

; Y = a stage (0..7): A is not 0 when it is beaten
SelBeaten subroutine
    lda SelBit,y
    and beaten
    rts

; the castle opens with the eight bosses: Z set while it is locked
SelOpen subroutine
    lda beaten
    cmp #$FF
    bne .locked
    lda beaten+1
    and #1                  ; the intro stage
    rts
.locked
    lda #0
    rts

SelBlank subroutine
.l
    sta WSYNC
    dex
    bne .l
    rts

SelTextColor subroutine
    sta COLUP0
    sta COLUP1
    rts

SelSetText subroutine
    TEXTPTRS
    rts

SelSetupText subroutine
    lda #3
    sta NUSIZ0
    sta NUSIZ1
    sta VDELP0
    sta VDELP1
    sta WSYNC
    sec
    nop
    lda #52
    ldx #0
    jsr SelPos
    lda #60
    inx
    jsr SelPos
    sta WSYNC
    sta HMOVE
    rts

SelPos subroutine
    sta WSYNC
    sec
.div
    sbc #15
    bcs .div
    eor #7
    asl
    asl
    asl
    asl
    sta HMP0,x
    sta RESP0,x
    rts

SelDraw1x subroutine
    sta WSYNC
    TEXTLINE 4
    TEXTLINE 3
    TEXTLINE 2
    TEXTLINE 1
    TEXTLINE 0
    jmp SelClear

SelDraw2x subroutine
    sta WSYNC
    TEXTLINE 4
    TEXTLINE 4
    TEXTLINE 3
    TEXTLINE 3
    TEXTLINE 2
    TEXTLINE 2
    TEXTLINE 1
    TEXTLINE 1
    TEXTLINE 0
    TEXTLINE 0
SelClear:
    lda #0
    sta WSYNC
    sta GRP0
    sta GRP1
    sta GRP0
    sta GRP1
    rts

SelRowOf:   .byte 0, 0, 0, 1, 1, 1, 2, 2, 2
SelColOf:   .byte 0, 1, 2, 0, 1, 2, 0, 1, 2
SelBase:    .byte 0, 4, 12              ; first block of each grid row
SelBit:     .byte $01, $02, $04, $08, $10, $20, $40, $80
SelColors:  .byte C_A8, C_F6, C_5C, C_9C, C_1C, C_8A, C_38, C_C8, C_46, C_0E

SelNameLo:  .byte <SxA1, <SxA2, <SxA3, <SxA4, <SxA5, <SxA6, <SxA7, <SxA8, <SxA9
            .byte <SxC1, <SxC2, <SxC3, <SxC4, <SxC5
SelNameHi:  .byte >SxA1, >SxA2, >SxA3, >SxA4, >SxA5, >SxA6, >SxA7, >SxA8, >SxA9
            .byte >SxC1, >SxC2, >SxC3, >SxC4, >SxC5
SelSubLo:   .byte <SxW1, <SxW2, <SxW3, <SxW4, <SxW5, <SxW6, <SxW7, <SxW8, <SxW9
            .byte <SxCA1, <SxCA2, <SxCA3, <SxCA4, <SxCA5
SelSubHi:   .byte >SxW1, >SxW2, >SxW3, >SxW4, >SxW5, >SxW6, >SxW7, >SxW8, >SxW9
            .byte >SxCA1, >SxCA2, >SxCA3, >SxCA4, >SxCA5

    include "../gen/select.inc"

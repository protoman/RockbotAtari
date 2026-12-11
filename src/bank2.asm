; ==============================================================================
; Bank 2 - title, weapon-get and ending screens
; 192 lines, timed with TIM64T; text is the 48 pixel two-player trick.
; ==============================================================================
    BANK 2

tPtr    = p0g           ; six pointers, p0g..m1m

    MAC TEXTPTRS        ; TEXTPTRS: A = low, Y = high of a 30 byte string
        sty tPtr+1
        sty tPtr+3
        sty tPtr+5
        sty tPtr+7
        sty tPtr+9
        sty tPtr+11
        clc
        sta tPtr
        adc #5
        sta tPtr+2
        adc #5
        sta tPtr+4
        adc #5
        sta tPtr+6
        adc #5
        sta tPtr+8
        adc #5
        sta tPtr+10
    ENDM

    MAC TEXT            ; TEXT label
        lda #<{1}
        ldy #>{1}
        jsr SetText
    ENDM

    MAC TEXTLINE        ; TEXTLINE row (one scanline of the 48 pixel string)
        ldy #{1}
        lda (tPtr),y
        sta GRP0
        sta WSYNC
        lda (tPtr+2),y
        sta GRP1
        lda (tPtr+4),y
        sta GRP0
        lda (tPtr+6),y
        sta tmp
        lda (tPtr+8),y
        tax
        lda (tPtr+10),y
        tay
        lda tmp
        sta GRP1
        stx GRP0
        sty GRP1
        sta GRP0
    ENDM

ScreenKernel subroutine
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
    sta VBLANK              ; picture on (A = 0)
    lda state
    bne .notTitle
    jmp TitleScreen
.notTitle
    cmp #ST_GET
    bne .end
    jmp GetScreen
.end
    jmp EndScreen

; wait out the rest of the 192 lines
ScreenDone subroutine
.wait
    lda INTIM
    bne .wait
    sta WSYNC
    sta WSYNC
    rts

TitleScreen subroutine
    lda #$9C
    sta COLUPF
    ldx #10
    jsr Blank
    ; ---- logo: 5 rows of 8 lines, asymmetric playfield
    ldx #4
.row
    ldy #8
.line
    sta WSYNC
    lda LogoPF0L,x
    sta PF0
    lda LogoPF1L,x
    sta PF1
    lda LogoPF2L,x
    sta PF2
    nop
    lda LogoPF0R,x
    sta PF0
    nop
    lda LogoPF1R,x
    sta PF1
    nop
    nop
    lda LogoPF2R,x
    sta PF2
    dey
    bne .line
    dex
    bpl .row
    sta WSYNC
    lda #0
    sta PF0
    sta PF1
    sta PF2

    jsr SetupText
    ldx #8
    jsr Blank
    lda #$0E
    jsr TextColor
    ldx level
    lda StageLo,x
    ldy StageHi,x
    jsr SetText
    jsr Draw2x
    ldx #6
    jsr Blank
    lda #$1C
    jsr TextColor
    ldx level
    lda AreaLo,x
    ldy AreaHi,x
    jsr SetText
    jsr Draw2x

    ; ---- the hero
    ldx #10
    jsr Blank
    jsr Hero
    ldx #14
    jsr Blank
    jsr SetupText
    lda #$08
    jsr TextColor
    TEXT TxCopy
    jsr Draw1x
    ldx #3
    jsr Blank
    TEXT TxName
    jsr Draw1x
    jmp ScreenDone

GetScreen subroutine
    jsr SetupText
    ldx #40
    jsr Blank
    lda #$0E
    jsr TextColor
    TEXT TxGot
    jsr Draw2x
    ldx #10
    jsr Blank
    ldx level
    inx
    lda WeaponColor2,x
    jsr TextColor
    ldx level
    lda WpnLo,x
    ldy WpnHi,x
    jsr SetText
    jsr Draw2x
    ldx #30
    jsr Blank
    jsr Hero
    jmp ScreenDone

EndScreen subroutine
    jsr SetupText
    ldx #50
    jsr Blank
    lda #$1C
    jsr TextColor
    TEXT TxEnd
    jsr Draw2x
    ldx #10
    jsr Blank
    TEXT TxThanks
    jsr Draw2x
    ldx #20
    jsr Blank
    jsr Hero
    ldx #20
    jsr Blank
    jsr SetupText
    lda #$08
    jsr TextColor
    TEXT TxCopy
    jsr Draw1x
    ldx #3
    jsr Blank
    TEXT TxName
    jsr Draw1x
    jmp ScreenDone

; X scanlines of nothing
Blank subroutine
.l
    sta WSYNC
    dex
    bne .l
    rts

TextColor subroutine
    sta COLUP0
    sta COLUP1
    rts

SetText subroutine
    TEXTPTRS
    rts

; P0 at 56, P1 at 64, three close copies each, vertical delay (3 lines)
SetupText subroutine
    lda #3
    sta NUSIZ0
    sta NUSIZ1
    sta VDELP0
    sta VDELP1
    sta WSYNC
    sec
    nop
    lda #52                 ; lands on pixel 55
    jsr .pos0
    lda #60
    jsr .pos1
    sta WSYNC
    sta HMOVE
    rts
.pos0
    ldx #0
    beq .pos
.pos1
    ldx #1
.pos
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

Draw1x subroutine
    sta WSYNC
    TEXTLINE 4
    TEXTLINE 3
    TEXTLINE 2
    TEXTLINE 1
    TEXTLINE 0
    jmp ClearText

Draw2x subroutine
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
ClearText:
    lda #0
    sta WSYNC
    sta GRP0
    sta GRP1
    sta GRP0
    sta GRP1
    rts

; the standing robot, in the current weapon colour, 32 lines
Hero subroutine
    lda #0
    sta VDELP0
    sta VDELP1
    sta NUSIZ0
    ldx weapon
    lda state
    cmp #ST_GET
    bne .col
    ldx level               ; show the new weapon's colour
    inx
.col
    lda WeaponColor2,x
    sta COLUP0
    sta WSYNC
    sec
    nop
    lda #73                 ; lands on pixel 76
    ldx #0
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
    sta HMP0
    sta RESP0
    sta WSYNC
    sta HMOVE
    ldx #7
.l
    lda HeroGfx,x
    sta WSYNC
    sta GRP0
    sta WSYNC
    sta WSYNC
    sta WSYNC
    dex
    bpl .l
    sta WSYNC
    lda #0
    sta GRP0
    rts

HeroGfx:
    .byte $66, $24, $BD, $FF, $3C, $5A, $7E, $3C

WeaponColor2:
    .byte $66, $46, $F6, $5C, $9C, $1C, $8A, $38, $C8

StageLo:    .byte <TxStage1, <TxStage2, <TxStage3, <TxStage4, <TxStage5, <TxStage6, <TxStage7, <TxStage8
StageHi:    .byte >TxStage1, >TxStage2, >TxStage3, >TxStage4, >TxStage5, >TxStage6, >TxStage7, >TxStage8
AreaLo:     .byte <TxArea1, <TxArea2, <TxArea3, <TxArea4, <TxArea5, <TxArea6, <TxArea7, <TxArea8
AreaHi:     .byte >TxArea1, >TxArea2, >TxArea3, >TxArea4, >TxArea5, >TxArea6, >TxArea7, >TxArea8
WpnLo:      .byte <TxWpn1, <TxWpn2, <TxWpn3, <TxWpn4, <TxWpn5, <TxWpn6, <TxWpn7, <TxWpn8
WpnHi:      .byte >TxWpn1, >TxWpn2, >TxWpn3, >TxWpn4, >TxWpn5, >TxWpn6, >TxWpn7, >TxWpn8

    include "../gen/text.inc"

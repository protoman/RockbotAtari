; ==============================================================================
; Bank 2 - title, weapon-get and ending screens
; 192 lines, timed with TIM64T; text is the 48 pixel two-player trick.
; ==============================================================================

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
    lda #C_9C
    sta COLUPF
    jsr Marks
    ldx #2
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
    ldx #14
    jsr Blank
    lda #C_0E
    jsr TextColor
    lda frame               ; blinks
    and #$20
    beq .noPush
    TEXT TxPush
    jsr Draw2x
    jmp .pushed
.noPush
    ldx #13                 ; the same 13 lines, so the hero does not move
    jsr Blank
.pushed
    ldx #6
    jsr Blank

    ; ---- the hero
    ldx #4
    jsr Blank
    jsr Hero
    ldx #4
    jsr Blank
    jsr SetupText
    lda #C_08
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
    lda #C_0E
    jsr TextColor
    lda level
    cmp #FIRST_CASTLE
    bcc .weapon
    TEXT TxDone             ; the castle gives no weapon
    jsr Draw2x
    ldx #54
    jsr Blank
    jsr Hero
    jmp ScreenDone
.weapon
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
    ldx #16
    jsr Blank
    jsr Hero
    jmp ScreenDone

EndScreen subroutine
    jsr SetupText
    ldx #30
    jsr Blank
    lda #C_1C
    jsr TextColor
    TEXT TxEnd
    jsr Draw2x
    ldx #10
    jsr Blank
    TEXT TxThanks
    jsr Draw2x
    ldx #12
    jsr Blank
    jsr Hero
    ldx #8
    jsr Blank
    jsr SetupText
    lda #C_08
    jsr TextColor
    TEXT TxCopy
    jsr Draw1x
    ldx #3
    jsr Blank
    TEXT TxName
    jsr Draw1x
    jmp ScreenDone

; one mark per stage: a block when it is beaten, always a line under it
pips    = p0g               ; 6 playfield bytes, before the text pointers are set
Marks subroutine
    ldx #5
    lda #0
.clear
    sta pips,x
    dex
    bpl .clear
    lda beaten
    sta tmp
    lda beaten+1
    sta tmp2
    ldx #0                  ; two playfield pixels per stage
.stage
    lsr tmp2
    ror tmp
    bcc .not
    ldy PipByte,x
    lda.w pips,y
    ora PipMask,x
    sta.w pips,y
    ldy PipByte+1,x
    lda.w pips,y
    ora PipMask+1,x
    sta.w pips,y
.not
    inx
    inx
    cpx #LEVEL_COUNT*2
    bne .stage
    lda #C_C8                ; green blocks, red on difficulty A
    bit SWCHB
    bvc .green
    lda #C_46
.green
    sta COLUPF
    ldy #3
    ldx #0
.line
    sta WSYNC
    lda pips,x
    sta PF0
    lda pips+1,x
    sta PF1
    lda pips+2,x
    sta PF2
    nop
    lda pips+3,x
    sta PF0
    nop
    lda pips+4,x
    sta PF1
    nop
    nop
    lda pips+5,x
    sta PF2
    dey
    bne .line
    sta WSYNC
    lda #C_06                ; the line shows every stage
    sta COLUPF
    lda PipAll
    sta PF0
    lda PipAll+1
    sta PF1
    lda PipAll+2
    sta PF2
    nop
    lda PipAll+3
    sta PF0
    nop
    lda PipAll+4
    sta PF1
    nop
    nop
    lda PipAll+5
    sta PF2
    sta WSYNC
    lda #0
    sta PF0
    sta PF1
    sta PF2
    lda #C_9C                ; the logo's colour
    sta COLUPF
    rts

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
    ldx #0
    jsr PosPlayer
    lda #60
    inx
    jsr PosPlayer
    sta WSYNC
    sta HMOVE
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

; the standing robot (art/hero.txt), in the current weapon colour:
; P0 and P1 side by side, double width, 3 lines a row = 32 x 48 on screen
Hero subroutine
    lda #0
    sta VDELP0
    sta VDELP1
    lda #5                  ; double width
    sta NUSIZ0
    sta NUSIZ1
    ldx weapon
    lda state
    cmp #ST_GET
    bne .col
    lda level
    cmp #FIRST_CASTLE
    bcs .col
    ldx level               ; show the new weapon's colour
    inx
.col
    lda WeaponColor2,x
    jsr TextColor
    sta WSYNC
    sec
    nop
    lda #61                 ; lands on pixel 64
    ldx #0
    jsr PosPlayer
    lda #77
    inx
    jsr PosPlayer
    sta WSYNC
    sta HMOVE
    ldx #15
.l
    sta WSYNC
    lda HeroGfxL,x
    sta GRP0
    lda HeroGfxR,x
    sta GRP1
    sta WSYNC
    sta WSYNC
    dex
    bpl .l
    sta WSYNC
    lda #0
    sta GRP0
    sta GRP1
    sta GRP0                ; empties the delayed copy of GRP1 too
    rts

; coarse and fine position of player X (HMOVE is up to the caller)
PosPlayer subroutine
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

WeaponColor2:
    .byte C_66, C_46, C_F6, C_5C, C_9C, C_1C, C_8A, C_38, C_C8

StageLo:    .byte <TxStage1, <TxStage2, <TxStage3, <TxStage4, <TxStage5, <TxStage6, <TxStage7, <TxStage8
            .byte <TxStage9, <TxStage10, <TxStage11, <TxStage12, <TxStage13
StageHi:    .byte >TxStage1, >TxStage2, >TxStage3, >TxStage4, >TxStage5, >TxStage6, >TxStage7, >TxStage8
            .byte >TxStage9, >TxStage10, >TxStage11, >TxStage12, >TxStage13
AreaLo:     .byte <TxArea1, <TxArea2, <TxArea3, <TxArea4, <TxArea5, <TxArea6, <TxArea7, <TxArea8
            .byte <TxArea9, <TxArea10, <TxArea11, <TxArea12, <TxArea13
AreaHi:     .byte >TxArea1, >TxArea2, >TxArea3, >TxArea4, >TxArea5, >TxArea6, >TxArea7, >TxArea8
            .byte >TxArea9, >TxArea10, >TxArea11, >TxArea12, >TxArea13
WpnLo:      .byte <TxWpn1, <TxWpn2, <TxWpn3, <TxWpn4, <TxWpn5, <TxWpn6, <TxWpn7, <TxWpn8
WpnHi:      .byte >TxWpn1, >TxWpn2, >TxWpn3, >TxWpn4, >TxWpn5, >TxWpn6, >TxWpn7, >TxWpn8

    include "../gen/text.inc"
    include "../gen/hero.inc"
    include "../gen/marks.inc"

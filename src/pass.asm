; ==============================================================================
; Bank 6 - the password screen, for those without a SaveKey. The progress (13
; bits) + a check sum make 24 bits = six hex digits, scrambled so that nearby
; progress looks nothing alike. Each digit is a column of four marks: the pad moves
; over the grid, fire marks or clears a cell, applies on OK, leaves on CANCEL.
; Shown on entry: the password of the game you have.
; ==============================================================================

pDig    = RowIds+8              ; the six digits (the room image is not in use)
pCur    = RowIds+14             ; digit being edited
pRow    = RowIds+16             ; grid row: 0..3 the bits, 4 = OK, 5 = CANCEL
pFrom   = RowIds+15             ; state we came from (0 title, ST_SELECT grid)
PW_KEY  = $B7

    MAC PWTEXT          ; PWTEXT label
        lda #<{1}
        ldy #>{1}
        jsr PwSetText
    ENDM

; A = low, X = high of the progress -> A = check byte (uses idx, ty)
PassSum subroutine
    sta idx
    asl
    clc
    adc idx                 ; 3 * low
    sta idx
    txa
    asl
    asl
    stx ty
    clc
    adc ty                  ; 5 * high
    clc
    adc idx
    adc #$5A
    rts

; A = byte, X = first of its two digits
PassSplit subroutine
    pha
    lsr
    lsr
    lsr
    lsr
    sta pDig,x
    pla
    and #$0F
    sta pDig+1,x
    rts

PassJoin subroutine         ; X = first digit -> A
    lda pDig,x
    asl
    asl
    asl
    asl
    ora pDig+1,x
    rts

PassInit subroutine
    lda beaten
    ldx beaten+1
    jsr PassSum
    sta tmp                 ; check
    and #$C0
    ora beaten+1
    sta tmp2                ; high bits + the top of the check
    lda beaten
    eor #PW_KEY
    pha                     ; w0
    eor tmp2
    sta tmp2                ; w1 = x1 ^ w0
    eor tmp
    ldx #4
    jsr PassSplit           ; w2 = check ^ w1
    lda tmp2
    ldx #2
    jsr PassSplit
    pla
    ldx #0
    jsr PassSplit
    lda #0
    sta pCur
    sta pRow
    jsr PwView
    bcc .edit
    lda #4
    sta pRow                ; only showing it: OK is the selected one
.edit
    rts

; carry set when the screen only shows the password (after a stage or a game over)
PwView subroutine
    lda pFrom
    beq .edit               ; the title and the grid may edit it
    cmp #ST_SELECT
    beq .edit
    sec
    rts
.edit
    clc
    rts

; the digits as a progress: carry set (and beaten changed) when it is a real one
PassApply subroutine
    ldx #0
    jsr PassJoin
    sta tmp                 ; w0
    ldx #2
    jsr PassJoin
    sta tmp2                ; w1
    ldx #4
    jsr PassJoin
    eor tmp2
    sta tx                  ; check
    lda tmp2
    eor tmp
    sta tmp2                ; x1
    lda tmp
    eor #PW_KEY
    sta tmp                 ; low
    lda tmp2
    and #$3F
    tax                     ; high
    lda tmp
    jsr PassSum
    cmp tx
    bne .bad
    and #$C0
    sta ty
    lda tmp2
    and #$C0
    cmp ty
    bne .bad
    lda tmp2
    and #$3F
    sta tmp2                ; high: bit 0 the intro stage, 1..5 the castle stages beaten
    lsr
    sta ty                  ; the castle stages: 1..n
    clc
    adc #1
    and ty
    bne .bad                ; (a gap)
    lda ty
    beq .low
    lda tmp
    cmp #$FF                ; the castle needs all eight
    bne .bad
.low
    lda tmp
    ora ty
    beq .ok
    lda tmp2
    lsr
    bcc .bad                ; the intro stage comes first
.ok
    lda tmp
    sta beaten
    lda tmp2
    sta beaten+1
    sec
    rts
.bad
    clc
    rts

; X = what to do: 0 nothing, SFX+1 a sound, $80 back, $81 applied
PassUpdate subroutine
    ldx pCur
    ldy pRow
    jsr PwView
    bcc .editing
    ldx #0
    lda pressed
    and #BTN_FIRE|BTN_JUMP
    beq .viewDone
    ldx #$80                ; OK: on to the grid
.viewDone
    rts
.editing
    lda pressed
    and #BTN_FIRE|BTN_JUMP
    beq .move
    cpy #5
    bne .notCancel
    ldx #$80                ; the CANCEL row
    rts
.notCancel
    cpy #4
    beq .apply              ; the OK row
    lda pDig,x              ; mark / unmark the cell
    eor PwBit,y
    sta pDig,x
    ldx #SFX_SWAP+1
    rts
.apply
    jsr PassApply
    bcc .refuse
    ldx #$81
    rts
.refuse
    ldx #SFX_HIT+1
    rts
.move
    lda pressed
    and #BTN_RIGHT
    beq .noRight
    inx
    cpx #6
    bne .set
    ldx #0
    beq .set
.noRight
    lda pressed
    and #BTN_LEFT
    beq .noLeft
    dex
    bpl .set
    ldx #5
    bne .set
.noLeft
    lda pressed
    and #BTN_DOWN
    beq .noDown
    iny
    cpy #6
    bne .set
    ldy #0
    beq .set
.noDown
    lda pressed
    and #BTN_UP
    beq .none
    dey
    bpl .set
    ldy #5
.set
    stx pCur
    sty pRow
    ldx #SFX_SWAP+1
    rts
.none
    ldx #0
    rts

PwBit:  .byte 8, 4, 2, 1        ; the bit of each grid row
PwGl:   .byte <PwOff, <PwOn, <PwOffC, <PwOnC

PassKernel subroutine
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
    jsr PwBlank
    jsr PwSetupText
    lda #C_0E
    jsr PwTextColor
    PWTEXT PwTitle
    jsr PwDraw2x
    ldx #6
    jsr PwBlank
    lda #C_1C
    jsr PwTextColor
    lda #0
    sta idx                 ; grid row
.row
    ldx #0                  ; six cells = the six sprites
.cell
    txa
    asl
    sta tmp                 ; pointer offset
    ldy idx
    lda pDig,x
    and PwBit,y
    beq .off
    lda #1
.off
    sta tmp2
    cpx pCur
    bne .plain
    cpy pRow
    bne .plain
    lda tmp2
    ora #2                  ; the cursor's cell has a frame
    sta tmp2
.plain
    ldy tmp2
    lda PwGl,y
    ldy tmp
    sta tPtr,y
    lda #>PwOff
    sta tPtr+1,y
    inx
    cpx #6
    bne .cell
    jsr PwDraw2x
    ldx #1
    jsr PwBlank
    inc idx
    lda idx
    cmp #4
    bne .row
    ldx #4
    jsr PwBlank
    lda #C_06               ; OK and CANCEL: the cursor goes down to them
    ldx pRow
    cpx #4
    bne .okColor
    lda #C_1C
.okColor
    jsr PwTextColor
    PWTEXT PwOk
    jsr PwDraw2x
    ldx #2
    jsr PwBlank
    lda #C_06
    ldx pRow
    cpx #5
    bne .cancelColor
    lda #C_1C
.cancelColor
    ldx pFrom
    beq .showCancel
    cpx #ST_SELECT
    beq .showCancel
    lda #0                  ; only OK is offered: CANCEL stays dark
.showCancel
    jsr PwTextColor
    PWTEXT PwBack
    jsr PwDraw2x
    ldx #6
    jsr PwBlank
    lda #C_1C
    ldx pFrom
    beq .showHint
    cpx #ST_SELECT
    beq .showHint
    lda #0                  ; nothing to mark here
.showHint
    jsr PwTextColor
    PWTEXT PwFire
    jsr PwDraw1x
.wait
    lda INTIM
    bne .wait
    sta WSYNC
    sta WSYNC
    rts

PwBlank subroutine
.l
    sta WSYNC
    dex
    bne .l
    rts

PwTextColor subroutine
    sta COLUP0
    sta COLUP1
    rts

PwSetText subroutine
    TEXTPTRS
    rts

PwSetupText subroutine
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
    jsr PwPos
    lda #60
    inx
    jsr PwPos
    sta WSYNC
    sta HMOVE
    rts

PwPos subroutine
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

PwDraw1x subroutine
    sta WSYNC
    TEXTLINE 4
    TEXTLINE 3
    TEXTLINE 2
    TEXTLINE 1
    TEXTLINE 0
    jmp PwClear

PwDraw2x subroutine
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
PwClear:
    lda #0
    sta WSYNC
    sta GRP0
    sta GRP1
    sta GRP0
    sta GRP1
    rts

    include "../gen/pass.inc"

; ==============================================================================
; Bank 3 - SaveKey (24LC256 on the RIGHT port: SDA = pin 3, SCL = pin 4)
; I2C primitives from the author's S.A.V.I.O.R. kernel. A line is pulled low by
; making its SWACNT bit an output (the SWCHA latch stays 0), released otherwise.
;
; Record at SK_ADDR, 5 bytes: 'R', 'L', one bit per stage beaten (2 bytes),
; checksum. The older 'R', 'K', stages beaten, checksum is still read.
; $7F40 does not clash with S.A.V.I.O.R. ($7F80/$7FE0). Before a public release
; ask for a slot in the AtariVox/SaveKey address list.
; ==============================================================================

SK_SDA      = $04
SK_SCL      = $08
SK_BOTH     = SK_SDA|SK_SCL
SK_ADDR_H   = $7F
SK_ADDR_L   = $40
SK_CTRL_W   = $A0
SK_CTRL_R   = $A1
SK_LEN      = 5

; scratch, dead on the screens where the key is accessed
SkBuf       = p0g       ; 5 bytes
SkB         = p1m
SkT         = p1m+1
SkL         = m0m

SkStart subroutine
    lda #SK_SDA
    sta SWACNT
    lda #SK_BOTH
    sta SWACNT
    rts

SkStop subroutine
    lda #SK_BOTH
    sta SWACNT
    lda #SK_SDA
    sta SWACNT
    lda #0
    sta SWACNT
    rts

SkRestart subroutine
    lda #SK_SCL
    sta SWACNT
    lda #0
    sta SWACNT
    jmp SkStart

; send A, C=0 when the chip ACKed
SkSend subroutine
    sta SkB
    ldx #8
.bit
    asl SkB
    ldy #SK_BOTH
    bcc .out
    ldy #SK_SCL
.out
    sty SWACNT
    tya
    and #SK_SDA
    sta SWACNT
    sty SWACNT
    dex
    bne .bit
    lda #SK_SCL
    sta SWACNT
    lda #0
    sta SWACNT
    lda SWCHA
    and #SK_SDA
    sta SkT
    lda #SK_SCL
    sta SWACNT
    lda #SK_BOTH
    sta SWACNT
    lda SkT
    cmp #1
    rts

; receive into A; C=1 on entry: NACK (last byte)
SkRecv subroutine
    lda #0
    rol
    sta SkT
    lda #SK_SCL
    sta SWACNT
    ldx #8
.bit
    lda #0
    sta SWACNT
    lda SWCHA
    and #SK_SDA
    cmp #1
    rol SkB
    lda #SK_SCL
    sta SWACNT
    dex
    bne .bit
    ldy #SK_BOTH
    lda SkT
    beq .ack
    ldy #SK_SCL
.ack
    sty SWACNT
    tya
    and #SK_SDA
    sta SWACNT
    sty SWACNT
    lda #SK_SCL
    sta SWACNT
    lda SkB
    rts

; open a transfer at the record address. C=1: no key
SkAddress subroutine
    lda #0
    sta SWCHA
    sta SWACNT
    jsr SkStart
    lda #SK_CTRL_W
    jsr SkSend
    bcs .none
    lda #SK_ADDR_H
    jsr SkSend
    lda #SK_ADDR_L
    jsr SkSend
    clc
    rts
.none
    jsr SkStop
    sec
    rts

; beaten = the saved stages, none when there is no key or no valid record
SaveLoad subroutine
    lda #0
    sta beaten
    sta beaten+1
    jsr SkAddress
    bcs .done
    jsr SkRestart
    lda #SK_CTRL_R
    jsr SkSend
    ldy #0
.read
    sty SkL
    cpy #SK_LEN-1
    jsr SkRecv
    ldy SkL
    sta SkBuf,y
    iny
    cpy #SK_LEN
    bne .read
    jsr SkStop
    lda SkBuf
    cmp #'R
    bne .done
    lda SkBuf+1
    cmp #'K
    beq .old
    cmp #'L
    bne .done
    lda SkBuf+2
    eor SkBuf+3
    eor #$A5
    cmp SkBuf+4
    bne .done
    lda SkBuf+2
    sta beaten
    lda SkBuf+3
    sta beaten+1
.done
    rts
.old                        ; a count: stages 1..n were beaten
    lda SkBuf+2
    eor #$A5
    cmp SkBuf+3
    bne .done
    ldx SkBuf+2
    cpx #LEVEL_COUNT+1
    bcs .done
    cpx #0
    beq .done
.bit
    sec
    rol beaten
    rol beaten+1
    dex
    bne .bit
    rts

; Never run. Stella plugs a SaveKey into the right port only when the ROM holds
; the opening bytes of the usual i2c.inc driver, which this one does not use.
    .byte $a9,$08,$8d,$80,$02,$a9,$0c,$8d,$81

; write the record. The chip finishes its write cycle by itself.
SaveStore subroutine
    lda #'R
    sta SkBuf
    lda #'L
    sta SkBuf+1
    lda beaten
    sta SkBuf+2
    lda beaten+1
    sta SkBuf+3
    eor beaten
    eor #$A5
    sta SkBuf+4
    jsr SkAddress
    bcs .done
    ldy #0
.write
    sty SkL
    lda SkBuf,y
    jsr SkSend
    ldy SkL
    iny
    cpy #SK_LEN
    bne .write
    jsr SkStop
.done
    rts

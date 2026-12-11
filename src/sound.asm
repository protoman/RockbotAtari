; ==============================================================================
; One-voice sound effects (bank 0)
; ==============================================================================
SFX_SHOT    = 0
SFX_JUMP    = 1
SFX_HIT     = 2
SFX_CLINK   = 3
SFX_DOOR    = 4
SFX_DIE     = 5
SFX_SWAP    = 6
SFX_LAND    = 7

SfxAudC:    .byte 4,  12, 8,  4,  12, 8,  4,  6
SfxFreq:    .byte 8,  18, 8,  2,  20, 4,  12, 6
SfxStep:    .byte 1,  $FF,2,  0,  $FF,1,  $FF,2
SfxLen:     .byte 8,  10, 10, 5,  18, 30, 8,  3

PlaySfx subroutine
    sta sfxId
    tax
    lda SfxLen,x
    sta sfxT
    rts

; AUDF = start + step * frames left
Sound subroutine
    lda sfxT
    beq .off
    dec sfxT
    ldx sfxId
    lda SfxAudC,x
    sta AUDC0
    lda SfxStep,x
    beq .flat
    bmi .rising
    lda sfxT                ; step > 0: AUDF falls as time passes -> pitch up
    ldy SfxStep,x
    cpy #2
    bne .add
    asl
.add
    clc
    adc SfxFreq,x
    bne .freq
.rising
    lda SfxFreq,x
    sec
    sbc sfxT
    bcs .freq
.flat
    lda SfxFreq,x
.freq
    sta AUDF0
    lda #8
    sta AUDV0
    rts
.off
    sta AUDV0
    rts

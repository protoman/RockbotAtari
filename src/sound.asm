; ==============================================================================
; One-voice sound effects, and the bass line of the stages (bank 0)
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
SfxLen:     SFXLENGTHS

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

; The bass has channel 1 to itself and keeps no state: the step comes from the
; frame counter and the tune from the stage, so a frame without a call is not heard.
GameMusic subroutine
    lda frame
    lsr
    lsr
    lsr                     ; 32 steps of 8 frames
    sta tmp
    lda level
    asl
    asl
    asl
    asl
    asl                     ; (level & 7) * 32
    ora tmp
    tax
    ldy level
    cpy #8
    bcs .castle
    lda GameBass,x
    bpl .note
    bmi .rest
.castle
    lda CastleBass,x
    bmi .rest
.note
    sta AUDF1
    lda BassWave,y
    sta AUDC1
    lda frame               ; a little softer in the second half of a step
    and #4
    lsr
    lsr
    eor #5
    sta AUDV1
    rts
.rest
    lda #0
    sta AUDV1
    rts

    include "../gen/bass.inc"

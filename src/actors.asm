; ==============================================================================
; Bank 3 - everything that moves besides the player: enemies, bosses, shots and
; hits. A bank cannot call into another one and come back, so the map probes and
; a few helpers of bank 0 are repeated here.
; ==============================================================================

; from StartRoom: hit points and timers for the three records just loaded
InitEnemies subroutine
    ldx #2
.en
    stx idx
    txa
    asl
    adc idx                 ; record offset = 3 * enemy
    tay
    lda enType,y
    and #$0F
    tay
    lda TypeHP,y
    sta enHP,x
    lda #0
    sta enHurt,x
    txa
    asl
    asl
    asl
    asl                     ; stagger the timers
    sta enT,x
    lda #$FF                ; face left
    sta enDir,x
    dex
    bpl .en
    rts
    rts

LevelBossRoom3:
    BOSSROOMS

TypeHP:
    .byte 0, 2, 2, 1, 2, 3, BOSS_HP

; once a frame, at the start of overscan
ActorsOver subroutine
    lda pdead
    bne .done
    jsr UpdateShots
    jmp Collisions
.done
    rts

APlaySfx subroutine
    sta sfxId
    tax
    lda ASfxLen,x
    sta sfxT
    rts
ASfxLen:
    SFXLENGTHS

AKillPlayer subroutine
    lda #0
    sta php
    lda #60
    sta pdead
    lda #SFX_DIE
    jmp APlaySfx

; ------------------------------------------------------------------ shots
Shoot subroutine
    lda sx
    bne .done
    ldx weapon
    lda pdir
    bne .left
    lda ShotSpeed,x
    sta sdx
    lda px
    clc
    adc #8
    bne .set
.left
    lda #0
    sec
    sbc ShotSpeed,x
    sta sdx
    lda px
    sec
    sbc #2
.set
    sta sx
    lda py
    clc
    adc #3
    sta sy
    lda #SFX_SHOT
    jmp APlaySfx
.done
    rts

; per weapon: pixels per frame
ShotSpeed:  .byte 3,   2,   4,   2,   3,   3,   4,   2,   3
UpdateShots subroutine
    lda sx
    beq .enemy
    clc
    adc sdx
    sta sx
    cmp #8
    bcc .killS
    cmp #152
    bcs .killS
    sta tx
    lda sy
    jsr AIsWall
    beq .enemy
.killS
    lda #0
    sta sx
.enemy
    lda ex
    beq .done
    clc
    adc edx
    sta ex
    cmp #8
    bcc .killE
    cmp #152
    bcs .killE
    sta tx
    lda ey
    jsr AIsWall
    beq .done
.killE
    lda #0
    sta ex
.done
    rts

    include "enemies.asm"

; ------------------------------------------------------------------ the map
; tx = pixel x, A = pair y -> Y = row id, X = column bit mask, A = column byte
ALocate subroutine
    lsr
    lsr
    cmp #22
    bcc .in
    lda #22                 ; terminator row: empty
.in
    tay
    lda RowIds,y
    tay
    lda tx
    lsr
    lsr
    lsr
    pha
    and #7
    tax
    lda AColBit,x
    tax
    pla
    lsr
    lsr
    lsr
    rts
AColBit:
    .byte $80,$40,$20,$10,$08,$04,$02,$01

    MAC APROBE           ; APROBE table
        subroutine
        jsr ALocate
        cmp #1
        beq .one
        bcs .two
        txa
        and {1}0,y
        rts
.one
        txa
        and {1}1,y
        rts
.two
        txa
        and {1}2,y
        rts
    ENDM

AIsWall:
    APROBE AWall
AIsFloor:
    APROBE AFloor

    include "../gen/rows_actors.inc"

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
    .byte 0, 2, 2, 1, 2, 3, BOSS_HP, 0, 0, 0, 0, 2, 1, 3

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
    lda #0
    sta shotT
    lda py
    clc
    adc #3
    sta sy
    lda #SFX_SHOT
    jmp APlaySfx
.done
    rts

; per weapon: pixels per frame
;           buster bomb quake petals sonar storm star dynamite chain
ShotSpeed:  .byte 3,   2,   4,     2,    3,    3,   4,     2,    4

UpdateShots subroutine
    lda sx
    bne .shot
    jmp EnemyShot
.shot
    inc shotT
    lda shotT
    cmp #BLAST
    bcc .flying
    cmp #BLAST_END          ; the dynamite stays where it went off
    bcc .still
    lda #0
    sta sx
.still
    jmp EnemyShot
.flying
    ldx weapon
    cpx #W_BOMB
    bne .n1
    lsr                     ; lobbed: up, over, and down
    lsr
    cmp #8
    bcc .arc
    lda #7
.arc
    tax
    lda sy
    clc
    adc BombArc,x
    jmp .vertical
.n1
    cpx #W_QUAKE
    bne .n2
    cmp #12                 ; flies a little, then runs along the ground
    bcc .move
    jsr FallToFloor
    jsr FallToFloor
    jmp .checkY
.n2
    cpx #W_PETALS
    bne .n3
    lsr                     ; weaves up and down
    lsr
    and #7
    tax
    lda sy
    clc
    adc PetalWave,x
    jmp .vertical
.n3
    cpx #W_STORM
    bne .n4
    ldx #2                  ; steers toward the first enemy standing
.seek
    lda enHP,x
    bne .found
    dex
    bpl .seek
    bmi .move
.found
    ldy RecordAt3,x
    lda enY,y
    clc
    adc #3
    cmp sy
    beq .move
    bcs .lower
    dec sy
    bcc .move
.lower
    inc sy
    bne .move
.n4
    cpx #W_STAR
    bne .n5
    cmp #24                 ; boomerang: out and back to the player
    bne .back
    jsr TurnShot
.back
    lda shotT
    cmp #24
    bcc .move
    lda sx
    sec
    sbc px
    clc
    adc #3
    cmp #10
    bcc .gone
    bcs .move
.n5
    cpx #W_CHAIN
    bne .move
    cmp #14                 ; lashes out and snaps back
    bne .chain
    jsr TurnShot
.chain
    lda shotT
    cmp #28
    bcs .gone
    bcc .move
.vertical
    sta sy
.checkY
    lda sy
    cmp #86
    bcs .gone
.move
    lda sx
    clc
    adc sdx
    sta sx
    cmp #8
    bcc .gone
    cmp #152
    bcs .gone
    ldx weapon
    cpx #W_SONAR            ; passes through walls
    beq EnemyShot
    sta tx
    lda sy
    jsr AIsWall
    beq EnemyShot
    ldx weapon
    cpx #W_DYNAMITE
    bne .gone
    jsr Detonate
    jmp EnemyShot
.gone
    lda #0
    sta sx
    ; fall through
EnemyShot
    lda ex
    beq .done
    lda edx
    and #$10
    beq .flat               ; level, like every shot but a castle boss's
    lda edx
    and #$20
    bne .steepStep
    jsr ShotX               ; the main axis moves every frame
    jmp .other
.steepStep
    jsr ShotY
.other
    lda enT+2               ; the other one by a Bresenham line
    sec
    sbc enDir+2
    sta tmp
    lda enHurt+2
    cmp tmp
    bcc .hold
    sbc tmp
    sta enHurt+2
    lda edx
    and #$20
    bne .stepX
    jsr ShotY
    jmp .moved
.stepX
    jsr ShotX
    jmp .moved
.hold
    adc enDir+2             ; carry is clear
    sta enHurt+2
    jmp .moved
.flat
    jsr ShotX
.moved
    lda ex
    cmp #8
    bcc .killE
    cmp #152
    bcs .killE
    sta tx
    lda ey
    cmp #86
    bcs .killE
    jsr AIsWall
    beq .done
.killE
    lda #0
    sta ex
.done
    rts

ShotX subroutine
    lda edx
    bmi .left
    inc ex
    rts
.left
    dec ex
    rts

ShotY subroutine
    lda edx
    and #$40
    bne .up
    inc ey
    rts
.up
    dec ey
    rts

; the dynamite goes off where it is
Detonate subroutine
    lda #BLAST
    sta shotT
    lda #SFX_DIE
    jmp APlaySfx

TurnShot subroutine
    lda #0
    sec
    sbc sdx
    sta sdx
    rts

; the quake wave drops a pair unless it has ground under it
FallToFloor subroutine
    lda sy
    clc
    adc #2
    and #3
    bne .fall
    lda sx
    sta tx
    lda sy
    clc
    adc #2
    jsr AIsFloor
    bne .done
.fall
    inc sy
.done
    rts

BombArc:    .byte -1, -1, 0, 0, 1, 1, 2, 2
PetalWave:  .byte -2, -1, 0, 1, 2, 1, 0, -1
RecordAt3:  .byte 0, 3, 6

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

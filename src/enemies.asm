; ==============================================================================
; Enemies, bosses, collisions (bank 0)
; ==============================================================================
EN_HELMET   = 1
EN_WALKER   = 2
EN_BEE      = 3
EN_JUMPER   = 4
EN_TURRET   = 5
EN_BOSS     = 6
HELMET_OPEN = 64        ; frames closed out of 128

; X = enemy index. Y = X*3, the offset into its record.
RecY subroutine
    stx idx
    txa
    asl
    adc idx
    tay
    rts

UpdateEnemies subroutine
    lda pdead
    bne .done
    ldx #2
.loop
    stx idx
    lda enHP,x
    beq .next
    lda enHurt,x
    beq .noHurt
    dec enHurt,x
.noHurt
    jsr RecY
    lda enType,y
    and #$0F
    cmp #EN_HELMET
    bne .n1
    jsr Helmet
    jmp .next
.n1
    cmp #EN_WALKER
    bne .n2
    lda frame
    and #1
    bne .next
    jsr Walk
    jmp .next
.n2
    cmp #EN_BEE
    bne .n3
    jsr Bee
    jmp .next
.n3
    cmp #EN_JUMPER
    bne .n4
    jsr Jumper
    jmp .next
.n4
    cmp #EN_TURRET
    bne .n5
    jsr Turret
    jmp .next
.n5
    jsr Boss
.next
    ldx idx
    dex
    bpl .loop
.done
    rts

; ------------------------------------------------------------------ helpers
; face the player: enDir = 1 or $FF
Face subroutine
    lda px
    cmp enX,y
    lda #1
    bcs .set
    lda #$FF
.set
    sta enDir,x
    rts

; fire a horizontal shot from enemy X (record Y) toward the player
EnemyFire subroutine
    lda ex
    bne .done
    jsr Face
    lda enX,y
    clc
    adc #4
    sta ex
    lda enY,y
    clc
    adc #3
    sta ey
    lda enDir,x
    sta edx
.done
    rts

; closed for 64 frames (invulnerable), open for 64, one shot while open
Helmet subroutine
    inc enT,x
    lda enT,x
    and #$7F
    bne .keep
    sta enT,x
.keep
    jsr Face
    lda enT,x
    and #$7F
    cmp #HELMET_OPEN+20
    bne .done
    jmp EnemyFire
.done
    rts

Turret subroutine
    jsr Face
    inc enT,x
    lda enT,x
    cmp #90
    bcc .done
    lda #0
    sta enT,x
    jmp EnemyFire
.done
    rts

; one pixel in enDir; turns at walls and ledges
Walk subroutine
    lda enDir,x
    bmi .left
    lda enX,y
    clc
    adc #8                  ; leading edge after the step
    bne .probe
.left
    lda enX,y
    sec
    sbc #1
.probe
    sta tx
    sty tmp2
    lda enY,y
    clc
    adc #4
    jsr IsWall
    bne .turn
    ldy tmp2
    lda enY,y
    clc
    adc #8
    ldx idx
    jsr IsFloor
    beq .turn
    ldy tmp2
    ldx idx
    lda enX,y
    clc
    adc enDir,x
    sta enX,y
    rts
.turn
    ldy tmp2
    ldx idx
    lda #0
    sec
    sbc enDir,x
    sta enDir,x
    rts

; drifts toward the player, through everything
Bee subroutine
    lda frame
    and #3
    bne .done
    jsr Face
    lda enX,y
    clc
    adc enDir,x
    sta enX,y
    lda frame
    and #7
    bne .done
    lda enY,y
    cmp py
    beq .done
    bcs .up
    clc
    adc #2
.up
    sec
    sbc #1
    sta enY,y
.done
    rts

; waits, then hops toward the player (floor row only)
Jumper subroutine
    inc enT,x
    lda enT,x
    cmp #40
    bcc .face
    sbc #40
    cmp #24
    bcs .landed
    stx tmp2
    tax
    lda ArcTab,x
    ldx tmp2
    clc
    adc enY,y
    sta enY,y
    lda frame
    and #1
    bne .done
    jmp StepIfFloor
.landed
    lda #0
    sta enT,x
.done
    rts
.face
    jmp Face

; height change per frame of a hop: up 12 pairs, down 12 pairs
ArcTab:
    .byte -2,-2,-2,-1,-1,-1,-1,-1, 0,-1, 0, 0
    .byte  0, 0, 1, 0, 1, 1, 1, 1, 1, 2, 2, 2

; move one pixel in enDir if there is floor-row ground and no wall there
StepIfFloor subroutine
    lda enX,y
    clc
    adc enDir,x
    sta tmp
    lda enDir,x
    bmi .probe
    lda tmp
    clc
    adc #7
    bne .set
.probe
    lda tmp
.set
    sta tx
    sty tmp2
    lda enY,y
    clc
    adc #4
    jsr IsWall
    bne .no
    lda #80
    jsr IsFloor
    beq .no
    ldy tmp2
    lda tmp
    sta enX,y
.no
    ldy tmp2
    ldx idx
    rts

; ------------------------------------------------------------------ bosses
; per stage: walk speed mask (0 = every frame), hop period, shot period, mode
BF_FLY      = 1
BF_TELE     = 2
BossMask:   .byte 1,   1,   1,   1,   0,   1,   1,   0
BossHop:    .byte 0,   60,  0,   0,   100, 0,   70,  56
BossShot:   .byte 80,  130, 90,  50,  120, 60,  65,  48
BossMode:   .byte 0,   0,   BF_FLY, BF_FLY, 0, BF_TELE, 0, 0
BossColor:  .byte $46, $2A, $5C, $9A, $1C, $6C, $36, $CA

Boss subroutine
    inc enT,x
    ldx level
    lda enT
    cmp BossShot,x
    bcc .noShot
    lda #0
    sta enT
    ldx #0
    jsr EnemyFire
.noShot
    ldx level
    lda BossMode,x
    and #BF_TELE
    beq .noTele
    lda frame
    and #$7F
    bne .noTele
    lda #168                ; reappear on the far side of the room
    sec
    sbc px
    cmp #16
    bcs .t1
    lda #16
.t1
    cmp #136
    bcc .t2
    lda #136
.t2
    sta enX
    ldx #0
    ldy #0
    jmp Face
.noTele
    lda BossMode,x
    and #BF_FLY
    beq .hop
    lda frame
    lsr
    lsr
    lsr
    and #15
    tax
    lda SwoopY,x
    sta enY
    jmp .walk
.hop
    lda BossHop,x
    beq .walk
    inc jclk
    cmp jclk
    bcs .arc
    lda #0
    sta jclk
.arc
    lda jclk
    cmp #24
    bcs .walk
    tax
    lda ArcTab,x
    asl                     ; twice the height: the player can run under it
    clc
    adc enY
    sta enY
.walk
    ldx level
    lda frame
    and BossMask,x
    bne .done
    ldx #0
    lda enDir
    clc
    adc enX
    cmp #12
    bcc .turn
    cmp #137
    bcs .turn
    sta enX
.done
    ldx #0
    rts
.turn
    lda #0
    sec
    sbc enDir
    sta enDir
    rts

SwoopY:
    .byte 40,44,50,58,66,72,72,72,66,58,50,44,40,38,38,38

; ------------------------------------------------------------------ collisions
; enemy X, record Y: sets tmp = left edge, tmp2 = width
EnemyBox subroutine
    lda #8
    sta tmp2
    lda enType,y
    and #$0F
    cmp #EN_BOSS
    bne .small
    lda #16
    sta tmp2
.small
    lda enX,y
    sta tmp
    rts

; C=0 when a box with its top at ty and bottom at A misses enemy record Y
VOverlap subroutine
    cmp enY,y
    bcc .done
    lda enY,y
    clc
    adc #7
    cmp ty
.done
    rts

Collisions subroutine
    lda pdead
    beq .start
    rts
.start
    ldx #2
.loop
    lda enHP,x
    bne .live
    jmp .next
.live
    jsr RecY
    jsr EnemyBox
    ; ---- player shot
    lda sx
    beq .body
    clc
    adc #3
    cmp tmp
    bcc .body
    lda tmp
    clc
    adc tmp2
    cmp sx
    bcc .body
    lda sy
    sta ty
    clc
    adc #1
    jsr VOverlap
    bcc .body
    lda #0
    sta sx
    jsr HitEnemy
    ldx idx
    lda enHP,x
    beq .next
.body
    lda pinv
    bne .next
    lda px                  ; player box px+1..px+6
    clc
    adc #6
    cmp tmp
    bcc .next
    lda tmp
    clc
    adc tmp2
    sec
    sbc #2
    cmp px
    bcc .next
    lda py
    sta ty
    clc
    adc #7
    jsr VOverlap
    bcc .next
    jsr HurtPlayer
    ldx idx
.next
    dex
    bpl .loop
    ; ---- enemy shot
    lda ex
    beq .clear
    lda pinv
    bne .clear
    lda px
    clc
    adc #6
    cmp ex
    bcc .clear
    lda ex
    clc
    adc #3
    cmp px
    bcc .clear
    lda ey
    clc
    adc #3
    cmp py
    bcc .clear
    lda py
    clc
    adc #7
    cmp ey
    bcc .clear
    lda #0
    sta ex
    jsr HurtPlayer
.clear
    ; ---- room cleared?
    lda doorOpen
    bne .stay
    lda enHP
    ora enHP+1
    ora enHP+2
    beq .allDead
.stay
    rts
.allDead
    inc doorOpen
    lda #0
    sta ex
    lda #90
    sta timer
    lda #SFX_DOOR
    jsr PlaySfx
    ldx level
    lda room
    cmp LevelBossRoom,x
    beq .out
    ldx #3
.open
    lda openIds,x
    sta RowIds+16,x
    dex
    bpl .open
.out
    rts

HurtPlayer subroutine
    lda php
    beq .done
    lda #60
    sta pinv
    dec php
    bne .sfx
    jmp KillPlayer
.sfx
    lda #SFX_HIT
    jmp PlaySfx
.done
    rts

; the player's shot reached enemy X (record Y)
HitEnemy subroutine
    lda enType,y
    lsr
    lsr
    lsr
    lsr
    beq .vulnerable
    cmp weapon              ; armored: only that weapon gets through
    bne .clink
.vulnerable
    lda enType,y
    and #$0F
    cmp #EN_HELMET
    bne .notHelmet
    lda enT,x
    and #$7F
    cmp #HELMET_OPEN
    bcc .clink
    bcs .one
.notHelmet
    cmp #EN_BOSS
    bne .one
    lda enHurt,x
    bne .done
    lda level               ; weak to the previous stage's weapon
    beq .one
    cmp weapon
    bne .one
    lda enHP,x
    sec
    sbc #3
    bcs .store
    lda #0
    beq .store
.one
    lda enHP,x
    sec
    sbc #1
.store
    sta enHP,x
    lda #16
    sta enHurt,x
    lda #SFX_HIT
    jmp PlaySfx
.clink
    lda #SFX_CLINK
    jmp PlaySfx
.done
    rts

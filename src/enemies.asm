; ==============================================================================
; Enemies, bosses, collisions (bank 3)
; ==============================================================================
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
    bne .live
    jsr Remains             ; explosion or capsule
    jmp .next
.live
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
    cmp #EN_BLADE
    bne .n6
    jsr Walk
    jmp .next
.n6
    cmp #EN_BAT
    bne .n7
    jsr Bat
    jmp .next
.n7
    cmp #EN_CHARGER
    bne .n8
    jsr Charger
    jmp .next
.n8
    jsr Boss
.next
    ldx idx
    dex
    bpl .loop
.done
    rts

; slot X with no hit points: run its explosion, let its capsule fall
Remains subroutine
    jsr RecY
    lda enType,y
    cmp #EN_BOOM
    beq .boom
    cmp #EN_PICKUP
    beq .fall
.done
    rts
.boom
    dec enT,x
    bne .done
    ldx level
    lda room
    cmp LevelBossRoom3,x
    beq .gone
    lda frame               ; about every other enemy leaves a capsule
    and #1
    beq .gone
    lda #EN_PICKUP
    sta enType,y
    ldx idx
    rts
.gone
    lda #0
    sta enType,y
    ldx idx
    rts
.fall
    lda enY,y
    and #3                  ; floors are on multiples of 4
    bne .drop
    lda enX,y
    clc
    adc #3
    sta tx
    sty tmp2
    lda enY,y
    clc
    adc #8
    jsr AIsFloor
    php
    ldy tmp2
    ldx idx
    plp
    bne .done
.drop
    lda enY,y
    clc
    adc #1
    sta enY,y
    cmp #80
    bcs .gone               ; fell out of the room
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
    lda enDir,x             ; bit 7: it flies left
    and #$80
    sta edx
.done
    rts

; castle bosses: a shot along the straight line to where the player stands now.
; edx: bit 7 left, bit 6 up, bit 5 steep (it travels faster along y than x),
; bit 4 aimed. The main axis moves a pixel a frame, the other one by a Bresenham
; line: enT+2 = steps along the main axis, enDir+2 = along the other, enHurt+2 =
; the running error. A castle boss room has no third enemy, so these are free.
AimFire subroutine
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
    lda px                  ; aim at the middle of him
    clc
    adc #2
    sta tmp
    cmp ex
    bcs .right
    lda ex
    sec
    sbc tmp
    ldx #$80
    bne .gotx
.right
    sbc ex                  ; carry is set
    ldx #0
.gotx
    sta tmp2                ; |dx|
    stx edx
    lda py
    clc
    adc #2
    sta tmp
    cmp ey
    bcs .down
    lda ey
    sec
    sbc tmp
    ldx #$40
    bne .goty
.down
    sbc ey
    ldx #0
.goty
    sta tmp                 ; |dy|
    txa
    ora edx
    sta edx
    lda tmp
    cmp tmp2
    bcc .wide
    sta enT+2               ; steep: y is the main axis
    lda tmp2
    sta enDir+2
    lda edx
    ora #$30
    bne .set
.wide
    lda tmp2
    sta enT+2
    lda tmp
    sta enDir+2
    lda edx
    ora #$10
.set
    sta edx
    lda #0
    sta enHurt+2
    ldx #0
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
    jsr AIsWall
    bne .turn
    ldy tmp2
    lda enY,y
    clc
    adc #8
    ldx idx
    jsr AIsFloor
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

; hangs still, then swoops down 24 pixels toward the player and back up.
; enT: 0 = look, 1..127 = rest, $80.. = swooping
Bat subroutine
    lda enT,x
    bmi .swoop
    beq .look
    dec enT,x
    rts
.look
    lda enX,y
    sec
    sbc px
    clc
    adc #24
    cmp #49
    bcs .done
    lda #$80
    sta enT,x
.done
    rts
.swoop
    lda frame               ; half speed: it moves on every other frame
    and #1
    bne .done
    inc enT,x
    lda enT,x
    cmp #$80+24
    bcs .up
    lda enY,y
    clc
    adc #1
    sta enY,y
    lda frame
    and #2
    bne .done
    jsr Face
    lda enX,y
    clc
    adc enDir,x
    sta enX,y
    rts
.up
    cmp #$80+47
    bcs .rest
    lda enY,y
    sec
    sbc #1
    sta enY,y
    rts
.rest
    lda #70
    sta enT,x
    rts

; stands facing the player; charges along the floor, two pixels a frame for
; 30 frames, when level with him. enDir is doubled during the rush (Walk adds it).
; The stack is nearly full: Walk is entered by a jump, like a walker's.
Charger subroutine
    lda enT,x
    bmi .charge
    beq .look
    dec enT,x
    jmp Face
.look
    jsr Face
    lda enY,y
    sec
    sbc py
    clc
    adc #10
    cmp #21
    bcs .done
    asl enDir,x
    lda #$80+30
    sta enT,x
.done
    rts
.charge
    dec enT,x
    lda enT,x
    cmp #$80
    beq .rest
    jmp Walk
.rest
    lda #50
    sta enT,x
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
    jsr AIsWall
    bne .no
    lda #80
    jsr AIsFloor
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
BossWeak:   .byte 3,   8,   4,   6,   1,   7,   2,   5      ; the weapon each boss is weak to
BossMask:   .byte 1,   1,   1,   1,   0,   1,   1,   0,   1
BossHop:    .byte 64,  60,  0,   0,   100, 0,   70,  56,  0
BossShot:   .byte 60,  130, 90,  50,  120, 60,  65,  48,  80
BossMode:   .byte 0,   0,   BF_FLY, BF_FLY, 0, BF_TELE, 0, 0,   0

Boss subroutine
    ldy level
    cpy #FIRST_CASTLE
    ldy #0
    bcc .robot
    jmp CastleBoss
.robot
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
    bcc .rise
    lda #72                 ; landed: back on the floor, whatever the arc added up to
    sta enY
    jmp .walk
.rise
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

; ------------------------------------------------------------------ castle
; The body of these bosses is the room itself; the enemy is only its weak
; point. It rides up and down (CsTop <> CsBottom) or drifts left and right,
; shoots, and in the last stage hides behind a shutter.
;            Spinner  Terror  Tank  Wasper  Destrin
CsTop:      .byte 24,     48,   32,     32,      40
CsBottom:   .byte 56,     48,   48,     32,      48
CsLeft:     .byte 104,    24,  104,     24,      96
CsRight:    .byte 104,   120,  104,    120,      96
CsMask:     .byte 3,       1,    7,      1,       3     ; frames per step - 1
CsShot:     .byte 70,     90,   60,     50,      40
CsMouth:    .byte 0,       0,    0,      0,      80     ; x of the shutter

; jclk = shutter open, enT+1 = its clock, enDir+1 = direction of travel
CastleBoss subroutine
    lda level
    sec
    sbc #FIRST_CASTLE
    tax
    lda frame
    and CsMask,x
    bne .shoot
    lda CsTop,x
    cmp CsBottom,x
    beq .sideways
    lda enY                 ; the direction follows from the end reached,
    cmp CsTop,x             ; so the starting position does not matter
    beq .forward
    cmp CsBottom,x
    beq .back
    bne .stepY
.forward
    lda #1
    sta enDir+1
    bne .stepY
.back
    lda #$FF
    sta enDir+1
.stepY
    lda enY
    clc
    adc enDir+1
    sta enY
    jmp .shoot
.sideways
    lda enX
    cmp CsLeft,x
    beq .right
    cmp CsRight,x
    beq .left
    bne .stepX
.right
    lda #1
    sta enDir+1
    bne .stepX
.left
    lda #$FF
    sta enDir+1
.stepX
    lda enX
    clc
    adc enDir+1
    sta enX
.shoot
    inc enT
    lda enT
    cmp CsShot,x
    bcc .shutter
    lda #0
    sta enT
    ldx #0
    jsr AimFire
.shutter
    lda level
    sec
    sbc #FIRST_CASTLE
    tax
    lda CsMouth,x
    beq .done
    inc enT+1
    lda enT+1
    and #$7F
    bne .done
    lda jclk
    beq .swap               ; closed: open
    lda px                  ; do not shut the player in
    clc
    adc #8
    cmp CsMouth,x
    bcc .swap
    dec enT+1               ; try again next frame
    rts
.swap
    lda jclk
    eor #1
    sta jclk
    ldx #0
    ldy doorRow
.rows
    lda.w RowIds,y
    sta tmp
    lda openIds,x
    sta.w RowIds,y
    lda tmp
    sta openIds,x
    iny
    inx
    cpx #4
    bne .rows
.done
    ldx #0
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
    jsr RecY
    lda enHP,x
    bne .live
    lda enType,y
    cmp #EN_PICKUP
    bne .skip
    lda enX,y               ; capsule: |dx| < 7 and |dy| < 8
    sec
    sbc px
    clc
    adc #6
    cmp #13
    bcs .skip
    lda enY,y
    sec
    sbc py
    clc
    adc #7
    cmp #15
    bcs .skip
    lda #0
    sta enType,y
    lda php
    clc
    adc #HEAL
    bit SWCHB               ; difficulty A: capsules give 1
    bvc .full
    sec
    sbc #1
.full
    cmp #MAX_HP
    bcc .heal
    lda #MAX_HP
.heal
    sta php
    lda #SFX_SWAP
    jsr APlaySfx
    ldx idx
.skip
    jmp .next
.live
    jsr EnemyBox
    ; ---- player shot (a blast reaches further: tx sideways, half that up and down)
    lda sx
    beq .body
    lda #0
    sta tx
    lda shotT
    cmp #BLAST
    bcc .point
    lda #20
    sta tx
.point
    lda sx
    clc
    adc #3
    adc tx
    cmp tmp
    bcc .body
    lda tmp
    clc
    adc tmp2
    adc tx
    cmp sx
    bcc .body
    lsr tx
    lda sy
    sec
    sbc tx
    sta ty
    lda sy
    sec
    adc tx
    jsr VOverlap
    bcc .body
    jsr HitEnemy
    jsr ShotHit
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
    bmi .loopDone
    jmp .loop
.loopDone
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
    jsr APlaySfx
    ldx level
    lda room
    cmp LevelBossRoom3,x
    beq .out
    ldx #0
    ldy doorRow
.open
    lda openIds,x
    sta.w RowIds,y
    iny
    inx
    cpx #4
    bne .open
.out
    rts

HurtPlayer subroutine
    bit savePend            ; the demo never loses
    bmi .done
    lda php
    beq .done
    lda #60
    sta pinv
    bit SWCHB               ; left difficulty A: hits cost 2
    bvc .one
    dec php
    beq .dead
.one
    dec php
    bne .sfx
.dead
    jmp AKillPlayer
.sfx
    lda #SFX_HIT
    jmp APlaySfx
.done
    rts

; what becomes of the shot after touching an enemy
ShotHit subroutine
    lda weapon
    cmp #W_QUAKE            ; the wave and the star carry on
    beq .done
    cmp #W_STAR
    beq .done
    cmp #W_DYNAMITE
    bne .stop
    lda shotT
    cmp #BLAST
    bcs .done
    jmp Detonate
.stop
    lda #0
    sta sx
.done
    rts

; the player's shot reached enemy X (record Y)
HitEnemy subroutine
    lda weapon              ; what stays on screen must not hit every frame
    cmp #W_QUAKE
    beq .once
    cmp #W_STAR
    beq .once
    cmp #W_DYNAMITE
    bne .first
.once
    lda enHurt,x
    beq .first
    rts
.first
    lda enType,y
    lsr
    lsr
    lsr
    lsr
    beq .vulnerable
    cmp weapon              ; armored: only that weapon gets through
    beq .vulnerable
    jmp .clink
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
    lda level               ; the last boss only takes hits with its mouth open,
    cmp #LEVEL_COUNT-1      ; except from the sonar, which goes through walls
    bne .exposed
    lda weapon
    cmp #W_SONAR
    beq .exposed
    lda jclk
    beq .clink
.exposed
    lda level               ; weak to the weapon before it in the chain
    cmp #8
    bcs .one                ; the intro and castle bosses have no weakness
    txa
    pha                     ; (X is the enemy)
    ldx level
    lda BossWeak,x
    cmp weapon
    beq .weak
    pla
    tax
    jmp .one
.weak
    pla
    tax
    lda enHP,x
    sec
    sbc #3
    bcs .store
    lda #0
    beq .store
.one
    lda weapon              ; dynamite and the chain hit twice as hard
    cmp #W_DYNAMITE
    bcs .two
    lda enHP,x
    sec
    sbc #1
    bcs .store
.two
    lda enHP,x
    sec
    sbc #2
    bcs .store
    lda #0
.store
    sta enHP,x
    bne .hurt
    lda #EN_BOOM            ; dead: explode where it stood
    sta enType,y
    lda #BOOM_TIME
    sta enT,x
    lda #0
    sta enHurt,x
    beq .sound
.hurt
    lda #16
    sta enHurt,x
.sound
    lda #SFX_HIT
    jmp APlaySfx
.clink
    lda #SFX_CLINK
    jmp APlaySfx
.done
    rts

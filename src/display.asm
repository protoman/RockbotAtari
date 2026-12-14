; ==============================================================================
; Gameplay display setup, runs at the end of VBLANK (bank 1)
; ==============================================================================

; point a graphics pointer so that line pair y reads the right sprite row
    MAC GFXPTR          ; GFXPTR ptr, topVar-or-A (A = low gfx), hi
        sec
        sbc #80
        sta {1}
        lda #>{2}
        sbc #0
        sta {1}+1
    ENDM

SetupDisplay subroutine
    ; ---- player graphics
    lda pdead               ; blowing up
    beq .living
    ldx #5
    cmp #48
    bcs .frame
    inx
    bne .frame
.living
    lda pstate
    cmp #P_LADDER
    bne .notClimb
    lda py
    and #4
    asl
    sta pdir                ; alternate the arms by mirroring
    ldx #4
    bne .frame
.notClimb
    cmp #P_AIR
    bne .ground
    ldx #3
    bne .frame
.ground
    ldx #0
    lda pwalk
    beq .frame
    lsr
    lsr
    lsr
    and #3
    tax
    lda WalkFrames,x
    tax
.frame
    lda PlayerFrameLo,x     ; low byte of (frame address)
    clc
    adc py
    sta tmp
    lda PlayerFrameHi,x
    adc #0
    sta tmp2
    lda tmp
    sec
    sbc #80
    sta p0g
    lda tmp2
    sbc #0
    sta p0g+1
    lda pdir
    sta REFP0

    ; ---- player mask (blinks while invulnerable or dying)
    lda py
    clc
    adc #8
    tax
    lda pdead
    beq .blink
    cmp #36                 ; gone once the explosion is over
    bcs .showP
    bcc .hideP
.blink
    lda pinv
    and #4
    beq .showP
.hideP
    ldx #0
.showP
    stx p0m
    lda #>MaskP
    sta p0m+1

    ldx weapon
    lda WeaponColor,x
    sta COLUP0

    ; ---- shots
    ldx #0
    lda sx
    beq .noS
    ldx sy
    inx
    inx
.noS
    stx m0m
    lda #>MaskM0
    sta m0m+1
    ldx weapon
    lda ShotWidth,x
    sta NUSIZ0
    ldx #0
    lda ex
    beq .noE
    lda ey
    clc
    adc #4
    tax
.noE
    stx m1m
    lda #>MaskM1
    sta m1m+1

    ; ---- one enemy per frame, round robin
    ldx shown
    bpl .valid
    ldx #0
.valid
    lda #3
    sta tmp
.pick
    inx
    cpx #3
    bcc .in
    ldx #0
.in
    lda enHP,x
    bne .found
    ldy RecordAt,x          ; explosions and capsules are drawn too
    lda enType,y
    and #$0F
    cmp #EN_PICKUP
    bcs .found
    dec tmp
    bne .pick
    ldx #$FF
    stx shown
    lda #0
    sta p1m
    lda #>MaskP
    sta p1m+1
    lda #<SprEnHelm
    sta p1g
    lda #>SprEnHelm
    sta p1g+1
    lda #0
    jmp .enemyX
.found
    stx shown
    jsr RecOfs
    ; graphics
    lda enType,y
    and #$0F
    sta tmp                 ; type
    cmp #EN_BOSS
    beq .bossGfx
    cmp #EN_BOOM
    bne .notBoom
    lda enT,x
    cmp #BOOM_TIME/2
    bcs .plain
    lda #10                 ; second half of the explosion
    sta tmp
    bne .plain
.notBoom
    cmp #EN_HELMET
    bne .plain
    lda enT,x
    and #$7F
    cmp #HELMET_OPEN
    bcc .plain
    lda #9                  ; open helmet
    sta tmp
.plain
    ldx tmp
    lda EnemyGfxLo-1,x
    sta tmp
    lda EnemyGfxHi-1,x
    sta tmp2
    jmp .gfx
.bossGfx
    lda level
    asl
    asl
    asl
    clc
    adc #<SprBoss1
    sta tmp
    lda #>SprBoss1
    adc #0
    sta tmp2
.gfx
    lda enY,y
    clc
    adc tmp
    sta tmp
    bcc .g1
    inc tmp2
.g1
    lda tmp
    sec
    sbc #80
    sta p1g
    lda tmp2
    sbc #0
    sta p1g+1
    lda enY,y
    clc
    adc #8
    sta p1m
    lda #>MaskP
    sta p1m+1
    ; colour, width, facing
    ldx shown
    lda enType,y
    and #$0F
    cmp #EN_BOSS
    bne .smallC
    lda #$25                ; double width, 4 pixel shot
    sta NUSIZ1
    ldx level
    lda BossColor,x
    ldx shown
    jmp .tint
.smallC
    lda #$20                ; 4 pixel shot
    sta NUSIZ1
    lda enType,y
    cmp #EN_PICKUP
    bne .notCapsule
    lda frame               ; the capsule twinkles
    and #8
    ora #C_C6
    bne .tint
.notCapsule
    cmp #EN_BOOM
    bne .armour
    lda #C_2E
    bne .tint
.armour
    lsr
    lsr
    lsr
    lsr
    beq .grey
    tax
    lda WeaponColor,x
    ldx shown
    jmp .tint
.grey
    lda #C_0A
.tint
    sta tmp
    lda enHurt,x
    and #2
    beq .col
    lda #C_0F
    sta tmp
.col
    lda tmp
    sta COLUP1
    lda #0
    ldx shown
    ldy enDir,x
    bpl .refl
    lda #8
.refl
    sta REFP1
    jsr RecOfs
    lda enX,y
.enemyX
    ; ---- horizontal positions (A = enemy x)
    ldx #1
    jsr SetX
    lda px
    ldx #0
    jsr SetX
    ldx sx
    inx
    txa
    ldx #2
    jsr SetX
    ldx ex
    inx
    txa
    ldx #3
    jsr SetX
    ldx ladderX
    inx
    txa
    ldx #4
    jsr SetX
    sta WSYNC
    sta HMOVE

    ; ---- colours and HUD bytes
    lda level
    and #3
    tax
    lda level
    cmp #FIRST_CASTLE
    bcc .theme
    ldx #4                  ; grey stone
.theme
    lda ThemeLo,x
    sta colPtr
    lda ThemeHi,x
    sta colPtr+1
    lda #$30                ; 8 pixel ball (ladder), playfield not reflected
    sta CTRLPF
    ; energy bars: n = 0..16 playfield pixels lit
    lda php
    asl
    tax
    lda BarPF2,x
    sta hud
    lda BarPF0,x
    sta hud+1
    lda BarPF1,x
    sta hud+2
    ldx #0
    stx hudBK
    lda enRec               ; a boss room has the boss as its first enemy
    and #$0F
    cmp #EN_BOSS
    bne .noBoss
    lda #COL_LOST
    sta hudBK
    ldx enHP                ; boss: 16 HP, one pixel each
    jmp .bar
.noBoss
    ldx lives               ; elsewhere the second bar shows the lives: blocks of two
    lda LivesPF2,x
    sta hud+3
    lda #0
    sta hud+4
    sta hud+5
    rts
.bar
    lda BarPF2,x
    sta hud+3
    lda BarPF0,x
    sta hud+4
    lda BarPF1,x
    sta hud+5
    rts

; A = x (0..159), X = object (0 P0, 1 P1, 2 M0, 3 M1, 4 ball)
; The loop below lands 3 pixels right of its argument, so take them off here.
SetX subroutine
    sec
    sbc #3
    bcs .ok
    adc #160                ; wraps around to the left edge
.ok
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

; X = enemy index. Y = X*3, the offset into its record.
RecOfs subroutine
    stx idx
    txa
    asl
    adc idx
    tay
    rts

; per weapon: NUSIZ0 missile width, colour
ShotWidth:  .byte $10, $30, $20, $30, $30, $20, $20, $30, $10
WeaponColor:
    .byte C_66, C_46, C_F6, C_5C, C_9C, C_1C, C_8A, C_38, C_C8
BossColor:  .byte C_A8, C_2A, C_5C, C_9A, C_1C, C_6C, C_36, C_CA, C_46, C_36, C_C8, C_1E, C_FA, C_44
WalkFrames:     .byte 1, 0, 2, 0
RecordAt:       .byte 0, 3, 6
PlayerFrameLo:  .byte <SprPlStand, <SprPlRun, <SprPlRun2, <SprPlJump, <SprPlClimb, <SprBoom, <SprBoom2
PlayerFrameHi:  .byte >SprPlStand, >SprPlRun, >SprPlRun2, >SprPlJump, >SprPlClimb, >SprBoom, >SprBoom2
; index = type - 1 (9 = open helmet, 10 = late explosion)
EnemyGfxLo:     .byte <SprEnHelm, <SprEnWalk, <SprEnBee, <SprEnJump, <SprEnTur, 0, <SprPickup, <SprBoom, <SprEnHelmO, <SprBoom2, <SprEnBlade, <SprEnBat, <SprEnCharge
EnemyGfxHi:     .byte >SprEnHelm, >SprEnWalk, >SprEnBee, >SprEnJump, >SprEnTur, 0, >SprPickup, >SprBoom, >SprEnHelmO, >SprBoom2, >SprEnBlade, >SprEnBat, >SprEnCharge
ThemeLo:        .byte <Theme0, <Theme1, <Theme2, <Theme3, <Theme4
ThemeHi:        .byte >Theme0, >Theme1, >Theme2, >Theme3, >Theme4
LivesPF2:       .byte $00,$03,$1B,$DB
BarPF2:         .byte $00,$01,$03,$07,$0F,$1F,$3F,$7F,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
BarPF0:         .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$10,$30,$70,$F0,$F0,$F0,$F0,$F0
BarPF1:         .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$80,$C0,$E0,$F0

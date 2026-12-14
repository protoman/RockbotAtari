; Zero page. 128 bytes of RIOT RAM, the stack grows down from $FF.
    seg.u ram
    org $80

; ---- room image. RowIds is read by the kernel with PLA, keep it together.
RowIds      ds 23       ; 22 half-rows (8 lines each) + 0 terminator
openIds     ds 4        ; replacement for RowIds[16..19] when the door opens
ladderX     ds 1

; ---- kernel pointers (the text screens reuse these 12 bytes)
p0g         ds 2        ; player graphics
p0m         ds 2        ; player mask
p1g         ds 2        ; enemy graphics
p1m         ds 2        ; enemy mask
m0m         ds 2        ; player shot mask
m1m         ds 2        ; enemy shot mask
colPtr      ds 2        ; playfield colour per line pair
farVec      ds 2

; ---- game
frame       ds 1
state       ds 1
level       ds 1        ; 0..7
room        ds 1
weapon      ds 1        ; 0 = buster, 1..8 = boss weapons
lives       ds 1        ; left in this try; 0 sends you back to the stage select
beaten      ds 2        ; one bit per stage beaten (what the SaveKey keeps)
savePend    ds 1
buttons     ds 1        ; held (see BTN_*)
pressed     ds 1        ; went down this frame
genpad      ds 1        ; non-zero: a Genesis pad answered on the title screen
timer       ds 1        ; screen / room-clear countdown

; ---- player
px          ds 1        ; pixels
py          ds 1        ; top, in line pairs 0..87
pyf         ds 1
vy          ds 1        ; signed 8.8, pairs per frame
vyf         ds 1
pstate      ds 1
pdir        ds 1        ; 0 right, 8 left (REFP0 value)
php         ds 1
pinv        ds 1
pdead       ds 1
pwalk       ds 1

; ---- shots (x = 0: none)
sx          ds 1
sy          ds 1
sdx         ds 1
shotT       ds 1        ; age of the player's shot; BLAST.. = dynamite going off
ex          ds 1
ey          ds 1
edx         ds 1

; ---- enemies, room record order: type,x,y
enRec       ds 9
enHP        ds 3
enT         ds 3        ; behaviour timer
enDir       ds 3        ; 1 or $FF (boss: also its jump clock in jclk)
enHurt      ds 3        ; flash / boss invulnerability frames
jclk        ds 1
shown       ds 1        ; enemy drawn this frame ($FF none)
doorOpen    ds 1
doorRow     ds 1        ; half row of the door's top
loaded      ds 1        ; a room was copied in this frame: skip collisions

; ---- HUD bar bytes and sound
hud         ds 6        ; PF2, PF0, PF1 of the player bar, then the boss bar
hudBK       ds 1        ; lost-part colour of the boss bar, 0 = hidden
sfxId       ds 1
sfxT        ds 1

; ---- scratch
tmp         ds 1
tmp2        ds 1
tx          ds 1        ; collision probe x
ty          ds 1
idx         ds 1
spSave      ds 1        ; last: the stack grows down into the top of RAM, and nothing
                        ; calls while the kernel runs

    echo "RAM used:", (. - $80)d, "bytes, stack room:", ($100 - .)d

enType      = enRec
enX         = enRec+1
enY         = enRec+2

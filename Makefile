ROM = bin/rockbot.bin
PAL_ROMS = bin/rockbot_PAL60.bin bin/rockbot_PAL50.bin
SRC = $(wildcard src/*.asm src/*.inc)

all: $(ROM) $(PAL_ROMS)

gen/stamp: tools/gen.py tools/music.py levels/levels.txt art/hero.txt
	python3 tools/gen.py levels/levels.txt gen
	python3 tools/music.py gen/music.inc gen/bass.inc
	@touch $@

$(ROM): $(SRC) gen/stamp
	@mkdir -p bin
	cd src && dasm main.asm -f3 -o../$(ROM) -l../bin/rockbot.lst -s../bin/rockbot.sym
	@test `stat -c %s $(ROM)` -eq 32768 || { echo "ROM is not 32K"; exit 1; }

# the same game with PAL colours, at 60 Hz and at 50 Hz
bin/rockbot_PAL60.bin: DEFS = -DPAL=1
bin/rockbot_PAL50.bin: DEFS = -DPAL=1 -DPAL50=1
$(PAL_ROMS): $(SRC) gen/stamp
	@mkdir -p bin
	cd src && dasm main.asm -f3 $(DEFS) -o../$@

run: $(ROM)
	stella -bs F4 $(ROM)

test: $(ROM)
	python3 tools/crossbank.py
	python3 tools/test.py
	python3 tools/reach.py

clean:
	rm -rf gen bin

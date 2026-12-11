#!/usr/bin/env python3
"""A bank only sees its own ROM. Fail if code reads or calls a label that lives
in another bank (FAR calls are the only way across)."""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
# listing lines: number, ROM image address (bank = address / 4K), bytes, source
LINE = re.compile(r"^\s*\d+\s+([0-9a-f]{4})\s(?:\s*(?:[0-9a-f]{2} )+\*?)?(.*)$")
OPS = ("lda ldx ldy sta stx sty adc sbc and ora eor cmp cpx cpy bit inc dec "
       "asl lsr rol ror jmp jsr").split()


def main():
    bank_of, uses = {}, []
    for line in (ROOT / "bin/rockbot.lst").read_text(errors="replace").splitlines():
        m = LINE.match(line)
        if not m:
            continue
        bank, code = int(m[1], 16) >> 12, m[2].split(";")[0].strip()
        label = re.match(r"^([A-Za-z_]\w*):?(?:\s+subroutine)?$", code)
        if label and label[1].lower() not in OPS:
            bank_of.setdefault(label[1], set()).add(bank)
        if int(m[1], 16) & 0xFFF >= 0xFE0:
            continue                    # boot stubs switch banks first
        for ref in re.findall(r"^(?:%s)(?:\.w)?\s+\(?([A-Za-z_]\w*)" % "|".join(OPS), code):
            uses.append((bank, ref, line.strip()))
    bad = [(b, r, l) for b, r, l in uses
           if r in bank_of and b not in bank_of[r] and not r.startswith(("FAR", "RESET"))]
    for b, ref, line in bad:
        print(f"bank {b} uses {ref} of bank {sorted(bank_of[ref])}: {line}")
    print(f"{len(uses)} references, {len(bad)} across banks")
    sys.exit(1 if bad or len(uses) < 500 else 0)


if __name__ == "__main__":
    main()

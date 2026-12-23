"""Instruction-level reference model of the implemented MIPS subset."""

START = 0x00400000
MASK = 0xFFFFFFFF
DMEM_WORDS = 1024

# FSM states each instruction passes through in rtl/control_unit.sv
CYCLES = {"r": 4, "i": 4, "lw": 5, "sw": 4, "branch": 4, "jump": 3}


def signed(v, bits=32):
    return v - (1 << bits) if v >> (bits - 1) & 1 else v


def run(words, max_steps=100_000):
    """Execute until the PC runs off the end. Returns (regs, dmem, cycles, steps)."""
    regs = [0] * 32
    dmem = [0] * DMEM_WORDS
    pc, cycles, steps = START, 0, 0
    end = START + 4 * len(words)

    while pc != end:
        steps += 1
        if steps > max_steps:
            raise RuntimeError("reference model: program did not finish")
        w = words[(pc - START) >> 2]
        pc = (pc + 4) & MASK

        op, rs, rt, rd = w >> 26, w >> 21 & 31, w >> 16 & 31, w >> 11 & 31
        sh, fn, imm = w >> 6 & 31, w & 63, w & 0xFFFF
        a, b, simm = regs[rs], regs[rt], signed(imm, 16)
        dest, val, kind = None, 0, "i"

        if op == 0:
            if fn == 0x08:
                pc, kind = a, "jump"
            else:
                dest, kind = rd, "r"
                val = {
                    0x20: a + b, 0x22: a - b,
                    0x24: a & b, 0x25: a | b, 0x26: a ^ b, 0x27: ~(a | b),
                    0x2A: int(signed(a) < signed(b)),
                    0x00: b << sh, 0x02: b >> sh, 0x03: signed(b) >> sh,
                }[fn]
        elif op in (0x02, 0x03):
            kind = "jump"
            if op == 0x03:
                dest, val = 31, pc
            pc = (pc & 0xF0000000) | (w & 0x03FFFFFF) << 2
        elif op in (0x04, 0x05):
            kind = "branch"
            if (a == b) == (op == 0x04):
                pc = (pc + (simm << 2)) & MASK
        elif op == 0x23:
            kind, dest, val = "lw", rt, dmem[((a + simm) & MASK) >> 2 & 1023]
        elif op == 0x2B:
            kind = "sw"
            dmem[((a + simm) & MASK) >> 2 & 1023] = b
        else:
            dest = rt
            val = {
                0x08: a + simm, 0x0A: int(signed(a) < simm),
                0x0C: a & imm, 0x0D: a | imm, 0x0E: a ^ imm,
            }[op]

        if dest:
            regs[dest] = val & MASK
        cycles += CYCLES[kind]

    return regs, dmem, cycles, steps

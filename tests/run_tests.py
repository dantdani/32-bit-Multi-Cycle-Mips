#!/usr/bin/env python3
"""Run programs on the RTL and on the reference model and compare the results.

Checks every register, all of data memory and the cycle count, for each program
in programs/ and for randomly generated ones.

    python3 tests/run_tests.py [--random N] [--seed S]

Needs Icarus Verilog 12 or later (iverilog, vvp).
"""
import argparse
import random
import subprocess
import sys
import tempfile
from pathlib import Path

import ref_model

ROOT = Path(__file__).resolve().parent.parent
R3 = ["add", "sub", "and", "or", "xor", "nor", "slt"]
SHIFT = ["sll", "srl", "sra"]
IMM = ["addi", "slti", "andi", "ori", "xori"]


def assemble(asm):
    out = subprocess.run([sys.executable, ROOT / "tools/assembler.py", asm],
                         capture_output=True, text=True)
    if out.returncode:
        raise RuntimeError(f"assembler failed on {asm}:\n{out.stderr}")
    return [int(x, 16) for x in out.stdout.split()]


def random_program(rng, length=120):
    """Random mix of every implemented instruction; branches and jumps go forward."""
    r = lambda: f"${rng.randrange(32)}"
    dst = lambda: f"${rng.choice([i for i in range(32) if i != 28])}"   # $28 is the base pointer
    lines = ["addi $28, $zero, 2048"]
    lines += [f"addi ${i}, $zero, {rng.randint(-32768, 32767)}" for i in range(1, 28)]
    for n in range(length):
        fwd = f"L{min(n + rng.randint(1, 4), length)}"
        op = rng.choice(["r3"] * 4 + ["shift"] * 2 + ["imm"] * 3 +
                        ["lw", "sw", "sw", "beq", "bne", "j", "jal", "jr"])
        if op == "r3":
            s = f"{rng.choice(R3)} {dst()}, {r()}, {r()}"
        elif op == "shift":
            s = f"{rng.choice(SHIFT)} {dst()}, {r()}, {rng.randrange(32)}"
        elif op == "imm":
            name = rng.choice(IMM)
            lo, hi = (-32768, 32767) if name in ("addi", "slti") else (0, 65535)
            s = f"{name} {dst()}, {r()}, {rng.randint(lo, hi)}"
        elif op == "lw":
            s = f"lw {dst()}, {4 * rng.randint(-512, 511)}($28)"
        elif op == "sw":
            s = f"sw {r()}, {4 * rng.randint(-512, 511)}($28)"
        elif op in ("beq", "bne"):
            a = r()
            s = f"{op} {a}, {rng.choice([a, r()])}, {fwd}"
        elif op == "jr":
            # jal records the address of S{n}; add 12 to it and jr past the filler
            lines += [f"L{n}:", f"jal S{n}", f"S{n}:", "addi $31, $31, 12", "jr $31",
                      f"addi {dst()}, $zero, 999"]
            continue
        else:
            s = f"{op} {fwd}"
        lines += [f"L{n}:", s]
    lines += [f"L{length}:", "nop"]
    return "\n".join(lines) + "\n"


def check(name, asm, sim, tmp):
    words = assemble(asm)
    if len(words) > 512:
        raise RuntimeError(f"{name}: program does not fit in instruction memory")
    regs, dmem, cycles, steps = ref_model.run(words)

    prog, rf, df = tmp / "prog.mem", tmp / "regs.hex", tmp / "dmem.hex"
    prog.write_text("\n".join(f"{w:08x}" for w in words) + "\n")
    halt = ref_model.START + 4 * len(words)
    out = subprocess.run(["vvp", "-n", sim, f"+prog={prog}", f"+halt={halt:x}",
                          f"+regs={rf}", f"+dmem={df}"], capture_output=True, text=True, timeout=120)

    load = lambda p: [x for x in p.read_text().split("\n") if x and not x.startswith("//")]
    problems = []
    if "CYCLES" not in out.stdout:
        return [f"simulation did not finish: {out.stdout.strip()[-200:]}"], steps, 0
    got_regs = [int(x, 16) for x in " ".join(load(rf)).split()]
    got_dmem = [int(x, 16) for x in " ".join(load(df)).split()]
    got_cycles = int(out.stdout.split("CYCLES")[1].split()[0])
    got_regs[0] = 0     # $zero is forced to 0 on read, not in storage
    problems += [f"${i}: got {g:08x}, expected {e:08x}"
                 for i, (g, e) in enumerate(zip(got_regs, regs)) if g != e]
    problems += [f"mem[{4 * i}]: got {g:08x}, expected {e:08x}"
                 for i, (g, e) in enumerate(zip(got_dmem, dmem)) if g != e]
    if got_cycles != cycles:
        problems.append(f"cycles: got {got_cycles}, expected {cycles}")
    return problems, steps, got_cycles


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--random", type=int, default=50, help="number of random programs")
    ap.add_argument("--seed", type=int, default=1)
    args = ap.parse_args()

    failed = 0
    with tempfile.TemporaryDirectory() as d:
        tmp = Path(d)
        sim = tmp / "cpu.vvp"
        subprocess.run(["iverilog", "-g2012", "-Wall", "-Wno-timescale", "-I", ROOT / "rtl", "-o", sim,
                        ROOT / "tb/cpu_tb.sv", *sorted((ROOT / "rtl").glob("*.sv"))], check=True)

        for asm in sorted((ROOT / "programs").glob("*.asm")):
            problems, steps, cyc = check(asm.name, asm, sim, tmp)
            failed += bool(problems)
            print(f"{'FAIL' if problems else 'PASS'}  {asm.name:<18} {steps:>5} instructions {cyc:>6} cycles")
            for p in problems[:10]:
                print("      " + p)

        total = 0
        for k in range(args.random):
            asm = tmp / "random.asm"
            asm.write_text(random_program(random.Random(args.seed * 100_003 + k)))
            problems, steps, _ = check(f"random {k}", asm, sim, tmp)
            total += steps
            if problems:
                failed += 1
                print(f"FAIL  random program {k} (seed {args.seed})")
                for p in problems[:10]:
                    print("      " + p)
        if args.random:
            print(f"ran   {args.random} random programs, {total} instructions")

    print("all passed" if not failed else f"{failed} failed")
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
#
# Two-pass MIPS assembler for the instructions this CPU implements.
#
# Usage:
#    python3 tools/assembler.py program.asm > program.mem
#
# Output is one 32-bit instruction per line in hex, ready for $readmemh.

import sys, re

# small helper for parsing memory operands like 4($t0)
MEM_RE = re.compile(r'^\s*([+-]?(?:0x[0-9A-Fa-f]+|\d+))\s*\(\s*(\$\w+|\$\d+)\s*\)\s*$')

# convert 32-bit binary string to 8-hex-digit string
def bin_to_hex(x: str) -> str:
    y = hex(int(x, 2))[2:]
    if len(y) < 8:
        y = (8 - len(y)) * "0" + y
    return y

# convert signed or unsigned decimal/hex into two's complement binary of width nbits
def dec_to_bin(value, nbits: int) -> str:
    value = int(value)
    fill = "0"
    if value < 0:
        value = (abs(value) ^ 0xFFFFFFFF) + 1
        fill = "1"
    b = bin(value)[2:]
    if len(b) < nbits:
        b = (nbits - len(b)) * fill + b
    if len(b) > nbits:
        b = b[-nbits:]
    return b

# register encodings (5 bits). numeric aliases $0..$31 added later.
registers = {
    '$zero': dec_to_bin(0, 5),
    '$at':   dec_to_bin(1, 5),
    '$v0':   dec_to_bin(2, 5),
    '$v1':   dec_to_bin(3, 5),
    '$a0':   dec_to_bin(4, 5),
    '$a1':   dec_to_bin(5, 5),
    '$a2':   dec_to_bin(6, 5),
    '$a3':   dec_to_bin(7, 5),
    '$t0':   dec_to_bin(8, 5),
    '$t1':   dec_to_bin(9, 5),
    '$t2':   dec_to_bin(10, 5),
    '$t3':   dec_to_bin(11, 5),
    '$t4':   dec_to_bin(12, 5),
    '$t5':   dec_to_bin(13, 5),
    '$t6':   dec_to_bin(14, 5),
    '$t7':   dec_to_bin(15, 5),
    '$s0':   dec_to_bin(16, 5),
    '$s1':   dec_to_bin(17, 5),
    '$s2':   dec_to_bin(18, 5),
    '$s3':   dec_to_bin(19, 5),
    '$s4':   dec_to_bin(20, 5),
    '$s5':   dec_to_bin(21, 5),
    '$s6':   dec_to_bin(22, 5),
    '$s7':   dec_to_bin(23, 5),
    '$t8':   dec_to_bin(24, 5),
    '$t9':   dec_to_bin(25, 5),
    '$k0':   dec_to_bin(26, 5),
    '$k1':   dec_to_bin(27, 5),
    '$gp':   dec_to_bin(28, 5),
    '$sp':   dec_to_bin(29, 5),
    '$fp':   dec_to_bin(30, 5),
    '$ra':   dec_to_bin(31, 5),
}
# accept numeric register names too
registers.update({f'${i}': dec_to_bin(i, 5) for i in range(32)})

def reg_bits(tok: str) -> str:
    t = tok.lower()
    if t in registers:
        return registers[t]
    raise ValueError(f"Unknown register {tok}")

def imm_bits(tok: str, nbits: int) -> str:
    return dec_to_bin(int(tok, 0), nbits)

def parse_mem(tok: str) -> tuple[str, str]:
    m = MEM_RE.match(tok)
    if not m:
        raise ValueError(f"Bad memory operand: {tok}")
    imm_tok = m.group(1) or "0"
    rs_tok = m.group(2)
    return imm_bits(imm_tok, 16), reg_bits(rs_tok)

# R-type names (including shifts and jr)
rtypes = [
    "add", "sub", "and", "or", "xor", "nor", "sll", "sra", "srl",
    "slt", "jr"
]

# small set of I-type arithmetic/logical immediates
itypes = ["addi", "andi", "ori", "xori", "slti"]

# opcodes mapping (6 bits)
op_codes = {
    "rtype": "000000",  # default for R-type
    # jumps
    "j":    "000010",
    "jal":  "000011",
    # branches
    "beq":  "000100",
    "bne":  "000101",
    # immediates
    "addi": "001000",
    "slti": "001010",
    "andi": "001100",
    "ori":  "001101",
    "xori": "001110",
    # data transfer
    "lw":   "100011",
    "sw":   "101011",
}

# function codes for R-type (6 bits)
function_codes = {
    "add": "100000",
    "sub": "100010",
    "and": "100100",
    "or":  "100101",
    "xor": "100110",
    "nor": "100111",
    "slt": "101010",
    # shifts
    "sll": "000000",
    "srl": "000010",
    "sra": "000011",
    # control
    "jr":  "001000",
}

class Assembler():
    '''
    Lightweight MIPS assembler: reads a text file of assembly and prints
    32-bit machine code words (as 8-hex-digit strings) to stdout.
    '''
    def assemble(self, optionalfile=None):
        labels = {}
        parsed_lines = []
        # keep original conventional start address used in many MIPS examples
        address = 0x00400000
        line_count = 0

        if optionalfile:
            f = open(optionalfile, "r")
        else:
            me, fname = sys.argv
            f = open(fname, "r")

        # regex that allows 0–3 arguments (so "nop" is valid)
        LINE_RE = re.compile(
            r'^\s*(?:(?P<label>[A-Za-z_]\w*):\s*)?'   # optional label
            r'(?P<instr>\w+)'                         # instruction
            r'(?:\s+(?P<arg0>[^\s,#;]+)'              # optional arg0
            r'(?:\s*,?\s*(?P<arg1>[^\s,#;]+))?'       # optional arg1
            r'(?:\s*,?\s*(?P<arg2>[^\s,#;]+))?'       # optional arg2
            r')?'                                     # whole arg group optional
            r'\s*(?:[#;].*)?$'
        )

        for line in f:
            line_count += 1
            # skip blank lines and comment-only lines
            if not line.strip() or line.strip().startswith("#"):
                continue

            # a label may sit on a line of its own
            alone = re.match(r'^\s*([A-Za-z_]\w*):\s*(?:[#;].*)?$', line)
            if alone:
                if alone.group(1) in labels:
                    raise ValueError(f"Duplicate label '{alone.group(1)}' on line {line_count}")
                labels[alone.group(1)] = address
                continue

            m = LINE_RE.match(line)
            if not m:
                raise ValueError(f"Cannot parse line {line_count}: {line.strip()}")

            label = m.group("label")
            instr = m.group("instr").lower()
            args = [m.group(g) for g in ("arg0", "arg1", "arg2") if m.group(g)]

            if label:
                if label in labels:
                    raise ValueError(f"Duplicate label '{label}' on line {line_count}")
                labels[label] = address

            line_attr = {
                "line_number": line_count,
                "instruction": instr,
                "args": args,
                "address": address
            }
            parsed_lines.append(line_attr)
            address += 4
        f.close()

        for line in parsed_lines:
            instr = line['instruction']
            args  = line['args']
            pc    = line.get('address', 0)

            if instr == 'nop':
                # canonical nop encoding is 32'b0
                print(8 * "0")
                continue

            # R-type instruction space (including shifts and jr)
            if instr in rtypes:
                op = op_codes['rtype']
                if instr not in function_codes:
                    raise ValueError(f"Unknown R-type function for {instr} on line {line['line_number']}")
                funct = function_codes[instr]

                if instr in ('sll', 'srl', 'sra'):
                    # format: rd, rt, shamt
                    if len(args) != 3:
                        raise ValueError(f"{instr} expects 3 arguments on line {line['line_number']}")
                    rd = reg_bits(args[0])
                    rt = reg_bits(args[1])
                    rs = "00000"
                    try:
                        shamt_val = int(args[2], 0)
                    except Exception:
                        raise ValueError(f"Invalid shift amount '{args[2]}' on line {line['line_number']}")
                    if shamt_val < 0 or shamt_val > 31:
                        raise ValueError(f"Shift amount out of range on line {line['line_number']}")
                    shamt = dec_to_bin(shamt_val, 5)
                elif instr == 'jr':
                    # format: jr rs
                    if len(args) != 1:
                        raise ValueError(f"jr expects 1 argument on line {line['line_number']}")
                    rs = reg_bits(args[0])
                    rt = "00000"
                    rd = "00000"
                    shamt = "00000"
                else:
                    # typical R-type: rd, rs, rt
                    if len(args) != 3:
                        raise ValueError(f"{instr} expects 3 arguments on line {line['line_number']}")
                    rd = reg_bits(args[0])
                    rs = reg_bits(args[1])
                    rt = reg_bits(args[2])
                    shamt = "00000"

                bits = op + rs + rt + rd + shamt + funct
                print(bin_to_hex(bits))
                continue

            # I-type arithmetic/logical immediates
            if instr in itypes:
                if len(args) != 3:
                    raise ValueError(f"{instr} expects 3 arguments on line {line['line_number']}")
                op = op_codes[instr]
                rt = reg_bits(args[0])
                rs = reg_bits(args[1])
                try:
                    imm_val = int(args[2], 0)
                except Exception:
                    raise ValueError(f"Bad immediate '{args[2]}' on line {line['line_number']}")
                imm = dec_to_bin(imm_val, 16)
                bits = op + rs + rt + imm
                print(bin_to_hex(bits))
                continue

            # load/store
            if instr in ('lw', 'sw'):
                if len(args) != 2:
                    raise ValueError(f"{instr} expects 2 arguments on line {line['line_number']}")
                op = op_codes[instr]
                rt = reg_bits(args[0])
                imm, rs = parse_mem(args[1])
                bits = op + rs + rt + imm
                print(bin_to_hex(bits))
                continue

            # branches (PC-relative)
            if instr in ('beq', 'bne'):
                if len(args) != 3:
                    raise ValueError(f"{instr} expects 3 arguments on line {line['line_number']}")
                op = op_codes[instr]
                rs = reg_bits(args[0])
                rt = reg_bits(args[1])
                target = args[2]
                if target in labels:
                    offset = (labels[target] - (pc + 4)) // 4
                    imm = dec_to_bin(offset, 16)
                else:
                    try:
                        imm_val = int(target, 0)
                    except Exception:
                        raise ValueError(f"Unknown label '{target}' on line {line['line_number']}")
                    imm = dec_to_bin(imm_val, 16)
                bits = op + rs + rt + imm
                print(bin_to_hex(bits))
                continue

            # jumps
            if instr in ('j', 'jal'):
                if len(args) != 1:
                    raise ValueError(f"{instr} expects 1 argument on line {line['line_number']}")
                op = op_codes[instr]
                target_tok = args[0]
                if target_tok in labels:
                    target_addr = labels[target_tok]
                else:
                    try:
                        target_addr = int(target_tok, 0)
                    except Exception:
                        raise ValueError(f"Unknown label '{target_tok}' on line {line['line_number']}")
                index = (target_addr >> 2) & 0x03FFFFFF
                bits = op + dec_to_bin(index, 26)
                print(bin_to_hex(bits))
                continue

            # nothing matched
            raise ValueError(f"Unhandled instruction on line {line['line_number']}: {instr}")


if __name__ == "__main__":
    my_assembler = Assembler()
    my_assembler.assemble()

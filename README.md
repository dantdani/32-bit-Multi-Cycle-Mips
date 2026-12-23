# MIPS32 Multicycle CPU (SystemVerilog)

A 32-bit multicycle MIPS processor written in SystemVerilog, with its own assembler and a test suite that checks the RTL against a reference model. It targets the Opal Kelly XEM7310 (Xilinx Artix-7).

Built by Dandi Desta for CS 1410 (Computing Hardware) at Harvard, Fall 2025.

## Design

- **Multicycle datapath** with one shared memory port for instructions and data, and separate IR, MDR, A, B and ALUOut registers.
- **15-state control FSM.** Each instruction uses only the states it needs, so it takes 3 to 5 cycles.
- **22 instructions**, all covered by the tests.

| Type | Instructions | Cycles |
| --- | --- | --- |
| Register ALU | `add` `sub` `and` `or` `xor` `nor` `slt` | 4 |
| Shift | `sll` `srl` `sra` | 4 |
| Immediate | `addi` `slti` `andi` `ori` `xori` | 4 |
| Load | `lw` | 5 |
| Store | `sw` | 4 |
| Branch | `beq` `bne` | 4 |
| Jump | `j` `jal` `jr` | 3 |

`addi` and `slti` sign-extend their immediate; `andi`, `ori` and `xori` zero-extend. There are no branch delay slots, overflow exceptions, unsigned variants, or byte and halfword accesses.

```mermaid
flowchart LR
    IF[Fetch] --> ID[Decode]
    ID --> EXR[Execute R] --> WBR[Write back]
    ID --> EXI[Execute I] --> WBI[Write back]
    ID --> ADDR[Address] --> RD[Memory read] --> WBM[Write back]
    ADDR --> WR[Memory write]
    ID --> TGT[Branch target] --> BR[Compare]
    ID --> J[Jump / JAL / JR]
```

## Run the tests

Needs Python 3 and [Icarus Verilog](https://steveicarus.github.io/iverilog/) 12 or later.

```bash
python3 tests/run_tests.py                 # programs plus 50 random programs
python3 tests/run_tests.py --random 300    # longer run
```

Each program is assembled, run on the RTL and run on an instruction-level model in Python. The test passes only if all registers, all 1,024 words of data memory and the cycle count match. A 300-program run executes 40,410 random instructions covering the whole instruction set.

Assemble a program on its own:

```bash
python3 tools/assembler.py programs/fibonacci.asm > fibonacci.mem
```

## Layout

| Path | Contents |
| --- | --- |
| `rtl/cpu.sv` | Datapath |
| `rtl/control_unit.sv` | Control FSM |
| `rtl/alu.sv`, `reg_file.sv`, `reg_en.sv` | ALU, register file, enabled register |
| `rtl/rw_ram.sv` | Memory model used in simulation |
| `rtl/cpu.svh` | Opcode, function-code and ALU definitions |
| `tools/assembler.py` | Two-pass assembler with labels |
| `programs/` | Test programs: Fibonacci, recursive calls, immediates, R-type |
| `tests/` | Test runner and reference model |
| `tb/cpu_tb.sv` | Testbench |
| `fpga/` | XEM7310 top level, clock divider, constraints and block RAM configuration |

## Memory map

| Region | Address | Size |
| --- | --- | --- |
| Data | `0x00000000` | 1,024 words |
| Instructions | `0x00400000` | 512 words |

The PC resets to `0x00400000`. On the FPGA both regions share one 1,536-word true dual-port block RAM: port A serves the CPU and port B lets the host load programs and read results over USB.

## FPGA build

1. In Vivado, create a project for the XC7A75T and add `rtl/` (except `rw_ram.sv`), `fpga/*.sv`, `fpga/XEM7310.xdc` and `fpga/ip/blk_mem_gen_0.xci`.
2. Add Opal Kelly's FrontPanel HDL for the XEM7310. It comes with the FrontPanel SDK and is not included here.
3. Set `cpu_top` as the top module and generate the bitstream.

| FrontPanel endpoint | Use |
| --- | --- |
| WireIn `0x11`, bit 0 | Reset the clock divider |
| WireIn `0x12`, bit 0 | CPU start / reset control |
| TriggerIn `0x40`, bit 0 | Reset the host memory pointers |
| PipeIn `0x80` / PipeOut `0xA0` | Load / read back memory |
| WireOut `0x20` to `0x3F` | Registers `$0` to `$31` |

## Credits

The CS 1410 staff provided the lab specification and starter files, including the FrontPanel wrapper. The constraints are based on Opal Kelly's XEM7310 template.

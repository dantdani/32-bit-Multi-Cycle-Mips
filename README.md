# MIPS32 Multicycle CPU (FPGA-Ready)

## Overview
This project implements a 32-bit multicycle MIPS CPU, featuring a complete control finite state machine (FSM), datapath, and memory interface. It is designed for understanding processor architecture and is synthesis-ready for FPGA deployment.

## Features
- **32-bit Architecture**: Full 32-bit data paths and registers.
- **Multicycle Execution**: Instructions are broken down into multiple clock cycles (Fetch, Decode, Execute, Memory, Writeback).
- **Supported Instructions**: 
    - Arithmetic: `add`, `sub`, `addi`, `addu`, `subu`, `addiu`
    - Logical: `and`, `or`, `xor`, `nor`, `andi`, `ori`, `xori`
    - Shift: `sll`, `srl`, `sra`
    - Comparison: `slt`, `slti`
    - Branch/Jump: `beq`, `bne`, `j`, `jal`, `jr`
    - Memory: `lw`, `sw`
- **FPGA Integration**: Includes modules for interfacing with FPGA IO (LEDs, 7-segment displays, switches).
- **Tooling**: Includes a custom assembler and client utilities for memory initialization.

## Repo Structure
- `rtl/`: SystemVerilog/Verilog source code for the CPU, datapath, and control unit.
- `tb/`: Testbenches for verification of individual modules and the full top-level CPU.
- `assembler/`: Python/C based assembler to convert MIPS assembly to machine code.
- `fpga/`: Constraint files (.xdc) and top-level wrappers for FPGA synthesis.
- `client/`: Host-side scripts/utilities for communicating with the FPGA implementation.
- `tests/`: Assembly programs, golden output vectors, and regression test scripts.
- `docs/`: Design notes and diagrams.

## Build & Run

### Simulation
To ignore specific instructions for running the simulation, assume a standard Verilog simulator (like ModelSim or Vivado Simulator) is used.
1. Compile the sources in `rtl/` and the desired testbench in `tb/`.
2. Run the simulation.

### Assembler
Use the tools in `assembler/` to compile assembly (`.s` or `.asm`) files into memory initialization files (`.mem` or `.hex`).
```bash
# Example usage (adjust based on actual script name)
python assembler/assembler.py tests/example.s
```

### FPGA Synthesis
The project relies on Xilinx Vivado for synthesis and implementation.
1. Create a new project in Vivado.
2. Add source files from `rtl/`.
3. Add constraint files from `fpga/`.
4. Run synthesis and implementation to generate the bitstream.

## Notes
Designed as a personal hardware project exploring computer architecture concepts.

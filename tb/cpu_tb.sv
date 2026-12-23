`timescale 1ns / 1ps
`include "cpu.svh"

// Runs one program and writes the final register file and data memory to disk.
//
//   +prog=<hex>    instruction words, loaded at 0x00400000
//   +data=<hex>    optional data memory image
//   +halt=<hex>    stop when an instruction is fetched from this address
//   +regs=<file>   register dump      +dmem=<file>  data memory dump
//
// tests/run_tests.py compares the dumps with a reference model.
module cpu_tb;
    logic        clk = 1'b0;
    logic        rst = 1'b1;
    logic        wr_en;
    logic [31:0] mem_addr, w_data, r_data, instr;
    logic [31:0] regs [0:31];

    logic [31:0] halt_pc;
    int          cycles = 0;
    string       regs_file, dmem_file;

    cpu dut (
        .clk(clk), .clk_en(1'b1), .rst(rst),
        .r_data(r_data), .wr_en(wr_en), .mem_addr(mem_addr), .w_data(w_data),
        .instr(instr), .regs_ok(regs)
    );

    rw_ram mem (
        .clk(clk), .clk_en(1'b1), .wr_en(wr_en),
        .addr(mem_addr), .w_data(w_data), .r_data(r_data)
    );

    always #5 clk = ~clk;

    initial begin
        if (!$value$plusargs("halt=%h", halt_pc)) $fatal(1, "missing +halt");
        if (!$value$plusargs("regs=%s", regs_file)) regs_file = "regs.hex";
        if (!$value$plusargs("dmem=%s", dmem_file)) dmem_file = "dmem.hex";
        if ($test$plusargs("vcd")) begin
            $dumpfile("cpu.vcd");
            $dumpvars(0, cpu_tb);
        end

        repeat (3) @(negedge clk);
        rst = 1'b0;

        while (!(dut.IRWrite && dut.PC == halt_pc)) begin
            @(negedge clk);
            cycles++;
            if (cycles > 200_000) $fatal(1, "timeout at pc=%h", dut.PC);
        end

        // read the array itself: Icarus does not dump arrays passed through ports
        $writememh(regs_file, dut.rf.regs);
        $writememh(dmem_file, mem.dmem);
        $display("CYCLES %0d", cycles);
        $finish;
    end
endmodule

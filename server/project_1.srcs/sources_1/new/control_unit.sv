`include "cpu.svh"

module control_unit (
    input  logic        clk,
    input  logic        rst,

    // From instruction / datapath (Flags)
    input  logic [5:0]  opcode,
    input  logic [5:0]  funct,
    input  logic        zero,        // used later for beq/bne (Part C)

    // ALU control
    output logic [3:0]  ALUControl,  // drives alu.op directly

    // PC / memory / instruction control
    output logic        PCWrite,     // enable PC update
    output logic        IorD,        // 0: use PC as mem_addr, 1: use ALUOut as mem_addr
    output logic        IRWrite,     // enable write into Instruction Register

    // ALU operand mux selection controls 
    output logic        ALUSrcA,     // 0: PC, 1: register A
    output logic [1:0]  ALUSrcB,     // 00: B, 01: 4, 10: imm, 11: imm<<2

    // Register writeback control
    output logic        RegDst,      // 0: rt, 1: rd
    output logic        RegWrite,    // write enable for reg file

    // PC source mux
    output logic        PCSrc        // 0: ALU result, 1: ALUOut
);

    // =========================
    // State encoding
    // =========================
    typedef enum logic [1:0] {
        S_IF   = 2'd0,  // Instruction Fetch
        S_ID   = 2'd1,  // Instruction Decode / Reg Fetch
        S_EX_R = 2'd2,  // Execute R-type only for this part
        S_WB_R = 2'd3   // Writeback R-type
    } state_t;

    state_t state, next_state;

    // =========================
    // State register
    // =========================
    always_ff @(posedge clk or posedge rst) begin
        if (rst)
            state <= S_IF;      // start in IF on reset
        else
            state <= next_state;
    end

    // ======================================
    // Next-state logic (Part B only: R-type)
    // ======================================
    always_comb begin
        unique case (state)
            S_IF:   next_state = S_ID;
            // later you'll branch here based on opcode for I/J-type
            S_ID:   next_state = S_EX_R;
            S_EX_R: next_state = S_WB_R;
            S_WB_R: next_state = S_IF;
            default: next_state = S_IF;
        endcase
    end

    // =========================
    // Output / control logic
    // =========================
    always_comb begin
        // ---------- default values (safe) ----------
        PCWrite    = 1'b0;
        IorD       = 1'b0;        // instruction memory (PC) only in Part B
        IRWrite    = 1'b0;

        ALUSrcA    = 1'b0;
        ALUSrcB    = 2'b00;

        RegDst     = 1'b0;
        RegWrite   = 1'b0;

        PCSrc      = 1'b0;        // PC comes from ALU result (PC+4) in Part B

        ALUControl = `ALU_ADD;    // default, overridden where needed

        // ---------- state-specific overrides ----------
        unique case (state)
            //--------------------------------------
            // Instruction Fetch
            //--------------------------------------
            S_IF: begin
                // PC = PC + 4, fetch instruction, write IR
                PCWrite    = 1'b1;          // update PC this cycle
                IorD       = 1'b0;          // use PC as memory address
                IRWrite    = 1'b1;          // load IR with r_data

                ALUSrcA    = 1'b0;          // A = PC
                ALUSrcB    = 2'b01;         // B = 4
                ALUControl = `ALU_ADD;      // ALU does PC + 4

                PCSrc      = 1'b0;          // PC <= ALU result
            end

            //--------------------------------------
            // Instruction Decode / Reg Fetch
            //--------------------------------------
            S_ID: begin
                // For Part B, mainly just read registers via reg_file
                // No writes, PC stays the same, ALU result is don't-care
                ALUSrcA    = 1'b0;
                ALUSrcB    = 2'b00;
                ALUControl = `ALU_ADD;      // don't-care
            end

            //--------------------------------------
            // Execute R-type
            //--------------------------------------
            S_EX_R: begin
                // Perform the R-type operation: result goes into ALUOut register

                ALUSrcA = 1'b1;             // use register A as ALU input A
                ALUSrcB = 2'b00;            // use register B as ALU input B

                RegDst   = 1'b1;            // destination = rd for R-type
                RegWrite = 1'b0;            // don't write back yet

                // Decode funct field to choose ALU operation
                unique case (funct)
                    `F_AND: ALUControl = `ALU_AND;
                    `F_OR:  ALUControl = `ALU_OR;
                    `F_XOR: ALUControl = `ALU_XOR;
                    `F_NOR: ALUControl = `ALU_NOR;
                    `F_SLL: ALUControl = `ALU_SLL;
                    `F_SRL: ALUControl = `ALU_SRL;
                    `F_SRA: ALUControl = `ALU_SRA;
                    `F_SLT: ALUControl = `ALU_SLT;
                    `F_ADD: ALUControl = `ALU_ADD;
                    `F_SUB: ALUControl = `ALU_SUB;
                    default: ALUControl = `ALU_ADD; // treat unknown funct as add / nop
                endcase
            end

            //--------------------------------------
            // Writeback R-type
            //--------------------------------------
            S_WB_R: begin
                // Write ALU result (latched in ALUOut) back to register file

                RegDst   = 1'b1;            // write rd
                RegWrite = 1'b1;            // perform register file write
                // PC, ALU, etc. otherwise idle
            end
        endcase
    end

endmodule

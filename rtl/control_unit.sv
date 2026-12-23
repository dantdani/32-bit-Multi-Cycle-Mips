`include "cpu.svh"

// Multicycle control unit supporting R-type, I-type, load/store, branch and jump instructions.
//
// This controller implements a simple finite state machine that sequences the
// datapath through the stages required to execute each supported MIPS
// instruction.  Compared to the textbook Harris & Harris machine, it drives
// additional microarchitectural enables (AWrite, BWrite, ALUOutWrite,
// MDRWrite) along with a small set of multiplexor controls (PCSrc,
// WriteDataSel, ImmSel).  PCSrc remains a single bit in this design; an
// extra Jump/Jr bit is provided to select between the normal PC update
// (from ALU or ALUOut) and the jump or jr targets.  Immediate values may
// be sign-extended or zero-extended based on the opcode.  Branch and
// branch-not instructions update PC conditionally using the `zero` input.

module control_unit (
    input  logic        clk,
    input  logic        rst,

    // Decoded instruction fields
    input  logic [5:0]  opcode,
    input  logic [5:0]  funct,
    input  logic        zero,       // ALU result == 0

    // ALU control output
    output logic [3:0]  ALUControl,

    // PC and memory controls
    output logic        PCWrite,
    output logic        IorD,
    output logic        IRWrite,

    // Operand selection
    output logic        ALUSrcA,
    output logic [1:0]  ALUSrcB,
    output logic        UseShamt,
    output logic        RegDst,
    output logic        RegWrite,
    output logic        PCSrc,
    output logic        ALUOutWrite,
    output logic        AWrite,
    output logic        BWrite,
    output logic        MemWrite,
    output logic        MDRWrite,
    output logic        ImmSel,
    output logic [1:0]  WriteDataSel,
    output logic        Jal,
    output logic        Jump,
    output logic        JrCtrl
);

    //=====================
    // State encoding
    //=====================
    typedef enum logic [3:0] {
        S_IF          = 4'd0,  // instruction fetch
        S_ID          = 4'd1,  // decode & register fetch
        S_EX_R        = 4'd2,  // execute R-type
        S_WB_R        = 4'd3,  // writeback R-type
        S_EX_I        = 4'd4,  // execute I-type ALU
        S_WB_I        = 4'd5,  // writeback I-type
        S_MEM_ADDR    = 4'd6,  // compute address for load/store
        S_MEM_RD      = 4'd7,  // memory read
        S_MEM_WB      = 4'd8,  // writeback load
        S_MEM_WR      = 4'd9,  // memory write
        S_BRANCH_ADDR = 4'd10, // compute branch target
        S_BRANCH      = 4'd11, // branch comparison
        S_JUMP        = 4'd12, // jump
        S_JAL         = 4'd13, // jump and link
        S_JR          = 4'd14  // jump register
    } state_t;

    state_t state, next_state;

    //=====================
    // Decode helpers
    //=====================
    logic is_rtype;
    logic is_jr;
    logic is_itype_al;
    logic is_branch;
    logic is_load;
    logic is_store;
    logic is_jump;
    logic is_jal;

    assign is_rtype    = (opcode == `OP_RTYPE);
    assign is_jr       = is_rtype && (funct == `F_JR);
    assign is_jump     = (opcode == `OP_J);
    assign is_jal      = (opcode == `OP_JAL);
    assign is_branch   = (opcode == `OP_BEQ) || (opcode == `OP_BNE);
    assign is_load     = (opcode == `OP_LW);
    assign is_store    = (opcode == `OP_SW);
    assign is_itype_al = (opcode == `OP_ADDI) || (opcode == `OP_ANDI) ||
                         (opcode == `OP_ORI)  || (opcode == `OP_XORI) ||
                         (opcode == `OP_SLTI);

    //=====================
    // State register
    //=====================
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            state <= S_IF;
        end else begin
            state <= next_state;
        end
    end

    //=====================
    // Next state logic
    //=====================
    always_comb begin
        next_state = S_IF; // default
        unique case (state)
            S_IF: begin
                next_state = S_ID;
            end
            S_ID: begin
                if (is_rtype && !is_jr)              next_state = S_EX_R;
                else if (is_itype_al)                next_state = S_EX_I;
                else if (is_load || is_store)         next_state = S_MEM_ADDR;
                else if (is_branch)                   next_state = S_BRANCH_ADDR;
                else if (is_jump)                     next_state = S_JUMP;
                else if (is_jal)                      next_state = S_JAL;
                else if (is_jr)                       next_state = S_JR;
                else                                   next_state = S_IF;
            end
            S_EX_R: begin
                next_state = S_WB_R;
            end
            S_WB_R: begin
                next_state = S_IF;
            end
            S_EX_I: begin
                next_state = S_WB_I;
            end
            S_WB_I: begin
                next_state = S_IF;
            end
            S_MEM_ADDR: begin
                if (is_load)       next_state = S_MEM_RD;
                else if (is_store) next_state = S_MEM_WR;
                else               next_state = S_IF;
            end
            S_MEM_RD: begin
                next_state = S_MEM_WB;
            end
            S_MEM_WB: begin
                next_state = S_IF;
            end
            S_MEM_WR: begin
                next_state = S_IF;
            end
            S_BRANCH_ADDR: begin
                next_state = S_BRANCH;
            end
            S_BRANCH: begin
                next_state = S_IF;
            end
            S_JUMP: begin
                next_state = S_IF;
            end
            S_JAL: begin
                next_state = S_IF;
            end
            S_JR: begin
                next_state = S_IF;
            end
            default: begin
                next_state = S_IF;
            end
        endcase
    end

    //=====================
    // PC write enable
    //=====================
    // The branch decision is kept out of the output block below: that block
    // drives the ALU inputs, so reading the ALU zero flag there would create a
    // false combinational loop.
    logic pc_write;
    logic branch_taken;

    assign branch_taken = (state == S_BRANCH) &&
                          ((opcode == `OP_BEQ && zero) || (opcode == `OP_BNE && !zero));
    assign PCWrite      = pc_write || branch_taken;

    //=====================
    // Output logic
    //=====================
    always_comb begin
        // defaults (safe)
        pc_write     = 1'b0;
        IorD         = 1'b0;
        IRWrite      = 1'b0;
        ALUSrcA      = 1'b0;
        ALUSrcB      = 2'b00;
        ALUControl   = `ALU_ADD;
        UseShamt     = 1'b0;
        RegDst       = 1'b0;
        RegWrite     = 1'b0;
        PCSrc        = 1'b0;
        ALUOutWrite  = 1'b0;
        AWrite       = 1'b0;
        BWrite       = 1'b0;
        MemWrite     = 1'b0;
        MDRWrite     = 1'b0;
        ImmSel       = 1'b0;        // 0 = sign-extend, 1 = zero-extend
        WriteDataSel = 2'b00;       // 00 = ALUOut, 01 = MDR, 10 = PC
        Jal          = 1'b0;
        Jump         = 1'b0;
        JrCtrl       = 1'b0;

        unique case (state)
            //=========================
            // Instruction Fetch
            //=========================
            S_IF: begin
                // Fetch instruction: PC <- PC + 4, IR <- mem[PC]
                pc_write    = 1'b1;
                IRWrite     = 1'b1;
                IorD        = 1'b0;      // address = PC
                ALUSrcA     = 1'b0;      // ALU X = PC
                ALUSrcB     = 2'b01;     // ALU Y = 4
                ALUControl  = `ALU_ADD;
                PCSrc       = 1'b0;      // next_PC = ALU result (PC + 4)
                // Do not write reg file or ALUOut/MDR in this stage
            end

            //=========================
            // Instruction Decode / Register Fetch
            //=========================
            S_ID: begin
                // Read regs into A/B
                AWrite      = 1'b1;
                BWrite      = 1'b1;
                // Optionally prepare ALU for PC+offset calculation (not needed here)
                ALUSrcA     = 1'b0;
                ALUSrcB     = 2'b00;
                ALUControl  = `ALU_ADD;
                // No writes
            end

            //=========================
            // Execute R-type
            //=========================
            S_EX_R: begin
                ALUSrcA     = 1'b1;      // use A
                ALUSrcB     = 2'b00;     // use B
                RegDst      = 1'b1;      // write to rd
                // Determine ALU operation from funct
                unique case (funct)
                    `F_AND: ALUControl = `ALU_AND;
                    `F_OR : ALUControl = `ALU_OR;
                    `F_XOR: ALUControl = `ALU_XOR;
                    `F_NOR: ALUControl = `ALU_NOR;
                    `F_SLL: begin
                        ALUControl = `ALU_SLL;
                        UseShamt   = 1'b1;
                    end
                    `F_SRL: begin
                        ALUControl = `ALU_SRL;
                        UseShamt   = 1'b1;
                    end
                    `F_SRA: begin
                        ALUControl = `ALU_SRA;
                        UseShamt   = 1'b1;
                    end
                    `F_SLT: ALUControl = `ALU_SLT;
                    `F_ADD: ALUControl = `ALU_ADD;
                    `F_SUB: ALUControl = `ALU_SUB;
                    default: ALUControl = `ALU_ADD;
                endcase
                ALUOutWrite = 1'b1;
            end

            //=========================
            // Writeback R-type
            //=========================
            S_WB_R: begin
                RegDst      = 1'b1;
                RegWrite    = 1'b1;
                WriteDataSel= 2'b00;    // write ALUOut to rd
            end

            //=========================
            // Execute I-type ALU
            //=========================
            S_EX_I: begin
                ALUSrcA     = 1'b1;      // use A (rs)
                ALUSrcB     = 2'b10;     // use immediate
                RegDst      = 1'b0;      // write to rt
                // Select zero or sign extension based on opcode
                ImmSel      = ((opcode == `OP_ANDI) || (opcode == `OP_ORI) || (opcode == `OP_XORI)) ? 1'b1 : 1'b0;
                // ALU operation based on opcode
                unique case (opcode)
                    `OP_ADDI: ALUControl = `ALU_ADD;
                    `OP_ANDI: ALUControl = `ALU_AND;
                    `OP_ORI : ALUControl = `ALU_OR;
                    `OP_XORI: ALUControl = `ALU_XOR;
                    `OP_SLTI: ALUControl = `ALU_SLT;
                    default : ALUControl = `ALU_ADD;
                endcase
                UseShamt    = 1'b0;
                ALUOutWrite = 1'b1;
            end

            //=========================
            // Writeback I-type
            //=========================
            S_WB_I: begin
                RegDst      = 1'b0;
                RegWrite    = 1'b1;
                WriteDataSel= 2'b00;    // ALUOut
            end

            //=========================
            // Address calculation for load/store
            //=========================
            S_MEM_ADDR: begin
                ALUSrcA     = 1'b1;      // use A (rs)
                ALUSrcB     = 2'b10;     // use immediate
                ImmSel      = 1'b0;      // sign extend for offsets
                ALUControl  = `ALU_ADD;  // address = rs + imm
                ALUOutWrite = 1'b1;
            end

            //=========================
            // Memory Read (LW)
            //=========================
            S_MEM_RD: begin
                IorD        = 1'b1;      // memory address = ALUOut
                MemWrite    = 1'b0;      // not a store
                MDRWrite    = 1'b1;      // latch memory data into MDR
            end

            //=========================
            // Memory Writeback (LW)
            //=========================
            S_MEM_WB: begin
                RegDst      = 1'b0;      // write to rt
                RegWrite    = 1'b1;
                WriteDataSel= 2'b01;    // write MDR into register file
            end

            //=========================
            // Memory Write (SW)
            //=========================
            S_MEM_WR: begin
                IorD        = 1'b1;      // address = ALUOut
                MemWrite    = 1'b1;      // enable memory write
                // data to store comes from B in datapath
            end

            //=========================
            // Branch target calculation
            //=========================
            S_BRANCH_ADDR: begin
                // Compute branch target: PC + (imm << 2)
                ALUSrcA     = 1'b0;      // use PC
                ALUSrcB     = 2'b11;     // use imm<<2
                ALUControl  = `ALU_ADD;
                ALUOutWrite = 1'b1;      // store in ALUOut
            end

            //=========================
            // Branch comparison and PC update
            //=========================
            S_BRANCH: begin
                // Compare A and B by subtracting
                ALUSrcA     = 1'b1;
                ALUSrcB     = 2'b00;
                ALUControl  = `ALU_SUB;
                // branch_taken below decides whether the PC is written
                PCSrc        = 1'b1;     // use ALUOut (branch target) as next_PC
            end

            //=========================
            // Unconditional Jump
            //=========================
            S_JUMP: begin
                // Set PC to jump target in datapath (jump_target)
                pc_write    = 1'b1;
                Jump        = 1'b1;
                // PCSrc and other controls remain default
            end

            //=========================
            // Jump and Link
            //=========================
            S_JAL: begin
                // Write link register with return address (PC)
                pc_write    = 1'b1;
                Jump        = 1'b1;
                Jal         = 1'b1;
                RegWrite    = 1'b1;
                WriteDataSel= 2'b10;    // write PC into reg31
            end

            //=========================
            // Jump Register (JR)
            //=========================
            S_JR: begin
                // Set PC to the contents of A register (rs)
                pc_write    = 1'b1;
                JrCtrl      = 1'b1;
                // no reg writes
            end
            default: ; // keep the safe defaults
        endcase
    end

endmodule
`include "cpu.svh"
/* im a cat, meow! */

module cpu
    #(
        parameter DATA_WIDTH = 32,
        parameter ADDR_WIDTH = 5
    )
    (
        input  logic clk,
        input  logic clk_en,
        input  logic rst,

        // memory interface
        input  logic [31:0] r_data,      // data read from memory
        output logic        wr_en,       // write enable to memory
        output logic [31:0] mem_addr,    // address to memory
        output logic [31:0] w_data,      // data to write to memory

        // debug
        output logic [31:0] instr,       // current instruction (IR)
        output logic [DATA_WIDTH-1:0] regs_ok [0:2**ADDR_WIDTH-1]
    );

    // ============================================================
    // Datapath signals
    // ============================================================

    // PC and next PC
    logic [31:0] PC;
    logic [31:0] next_PC;

    // Instruction register
    logic [31:0] IR;

    // Register file read data
    logic [31:0] rd1, rd2;

    // A/B pipeline registers for ALU inputs
    logic [31:0] A, B;

    // ALU signals
    logic [31:0] alu_inA, alu_inB;
    logic [31:0] alu_result;
    logic        alu_zero;

    // ALUOut register
    logic [31:0] ALUOut;

    // Decoded instruction fields
    logic [5:0] opcode, funct;
    logic [4:0] rs, rt, rd;
    logic [4:0] write_reg;
    logic [4:0] shamt;
    logic [31:0] shamt_zx;

    // Immediate (for later parts; mostly unused in Part B)
    logic [15:0] imm16;
    logic [31:0] imm_ext, imm_shifted;

    // Control signals
    logic [3:0] ALUControl;
    logic       PCWrite;
    logic       IorD;
    logic       IRWrite;
    logic       ALUSrcA;
    logic [1:0] ALUSrcB;
    logic       RegDst;
    logic       RegWrite;
    logic       PCSrc;
    logic       UseShamt;
    logic       ALUOutWrite;
    // New control signals for Part C
    logic       AWrite;
    logic       BWrite;
    logic       MemWrite;
    logic       MDRWrite;
    logic       ImmSel;
    logic [1:0] WriteDataSel;
    logic       Jal;
    logic       Jump;
    logic       JrCtrl;

    // ============================================================
    // Decode instruction fields
    // ============================================================
    assign opcode   = IR[31:26];
    assign rs       = IR[25:21];
    assign rt       = IR[20:16];
    assign rd       = IR[15:11];
    assign funct    = IR[5:0];
    assign shamt    = IR[10:6];
    assign shamt_zx = {27'b0, shamt};

    // expose current instruction for debug
    assign instr = IR;

    // immediate stuff (for future I-type/branch; safe to have now)
    assign imm16       = IR[15:0];
    assign imm_ext     = {{16{imm16[15]}}, imm16};
    assign imm_shifted = imm_ext << 2;

    // ============================================================
    // Program Counter
    // ============================================================
    // Compute jump target from instruction
    logic [31:0] jump_target;
    assign jump_target = {PC[31:28], IR[25:0], 2'b00};

    // Next PC selection: normal, branch (ALUOut), jump, or jr
    logic [31:0] next_PC;
    assign next_PC = Jump   ? jump_target :
                      (JrCtrl ? A :
                      (PCSrc ? ALUOut : alu_result));

    reg_en #(
        .N   (32),
        .INIT(`I_START_ADDRESS)
    ) pc_reg (
        .clk (clk),
        .rst (rst),
        .en  (PCWrite && clk_en),
        .d   (next_PC),
        .q   (PC)
    );

    // ============================================================
    // Instruction Register
    // ============================================================
    reg_en #(
        .N   (32),
        .INIT(32'h00000000)
    ) ir_reg (
        .clk (clk),
        .rst (rst),
        .en  (IRWrite && clk_en),
        .d   (r_data),
        .q   (IR)
    );

    // ============================================================
    // Register File
    // ============================================================
    // Write address selection: for JAL write to $ra (31), otherwise use rd or rt
    logic [4:0] rf_w_addr;
    assign rf_w_addr = (Jal) ? 5'd31 : (RegDst ? rd : rt);

    // Memory data register (MDR) to hold load results
    logic [31:0] MDR;
    reg_en #(.N(32), .INIT(32'h0)) mdr_reg (
        .clk(clk),
        .rst(rst),
        .en (MDRWrite && clk_en),
        .d  (r_data),
        .q  (MDR)
    );

    // Register file write data selection
    logic [31:0] rf_w_data;
    always_comb begin
        unique case (WriteDataSel)
            2'b00: rf_w_data = ALUOut;
            2'b01: rf_w_data = MDR;
            2'b10: rf_w_data = PC;
            default: rf_w_data = ALUOut;
        endcase
    end

    reg_file #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) rf (
        .clk    (clk),
        .wr_en  (RegWrite && clk_en),
        .w_addr (rf_w_addr),
        .r0_addr(rs),
        .r1_addr(rt),
        .w_data (rf_w_data),
        .r0_data(rd1),
        .r1_data(rd2),
        .regs_ok(regs_ok)
    );

    // ============================================================
    // A and B registers (pipeline regs for ALU inputs)
    // Use reg_en with write enable so that A/B only update during ID
    reg_en #(.N(32), .INIT(32'h0)) regA (
        .clk(clk),
        .rst(rst),
        .en (AWrite && clk_en),
        .d  (rd1),
        .q  (A)
    );

    reg_en #(.N(32), .INIT(32'h0)) regB (
        .clk(clk),
        .rst(rst),
        .en (BWrite && clk_en),
        .d  (rd2),
        .q  (B)
    );

    // ============================================================
    // ALU input selection (with shift support)
    // ============================================================
    // For non-shift ops:
    //   ALUSrcA: 0 -> PC, 1 -> A
    //   ALUSrcB: 00 -> B, 01 -> 4, 10 -> imm_ext, 11 -> imm_shifted
    //
    // For shift ops (UseShamt == 1):
    //   X = B (rt value)
    //   Y = shamt_zx

    logic [31:0] four;
    logic [31:0] alu_B_base;
    assign four = 32'd4;

    // Base ALU A before shift override
    logic [31:0] alu_A_base;
    assign alu_A_base = (ALUSrcA == 1'b0) ? PC : A;

    // Base ALU B before shift override
    // Choose between sign-extended and zero-extended immediates based on ImmSel
    logic [31:0] imm_zext;
    logic [31:0] imm_final;
    assign imm_zext = {16'h0000, imm16};
    assign imm_final = ImmSel ? imm_zext : imm_ext;

    always_comb begin
        unique case (ALUSrcB)
            2'b00: alu_B_base = B;
            2'b01: alu_B_base = four;
            2'b10: alu_B_base = imm_final;   // use immediate (sign or zero ext)
            2'b11: alu_B_base = imm_shifted; // use imm<<2 for branches
            default: alu_B_base = B;
        endcase
    end

    // Final ALU inputs
    assign alu_inA = UseShamt ? B         : alu_A_base;
    assign alu_inB = UseShamt ? shamt_zx  : alu_B_base;

    // ============================================================
    // ALU + ALUOut
    // ============================================================
    alu #(.N(32)) alu0 (
        .x   (alu_inA),
        .y   (alu_inB),
        .op  (ALUControl),
        .z   (alu_result),
        .zero(alu_zero)
    );

    // Latch ALU result only in the EX_R state (via ALUOutWrite)
    reg_en #(.N(32)) aluout_reg (
        .clk(clk),
        .rst(rst),
        .en (ALUOutWrite && clk_en),
        .d  (alu_result),
        .q  (ALUOut)
    );

    // ============================================================
    // Memory interface
    // ============================================================
    // IorD: 0 -> PC (instruction), 1 -> ALUOut (data)
    assign mem_addr = (IorD == 1'b0) ? PC : ALUOut;

    // Memory interface
    // Drive address either from PC (instruction fetch) or ALUOut (data access)
    // wr_en is asserted only on stores (MemWrite). w_data always drives B.
    assign wr_en  = MemWrite && clk_en;
    assign w_data = B;

    // ============================================================
    // Control Unit
    // ============================================================
    control_unit cu (
        .clk        (clk),
        .rst        (rst),
        .opcode     (opcode),
        .funct      (funct),
        .zero       (alu_zero),

        // ALU and core control outputs
        .ALUControl (ALUControl),
        .PCWrite    (PCWrite),
        .IorD       (IorD),
        .IRWrite    (IRWrite),
        .ALUSrcA    (ALUSrcA),
        .ALUSrcB    (ALUSrcB),
        .UseShamt   (UseShamt),
        .RegDst     (RegDst),
        .RegWrite   (RegWrite),
        .PCSrc      (PCSrc),
        .ALUOutWrite(ALUOutWrite),
        // New control outputs for Part C
        .AWrite     (AWrite),
        .BWrite     (BWrite),
        .MemWrite   (MemWrite),
        .MDRWrite   (MDRWrite),
        .ImmSel     (ImmSel),
        .WriteDataSel(WriteDataSel),
        .Jal        (Jal),
        .Jump       (Jump),
        .JrCtrl     (JrCtrl)
    );

endmodule

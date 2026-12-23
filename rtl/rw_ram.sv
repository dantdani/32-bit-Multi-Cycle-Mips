`include "cpu.svh"

// Simulation memory: 512 instruction words at 0x00400000 and 1024 data words
// at 0x00000000. Load with +prog=<hex> and +data=<hex>.
// The FPGA build uses the block RAM in fpga/ip instead.

module rw_ram
    #(
        parameter I_LENGTH = 512,
        parameter I_WIDTH = 9,
        parameter D_LENGTH = 1024,
        parameter D_WIDTH = 10
    )
    (
        input logic clk, clk_en,
        input logic wr_en,
        input logic [31:0] addr,
        input logic [31:0] w_data,
        output logic [31:0] r_data
    );

    logic [31:0] imem [0:I_LENGTH-1];
    logic [31:0] dmem [0:D_LENGTH-1];
    logic [31:0] data_reg;
    logic i, wr_i_en, wr_d_en;

    logic [I_WIDTH-1:0] phy_i_addr;
    logic [D_WIDTH-1:0] phy_d_addr;

    assign i = (addr >= `I_START_ADDRESS);
    assign wr_i_en = i & wr_en;
    assign wr_d_en = ~i & wr_en;

    assign phy_i_addr = addr[I_WIDTH+1:2];
    assign phy_d_addr = addr[D_WIDTH+1:2];

    initial begin
        string prog, data;
        for (int k = 0; k < I_LENGTH; k++) imem[k] = 32'd0;
        for (int k = 0; k < D_LENGTH; k++) dmem[k] = 32'd0;
        if ($value$plusargs("prog=%s", prog)) $readmemh(prog, imem);
        if ($value$plusargs("data=%s", data)) $readmemh(data, dmem);
    end

    always_ff @(posedge clk) begin
        if (wr_d_en && clk_en)
            dmem[phy_d_addr] <= w_data;
    end

    always_ff @(posedge clk) begin
        if (wr_i_en && clk_en)
            imem[phy_i_addr] <= w_data;
    end

    assign r_data = i ? imem[phy_i_addr] : dmem[phy_d_addr];
endmodule

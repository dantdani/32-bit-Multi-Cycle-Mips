// 32x32 register file

module reg_file
    #(
        parameter DATA_WIDTH = 32, // bits per reg
                  ADDR_WIDTH = 5   // number of address bits
    )
    (
        input logic clk,
        input logic wr_en,
        input logic [ADDR_WIDTH-1:0] w_addr, r0_addr, r1_addr,
        input logic [DATA_WIDTH-1:0] w_data,
        output logic [DATA_WIDTH-1:0] r0_data, r1_data,
        
        //OK debug
        output logic [DATA_WIDTH-1:0] regs_ok [0:2**ADDR_WIDTH-1]
        
    );

    logic [DATA_WIDTH-1:0] regs [0:2**ADDR_WIDTH-1];
    // Initialize all registers to zero to avoid X propagation
    // This initial block is synthesizable in FPGA flows and helps simulation
    // show known values at time zero.  Register 0 is always 0 by design and
    // overwritten accordingly in the read logic.
    initial begin
        integer idx;
        for (idx = 0; idx < (1<<ADDR_WIDTH); idx = idx + 1) begin
            regs[idx] = '0;
        end
    end

    // Drive the debug bus with the contents of the register file.  This loop
    // expands the packed array into an unpacked output.  Without this loop the
    // assignment would be illegal in SystemVerilog.Again only for te purpose of debug!!
    generate
        genvar i;
        for (i = 0; i < (1<<ADDR_WIDTH); i = i + 1) begin : gen_regs_ok
            assign regs_ok[i] = regs[i];
        end
    endgenerate
    
    always_ff @(posedge clk)
        if (wr_en)
            regs[w_addr] <= w_data;

    assign r0_data = r0_addr == 0 ? 0 : regs[r0_addr];
    assign r1_data = r1_addr == 0 ? 0 : regs[r1_addr];
endmodule

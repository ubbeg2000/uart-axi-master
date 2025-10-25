`timescale 1ns/1ps

module mem_dummy (
    input p0_clk,
    input p0_rstn,
    input p0_mem_en,
    input [13:0] p0_mem_addr,
    input p0_mem_rw,
    output reg [31:0] p0_mem_data_out,
    input [31:0] p0_mem_data_in,
    
    input p1_clk,
    input p1_rstn,
    input p1_mem_en,
    input [13:0] p1_mem_addr,
    input p1_mem_rw,
    output reg [31:0] p1_mem_data_out,
    input [31:0] p1_mem_data_in
);
    reg [31:0] internal_mem [0:256];

    initial begin
        $readmemh("./sim/axi_master/dummy.mem", internal_mem); // Load hexadecimal data from file
    end

    always @(posedge p0_clk or ~p0_rstn) begin
        if (~p0_rstn) begin
            for (integer i = 0; i < 1 << 14; i++) begin
                internal_mem[i] <= 64'h0000_0000_0000_0000;
            end
        end
        else begin
            if (p0_mem_en & p1_mem_rw) begin
                internal_mem[p0_mem_addr >> 2] <= p0_mem_data_in;
            end
        end
    end

    always @(posedge p1_clk or ~p1_rstn) begin
        if (~p1_rstn) begin
            for (integer i = 0; i < 1 << 14; i++) begin
                internal_mem[i] <= 64'h0000_0000_0000_0000;
            end
        end
        else begin
            if (p1_mem_en & p1_mem_rw) begin
                internal_mem[p1_mem_addr >> 2] <= p1_mem_data_in;
            end
        end
    end

    always @(posedge p0_clk) begin
        #1;
        p0_mem_data_out = p0_mem_en & ~p0_mem_rw ? internal_mem[p0_mem_addr >> 2] : 32'h0000_0000;
    end

    always @(posedge p1_clk) begin
        #1;
        p1_mem_data_out = p1_mem_en & ~p1_mem_rw ? internal_mem[p1_mem_addr >> 2] : 32'h0000_0000;
    end
    
endmodule
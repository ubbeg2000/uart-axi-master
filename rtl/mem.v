module atd_mem (
    input p0_clk,
    input p0_rstn,
    input p0_mem_en,
    input [13:0] p0_mem_addr,
    input p0_mem_rw,
    output [31:0] p0_mem_data_out,
    input [31:0] p0_mem_data_in,
    
    input p1_clk,
    input p1_rstn,
    input p1_mem_en,
    input [13:0] p1_mem_addr,
    input p1_mem_rw,
    output [31:0] p1_mem_data_out,
    input [31:0] p1_mem_data_in
);
    reg [31:0] internal_mem [0:13];

    always @(posedge p0_clk or rstn) begin
        if (~p0_rstn) begin
            for (integer i = 0; i < 1 << 14; i++) begin
                internal_mem[i] <= 64'h0000_0000_0000_0000;
            end
        end
        else begin
            if (p0_mem_en & p1_mem_rw) begin
                internal_mem[p0_mem_addr] <= p0_mem_data_in;
            end
        end
    end

    always @(posedge p1_clk or rstn) begin
        if (~p1_rstn) begin
            for (integer i = 0; i < 1 << 14; i++) begin
                internal_mem[i] <= 64'h0000_0000_0000_0000;
            end
        end
        else begin
            if (p1_mem_en & p1_mem_rw) begin
                internal_mem[p1_mem_addr] <= p1_mem_data_in;
            end
        end
    end

    assign p0_mem_data_out = p0_mem_en & ~p0_mem_rw ? internal_mem[p0_mem_addr];
    assign p1_mem_data_out = p1_mem_en & ~p1_mem_rw ? internal_mem[p1_mem_addr];
    
endmodule
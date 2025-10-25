`timescale 1ns/1ps

module axi_master_tb;
    parameter AXI_ADDR_W = 64;
    parameter AXI_DATA_W = 64;
    parameter CLK_PERIOD = 10;
    parameter ATR_BAR = 1 << 7;

    reg clk;
    reg rstn;
    reg en;

    // control/status
    reg  instr_exec;
    wire instr_done;
    wire instr_busy;
    wire instr_brk;
    wire instr_end;

    // memory interface
    wire        mem_en;
    wire [13:0] mem_addr;
    wire        mem_rw;
    wire [31:0] mem_wr_data;
    wire  [31:0] mem_rd_data;

    // AXI interface
    wire                   arvalid;
    reg                    arready;
    wire [AXI_ADDR_W-1:0]  araddr;

    wire                   awvalid;
    reg                    awready;
    wire [AXI_ADDR_W-1:0]  awaddr;
    wire [7:0]             awlen;
    wire [5:0]             awsize;

    reg                    rvalid;
    wire                   rready;
    reg  [AXI_DATA_W-1:0]  rdata;

    wire                   wvalid;
    reg                    wready;
    wire [AXI_DATA_W-1:0]  wdata;

    reg                    bvalid;
    wire                   bready;
    reg  [2:0]             bresp;

    //======================================================
    // Clock and Reset
    //======================================================
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    initial begin
        rstn = 0;
        #10;
        rstn = 1;
    end

    //======================================================
    // DUT Instantiation
    //======================================================
    axi_master #(
        .AXI_ADDR_W(AXI_ADDR_W),
        .AXI_DATA_W(AXI_DATA_W),
        .ATR_BAR(ATR_BAR)
    ) dut (
        .clk(clk),
        .rstn(rstn),
        .en(en),

        .instr_exec(instr_exec),
        .instr_done(instr_done),
        .instr_busy(instr_busy),
        .instr_brk(instr_brk),
        .instr_end(instr_end),

        .mem_en(mem_en),
        .mem_addr(mem_addr),
        .mem_rw(mem_rw),
        .mem_wr_data(mem_wr_data),
        .mem_rd_data(mem_rd_data),

        .arvalid(arvalid),
        .arready(arready),
        .araddr(araddr),

        .awvalid(awvalid),
        .awready(awready),
        .awaddr(awaddr),
        .awlen(awlen),
        .awsize(awsize),

        .rvalid(rvalid),
        .rready(rready),
        .rdata(rdata),

        .wvalid(wvalid),
        .wready(wready),
        .wdata(wdata),

        .bvalid(bvalid),
        .bready(bready),
        .bresp(bresp)
    );

    mem_dummy atd_mem_inst (
        .p0_clk(clk),
        .p0_rstn(1'b1),
        .p0_mem_en(mem_en),
        .p0_mem_addr(mem_addr),
        .p0_mem_rw(mem_rw),
        .p0_mem_data_out(mem_rd_data),
        .p0_mem_data_in(mem_wr_data),

        .p1_clk(clk),
        .p1_rstn(1'b1),
        .p1_mem_en(1'b0),
        .p1_mem_addr(14'h0),
        .p1_mem_rw(1'b0),
        .p1_mem_data_out(),
        .p1_mem_data_in(32'h0)
    );

    //======================================================
    // Stimulus
    //======================================================
    initial begin
        // default initialization
        en          = 0;
        instr_exec  = 0;
        arready     = 1;
        awready     = 1;
        wready      = 0;
        rvalid      = 0;
        bvalid      = 0;
        bresp       = 3'b000;
        // mem_rd_data = 32'h0;
        rdata       = 64'h0;

        // Wait for reset
        @(posedge rstn);
        @(posedge clk);
        en = 1;

        // Trigger instruction
        @(posedge clk);
        instr_exec = 1;
        @(posedge clk);
        instr_exec = 0;

        // Drive some dummy AXI handshake activity
        repeat (20) begin
            @(posedge clk);
            arready = $random;
            wready  = $random;
            rvalid  = $random;
            bvalid  = $random;
            rdata   = $random;
            
            awready = awvalid;
        end

        // Wait and end simulation
        repeat (50) @(posedge clk);
        $finish;
    end

    //======================================================
    // Optional waveform dump
    //======================================================
    initial begin
        $dumpfile("axi_master_tb.vcd");
        $dumpvars(0, axi_master_tb);
    end

endmodule

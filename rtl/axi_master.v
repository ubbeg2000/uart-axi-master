
module axi_master #(
    parameter AXI_ADDR_W = 64,
    parameter AXI_DATA_W = 64,
    parameter AXI_BURST_LEN = 16,
    parameter ATR_BAR = 1 << 7
) (
    input clk,
    input rstn,
    input en,

    // control and status signals
    input instr_exec,
    output instr_busy,
    output instr_brk,
    output instr_end,

    // memory interface signals
    output mem_en,
    output reg [13:0] mem_addr,
    output mem_rw,
    output reg [31:0] mem_wr_data,
    input [31:0] mem_rd_data,

    // axi signals
    output arvalid,
    input arready,
    output [AXI_ADDR_W-1:0] araddr,

    output awvalid,
    input awready,
    output [AXI_ADDR_W-1:0] awaddr,
    output [7:0] awlen,
    output [5:0] awsize,

    input rvalid,
    output rready,
    input [AXI_DATA_W-1:0] rdata,
    
    output wvalid,
    input wready,
    output [AXI_DATA_W-1:0] wdata,
    output wlast,
    output [$clog2(AXI_DATA_W)-1:0] wstrobe,

    input bvalid,
    output bready,
    input [2:0] bresp
);

localparam IDLE = 4'b0001;
localparam FETCH = 4'b0010;
localparam REQ = 4'b0011;
localparam SEND_DATA = 4'b0100;
localparam WAIT_DATA = 4'b0101;
localparam WAIT_RESP = 4'b0110;
localparam STORE = 4'b0111;
localparam HALTED = 4'b1000;

localparam FETCH_INIT = 3'b000;
localparam FETCH_DW1  = 3'b001;
localparam FETCH_DW2  = 3'b010;
localparam FETCH_DW3  = 3'b011;

localparam SEND_DATA_FETCH_DW1 = 3'b000;
localparam SEND_DATA_FETCH_DW2 = 3'b001;
localparam SEND_DATA_WRITE     = 3'b010;

localparam READ_DATA_WAIT = 3'b000;
localparam READ_DATA_ACK  = 3'b001;

reg [3:0] state, next_state;
reg [2:0] substate, next_substate;

wire [3:0]  atd_type       = atd[3:0];
wire [8:0]  atd_id         = atd[12:4];
wire [7:0]  atd_tid        = atd[20:13];
wire        atd_tunq       = atd[21];
wire        atd_trxt       = atd[22];
wire [2:0]  atd_tsize      = atd[25:23];
wire [7:0]  atd_strb       = atd[33:26];
wire [2:0]  atd_wpat       = atd[36:34];
wire        atd_brk        = atd[37];
wire [7:0]  atd_dlen       = atd[45:38];
wire [13:0] atd_next       = atd[59:46];
wire [64:0] atd_addr_field = atd[127:64];

wire write_trx = atd_trxt;

wire fetch_done;
wire req_done;
wire send_done;
wire read_done;

wire halt_exec = atd_brk | atd_next == 14'h0000;

// main block state machine
always @(*) begin
    case (state)
        IDLE: begin
            next_state = instr_exec ? FETCH : IDLE;
            next_substate = instr_exec ? FETCH_INIT : 3'b000;
        end
        
        FETCH: begin
            next_state = fetch_done ? REQ : FETCH;
            case (substate)
                FETCH_INIT : next_substate = fetch_done ? 3'b000 : FETCH_DW1;
                FETCH_DW1  : next_substate = fetch_done ? 3'b000 : FETCH_DW2;
                FETCH_DW2  : next_substate = fetch_done ? 3'b000 : FETCH_DW3;
                FETCH_DW3  : next_substate = fetch_done ? 3'b000 : FETCH_DW3;
                default    : next_substate = substate;
            endcase
        end

        REQ : begin
            next_state    = req_done ? (write_trx ? SEND_DATA : WAIT_DATA) : REQ;
            next_substate = req_done ? (write_trx ? SEND_DATA_FETCH_DW1 : READ_DATA_WAIT) : 3'b000;
        end
        
        SEND_DATA : begin
            next_state = send_done ? WAIT_RESP : SEND_DATA;
            case (substate)
                SEND_DATA_FETCH_DW1 : next_substate = SEND_DATA_FETCH_DW2;
                SEND_DATA_FETCH_DW2 : next_substate = send_data_fetch_done ? SEND_DATA_WRITE : SEND_DATA_FETCH_DW1;
                SEND_DATA_WRITE     : next_substate = wready & send_data_write_done ? 3'b000 : SEND_DATA_WRITE;
                default             : next_substate = substate;
            endcase
        end

        WAIT_DATA : begin
            next_state = read_done ? WAIT_RESP : WAIT_DATA;
            case (substate)
                READ_DATA_WAIT : next_substate = rvalid ? READ_DATA_ACK : READ_DATA_WAIT;
                READ_DATA_ACK  : next_substate = READ_DATA_WAIT;
                default        : next_substate = substate;
            endcase
        end

        WAIT_RESP : next_state = halt_exec ? HALTED : FETCH;
        STORE     : next_state = IDLE; // TODO: figure out this
        HALTED    : next_state = instr_exec ? FETCH : HALTED;
        default   : next_state = IDLE;
    endcase
end

always @(posedge clk or ~rstn) begin
    if (~rstn) begin
        state <= IDLE;
        substate <= 3'b000;
    end
    else begin
        state <= next_state;
        substate <= next_substate;
    end
end

// ATD/ATR access logic
reg [13:0]  atd_data_ptr, next_atd_data_ptr;
reg [13:0]  atd_addr, next_atd_addr;
reg [13:0]  atr_addr, next_atr_addr;
reg [127:0] atd, next_atd;
reg [7:0]   atd_data_ctr, next_atd_data_ctr;

always @(*) begin
    next_atd_data_ctr     = atd_data_ctr;
    next_atd_addr         = atd_addr;
    next_atd              = atd;
    next_atr_addr         = atr_addr;

    if (state == FETCH) begin
        next_atd_data_ctr = fetch_done ? 8'h00 : (substate == FETCH_DW3 ? atd_data_ctr + 1 : atd_data_ctr);

        case (substate)
            FETCH_INIT : next_atd_addr = atd_addr + 4;
            FETCH_DW1  : next_atd_addr = atd_addr + 4;
            FETCH_DW2  : next_atd_addr = atd_addr + 4;
            FETCH_DW3  : next_atd_addr = fetch_done ? atd_next : atd_addr + (next_atd_data_ctr << 2);
        endcase

        case (substate)
            FETCH_INIT : next_atd[31:0]   = mem_rd_data;
            FETCH_DW1  : next_atd[63:32]  = mem_rd_data;
            FETCH_DW2  : next_atd[95:64]  = mem_rd_data;
            FETCH_DW3  : next_atd[127:96] = mem_rd_data;
            default    : next_atd         = atd;
        endcase

        next_atd_data_ptr = fetch_done ? atd_addr + 4 : atd_data_ptr;
    end
    else if (state == SEND_DATA) begin
        case (substate)
            SEND_DATA_FETCH_DW1 : next_atd_data_ptr = atd_data_ptr + 4;
            SEND_DATA_FETCH_DW2 : next_atd_data_ptr = send_data_fetch_done ? 14'h0000 : atd_data_ptr + 4;
            default             : next_atd_data_ptr = atd_data_ptr;
        endcase
    end
    else if (state == WAIT_RESP) begin
        next_atr_addr = atr_addr + 4;
    end
    else begin
        next_atd_data_ctr     = atd_data_ctr;
        next_atd_addr         = atd_addr;
        next_atd              = atd;
        next_atr_addr         = atr_addr;
    end
end

always @(posedge clk or rstn) begin
    if (~rstn) begin
        atd_data_ptr <= 14'h0000;
        atd_addr     <= 14'h0000;
        atr_addr     <= ATR_BAR;
        atd_data_ctr <= 8'h00;
        atd          <= 64'h0000_0000_0000_0000;
    end
    else begin
        atd_data_ptr <= next_atd_data_ptr;
        atd_addr     <= next_atd_addr;
        atr_addr     <= next_atr_addr;
        atd_data_ctr <= next_atd_data_ctr;
        atd          <= next_atd;
    end
end

assign fetch_done = state == FETCH & substate == FETCH_DW3;

// AXI read/write request logic
assign req_done = state == REQ & ((atd_trxt & awready) | (~atd_trxt & arready));

assign write_req = state == REQ & atd_trxt;
assign awvalid   = write_req;
assign awaddr    = write_req ? atd_addr_field : {AXI_ADDR_W{1'b0}};
assign awlen     = write_req ? atd_dlen - 1 : 8'h00;
assign awsize    = write_req ? atd_tsize : 6'h00;

assign read_req = state == REQ & ~atd_trxt;
assign arvalid  = read_req;
assign araddr   = read_req ? atd_addr_field : {AXI_ADDR_W{1'b0}};
assign arlen    = read_req ? atd_dlen - 1 : 8'h00;
assign arsize   = read_req ? atd_tsize : 6'h00;

// AXI write data logic
reg [AXI_DATA_W-1:0] wdata_buffer [0:AXI_BURST_LEN-1];
reg [7:0]            fetch_data_cnt, next_fetch_data_cnt;
reg [7:0]            send_data_cnt, next_send_data_cnt;
reg [31:0]           wdata_lo;

wire send_data_fetch_done = fetch_data_cnt == atd_dlen - 1;
wire send_data_write_done = send_data_cnt == atd_dlen - 1;
wire [63:0] wdata_hihi = wdata_buffer[send_data_cnt << 2];

always @(*) begin
    if (state == SEND_DATA) begin
        next_fetch_data_cnt = substate == SEND_DATA_FETCH_DW2 ? fetch_data_cnt + 1 : fetch_data_cnt;
        next_send_data_cnt  = substate == SEND_DATA_WRITE & wready ? send_data_cnt + 1 : send_data_cnt;
    end
    else begin
        next_fetch_data_cnt = fetch_data_cnt;
        next_send_data_cnt  = send_data_cnt;
    end
end

always @(posedge clk or ~rstn) begin
    if (~rstn) begin
        for (integer i = 0; i < AXI_BURST_LEN; i = i + 1) begin
            wdata_buffer[i] <= 64'h0000_0000_0000_0000;
        end
    end
    else begin
        if (state == SEND_DATA & substate == SEND_DATA_FETCH_DW1) begin
            wdata_lo <= mem_rd_data;
        end
        if (state == SEND_DATA & substate == SEND_DATA_FETCH_DW2) begin
            wdata_buffer[fetch_data_cnt] <= mem_rd_data << 32 | wdata_lo;
        end
    end
end

always @(posedge clk or ~rstn) begin
    if (~rstn) begin
        fetch_data_cnt <= 4'h0;
        send_data_cnt  <= 4'h0;
    end
    else begin
        fetch_data_cnt <= next_fetch_data_cnt;
        send_data_cnt  <= next_send_data_cnt;
    end
end

assign send_done = state == SEND_DATA & substate == SEND_DATA_WRITE & wready & send_data_write_done;
assign wdata     = state == SEND_DATA & substate == SEND_DATA_WRITE ? wdata_buffer[send_data_cnt << 2] : {AXI_DATA_W{1'b0}};
assign wvalid    = state == SEND_DATA & substate == SEND_DATA_WRITE;
assign wlast     = state == SEND_DATA & substate == SEND_DATA_WRITE & send_data_write_done;
assign wstrobe   = 1 << (atd_tsize + 1) - 1;

// Wait response logic
assign bready = state == WAIT_DATA & bvalid;

// Read data logic
reg [7:0] read_data_cnt, next_read_data_cnt;

always @(posedge clk ) begin
    if (~rstn) begin
        read_data_cnt <= 8'h00;
    end
    else begin
        if (state == WAIT_DATA & substate == READ_DATA_ACK & rvalid) begin
            read_data_cnt <= read_data_cnt + 1;
        end
        else begin
            read_data_cnt <= read_data_cnt;
        end
    end
end

assign read_done = read_data_cnt == atd_dlen - 1;
assign rready = state == WAIT_DATA & substate == READ_DATA_ACK & rvalid;

// Drive memory access
assign mem_reading = state == FETCH | (state == SEND_DATA & (substate == SEND_DATA_FETCH_DW1 | substate == SEND_DATA_FETCH_DW2));
assign mem_writing = state == WAIT_RESP;
assign mem_en      = mem_reading | mem_writing;
assign mem_rw      = mem_writing;

always @(*) begin
    case (state)
        FETCH     : mem_addr = atd_addr;
        SEND_DATA : mem_addr = atd_data_ptr;
        WAIT_RESP : mem_addr = atr_addr;
        default   : mem_addr = 14'h0000;
    endcase
end

always @(*) begin
    case (state)
        WAIT_RESP : mem_wr_data = {atd_id, next_atr_addr, bresp, 4'h0};
        default   : mem_wr_data = 14'h0000;
    endcase
end

// Drive status signals
assign instr_busy = state != IDLE & state != HALTED;
assign instr_brk  = atd_brk & state == HALTED;
assign instr_end  = atd_next == 14'h0000 & state == HALTED;
    
endmodule
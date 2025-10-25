iverilog -o axi_master_sim ./rtl/axi_master.v ./sim/axi_master/mem_dummy.v ./sim/axi_master/axi_master_tb.v
vvp axi_master_sim
gtkwave ./axi_master_tb.vcd -a ./sim/axi_master/gtkwave/axi_master_tb.gtkw
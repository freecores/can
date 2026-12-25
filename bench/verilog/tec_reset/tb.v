// Standalone reproducer: a TEC written in reset mode right after a hardware reset drops by one
// at the first bus idle, although the node never transmits. The core is alone on an idle bus
// (rx_i tied to its own tx_o). ISO 11898-1 changes TEC only for a transmitter's errors and
// successful transmissions, and during bus-off recovery. Writing TEC again after that first
// bus idle keeps the value. Last, a forced bus off checks that recovery still counts TEC down.
`include "timescale.v"

module tb;
  reg clk = 0, rst = 1;
  always #5 clk = ~clk;

  reg [7:0] adr = 0, dat = 0; reg cyc = 0, we = 0;
  wire [7:0] dout; wire ack, tx, bus_off_n;
  can_top core(.wb_clk_i(clk), .wb_rst_i(rst), .wb_dat_i(dat), .wb_dat_o(dout), .wb_cyc_i(cyc),
               .wb_stb_i(cyc), .wb_we_i(we), .wb_adr_i(adr), .wb_ack_o(ack), .clk_i(clk),
               .rx_i(tx), .tx_o(tx), .bus_off_on(bus_off_n), .irq_on(), .clkout_o());

  task wr(input [7:0] a, input [7:0] d);   // one WISHBONE write
    begin
      @(posedge clk); adr <= a; dat <= d; we <= 1; cyc <= 1;
      @(posedge clk); while (!ack) @(posedge clk);
      cyc <= 0; we <= 0;
    end
  endtask

  task rd(input [7:0] a, output [7:0] d);  // one WISHBONE read
    begin
      @(posedge clk); adr <= a; we <= 0; cyc <= 1;
      @(posedge clk); while (!ack) @(posedge clk);
      d = dout; cyc <= 0;
    end
  endtask

  reg [7:0] v1, v2, v3;
  integer bits;
  initial begin
    repeat (4) @(posedge clk); rst <= 0;
    wr(31, 8'h80);                             // CDR: PeliCAN mode (core starts in reset mode)
    wr(6, 8'h01);                              // BTR0: SJW 1, BRP 1 (a quantum is 4 clocks)
    wr(7, 8'h2a);                              // BTR1: TSEG2 3, TSEG1 11: 60 clocks a bit
    wr(15, 8'd100);                            // TXERR: preset TEC
    wr(0, 8'h00);                              // MOD: leave reset mode
    repeat (40 * 60) @(posedge clk);           // 40 idle bits
    rd(15, v1);
    wr(0, 8'h01); wr(15, 8'd100); wr(0, 8'h00);   // the same again
    repeat (40 * 60) @(posedge clk);
    rd(15, v2);
    $display("TEC written after reset: 100, read after 40 idle bits: %0d%0s", v1, v1 != 100 ? "  CHANGED" : "");
    $display("TEC written again:       100, read after 40 idle bits: %0d%0s", v2, v2 != 100 ? "  CHANGED" : "");
    wr(0, 8'h01); wr(15, 8'd255); wr(0, 8'h00);   // force bus off, then recover
    bits = 0;
    while (!bus_off_n && bits < 2000) begin repeat (60) @(posedge clk); bits = bits + 1; end
    rd(15, v3);
    $display("bus off forced: recovered after %0d idle bits, TEC %0d", bits, v3);
    $finish;
  end
endmodule

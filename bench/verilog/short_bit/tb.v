// Standalone reproducer for the can_btl.v short-bit bug: two cores from rtl/verilog on one
// wired-AND bus. Node a sends ID 0x123, data 55 55; one 48-clock
// dominant glitch hits line bit 21 (data bit 1, recessive between dominant bits) at +at=<% of
// the bit>. Prints the shortest bit on a's own TX in clocks and in bits. ISO 11898-1 lets one
// resync shorten a bit by SJW at most: here 1 of 15 quanta, so nothing under 448 clocks.
// Bit: 480 clocks = 15 quanta of 32 (BRP 15). +sp=<sample point % of a's bit> (b: 60%).
`include "timescale.v"

module tb;
  localparam BIT = 480, GLITCH = 48, LINE_BIT = 21;
  reg clk = 0, rst = 1;
  always #5 clk = ~clk;

  reg  [7:0] adr; reg [7:0] dat; reg cyc_a = 0, cyc_b = 0, we = 1;
  wire [7:0] do_a, do_b; wire ack_a, ack_b, tx_a, tx_b;
  reg glitch = 0;
  wire bus = tx_a & tx_b & ~glitch;

  can_top a(.wb_clk_i(clk), .wb_rst_i(rst), .wb_dat_i(dat), .wb_dat_o(do_a), .wb_cyc_i(cyc_a),
            .wb_stb_i(cyc_a), .wb_we_i(we), .wb_adr_i(adr), .wb_ack_o(ack_a), .clk_i(clk),
            .rx_i(bus), .tx_o(tx_a), .bus_off_on(), .irq_on(), .clkout_o());
  can_top b(.wb_clk_i(clk), .wb_rst_i(rst), .wb_dat_i(dat), .wb_dat_o(do_b), .wb_cyc_i(cyc_b),
            .wb_stb_i(cyc_b), .wb_we_i(we), .wb_adr_i(adr), .wb_ack_o(ack_b), .clk_i(clk),
            .rx_i(bus), .tx_o(tx_b), .bus_off_on(), .irq_on(), .clkout_o());

  task wr(input which, input [7:0] ad, input [7:0] d);   // one WISHBONE write
    begin
      @(posedge clk); adr <= ad; dat <= d;
      if (which) cyc_b <= 1; else cyc_a <= 1;
      @(posedge clk); while (!(which ? ack_b : ack_a)) @(posedge clk);
      cyc_a <= 0; cyc_b <= 0;
    end
  endtask

  task setup(input which, input integer sp);   // PeliCAN, 15 quanta, SJW 1, accept all
    integer seg1, i;
    begin
      seg1 = (sp * 15 + 50) / 100 - 1;           // quanta before the sample point (sync + TSEG1)
      wr(which, 31, 8'h80);                      // CDR: PeliCAN mode
      wr(which, 6, 8'h0F);                       // BTR0: SJW 1, BRP 15
      wr(which, 7, (15 - 1 - seg1 - 1) << 4 | (seg1 - 1));   // BTR1: TSEG2, TSEG1
      for (i = 20; i < 24; i = i + 1) wr(which, i, 8'hFF);  // AMR: accept all
      wr(which, 0, 8'h00);                       // MOD: leave reset mode
    end
  endtask

  integer cyc = 0, sp, at, sof = -1, last = -1, shortest = 1 << 30;
  reg prev = 1;
  always @(posedge clk) begin
    cyc = cyc + 1;
    if (sof < 0 && !tx_a) begin sof = cyc; last = cyc; end
    if (sof >= 0) begin
      glitch <= cyc >= sof + LINE_BIT * BIT + at * BIT / 100
             && cyc < sof + LINE_BIT * BIT + at * BIT / 100 + GLITCH;
      if (tx_a != prev && cyc != sof && cyc <= sof + (LINE_BIT + 4) * BIT) begin
        if (cyc - last < shortest) shortest = cyc - last;
        last = cyc;
      end
    end
    prev <= tx_a;
  end

  initial begin
    if (!$value$plusargs("sp=%d", sp)) sp = 80;
    if (!$value$plusargs("at=%d", at)) at = 90;
    repeat (4) @(posedge clk); rst <= 0;
    setup(0, sp); setup(1, 60);
    repeat (20 * BIT) @(posedge clk);            // both nodes see bus idle
    wr(0, 16, 8'h02); wr(0, 17, 8'h24); wr(0, 18, 8'h60);   // SFF, DLC 2, ID 0x123
    wr(0, 19, 8'h55); wr(0, 20, 8'h55); wr(0, 1, 8'h01);   // data 55 55, CMR: transmit
    wait (sof >= 0);
    wait (cyc > sof + (LINE_BIT + 5) * BIT);
    $display("sample point %0d%%, glitch at %0d%% of line bit %0d: shortest sender bit %0d clocks = %0.2f bit (ISO floor %0d)%0s",
             sp, at, LINE_BIT, shortest, shortest / 480.0, BIT - BIT / 15,
             shortest < BIT - BIT / 15 ? "  SHORT" : "");
    $finish;
  end
endmodule

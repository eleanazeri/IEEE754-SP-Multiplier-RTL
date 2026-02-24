// Top-level wrapper for the IEEE-754 single-precision FP multiplier.
// Instantiates fp_mult as 'multiplier' so that the hierarchy expected by
// bound assertion modules and simulation wave paths is preserved:
//   tb_fp_mult / dut (fp_mult_top) / multiplier (fp_mult) / round_module (round_mult)

module fp_mult_top (
  input  logic [31:0] a,
  input  logic [31:0] b,
  input  logic [2:0]  rnd,
  output logic [31:0] z,
  output logic [7:0]  status,
  input  logic        clk,
  input  logic        rst
);

  fp_mult multiplier (
    .a      (a),
    .b      (b),
    .rnd    (rnd),
    .z      (z),
    .status (status),
    .clk    (clk),
    .rst    (rst)
  );

endmodule

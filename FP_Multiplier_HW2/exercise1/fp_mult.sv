module fp_mult (
  input logic [31:0] a, b,
  input logic [2:0] rnd,
  output logic [31:0] z,
  output logic [7:0] status,
  input logic clk, rst
);

// local parameters
localparam BIAS = 8'd127;
localparam MAX_EXP = 8'd254;
localparam MIN_EXP = 8'd1;



logic [7:0] exp_a;
logic [7:0] exp_b;
logic [9:0] add_out; 
assign exp_a = a[30:23];
assign exp_b = b[30:23];
assign add_out = $signed(exp_a) + $signed(exp_b) - BIAS;


logic [23:0] mant_a;
logic [23:0] mant_b;
logic [47:0] mult_out;

assign mant_a = {1'b1, a[22:0]};  // 24 bits (1 + 23)
assign mant_b = {1'b1, b[22:0]};  // 24 bits (1 + 23)
assign mult_out = mant_a * mant_b;

//xor output
logic sign_d;

//exception handling module connections
assign sign_d = a[31] ^ b[31];


//normalization args and instantiation
logic [9:0] norm_exp_d;
logic [22:0] norm_mantis_d;
logic guard_d;
logic sticky_d; 


normalize_mult norm_module( 
.P(mult_out), 
.exp(add_out), 
.norm_mantis(norm_mantis_d), 
.norm_exp(norm_exp_d), 
.guard(guard_d),
.sticky(sticky_d)
);

//Pipeline registers
logic sign_q;
logic [9:0] norm_exp_q;
logic [22:0] norm_mantis_q;
logic guard_q;
logic sticky_q;
logic [2:0] rnd_q;          

// Pipeline και Συγχρονισμός
always_ff @(posedge clk) begin
  if(~rst) begin
    sign_q <= 1'b0;
    norm_exp_q <= 10'b0;
    norm_mantis_q <= 23'b0;
    guard_q <= 1'b0;
    sticky_q <= 1'b0;
    rnd_q         <= 3'b0;
  end 
  else begin
    sign_q <= sign_d;
    norm_exp_q <= norm_exp_d;
    norm_mantis_q <= norm_mantis_d;
    guard_q <= guard_d;
    sticky_q <= sticky_d;
    rnd_q <= rnd; 
  end 
end

//rounding module
logic [24:0] long_res;
logic inexact_from_rounding;

round_mult round_module (
  .guard(guard_q),
  .sticky(sticky_q),
  .round(rnd_q),
  .sign(sign_q),
  .long_mantis({1'b1, norm_mantis_q}),  // 24 bits (1 + 23)
  .long_res(long_res),
  .inexact(inexact_from_rounding)
);


// Post-rounding normalization και exception handling module 
logic [9:0] post_round_exp;
logic overflow_flag, underflow_flag;
logic [31:0] z_calc;
logic [24:0] shifted_man;


always_comb begin
  post_round_exp = norm_exp_q; 
  underflow_flag = 1'b0;
  overflow_flag = 1'b0;
  shifted_man = long_res;

  if (long_res[24] == 1'b1) begin
     post_round_exp = norm_exp_q + 10'd1;
     shifted_man = long_res >> 1;
  end 

  if ($signed(post_round_exp) > $signed({2'b00, MAX_EXP})) begin
    overflow_flag = 1'b1;
    underflow_flag = 1'b0;
  end else if ($signed(norm_exp_q) < $signed({2'b00, MIN_EXP})) begin
    underflow_flag = 1'b1;
    overflow_flag = 1'b0;
  end else begin
    overflow_flag = 1'b0;
    underflow_flag = 1'b0;
  end
  

  // Σύνθεση z_calc
  z_calc = {sign_q, post_round_exp[7:0], shifted_man[22:0]};

end


exception_mult exception_handle_module (
  .a(a),
  .b(b),
  .z_calc(z_calc),
  .overflow(overflow_flag),
  .underflow(underflow_flag),
  .rnd(rnd_q),
  .inexact(inexact_from_rounding),
  .z(z),
  .zero_f(status[0]),
  .inf_f(status[1]),
  .nan_f(status[2]),
  .tiny_f(status[3]),
  .huge_f(status[4]),
  .inexact_f(status[5])
);

assign status[6] = 1'b0;  // Unused
assign status[7] = 1'b0;  // Div by 0 

endmodule



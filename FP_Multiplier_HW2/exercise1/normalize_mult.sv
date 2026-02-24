module normalize_mult (
  input logic [47:0] P, 
  input logic [9:0] exp, 
  output logic [22:0] norm_mantis, 
  output logic [9:0] norm_exp, 
  output logic guard,
  output logic sticky  
);

  always_comb begin
    if (P[47] == 1'b1) begin  
      // Περίπτωση 1: Shift αριστερά (MSB = 1)
      norm_exp = exp + 10'd1; 
      norm_mantis = P[46:24];  // 23 bits (P[46:24])
      guard = P[23];                 
      sticky = |P[22:0];      // OR 23 bits -> 1 bit
    end 
    else begin  
      // Περίπτωση 2: Χωρίς shift (MSB = 0)
      norm_mantis = P[45:23];  // 23 bits (P[45:23])
      norm_exp = exp;
      guard = P[22];           
      sticky = |P[21:0];     // OR 22 bits -> 1 bit
    end
  end

endmodule
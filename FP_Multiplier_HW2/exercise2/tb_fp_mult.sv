`timescale 1ns/1ps

// multiplication.sv is included here so its CU-scope function is available
// inside this compilation unit.
`include "multiplication.sv"

// fp_mult_top.sv and fp_mult_assertions.sv are compiled as separate vlog
// steps (see README How to Run). Including them here would cause duplicate
// module-definition errors in Questa.

module tb_fp_mult;

  localparam CLK_PERIOD = 10;

  logic        clk_tb;
  logic        rst_tb;
  logic [31:0] a_tb, b_tb;
  logic [31:0] z_tb;      
  logic [2:0]  rnd_tb;
  logic [7:0]  status_tb; 


  integer error_count = 0;
  integer test_case_count = 0;

  // DUT Instantiation
  fp_mult_top dut (
    .a(a_tb), .b(b_tb), .rnd(rnd_tb),
    .z(z_tb), .status(status_tb),
    .clk(clk_tb), .rst(rst_tb)
  );


  // Clock generation
  initial clk_tb = 0;
  always #(CLK_PERIOD/2) clk_tb = ~clk_tb;


  // Enum για corner cases
  typedef enum {
    pos_zero, neg_zero,
    pos_inf, neg_inf,
    pos_norm, neg_norm,
    pos_denorm, neg_denorm,
    pos_qnan, neg_qnan,
    pos_snan, neg_snan
  } val_type;

  // enum για rounding modes
  typedef enum logic [2:0] {
    RND_NEAR, RND_ZERO, RND_PINF, 
    RND_NINF, RND_NEAR_UP, RND_AWAY_ZERO
  } tb_round_mode;

  // ονόματα rounding modes
  string round_mode_strings[6] = '{
    "IEEE_near", "IEEE_zero", "IEEE_pinf", 
    "IEEE_ninf", "near_up", "away_zero"
  };


  // Λειτουργία μετατροπής rnd σε string
  function automatic string rnd_to_string(logic [2:0] rnd);
    case (rnd)
      3'b000: return "IEEE_near";
      3'b001: return "IEEE_zero";
      3'b010: return "IEEE_pinf";  
      3'b011: return "IEEE_ninf";
      3'b100: return "near_up";
      3'b101: return "away_zero";  
      default: return "IEEE_near"; 
    endcase
  endfunction

  // Δημιουργία array
  val_type all_cases[12] = '{
    pos_zero, neg_zero,
    pos_inf,  neg_inf,
    pos_norm, neg_norm,
    pos_denorm, neg_denorm,
    pos_qnan, neg_qnan,
    pos_snan, neg_snan
  };

  // Συνάρτηση make_val
  function automatic logic [31:0] make_val(val_type val);
    case (val)
      pos_zero   : return {1'b0, 8'd0,     23'd0};
      neg_zero   : return {1'b1, 8'd0,     23'd0};
      pos_inf    : return {1'b0, 8'hFF,    23'd0};
      neg_inf    : return {1'b1, 8'hFF,    23'd0};
      pos_norm   : return {1'b0, $urandom_range(254,1), $urandom()};
      neg_norm   : return {1'b1, $urandom_range(254,1), $urandom()};
      pos_denorm : return {1'b0, 8'd0,     23'h000123};
      neg_denorm : return {1'b1, 8'd0,     23'h000456};
      pos_qnan   : return {1'b0, 8'hFF,    23'h600001};
      neg_qnan   : return {1'b1, 8'hFF,    23'h600ABC};
      pos_snan   : return {1'b0, 8'hFF,    23'h200002};
      neg_snan   : return {1'b1, 8'hFF,    23'h200DEF};
      default    : return 32'd0;
    endcase
  endfunction

  // random αρχικοποίηση
  logic [31:0] expected_z_val = 32'hDEADBEEF;

  initial begin
    clk_tb = 0; rst_tb = 1; a_tb = 0; b_tb = 0; rnd_tb = RND_NEAR;
    $display("SIMULATION START");
    
    #(CLK_PERIOD); rst_tb = 0; $display("[%0t] Reset Asserted", $time);
    #(CLK_PERIOD); rst_tb = 1; $display("[%0t] Reset De-asserted", $time);
    
    #(CLK_PERIOD);


    //  Targeted Test Case 
    $display("\n  Targeted Test Case: Rounding Mantissa Overflow ");
    test_case_count++;

    a_tb = 32'h3F7FFFFE; // 0 | 01111111 | 11111111111111111111110
    b_tb = 32'h15000001; // 0 | 00101010 | 00000000000000000000001
    rnd_tb = tb_round_mode'(RND_AWAY_ZERO); // 3'b101
 
    $display("[%0t] Targeted Test: a=0x%h, b=0x%h, rnd=%s", $time, a_tb, b_tb, round_mode_strings[RND_NEAR]);
    expected_z_val = multiplication(rnd_to_string(rnd_tb), a_tb, b_tb);


    #(4 * CLK_PERIOD); // ώστε να ολοκληρωθεί η πράξη στο DUT

    if (z_tb != expected_z_val) begin
      $error("TARGETED MISMATCH! Test %0d: a=0x%h, b=0x%h, rnd=%s. DUT z=0x%h, Expected z=0x%h, DUT status=0x%h",
             test_case_count, a_tb, b_tb, round_mode_strings[RND_NEAR], z_tb, expected_z_val, status_tb);
      error_count++;
    end else begin
      $display("[%0t] Targeted Test PASSED. DUT z=0x%h, Expected z=0x%h", $time, z_tb, expected_z_val);
    end
    // για να παρατηρήσουμε τα σήματα
    #(5 * CLK_PERIOD);



    // Random Values 
    $display("\n  Random Value Tests ");
    begin
      int num_random_tests_per_mode;
      num_random_tests_per_mode = 20;

      foreach (round_mode_strings[i]) begin
        rnd_tb = tb_round_mode'(i); // Χρήση enum
        $display("\nTesting Rounding Mode: %s (rnd_tb = 3'b%b)", round_mode_strings[i], rnd_tb);
        for (int j = 0; j < num_random_tests_per_mode; j++) begin
          test_case_count++;
          a_tb = $urandom();
          b_tb = $urandom();
          
          
          expected_z_val = multiplication(rnd_to_string(rnd_tb), a_tb, b_tb); 

          #(4 * CLK_PERIOD);
          
          if (z_tb != expected_z_val) begin
            $error("RANDOM MISMATCH! Test %0d: a=0x%h, b=0x%h, rnd=%s. DUT z=0x%h, Expected z=0x%h, DUT status=0x%h",
                   test_case_count, a_tb, b_tb, round_mode_strings[i], z_tb, expected_z_val, status_tb);
            error_count++;
          end
        end
      end
    end



    // Corner Case Tests 
    $display("\n  Corner Case Tests ");
    begin
      logic [31:0] corner_a, corner_b, expected_z_corner;

      foreach (all_cases[i]) begin
        foreach (all_cases[j]) begin
          for (int r = 0; r < 6; r++) begin
            test_case_count++;

            corner_a = make_val(all_cases[i]); 
            corner_b = make_val(all_cases[j]);
            a_tb = corner_a;
            b_tb = corner_b;
            rnd_tb = r; // Ορισμός rounding mode

            expected_z_corner = multiplication(rnd_to_string(rnd_tb), a_tb, b_tb);
            #(4 * CLK_PERIOD);

            if (z_tb != expected_z_corner) begin
              $error("CORNER MISMATCH! Test %0d: a_type=%s (0x%h), b_type=%s (0x%h), rnd=%s. DUT z=0x%h, Expected z=0x%h, DUT status=0x%h",
                     test_case_count, all_cases[i].name(), a_tb,
                     all_cases[j].name(), b_tb,
                     round_mode_strings[r], z_tb, expected_z_corner, status_tb);
              error_count++;
            end
          end
        end
      end
    end

    $display("\nSIMULATION FINISHED. Total errors: %0d", error_count);
  end

endmodule

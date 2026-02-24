`timescale 1ns/1ps


// Module 1: Immediate Assertions for Status Bit Combinations

module test_status_bits (
    input logic [7:0] status,
    input logic clk,         
    input logic rst          
);

    // Extract individual status bits for clarity
    logic zero_f, inf_f, nan_f, tiny_f, huge_f, inexact_f ; 
    assign zero_f = status[0];
    assign inf_f  = status[1];
    assign nan_f  = status[2];
    assign tiny_f = status[3];
    assign huge_f = status[4];
    assign inexact_f = status[5]; 

    property p_zero_not_inf; @(posedge clk) disable iff (!rst) !(zero_f && inf_f); endproperty
    A_ZERO_NOT_INF: assert property (p_zero_not_inf) $display("[%0t] SVA PASS: %m. Zero/Inf OK. status=%h", $time, status);
        else $error("[%0t] SVA FAIL: %m. Zero and Inf flags are both set! status=%h", $time, status);

    property p_zero_not_tiny; @(posedge clk) disable iff (!rst) !(zero_f && tiny_f); endproperty
    A_ZERO_NOT_TINY: assert property (p_zero_not_tiny) $display("[%0t] SVA PASS: %m. Zero/Tiny OK. status=%h", $time, status);
        else $error("[%0t] SVA FAIL: %m. Zero and Tiny flags are both set! status=%h", $time, status);

    property p_zero_not_huge; @(posedge clk) disable iff (!rst) !(zero_f && huge_f); endproperty
    A_ZERO_NOT_HUGE: assert property (p_zero_not_huge) $display("[%0t] SVA PASS: %m. Zero/Huge OK. status=%h", $time, status);
        else $error("[%0t] SVA FAIL: %m. Zero and Huge flags are both set! status=%h", $time, status);

    property p_inf_not_tiny; @(posedge clk) disable iff (!rst) !(inf_f && tiny_f); endproperty
    A_INF_NOT_TINY: assert property (p_inf_not_tiny) $display("[%0t] SVA PASS: %m. Inf/Tiny OK. status=%h", $time, status);
        else $error("[%0t] SVA FAIL: %m. Inf and Tiny flags are both set! status=%h", $time, status);

    property p_tiny_not_huge; @(posedge clk) disable iff (!rst) !(tiny_f && huge_f); endproperty
    A_TINY_NOT_HUGE: assert property (p_tiny_not_huge) $display("[%0t] SVA PASS: %m. Tiny/Huge OK. status=%h", $time, status);
        else $error("[%0t] SVA FAIL: %m. Tiny and Huge flags are both set! status=%h", $time, status);


endmodule


// Module 2: Concurrent Assertions for Status-Output Combinations

module test_status_z_combinations (
    input logic [31:0] a, b, z,
    input logic [7:0] status,
    input logic clk,
    input logic rst // Active-low reset
);

    // Extract individual status bits
    logic zero_f, inf_f, nan_f, tiny_f, huge_f, inexact_f; 
    assign zero_f = status[0];
    assign inf_f  = status[1];
    assign nan_f  = status[2];
    assign tiny_f = status[3];
    assign huge_f = status[4];
    assign inexact_f = status[5]; 

    // Extract exponent and mantissa fields
    logic [7:0] exp_a, exp_b, exp_z;
    logic [22:0] mant_z;
    assign exp_a  = a[30:23];
    assign exp_b  = b[30:23];
    assign exp_z  = z[30:23];
    assign mant_z = z[22:0];

    // Concurrent Assertion 1: Zero flag implies zero exponent in output
    property p_zero_implies_zero_exp;  
        @(posedge clk) disable iff (!rst) zero_f |-> (exp_z == 8'h00);
    endproperty
    A_ZERO_IMPLIES_ZERO_EXP: assert property (p_zero_implies_zero_exp) 
        $display("[%0t] SVA PASS: %m. zero_f=%b, exp_z=%h", $time, zero_f, exp_z);
    else
        $error("[%0t] SVA FAIL: %m. zero_f=1 but exp_z=%h (expected 8'h00). z=%h", $time, exp_z, z);

    // Concurrent Assertion 2: Infinity flag implies all-ones exponent in output
    property p_inf_implies_ones_exp; 
        @(posedge clk) disable iff (!rst) inf_f |-> (exp_z == 8'hFF);
    endproperty
    A_INF_IMPLIES_ONES_EXP: assert property (p_inf_implies_ones_exp) 
        $display("[%0t] SVA PASS: %m. inf_f=%b, exp_z=%h", $time, inf_f, exp_z);
    else
        $error("[%0t] SVA FAIL: %m. inf_f=1 but exp_z=%h (expected 8'hFF). z=%h", $time, exp_z, z);

    // Concurrent Assertion 3: NaN flag implies specific input pattern 3 cycles before
    property p_nan_implies_input_pattern; 
        @(posedge clk) disable iff (!rst)
        nan_f |-> ($past((exp_a == 8'h00 && exp_b == 8'hFF) || (exp_a == 8'hFF && exp_b == 8'h00), 2));
    endproperty
    A_NAN_IMPLIES_INPUT_PATTERN: assert property (p_nan_implies_input_pattern) 
        $display("[%0t] SVA PASS: %m. nan_f=%b, past_exp_a=%h, past_exp_b=%h", $time, nan_f, $past(exp_a,2), $past(exp_b,2));
    else
        $error("[%0t] SVA FAIL: %m. nan_f=1 but input pattern 3 cycles ago was not 0*Inf or Inf*0. past_exp_a=%h, past_exp_b=%h", $time, $past(exp_a,2), $past(exp_b,2));

    // Concurrent Assertion 4: Huge flag implies infinity or maxNormal output
    property p_huge_implies_max_or_inf; 
        @(posedge clk) disable iff (!rst)
        huge_f |-> ((exp_z == 8'hFF && mant_z == 23'h0) || (exp_z == 8'hFE && mant_z == 23'h7FFFFF));
    endproperty
    A_HUGE_IMPLIES_MAX_OR_INF: assert property (p_huge_implies_max_or_inf) 
        $display("[%0t] SVA PASS: %m. huge_f=%b, z=%h", $time, huge_f, z);
    else
        $error("[%0t] SVA FAIL: %m. huge_f=1 but z=%h is not Inf or MaxNormal. exp_z=%h, mant_z=%h", $time, z, exp_z, mant_z);

    // Concurrent Assertion 5: Tiny flag implies zero or minNormal output
    property p_tiny_implies_min_or_zero; 
        @(posedge clk) disable iff (!rst)
        tiny_f |-> ((exp_z == 8'h00) || (exp_z == 8'h01 && mant_z == 23'h000000));
    endproperty
    A_TINY_IMPLIES_MIN_OR_ZERO: assert property (p_tiny_implies_min_or_zero) 
        $display("[%0t] SVA PASS: %m. tiny_f=%b, z=%h", $time, tiny_f, z);
    else
        $error("[%0t] SVA FAIL: %m. tiny_f=1 but z=%h is not Zero or MinNormal. exp_z=%h, mant_z=%h", $time, z, exp_z, mant_z);

endmodule


// Bind Statements - Connect assertion modules to the design


// Bind immediate assertions module to the top-level wrapper
bind fp_mult_top test_status_bits status_bit_checker (
    .clk(clk),
    .rst(rst),
    .status(status)
);

// Bind concurrent assertions module to the top-level wrapper
bind fp_mult_top test_status_z_combinations status_z_checker (
    .clk(clk),
    .rst(rst),
    .status(status),
    .z(z),
    .a(a),
    .b(b)
);
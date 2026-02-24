// =============================================================================
// multiplication.sv — Software reference model for fp_mult_top
// =============================================================================
// Provides the golden IEEE-754 single-precision multiplication result used by
// the self-checking testbench (tb_fp_mult.sv) for comparison against the DUT.
//
// Special-case handling mirrors the DUT's exception_mult.sv exactly:
//   • Denormals (exp == 0)   are flushed to Zero.
//   • NaN      (exp == 0xFF, mant != 0) are treated as Infinity.
//   • 0 × Inf → +Inf  (inf_f=1, nan_f=1, sign forced to 0).
//   • Overflow / Underflow resolution follows the same rounding-mode table.
// =============================================================================

// ---------------------------------------------------------------------------
// Helper: classify a 32-bit FP word using the same rules as exception_mult.sv
//   Returns  0 → ZERO  (exp == 0, i.e. Zero and Denormal)
//            1 → INF   (exp == 0xFF, i.e. Inf AND NaN)
//            2 → NORM
// ---------------------------------------------------------------------------
function automatic int fp_interp(logic [31:0] fp);
    if      (fp[30:23] == 8'hFF) return 1;
    else if (fp[30:23] == 8'h00) return 0;
    else                          return 2;
endfunction

// ---------------------------------------------------------------------------
// multiplication()
//   rnd_mode : one of "IEEE_near", "IEEE_zero", "IEEE_pinf",
//                     "IEEE_ninf", "near_up", "away_zero"
//   a, b     : 32-bit IEEE-754 single-precision operands
//   returns    32-bit IEEE-754 single-precision result
// ---------------------------------------------------------------------------
function automatic logic [31:0] multiplication(
    string       rnd_mode,
    logic [31:0] a,
    logic [31:0] b
);

    logic        sign_a, sign_b, sign_z;
    int          ia, ib;

    logic [7:0]  exp_a_f, exp_b_f;
    logic [9:0]  exp_sum;
    logic [23:0] mant_a_full, mant_b_full;
    logic [47:0] product;

    logic [9:0]  norm_exp;
    logic [22:0] norm_mantis;
    logic        guard_b, sticky_b, inexact_b;

    logic [24:0] long_res;
    logic        round_up;

    logic [9:0]  post_rnd_exp;
    logic [24:0] shifted_man;
    logic        overflow_b, underflow_b;
    logic [31:0] z_calc;
    logic        f_sign;

    sign_a = a[31];
    sign_b = b[31];
    sign_z = sign_a ^ sign_b;
    ia     = fp_interp(a);
    ib     = fp_interp(b);

    // ── Case 1 : 0 × Inf  →  +Inf  (sign forced 0, nan_f=1 inf_f=1) ──────
    if ((ia == 0 && ib == 1) || (ia == 1 && ib == 0))
        return {1'b0, 8'hFF, 23'b0};

    // ── Case 2 : Inf × Inf  →  ±Inf ──────────────────────────────────────
    if (ia == 1 && ib == 1)
        return {sign_z, 8'hFF, 23'b0};

    // ── Case 3 : Inf × Norm  →  ±Inf ─────────────────────────────────────
    if ((ia == 1 && ib == 2) || (ia == 2 && ib == 1))
        return {sign_z, 8'hFF, 23'b0};

    // ── Case 4 : 0 × 0  →  ±0 ────────────────────────────────────────────
    if (ia == 0 && ib == 0)
        return {sign_z, 31'b0};

    // ── Case 5 : 0 × Norm  →  ±0 ─────────────────────────────────────────
    if ((ia == 0 && ib == 2) || (ia == 2 && ib == 0))
        return {sign_z, 31'b0};

    // ── Case 6 : Norm × Norm ─────────────────────────────────────────────

    exp_a_f     = a[30:23];
    exp_b_f     = b[30:23];
    exp_sum     = 10'(unsigned'(exp_a_f)) + 10'(unsigned'(exp_b_f)) - 10'd127;

    mant_a_full = {1'b1, a[22:0]};
    mant_b_full = {1'b1, b[22:0]};
    product     = mant_a_full * mant_b_full;

    // -- Normalise (mirrors normalize_mult.sv) --
    if (product[47]) begin
        norm_exp    = exp_sum + 10'd1;
        norm_mantis = product[46:24];
        guard_b     = product[23];
        sticky_b    = |product[22:0];
    end else begin
        norm_exp    = exp_sum;
        norm_mantis = product[45:23];
        guard_b     = product[22];
        sticky_b    = |product[21:0];
    end

    inexact_b = guard_b | sticky_b;
    round_up  = 1'b0;

    // -- Round (mirrors round_mult.sv) --
    case (rnd_mode)
        "IEEE_near": begin
            if (guard_b) begin
                if (sticky_b)            round_up = 1'b1;
                else if (norm_mantis[0]) round_up = 1'b1; // ties-to-even
            end
        end
        "IEEE_zero": round_up = 1'b0;
        "IEEE_pinf": if (!sign_z &&  inexact_b) round_up = 1'b1;
        "IEEE_ninf": if ( sign_z &&  inexact_b) round_up = 1'b1;
        "near_up"  : if ( guard_b)              round_up = 1'b1;
        "away_zero": if ( inexact_b)            round_up = 1'b1;
        default    : begin  // treat unknown as IEEE_near
            if (guard_b) begin
                if (sticky_b)            round_up = 1'b1;
                else if (norm_mantis[0]) round_up = 1'b1;
            end
        end
    endcase

    if (round_up) long_res = {1'b0, 1'b1, norm_mantis} + 25'd1;
    else          long_res = {1'b0, 1'b1, norm_mantis};

    // -- Post-rounding normalisation (mirrors fp_mult.sv always_comb) --
    post_rnd_exp = norm_exp;
    shifted_man  = long_res;
    if (long_res[24]) begin
        post_rnd_exp = norm_exp + 10'd1;
        shifted_man  = long_res >> 1;
    end

    // Overflow  : post_rnd_exp > MAX_EXP (254)
    // Underflow : norm_exp < MIN_EXP (1) — uses pre-round exponent, same as DUT
    overflow_b  = ($signed(post_rnd_exp) > $signed(10'd254)) ? 1'b1 : 1'b0;
    underflow_b = ($signed(norm_exp)     < $signed(10'd1  )) ? 1'b1 : 1'b0;

    z_calc = {sign_z, post_rnd_exp[7:0], shifted_man[22:0]};
    f_sign = sign_z;

    // -- Exception resolution for overflow (mirrors exception_mult.sv Case 6) --
    if (overflow_b) begin
        case (rnd_mode)
            "IEEE_zero": return {f_sign, 8'hFE, 23'h7FFFFF};
            "IEEE_ninf": return  f_sign ? {f_sign, 8'hFF, 23'b0} : {f_sign, 8'hFE, 23'h7FFFFF};
            "IEEE_pinf": return !f_sign ? {f_sign, 8'hFF, 23'b0} : {f_sign, 8'hFE, 23'h7FFFFF};
            default    : return {f_sign, 8'hFF, 23'b0}; // IEEE_near, near_up, away_zero
        endcase
    end

    // -- Exception resolution for underflow --
    if (underflow_b) begin
        case (rnd_mode)
            "IEEE_zero",
            "IEEE_near",
            "near_up"  : return {f_sign, 31'b0};
            "away_zero": return {f_sign, 8'h01, 23'b0};
            "IEEE_pinf": return !f_sign ? {f_sign, 8'h01, 23'b0} : {f_sign, 31'b0};
            "IEEE_ninf": return  f_sign ? {f_sign, 8'h01, 23'b0} : {f_sign, 31'b0};
            default    : return {f_sign, 31'b0};
        endcase
    end

    return z_calc;

endfunction

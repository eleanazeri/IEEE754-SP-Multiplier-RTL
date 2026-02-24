module exception_mult (
  input logic [31:0] a, b,        // Αρχικές είσοδοι
  input logic [31:0] z_calc,      // Προσωρινό αποτέλεσμα μετά το rounding
  input logic overflow,           // 1 αν υπερχείλιση εκθέτη
  input logic underflow,          // 1 αν υποχείλιση εκθέτη
  input logic [2:0] rnd,          // Rounding mode
  input logic inexact,            // 1 αν το αποτέλεσμα δεν είναι ακριβές
  output logic [31:0] z,          // Η τελική έξοδος του πολλαπλασιαστή
  output logic zero_f, inf_f, nan_f, tiny_f, huge_f, inexact_f  // Status flags
);


  typedef enum {
    ZERO, INF, NORM, MIN_NORM, MAX_NORM
  } interp_t;


  // Συνάρτηση ερμηνείας αριθμού (Denormals -> Zero, NaNs -> Inf)
  function automatic interp_t num_interp(input logic [31:0] fp);
    logic [7:0] exp = fp[30:23];
    if (exp == 8'hFF) return INF;     // NaN/Inf -> INF
    else if (exp == 0) return ZERO;   // Denormal/Zero -> ZERO
    else return NORM;
  endfunction

  // Συνάρτηση δημιουργίας τιμής από enum (χωρίς sign)

  function automatic logic [30:0] z_num(input interp_t interp);
    case (interp)
      ZERO:     return 31'b0;
      INF:      return {8'hFF, 23'b0};
      MIN_NORM: return {8'h01, 23'b0};
      MAX_NORM: return {8'hFE, 23'h7FFFFF};
      default:  return 31'b0; 
    endcase
  endfunction


  interp_t interp_a, interp_b;
  logic sign_a, sign_b, current_result_sign;


  // Rounding modes enum 

  typedef enum logic [2:0] {
    RND_IEEE_near  = 3'b000,
    RND_IEEE_zero  = 3'b001,
    RND_IEEE_pinf  = 3'b010,
    RND_IEEE_ninf  = 3'b011,
    RND_near_up    = 3'b100,
    RND_away_zero  = 3'b101
  } round_mode_enum_t;
  
  round_mode_enum_t rnd_mode;


  always_comb begin
    // Αρχικοποίηση status flags
    zero_f = 1'b0;
    inf_f = 1'b0;
    nan_f = 1'b0;
    tiny_f = 1'b0;
    huge_f = 1'b0;
    inexact_f = 1'b0;
    z = z_calc;


    interp_a = num_interp(a);
    interp_b = num_interp(b);
    sign_a = a[31];
    sign_b = b[31];
    current_result_sign = sign_a ^ sign_b; // Γενικό πρόσημο γινομένου
    

     // Χειρισμός invalid rounding mode -> default σε IEEE_near

    if (rnd == 3'b110 || rnd == 3'b111) begin
      rnd_mode = RND_IEEE_near;
    end else begin
      rnd_mode = round_mode_enum_t'(rnd);
    end

    // Case 1: 0 * Inf ή Inf * 0 -> +Inf (σύμφωνα με Πίνακα 4)

    if ((interp_a == ZERO && interp_b == INF) || 
             (interp_a == INF && interp_b == ZERO)) begin
      z = {1'b0, z_num(INF)}; // +Inf ανεξάρτητα προσήμου
      inf_f = 1'b1;
      nan_f = 1'b1;
    end

    // Case 2: Inf * Inf -> Inf 

    else if (interp_a == INF && interp_b == INF) begin
      z = {current_result_sign, z_num(INF)};
      inf_f = 1'b1;
    end

    // Case 3: Inf * Norm -> Inf

    else if ((interp_a == INF && interp_b == NORM) || 
             (interp_a == NORM && interp_b == INF)) begin
      z = {current_result_sign, z_num(INF)};
      inf_f = 1'b1;
    end

    // Case 4: 0 * 0 -> 0

    else if (interp_a == ZERO && interp_b == ZERO) begin
      z = {current_result_sign, z_num(ZERO)};
      zero_f = 1'b1;
    end

    // Case 5: 0 * Norm -> 0

    else if ((interp_a == ZERO && interp_b == NORM) || 
             (interp_a == NORM && interp_b == ZERO)) begin
      z = {current_result_sign, z_num(ZERO)};
      zero_f = 1'b1;
    end

    // Case 6: Norm * Norm (Overflow/Underflow)

    else if (interp_a == NORM && interp_b == NORM) begin
  
      logic f_sign; // Πρόσημο του F (z_calc)
      f_sign = z_calc[31];
    
      if (overflow) begin
          huge_f = 1'b1;
          inexact_f = 1'b1; 
          case (rnd_mode) 
              RND_IEEE_zero :
                  z = {f_sign, z_num(MAX_NORM)};
              RND_IEEE_ninf :    
                  z = (f_sign == 1'b1) ? {f_sign, z_num(INF)} : {f_sign, z_num(MAX_NORM)};
              RND_IEEE_pinf :    
                  z = (f_sign == 1'b0) ? {f_sign, z_num(INF)} : {f_sign, z_num(MAX_NORM)};
              RND_away_zero, RND_IEEE_near, RND_near_up :
                  z = {f_sign, z_num(INF)};
          endcase
          if (z[30:23] == 8'hFF && z[22:0] == 23'b0) begin
            inf_f = 1'b1;
          end
      end 
      else if (underflow) begin
          inexact_f = 1'b1;
          case (rnd_mode)
              RND_IEEE_zero, RND_IEEE_near, RND_near_up : 
                  z = {f_sign, z_num(ZERO)};
              RND_away_zero :
                  z = {f_sign, z_num(MIN_NORM)};
              RND_IEEE_pinf:
                  z = (f_sign == 1'b0) ? {f_sign, z_num(MIN_NORM)} : {f_sign, z_num(ZERO)};
              RND_IEEE_ninf:
                  z = (f_sign == 1'b1) ? {f_sign, z_num(MIN_NORM)} : {f_sign, z_num(ZERO)};
          endcase
          if (z[30:0] == z_num(ZERO)) begin
              zero_f = 1'b1;
              tiny_f = 1'b0; 
          end else begin 
              tiny_f = 1'b1; 
              zero_f = 1'b0;
          end
      end          

      else begin
        z = z_calc;  
        inexact_f = inexact;  
        if (z_calc[30:0] == z_num(ZERO)) begin
            zero_f = 1'b1;
        end
      end  
    end

  end

endmodule
module round_mult(
input logic guard,
input logic sticky,
input logic [2:0] round,
input logic sign,
input logic [23:0] long_mantis, // Περιλαμβάνει το leading '1'
output logic [24:0] long_res,   // 24 plus 1 more bit for possible overflow
output logic inexact
);
// Enum για αναγνωσιμότητα
typedef enum logic [2:0] {
IEEE_near  = 3'b000,
IEEE_zero  = 3'b001,
IEEE_pinf  = 3'b010,
IEEE_ninf  = 3'b011,
near_up    = 3'b100, // Στην εκφώνηση το λέει "Round to the nearest representable value, if both are equally near, output the result closer to +Infinity."
away_zero  = 3'b101  // Στην εκφώνηση το λέει "Round away from zero."
} round_mode_t;
round_mode_t current_mode;
logic round_up_decision;  // Σήμα για απόφαση rounding
always_comb begin
if (round == 3'b110 || round == 3'b111) begin
current_mode = IEEE_near;
end else begin
current_mode = round_mode_t'(round);
end
inexact = (guard | sticky);  // Inexact = 1 αν υπάρχει guard ή/και sticky

// Αρχικοποίηση
round_up_decision = 1'b0;

long_res = {1'b0, long_mantis}; // Προσθήκη leading zero για πιθανό overflow

// Επιλογή rounding ανάλογα με το current_mode
case (current_mode)
  IEEE_near: begin // Round to nearest, ties to even
    if (guard) begin // Αν G=1, τότε το υπόλοιπο είναι >= 0.5
      if (sticky) begin // Αν S=1, τότε το υπόλοιπο είναι > 0.5
        round_up_decision = 1'b1; // Round up
      end
      else begin // Αν S=0 (G=1, S=0), τότε το υπόλοιπο είναι ακριβώς 0.5 (tie)
        if (long_mantis[0]) begin // Ελέγχουμε το LSB της mantissa (πριν το rounding)
          round_up_decision = 1'b1; // LSB=1 (odd) -> round up για να γίνει even
        end
        else begin // LSB=0 (even)
          round_up_decision = 1'b0; // -> round down (truncate) για να παραμείνει even
        end
      end
    end
    else begin // Αν G=0, τότε το υπόλοιπο είναι < 0.5
      round_up_decision = 1'b0; // Round down (truncate)
    end
  end

  IEEE_zero: begin // Round towards zero (truncate)
    round_up_decision = 1'b0;
  end

  IEEE_pinf: begin // Round towards +Infinity
    // Round up αν το αποτέλεσμα είναι θετικό ΚΑΙ υπάρχει κάτι για round (inexact)
    if (!sign && inexact) begin
      round_up_decision = 1'b1;
    end
    // else: αν αρνητικό ή exact, τότε truncate (round_up_decision παραμένει 0)
  end

  IEEE_ninf: begin // Round towards -Infinity
    if (sign && inexact) begin
      round_up_decision = 1'b1;
    end
    // else: αν θετικό ή exact, τότε truncate (round_up_decision παραμένει 0)
  end

  near_up: begin // Round to nearest, ties to +Infinity
    // (στην εκφώνηση: "Round to the nearest representable value, if both are
    // equally near, output the result closer to +Infinity.")
    if (guard) begin // Υπόλοιπο >= 0.5
        if (sticky) begin // Υπόλοιπο > 0.5
            round_up_decision = 1'b1; // Round up
        end
        else begin // Υπόλοιπο == 0.5 (tie, G=1, S=0)
            // Tie -> round towards +Infinity. Για θετικούς round up, για αρνητικούς round up.
            // Ουσιαστικά, πάντα round up σε περίπτωση tie εδώ.
            round_up_decision = 1'b1;
        end
    end
    // else (G=0) -> υπόλοιπο < 0.5 -> truncate, round_up_decision παραμένει 0.
  end

  away_zero: begin // Round away from zero
    // Round up αν υπάρχει οτιδήποτε για round (inexact)
    // Αυτό θα αυξήσει τη magnitude, απομακρύνοντας από το μηδέν.
    if (inexact) begin
      round_up_decision = 1'b1;
    end
  end
endcase

  // Εφαρμογή rounding
  if (round_up_decision) begin
    long_res = {1'b0, long_mantis} + 25'd1;
  end

  end
endmodule
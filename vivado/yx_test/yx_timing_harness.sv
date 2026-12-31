// Timing-only harness: model synchronous upstream and downstream registers.
// The DUT itself and its datapath remain unchanged.
module yx_timing_harness #(parameter integer H_W=18) (
    input  logic clk, rst_n, s_valid, s_last, m_ready,
    input  logic signed [17:0] y_i, y_q,
    input  logic x_i_neg, x_q_neg,
    output logic s_ready, m_valid, m_last,
    output logic signed [H_W-1:0] h_i, h_q
);
    (* DONT_TOUCH = "TRUE" *) logic valid_r, last_r, ready_r, reset_r;
    (* DONT_TOUCH = "TRUE" *) logic signed [17:0] yi_r, yq_r;
    (* DONT_TOUCH = "TRUE" *) logic xi_r, xq_r;
    wire ready_d, valid_d, last_d;
    wire signed [H_W-1:0] hi_d, hq_d;

    always_ff @(posedge clk) begin
        reset_r <= rst_n;
        valid_r <= s_valid;
        last_r <= s_last;
        ready_r <= m_ready;
        yi_r <= y_i;
        yq_r <= y_q;
        xi_r <= x_i_neg;
        xq_r <= x_q_neg;
        s_ready <= ready_d;
        m_valid <= valid_d;
        m_last <= last_d;
        h_i <= hi_d;
        h_q <= hq_d;
    end

    (* KEEP_HIERARCHY = "TRUE" *) yx_compensator #(.H_W(H_W)) dut (
        .clk(clk), .rst_n(reset_r), .s_valid(valid_r),
        .s_ready(ready_d), .s_last(last_r), .y_i(yi_r), .y_q(yq_r),
        .x_i_neg(xi_r), .x_q_neg(xq_r), .m_valid(valid_d),
        .m_ready(ready_r), .m_last(last_d), .h_i(hi_d), .h_q(hq_d)
    );
endmodule

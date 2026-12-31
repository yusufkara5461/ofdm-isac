`timescale 1ns/1ps

module yx_compensator #(
    parameter integer H_W = 18
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // FFT output: signed 18-bit, 13 fractional bits per component.
    input  logic signed [17:0]        y_i,
    input  logic signed [17:0]        y_q,

    // Transmitted QPSK signs: 0 = +1, 1 = -1.
    input  logic                     x_i_neg,
    input  logic                     x_q_neg,

    // Input handshake and symbol boundary.
    input  logic                     s_valid,
    output logic                     s_ready,
    input  logic                     s_last,

    // Channel estimate: H_W bits, H_W-5 fractional bits per component.
    output logic signed [H_W-1:0]     h_i,
    output logic signed [H_W-1:0]     h_q,

    // Output handshake and symbol boundary.
    output logic                     m_valid,
    input  logic                     m_ready,
    output logic                     m_last
);

    localparam integer SUM_W = 20;
    localparam integer SHIFT = 19 - H_W;

    logic signed [SUM_W:0] ara_y_i;
    logic signed [SUM_W:0] ara_y_q;
    logic ara_x_i_neg;
    logic ara_x_q_neg;
    
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            m_valid <= 0;
            m_last  <= 0;
        end
        else if (s_ready) begin
            m_valid <= s_valid;
            if(s_valid) begin
                ara_y_i<=y_i;
                ara_y_q<=y_q;
                ara_x_i_neg<=x_i_neg;
                ara_x_q_neg<=x_q_neg;
                m_last<=s_last;
            end
        end
        
    end


    logic signed [SUM_W:0] top_H_i;
    logic signed [SUM_W:0] top_H_q;

    logic signed [SUM_W:0] shifted_H_i;
    logic signed [SUM_W:0] shifted_H_q;

    logic signed [SUM_W:0] rounded_H_i;
    logic signed [SUM_W:0] rounded_H_q;

    logic signed [SUM_W:0] saturated_H_i;
    logic signed [SUM_W:0] saturated_H_q;

    localparam logic signed [SUM_W:0] ROUND_OFFSET =
    (SHIFT > 0) ? (1 <<< (SHIFT-1)) : 0;

    localparam logic signed [H_W-1:0] MAX_VAL = {1'b0, {(H_W-1){1'b1}}};

    localparam logic signed [H_W-1:0] MIN_VAL = {1'b1, {(H_W-1){1'b0}}};

    always_comb begin : hToplam
        case ({ara_x_i_neg,ara_x_q_neg})
            2'b00: begin top_H_i=(ara_y_i+ara_y_q); top_H_q=(ara_y_q-ara_y_i); end
            2'b01: begin top_H_i=(ara_y_i-ara_y_q); top_H_q=(ara_y_q+ara_y_i); end
            2'b10: begin top_H_i=(-ara_y_i+ara_y_q); top_H_q=(-ara_y_q-ara_y_i); end
            2'b11: begin top_H_i=(-ara_y_i-ara_y_q); top_H_q=(-ara_y_q+ara_y_i); end
            default: begin top_H_i=0; top_H_q=0; end
        endcase


        if(SHIFT>0) begin       
            if (top_H_i >= 0)
                rounded_H_i = (top_H_i + ROUND_OFFSET) >>> SHIFT;
            else
                rounded_H_i = -((-top_H_i + ROUND_OFFSET) >>> SHIFT);
        end else 
            rounded_H_i = top_H_i <<< (-SHIFT);

        if(SHIFT>0) begin       
            if (top_H_q >= 0)
                rounded_H_q = (top_H_q + ROUND_OFFSET) >>> SHIFT;
            else
                rounded_H_q = -((-top_H_q + ROUND_OFFSET) >>> SHIFT);
        end else 
            rounded_H_q = top_H_q <<< (-SHIFT);

        if (rounded_H_i > MAX_VAL)
            saturated_H_i = MAX_VAL;
        else if (rounded_H_i < MIN_VAL)
            saturated_H_i = MIN_VAL;
        else
            saturated_H_i = rounded_H_i;

        if (rounded_H_q > MAX_VAL)
            saturated_H_q = MAX_VAL;
        else if (rounded_H_q < MIN_VAL)
            saturated_H_q = MIN_VAL;
        else
            saturated_H_q = rounded_H_q;        
    end

    assign h_i=saturated_H_i;
    assign h_q=saturated_H_q;
    
    assign s_ready = !m_valid || m_ready;


    // TODO 1: Compute the signed I and Q intermediate sums.
    // TODO 2: Scale, round and saturate to H_W bits.
    // TODO 3: Register the output and handle valid/ready, last and reset.

endmodule

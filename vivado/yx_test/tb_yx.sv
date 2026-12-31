`timescale 1ns/1ps
module tb_yx;
  parameter integer H_W = 18;
  localparam integer Y_W = 18;
  localparam integer N = 256;
  localparam integer FILE_COUNT = 128*N;
  localparam integer CORNER_COUNT = 4*8;
  localparam integer COUNT = FILE_COUNT+CORNER_COUNT;
  localparam integer SHIFT = Y_W+1-H_W;

  logic clk=0, rst_n=0;
  always #5 clk=~clk;
  logic s_valid=0, s_last=0;
  wire s_ready;
  logic signed [Y_W-1:0] y_i=0, y_q=0;
  logic x_i_neg=0, x_q_neg=0;
  wire m_valid, m_last;
  logic m_ready=0;
  wire signed [H_W-1:0] h_i, h_q;

  yx_compensator #(.H_W(H_W)) dut (
    .clk(clk), .rst_n(rst_n),
    .s_valid(s_valid), .s_ready(s_ready), .s_last(s_last),
    .y_i(y_i), .y_q(y_q), .x_i_neg(x_i_neg), .x_q_neg(x_q_neg),
    .m_valid(m_valid), .m_ready(m_ready), .m_last(m_last),
    .h_i(h_i), .h_q(h_q)
  );

  longint signed expected_i [0:COUNT-1], expected_q [0:COUNT-1];
  real ideal_i [0:FILE_COUNT-1], ideal_q [0:FILE_COUNT-1];
  integer input_i [0:COUNT-1], input_q [0:COUNT-1];
  bit sign_i [0:COUNT-1], sign_q [0:COUNT-1];
  integer sent=0, received=0, cycle=0;
  integer f_y, f_x, f_h, a, b, si, sq, hi, hq, n, corner;
  longint signed sum_i, sum_q;
  real signal_power=0.0, error_power=0.0, di, dq, sqnr;
  string vector_dir;
  bit stalled=0;
  logic signed [H_W-1:0] stalled_i, stalled_q;
  logic stalled_last;

  // Integer reference: round to nearest, ties away from zero, then saturate.
  function automatic longint signed quantize(input longint signed value, input integer shift, input integer width);
    longint signed magnitude, rounded;
    if (shift > 0) begin
      magnitude = (value < 0) ? -value : value;
      rounded = (magnitude + (64'sd1 <<< (shift-1))) >>> shift;
      if (value < 0) rounded = -rounded;
    end else begin
      rounded = value <<< (-shift);
    end
    if (rounded > (64'sd1 <<< (width-1))-1) return (64'sd1 <<< (width-1))-1;
    if (rounded < -(64'sd1 <<< (width-1))) return -(64'sd1 <<< (width-1));
    return rounded;
  endfunction

  function automatic bit last_at(input integer index);
    return (index < FILE_COUNT) ? ((index%N)==N-1) : (index==COUNT-1);
  endfunction

  task automatic add_expected(input integer index, input integer ai, aq, xi, xq);
    longint signed ri, rq;
    input_i[index]=ai; input_q[index]=aq;
    sign_i[index]=(xi<0); sign_q[index]=(xq<0);
    ri = longint'(ai)*xi + longint'(aq)*xq;
    rq = longint'(aq)*xi - longint'(ai)*xq;
    expected_i[index]=quantize(ri,SHIFT,H_W);
    expected_q[index]=quantize(rq,SHIFT,H_W);
    if (index < FILE_COUNT) begin
      ideal_i[index]=$itor(ri)/16384.0;
      ideal_q[index]=$itor(rq)/16384.0;
    end
  endtask

  // Includes prolonged backpressure to detect missing output holding logic.
  always @(negedge clk) begin
    cycle=cycle+1;
    m_ready=rst_n && (cycle%17 < 11);
  end

  always @(posedge clk) if (rst_n) begin
    if (stalled && (m_valid !== 1'b1 || h_i !== stalled_i || h_q !== stalled_q || m_last !== stalled_last))
      $fatal(1,"Output changed while stalled");
    stalled = m_valid && !m_ready;
    stalled_i=h_i; stalled_q=h_q; stalled_last=m_last;
    if (s_valid && s_ready) sent=sent+1;
    if (m_valid && m_ready) begin
      if (received>=COUNT || received>=sent) $fatal(1,"Unexpected output %0d",received);
      if ($isunknown({h_i,h_q,m_last})) $fatal(1,"Unknown output at %0d",received);
      if ($signed(h_i)!=expected_i[received] || $signed(h_q)!=expected_q[received])
        $fatal(1,"Mismatch at %0d: got (%0d,%0d) expected (%0d,%0d)",received,$signed(h_i),$signed(h_q),expected_i[received],expected_q[received]);
      if (m_last !== last_at(received)) $fatal(1,"TLAST mismatch at %0d",received);
      if (received < FILE_COUNT) begin
        di=$itor($signed(h_i))/(2.0**(H_W-5))-ideal_i[received];
        dq=$itor($signed(h_q))/(2.0**(H_W-5))-ideal_q[received];
        signal_power=signal_power+ideal_i[received]**2+ideal_q[received]**2;
        error_power=error_power+di**2+dq**2;
      end
      received=received+1;
    end
  end

  initial begin
    if (!(H_W inside {16,18,20})) $fatal(1,"H_W must be 16, 18 or 20");
    if (!$value$plusargs("VECTORS=%s",vector_dir)) $fatal(1,"Missing +VECTORS=<matlab/test_vectors path>");
    f_y=$fopen({vector_dir,"/Y.txt"},"r");
    f_x=$fopen({vector_dir,"/X_ref.txt"},"r");
    f_h=$fopen({vector_dir,"/H.txt"},"r");
    if (!f_y || !f_x || !f_h) $fatal(1,"Cannot open Emre's test vectors");
    for (n=0;n<FILE_COUNT;n=n+1) begin
      if ($fscanf(f_y,"%d %d",a,b)!=2 || $fscanf(f_x,"%d %d",si,sq)!=2 || $fscanf(f_h,"%d %d",hi,hq)!=2)
        $fatal(1,"Short vector file at %0d",n);
      if (!(si inside {-1,1}) || !(sq inside {-1,1}) || a< -131072 || a>131071 || b< -131072 || b>131071)
        $fatal(1,"Invalid input at %0d",n);
      sum_i=longint'(a)*si+longint'(b)*sq;
      sum_q=longint'(b)*si-longint'(a)*sq;
      // 18-bit independent check against MATLAB's original H.txt.
      if (quantize(sum_i,1,18)!=hi || quantize(sum_q,1,18)!=hq)
        $fatal(1,"Emre's H.txt disagrees with arithmetic at %0d",n);
      add_expected(n,a,b,si,sq);
      if (H_W==18) begin
        expected_i[n]=hi;
        expected_q[n]=hq;
      end
    end
    if ($fscanf(f_y,"%d",a)==1 || $fscanf(f_x,"%d",a)==1 || $fscanf(f_h,"%d",a)==1) $fatal(1,"Extra vector rows");
    $fclose(f_y); $fclose(f_x); $fclose(f_h);
    // Cover all QPSK quadrants, signed extrema, cancellation and half-LSB rounding.
    for (integer quadrant=0; quadrant<4; quadrant=quadrant+1) begin
      si=(quadrant&1) ? -1 : 1;
      sq=(quadrant&2) ? -1 : 1;
      for (corner=0;corner<8;corner=corner+1) begin
        case(corner)
          0: begin a=0; b=0; end
          1: begin a=1; b=0; end
          2: begin a=-1; b=0; end
          3: begin a=7; b=-4; end
          4: begin a=131071; b=131071; end
          5: begin a=-131072; b=-131072; end
          6: begin a=131071; b=-131072; end
          7: begin a=-131072; b=131071; end
        endcase
        add_expected(FILE_COUNT+8*quadrant+corner,a,b,si,sq);
      end
    end
    repeat(8) @(negedge clk);
    rst_n=1;
    for(n=0;n<COUNT;n=n+1) begin
      @(negedge clk);
      if (n%13==0) begin
        s_valid=0;
        @(negedge clk);
      end
      y_i=input_i[n]; y_q=input_q[n]; x_i_neg=sign_i[n]; x_q_neg=sign_q[n];
      s_valid=1; s_last=last_at(n);
      do @(posedge clk); while (!s_ready);
    end
    @(negedge clk); s_valid=0; s_last=0;
    wait(received==COUNT);
    repeat(20) @(negedge clk);
    if (error_power==0.0) $display("H_W=%0d arithmetic SQNR=Inf",H_W);
    else begin
      sqnr=10.0*$log10(signal_power/error_power);
      $display("H_W=%0d arithmetic SQNR=%0.4f dB",H_W,sqnr);
    end
    $display("PASS: %0d MATLAB samples + %0d corner samples, all bit-exact",FILE_COUNT,CORNER_COUNT);
    $finish;
  end
  initial begin
    #10000000;
    $fatal(1,"Timeout: sent=%0d received=%0d",sent,received);
  end
endmodule

`timescale 1ns/1ps
module tb_fft;
  parameter integer W = 16;
  localparam integer N = 256;
  localparam integer COUNT = 7*N;
  localparam integer IN_SLOT = ((W+7)/8)*8;
  localparam integer OUT_W = W+9;
  localparam integer OUT_SLOT = ((OUT_W+7)/8)*8;
  logic clk=0, resetn=0;
  always #5 clk=~clk;
  logic [7:0] config_data=8'h01; // Forward FFT; fixed length, unscaled.
  logic config_valid=0;
  wire config_ready;
  logic [2*IN_SLOT-1:0] input_data='0;
  logic input_valid=0, input_last=0;
  wire input_ready;
  wire [2*OUT_SLOT-1:0] output_data;
  wire output_valid, output_last;
  logic output_ready=0;
  wire event_started, event_unexpected, event_missing;
  integer received=0, cycle=0, infile, outfile, status;
  integer sample_i, sample_q;
  string input_path, output_path;

  fft256 dut (
    .aclk(clk), .aresetn(resetn),
    .s_axis_config_tdata(config_data), .s_axis_config_tvalid(config_valid),
    .s_axis_config_tready(config_ready),
    .s_axis_data_tdata(input_data), .s_axis_data_tvalid(input_valid),
    .s_axis_data_tready(input_ready), .s_axis_data_tlast(input_last),
    .m_axis_data_tdata(output_data), .m_axis_data_tvalid(output_valid),
    .m_axis_data_tready(output_ready), .m_axis_data_tlast(output_last),
    .event_frame_started(event_started),
    .event_tlast_unexpected(event_unexpected), .event_tlast_missing(event_missing)
  );

  // Drive away from sampling edge. Exercise downstream backpressure.
  always @(negedge clk) begin
    cycle = cycle+1;
    output_ready = resetn && (cycle%11 != 0) && (cycle%11 != 1);
  end
  always @(posedge clk) if (resetn) begin
    if (event_unexpected || event_missing) $fatal(1,"Input TLAST protocol error");
    if (output_valid && output_ready) begin
      if (received>=COUNT) $fatal(1,"Extra output sample");
      if ($isunknown(output_data)) $fatal(1,"Unknown output bits");
      if (output_last !== ((received%N)==N-1)) $fatal(1,"Output TLAST/order error");
      $fwrite(outfile,"%0d %0d\n",$signed(output_data[OUT_W-1:0]),
        $signed(output_data[OUT_SLOT +: OUT_W]));
      received=received+1;
    end
  end

  initial begin
    if (!$value$plusargs("INPUT=%s",input_path)) $fatal(1,"Missing +INPUT");
    if (!$value$plusargs("OUTPUT=%s",output_path)) $fatal(1,"Missing +OUTPUT");
    infile=$fopen(input_path,"r"); outfile=$fopen(output_path,"w");
    if (!infile || !outfile) $fatal(1,"Cannot open vector files");
    repeat(8) @(negedge clk);
    resetn=1;
    repeat(4) @(negedge clk);
    config_valid=1;
    do @(posedge clk); while (!config_ready);
    @(negedge clk); config_valid=0;
    for (integer k=0;k<COUNT;k=k+1) begin
      status=$fscanf(infile,"%d %d",sample_i,sample_q);
      if(status!=2) $fatal(1,"Short input file at %0d",k);
      if(sample_i < -(2**(W-1)) || sample_i >= 2**(W-1) ||
         sample_q < -(2**(W-1)) || sample_q >= 2**(W-1))
        $fatal(1,"Input exceeds selected width");
      @(negedge clk);
      input_data='0;
      input_data[W-1:0]=sample_i;
      input_data[IN_SLOT +: W]=sample_q;
      input_valid=1; input_last=(k%N==N-1);
      do @(posedge clk); while(!input_ready);
      @(negedge clk); input_valid=0; input_last=0;
    end
    status=$fscanf(infile,"%d",sample_i);
    if(status==1) $fatal(1,"Extra input samples");
    wait(received==COUNT);
    repeat(20) @(negedge clk);
    $fclose(infile); $fclose(outfile);
    $display("PROTOCOL PASS: %0d samples. Run check_fft_result(%0d) for numerical acceptance.",received,W);
    $finish;
  end
  initial begin
    #20000000;
    $fatal(1,"Timeout: received %0d samples",received);
  end
endmodule

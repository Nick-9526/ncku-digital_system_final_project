module VGA_Timing_Generator (
    input  wire       clk_25m,
    input  wire       rst_n,
    output wire       vga_hs,
    output wire       vga_vs,
    output wire [9:0] pixel_x,
    output wire [9:0] pixel_y,
    output wire       video_on
);

    reg [9:0] h_cnt; // 0 ~ 799
    reg [9:0] v_cnt; // 0 ~ 524

    always @(posedge clk_25m or negedge rst_n) begin
        if (!rst_n) begin
            h_cnt <= 10'd0;
            v_cnt <= 10'd0;
        end else begin
            if (h_cnt == 10'd799) begin
                h_cnt <= 10'd0;
                if (v_cnt == 10'd524)
                    v_cnt <= 10'd0;
                else
                    v_cnt <= v_cnt + 10'd1;
            end else begin
                h_cnt <= h_cnt + 10'd1;
            end
        end
    end

    // 同步訊號 (低態有效)
    assign vga_hs   = ~((h_cnt >= 10'd656) && (h_cnt <= 10'd751));
    assign vga_vs   = ~((v_cnt >= 10'd490) && (v_cnt <= 10'd491));

    // 輸出目前像素座標與有效顯示區訊號
    assign pixel_x  = h_cnt;
    assign pixel_y  = v_cnt;
    assign video_on = (h_cnt < 10'd640) && (v_cnt < 10'd480);

endmodule

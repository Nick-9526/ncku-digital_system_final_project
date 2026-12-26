module vga_fill_screen (
    input  wire       MAX10_CLK1_50, // 50MHz 時脈
    output reg  [3:0] VGA_R,
    output reg  [3:0] VGA_G,
    output reg  [3:0] VGA_B,
    output wire       VGA_HS,
    output wire       VGA_VS
);

    // 1. 產生 25MHz 像素時脈
    reg clk_25m = 0;
    always @(posedge MAX10_CLK1_50) begin
        clk_25m <= ~clk_25m;
    end

    // 2. 640x480 @ 60Hz 掃描計數器
    reg [9:0] h_cnt = 0; // 0 ~ 799
    reg [9:0] v_cnt = 0; // 0 ~ 524

    always @(posedge clk_25m) begin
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

    // 同步訊號 (低態有效)
    assign VGA_HS = ~((h_cnt >= 10'd656) && (h_cnt <= 10'd751));
    assign VGA_VS = ~((v_cnt >= 10'd490) && (v_cnt <= 10'd491));

    // 是否在看得見的 640x480 範圍內
    wire video_on = (h_cnt < 10'd640) && (v_cnt < 10'd480);

    // 3. 判斷當前座標 (x, y) 要塗什麼顏色
    integer i;
    reg in_card;
    reg in_card_border;
    reg [9:0] card_x;

    always @(*) begin
        // 預設值 (避免 Latch)
        in_card = 1'b0;
        in_card_border = 1'b0;

        // 用 for 迴圈一次判斷下方 13 張手牌 (每張寬 40、高 64、間距 6)
        for (i = 0; i < 13; i = i + 1) begin
            card_x = 10'd24 + i * 10'd46;
            if (h_cnt >= card_x && h_cnt < card_x + 10'd40 &&
                v_cnt >= 10'd360 && v_cnt < 10'd424) begin
                in_card = 1'b1;
                // 邊框 2 pixels
                if (h_cnt < card_x + 10'd2 || h_cnt >= card_x + 10'd38 ||
                    v_cnt < 10'd362 || v_cnt >= 10'd422) begin
                    in_card_border = 1'b1;
                end
            end
        end

        // 4. 圖層上色 (越上面的條件優先權越高)
        if (!video_on) begin
            // 看不到的消隱區一定要填黑
            {VGA_R, VGA_G, VGA_B} = 12'h000;
        end else if (in_card_border) begin
            // 卡片黑框
            {VGA_R, VGA_G, VGA_B} = 12'h222;
        end else if (in_card) begin
            // 卡片白底
            {VGA_R, VGA_G, VGA_B} = 12'hFFF;
        end else if (h_cnt >= 10'd180 && h_cnt < 10'd460 &&
                     v_cnt >= 10'd170 && v_cnt < 10'd270) begin
            // 中央出牌區 (深綠色)
            {VGA_R, VGA_G, VGA_B} = 12'h041;
        end else begin
            // 最底層背景：撲克牌桌綠色
            {VGA_R, VGA_G, VGA_B} = 12'h162;
        end
    end

endmodule

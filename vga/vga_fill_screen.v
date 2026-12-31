module vga_fill_screen (//我這邊剩把手牌狀態傳進來希望能串成rank在前花色在後表示
    input  wire       MAX10_CLK1_50, // 50MHz 時脈
    output reg  [3:0] VGA_R,
    output reg  [3:0] VGA_G,
    output reg  [3:0] VGA_B,
    output wire       VGA_HS,
    output wire       VGA_VS
);
	
    // 1. 產生 25MHz 像素時脈
    reg clk_25m = 1'b0;
    always @(posedge MAX10_CLK1_50) begin
        clk_25m <= ~clk_25m;
    end

    // 2. 640x480 @ 60Hz 掃描計數器
    reg [9:0] h_cnt = 10'd0; // 0 ~ 799
    reg [9:0] v_cnt = 10'd0; // 0 ~ 524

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

    // =========================================================================
    // 3. 測試用 13 張手牌 (6-bit 編碼：{rank[3:0], suit[1:0]})
    //    rank: 0='3', 1='4', ..., 7='10', 8='J', 9='Q', 10='K', 11='A', 12='2'
    //    suit: 0=梅花(黑), 1=方塊(紅), 2=愛心(紅), 3=黑桃(黑)
    // =========================================================================
    reg [5:0] test_hand [0:12];//測試牌到時換正式的
    initial begin
        test_hand[0]  = {4'd0,  2'd0}; // 梅花 3
        test_hand[1]  = {4'd1,  2'd1}; // 方塊 4
        test_hand[2]  = {4'd2,  2'd2}; // 愛心 5
        test_hand[3]  = {4'd3,  2'd3}; // 黑桃 6
        test_hand[4]  = {4'd4,  2'd0}; // 梅花 7
        test_hand[5]  = {4'd5,  2'd1}; // 方塊 8
        test_hand[6]  = {4'd6,  2'd2}; // 愛心 9
        test_hand[7]  = {4'd7,  2'd3}; // 黑桃 10
        test_hand[8]  = {4'd8,  2'd0}; // 梅花 J
        test_hand[9]  = {4'd9,  2'd1}; // 方塊 Q
        test_hand[10] = {4'd10, 2'd2}; // 愛心 K
        test_hand[11] = {4'd11, 2'd3}; // 黑桃 A
        test_hand[12] = {4'd12, 2'd2}; // 愛心 2
    end
	 // 測試用中央出牌區 5 張牌 (如果少於 5 張，沒牌的格子到時填 6'b111111 就不會畫出來)
    reg [5:0] test_table [0:4];
    initial begin
        test_table[0] = {4'd3, 2'd0}; // 梅花 6
        test_table[1] = {4'd4, 2'd1}; // 方塊 7
        test_table[2] = {4'd5, 2'd2}; // 愛心 8
        test_table[3] = {4'd6, 2'd3}; // 黑桃 9
        test_table[4] = {4'd7, 2'd1}; // 方塊 10
    end

    // =========================================================================
    // 4. 判斷當前座標 (h_cnt, v_cnt) 是否落在某張牌、邊框或字型區域
    // =========================================================================
    integer i;
    reg       in_card;
    reg       in_card_border;
    reg       in_rank_area;
    reg       in_suit_area;
    reg [9:0] card_x;
    reg [9:0] rel_x;
    reg [9:0] rel_y;
    reg [3:0] cur_rank;
    reg [1:0] cur_suit;
    reg       cur_is_red;
    reg [2:0] font_row;
    reg [2:0] font_col;
	 reg [9:0] card_y;//手牌浮起時改變值
	 wire [12:0] selected_mask = 13'b0_0000_0010_0101;//測試用記得換
    always @(*) begin
        // 預設值 (防止 Latch)
        in_card        = 1'b0;
        in_card_border = 1'b0;
        in_rank_area   = 1'b0;
        in_suit_area   = 1'b0;
        cur_rank       = 4'd0;
        cur_suit       = 2'd0;
        cur_is_red     = 1'b0;
        font_row       = 3'd0;
        font_col       = 3'd0;
		  card_x = 10'd0;
		  card_y = 10'd0;
		  rel_x  = 10'd0;
		  rel_y  = 10'd0;

        for (i = 0; i < 13; i = i + 1) begin
            card_x = 10'd24 + i * 10'd46;
				card_y = selected_mask[i] ? 10'd340 : 10'd360;
            if (h_cnt >= card_x && h_cnt < card_x + 10'd40 &&
                v_cnt >= card_y && v_cnt < card_y+10'd64) begin
                in_card    = 1'b1;
                rel_x      = h_cnt - card_x;
                rel_y      = v_cnt - card_y;
                cur_rank   = test_hand[i][5:2];
                cur_suit   = test_hand[i][1:0];
                cur_is_red = (cur_suit == 2'd1) || (cur_suit == 2'd2);

                // 外框 2 pixels
                if (rel_x < 10'd2 || rel_x >= 10'd38 ||
                    rel_y < 10'd2 || rel_y >= 10'd62) begin
                    in_card_border = 1'b1;
                end

                // 上半部點數區域 (放大 2 倍成 16x16：rel_x 12~27, rel_y 8~23)
                if (rel_x >= 10'd12 && rel_x < 10'd28 &&
                    rel_y >= 10'd8  && rel_y < 10'd24) begin
                    in_rank_area = 1'b1;
                    font_col     = (rel_x - 10'd12) >> 1;//右移少一個bit來填入函式確認點陣圖的字樣
                    font_row     = (rel_y - 10'd8)  >> 1;
                end

                // 下半部花色區域 (放大 2 倍成 16x16：rel_x 12~27, rel_y 34~49)
                if (rel_x >= 10'd12 && rel_x < 10'd28 &&
                    rel_y >= 10'd34 && rel_y < 10'd50) begin
                    in_suit_area = 1'b1;
                    font_col     = (rel_x - 10'd12) >> 1;
                    font_row     = (rel_y - 10'd34) >> 1;
                end
            end
        end
		  for (i = 0; i < 5; i = i + 1) begin
            card_x = 10'd208 + i * 10'd46;
            card_y = 10'd188;
            // 若該格有牌 (不是 6'b111111 空牌)，才檢查座標
            if (test_table[i] != 6'b111111 &&
                h_cnt >= card_x && h_cnt < card_x + 10'd40 &&
                v_cnt >= card_y && v_cnt < card_y + 10'd64) begin
                in_card    = 1'b1;
                rel_x      = h_cnt - card_x;
                rel_y      = v_cnt - card_y;
                cur_rank   = test_table[i][5:2];
                cur_suit   = test_table[i][1:0];
                cur_is_red = (cur_suit == 2'd1) || (cur_suit == 2'd2);

                // 外框 2 pixels
                if (rel_x < 10'd2 || rel_x >= 10'd38 ||
                    rel_y < 10'd2 || rel_y >= 10'd62) begin
                    in_card_border = 1'b1;
                end

                // 上半部點數區域 (放大 2 倍成 16x16)
                if (rel_x >= 10'd12 && rel_x < 10'd28 &&
                    rel_y >= 10'd8  && rel_y < 10'd24) begin
                    in_rank_area = 1'b1;
                    font_col     = (rel_x - 10'd12) >> 1;
                    font_row     = (rel_y - 10'd8)  >> 1;
                end

                // 下半部花色區域 (放大 2 倍成 16x16)
                if (rel_x >= 10'd12 && rel_x < 10'd28 &&
                    rel_y >= 10'd34 && rel_y < 10'd50) begin
                    in_suit_area = 1'b1;
                    font_col     = (rel_x - 10'd12) >> 1;
                    font_row     = (rel_y - 10'd34) >> 1;
                end
            end
        end
    end

    // 呼叫點陣字庫 ROM 查詢當前像素是否為文字/花色筆畫
    wire [7:0] font_row_bits;
    wire       font_pixel_on = font_row_bits[3'd7 - font_col];

    card_font_rom u_font_rom (
        .rank    (cur_rank),
        .suit    (cur_suit),
        .is_suit (in_suit_area),
        .row     (font_row),
        .row_bits(font_row_bits)
    );

    // =========================================================================
    // 5. 圖層上色輸出 (越上面的條件優先權越高)
    // =========================================================================
    always @(*) begin
        if (!video_on) begin
            // 消隱區必須輸出純黑
            {VGA_R, VGA_G, VGA_B} = 12'h000;
        end else if (in_card_border) begin
            // 卡片黑框
            {VGA_R, VGA_G, VGA_B} = 12'h222;
        end else if ((in_rank_area || in_suit_area) && font_pixel_on) begin
            // 點數與花色筆畫：方塊/愛心為紅色，梅花/黑桃為黑色
            {VGA_R, VGA_G, VGA_B} = cur_is_red ? 12'hE11 : 12'h111;
        end else if (in_card) begin
            // 卡片純白底色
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

// =============================================================================
// 完整 8x8 點陣字庫 ROM (點數 3~2 共 13 種 + 4 種花色)
// =============================================================================
module card_font_rom (
    input  wire [3:0] rank,     // 0:3, 1:4, ..., 7:10, 8:J, 9:Q, 10:K, 11:A, 12:2
    input  wire [1:0] suit,     // 0:梅花, 1:方塊, 2:愛心, 3:黑桃
    input  wire       is_suit,  // 0: 點數, 1: 花色
    input  wire [2:0] row,      // 0~7
    output reg  [7:0] row_bits
);

    always @(*) begin
        row_bits = 8'b00000000;
        if (is_suit) begin
            case (suit)
                2'd0: begin // 梅花 Club
                    case (row)
                        3'd0: row_bits = 8'b00011000;
                        3'd1: row_bits = 8'b00111100;
                        3'd2: row_bits = 8'b00011000;
                        3'd3: row_bits = 8'b01111110;
                        3'd4: row_bits = 8'b11111111;
                        3'd5: row_bits = 8'b01111110;
                        3'd6: row_bits = 8'b00011000;
                        3'd7: row_bits = 8'b00111100;
                    endcase
                end
                2'd1: begin // 方塊 Diamond
                    case (row)
                        3'd0: row_bits = 8'b00011000;
                        3'd1: row_bits = 8'b00111100;
                        3'd2: row_bits = 8'b01111110;
                        3'd3: row_bits = 8'b11111111;
                        3'd4: row_bits = 8'b11111111;
                        3'd5: row_bits = 8'b01111110;
                        3'd6: row_bits = 8'b00111100;
                        3'd7: row_bits = 8'b00011000;
                    endcase
                end
                2'd2: begin // 愛心 Heart
                    case (row)
                        3'd0: row_bits = 8'b00000000;
                        3'd1: row_bits = 8'b01100110;
                        3'd2: row_bits = 8'b11111111;
                        3'd3: row_bits = 8'b11111111;
                        3'd4: row_bits = 8'b11111111;
                        3'd5: row_bits = 8'b01111110;
                        3'd6: row_bits = 8'b00111100;
                        3'd7: row_bits = 8'b00011000;
                    endcase
                end
                2'd3: begin // 黑桃 Spade
                    case (row)
                        3'd0: row_bits = 8'b00011000;
                        3'd1: row_bits = 8'b00111100;
                        3'd2: row_bits = 8'b01111110;
                        3'd3: row_bits = 8'b11111111;
                        3'd4: row_bits = 8'b11111111;
                        3'd5: row_bits = 8'b01111110;
                        3'd6: row_bits = 8'b00011000;
                        3'd7: row_bits = 8'b00111100;
                    endcase
                end
            endcase
        end else begin
            case (rank)
                4'd0: begin // '3'
                    case (row)
                        3'd0: row_bits = 8'b01111100;
                        3'd1: row_bits = 8'b10000010;
                        3'd2: row_bits = 8'b00000010;
                        3'd3: row_bits = 8'b00111100;
                        3'd4: row_bits = 8'b00000010;
                        3'd5: row_bits = 8'b00000010;
                        3'd6: row_bits = 8'b10000010;
                        3'd7: row_bits = 8'b01111100;
                    endcase
                end
                4'd1: begin // '4'
                    case (row)
                        3'd0: row_bits = 8'b00001000;
                        3'd1: row_bits = 8'b00011000;
                        3'd2: row_bits = 8'b00101000;
                        3'd3: row_bits = 8'b01001000;
                        3'd4: row_bits = 8'b11111110;
                        3'd5: row_bits = 8'b00001000;
                        3'd6: row_bits = 8'b00001000;
                        3'd7: row_bits = 8'b00001000;
                    endcase
                end
                4'd2: begin // '5'
                    case (row)
                        3'd0: row_bits = 8'b11111110;
                        3'd1: row_bits = 8'b10000000;
                        3'd2: row_bits = 8'b10000000;
                        3'd3: row_bits = 8'b11111100;
                        3'd4: row_bits = 8'b00000010;
                        3'd5: row_bits = 8'b00000010;
                        3'd6: row_bits = 8'b10000010;
                        3'd7: row_bits = 8'b01111100;
                    endcase
                end
                4'd3: begin // '6'
                    case (row)
                        3'd0: row_bits = 8'b01111100;
                        3'd1: row_bits = 8'b10000010;
                        3'd2: row_bits = 8'b10000000;
                        3'd3: row_bits = 8'b11111100;
                        3'd4: row_bits = 8'b10000010;
                        3'd5: row_bits = 8'b10000010;
                        3'd6: row_bits = 8'b10000010;
                        3'd7: row_bits = 8'b01111100;
                    endcase
                end
                4'd4: begin // '7'
                    case (row)
                        3'd0: row_bits = 8'b11111110;
                        3'd1: row_bits = 8'b00000010;
                        3'd2: row_bits = 8'b00000100;
                        3'd3: row_bits = 8'b00001000;
                        3'd4: row_bits = 8'b00010000;
                        3'd5: row_bits = 8'b00100000;
                        3'd6: row_bits = 8'b00100000;
                        3'd7: row_bits = 8'b00100000;
                    endcase
                end
                4'd5: begin // '8'
                    case (row)
                        3'd0: row_bits = 8'b01111100;
                        3'd1: row_bits = 8'b10000010;
                        3'd2: row_bits = 8'b10000010;
                        3'd3: row_bits = 8'b01111100;
                        3'd4: row_bits = 8'b10000010;
                        3'd5: row_bits = 8'b10000010;
                        3'd6: row_bits = 8'b10000010;
                        3'd7: row_bits = 8'b01111100;
                    endcase
                end
                4'd6: begin // '9'
                    case (row)
                        3'd0: row_bits = 8'b01111100;
                        3'd1: row_bits = 8'b10000010;
                        3'd2: row_bits = 8'b10000010;
                        3'd3: row_bits = 8'b01111110;
                        3'd4: row_bits = 8'b00000010;
                        3'd5: row_bits = 8'b00000010;
                        3'd6: row_bits = 8'b10000010;
                        3'd7: row_bits = 8'b01111100;
                    endcase
                end
                4'd7: begin // '10'
                    case (row)
                        3'd0: row_bits = 8'b01001110;
                        3'd1: row_bits = 8'b11010001;
                        3'd2: row_bits = 8'b01010001;
                        3'd3: row_bits = 8'b01010001;
                        3'd4: row_bits = 8'b01010001;
                        3'd5: row_bits = 8'b01010001;
                        3'd6: row_bits = 8'b01010001;
                        3'd7: row_bits = 8'b11101110;
                    endcase
                end
                4'd8: begin // 'J'
                    case (row)
                        3'd0: row_bits = 8'b00111111;
                        3'd1: row_bits = 8'b00000100;
                        3'd2: row_bits = 8'b00000100;
                        3'd3: row_bits = 8'b00000100;
                        3'd4: row_bits = 8'b00000100;
                        3'd5: row_bits = 8'b10000100;
                        3'd6: row_bits = 8'b10000100;
                        3'd7: row_bits = 8'b01111000;
                    endcase
                end
                4'd9: begin // 'Q'
                    case (row)
                        3'd0: row_bits = 8'b01111000;
                        3'd1: row_bits = 8'b10000100;
                        3'd2: row_bits = 8'b10000100;
                        3'd3: row_bits = 8'b10000100;
                        3'd4: row_bits = 8'b10010100;
                        3'd5: row_bits = 8'b10001000;
                        3'd6: row_bits = 8'b01110100;
                        3'd7: row_bits = 8'b00000010;
                    endcase
                end
                4'd10: begin // 'K'
                    case (row)
                        3'd0: row_bits = 8'b10000100;
                        3'd1: row_bits = 8'b10001000;
                        3'd2: row_bits = 8'b10010000;
                        3'd3: row_bits = 8'b11100000;
                        3'd4: row_bits = 8'b10010000;
                        3'd5: row_bits = 8'b10001000;
                        3'd6: row_bits = 8'b10000100;
                        3'd7: row_bits = 8'b10000010;
                    endcase
                end
                4'd11: begin // 'A'
                    case (row)
                        3'd0: row_bits = 8'b00111000;
                        3'd1: row_bits = 8'b01000100;
                        3'd2: row_bits = 8'b10000010;
                        3'd3: row_bits = 8'b10000010;
                        3'd4: row_bits = 8'b11111110;
                        3'd5: row_bits = 8'b10000010;
                        3'd6: row_bits = 8'b10000010;
                        3'd7: row_bits = 8'b10000010;
                    endcase
                end
                4'd12: begin // '2'
                    case (row)
                        3'd0: row_bits = 8'b01111100;
                        3'd1: row_bits = 8'b10000010;
                        3'd2: row_bits = 8'b00000010;
                        3'd3: row_bits = 8'b00001100;
                        3'd4: row_bits = 8'b00110000;
                        3'd5: row_bits = 8'b01000000;
                        3'd6: row_bits = 8'b10000000;
                        3'd7: row_bits = 8'b11111110;
                    endcase
                end
                default: row_bits = 8'b00000000;
            endcase
        end
    end
endmodule

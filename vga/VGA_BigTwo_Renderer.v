module VGA_BigTwo_Renderer ( // 已對齊 Top 模組介面，保留 rank 在前 [5:2]、花色在後 [1:0] 表示
    input  wire        clk_25m,
    input  wire        rst_n,
    input  wire        video_on,
    input  wire [9:0]  pixel_x,          //從timeRender傳進實際座標
    input  wire [9:0]  pixel_y,
    input  wire [77:0] p0_hand_flat,     // 13 張手牌 * 6-bit ({rank[3:0], suit[1:0]})
    input  wire [12:0] sel_mask,         // 手牌選中浮起遮罩
    input  wire [3:0]  cursor,           // 游標位置 (目前預留，之後可畫黃框)
    input  wire [29:0] table_cards_flat, // 中央出牌區 5 張牌 * 6-bit
    input  wire [2:0]  table_count,      // 中央目前張數 (預留)
    input  wire [1:0]  current_player,   // 當前輪到的玩家 (預留)
    input  wire [3:0]  p1_count,         // AI 1 剩餘張數 (預留)
    input  wire [3:0]  p2_count,         // AI 2 剩餘張數 (預留)
    input  wire [3:0]  p3_count,         // AI 3 剩餘張數 (預留)
    input  wire        game_over,        // 遊戲結束旗標 (預留)
    input  wire [1:0]  winner,           // 贏家編號 (預留)
    output reg  [3:0]  vga_r,
    output reg  [3:0]  vga_g,
    output reg  [3:0]  vga_b
);

    // =========================================================================
    // 1. 判斷當前座標 (pixel_x, pixel_y) 是否落在某張牌、邊框或字型區域
    //    6-bit 編碼：{rank[3:0], suit[1:0]}
    //    rank: 0='3', 1='4', ..., 7='10', 8='J', 9='Q', 10='K', 11='A', 12='2'
    //    suit: 0=梅花(黑), 1=方塊(紅), 2=愛心(紅), 3=黑桃(黑)
    // =========================================================================
    integer i;
    reg       in_card;
    reg       in_card_border;
    reg       in_rank_area;
    reg       in_suit_area;
    reg [9:0] card_x;
    reg [9:0] card_y; // 手牌浮起時改變值
    reg [9:0] rel_x;
    reg [9:0] rel_y;
    reg [5:0] cur_card;
    reg [3:0] cur_rank;
    reg [1:0] cur_suit;
    reg       cur_is_red;
    reg [2:0] font_row;
    reg [2:0] font_col;

    always @(*) begin
        // 預設值 (防止 Latch)
        in_card        = 1'b0;
        in_card_border = 1'b0;
        in_rank_area   = 1'b0;
        in_suit_area   = 1'b0;
        cur_card       = 6'd0;
        cur_rank       = 4'd0;
        cur_suit       = 2'd0;
        cur_is_red     = 1'b0;
        font_row       = 3'd0;
        font_col       = 3'd0;
        card_x         = 10'd0;
        card_y         = 10'd0;
        rel_x          = 10'd0;
        rel_y          = 10'd0;

        // -----------------------------------------------------------------
        // 檢查玩家 13 張手牌
        // -----------------------------------------------------------------
        for (i = 0; i < 13; i = i + 1) begin
            cur_card = p0_hand_flat[i*6 +: 6];
            card_x   = 10'd24 + i * 10'd46;
            card_y   = sel_mask[i] ? 10'd340 : 10'd360;

            // 若該格有牌 (不是 6'b111111 空牌)，才檢查座標
            if (cur_card != 6'b111111 &&
                pixel_x >= card_x && pixel_x < card_x + 10'd40 &&
                pixel_y >= card_y && pixel_y < card_y + 10'd64) begin
                in_card    = 1'b1;
                rel_x      = pixel_x - card_x;
                rel_y      = pixel_y - card_y;
                cur_rank   = cur_card[5:2];
                cur_suit   = cur_card[1:0];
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
                    font_col     = (rel_x - 10'd12) >> 1; // 右移少一個bit來填入函式確認點陣圖的字樣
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

        // -----------------------------------------------------------------
        // 檢查中央出牌區 5 張牌 (如果少於 5 張，沒牌的格子填 6'b111111 就不會畫出來)
        // -----------------------------------------------------------------
        for (i = 0; i < 5; i = i + 1) begin
            cur_card = table_cards_flat[i*6 +: 6];
            card_x   = 10'd208 + i * 10'd46;
            card_y   = 10'd188;

            // 若該格有牌 (不是 6'b111111 空牌)，才檢查座標
            if (cur_card != 6'b111111 &&
                pixel_x >= card_x && pixel_x < card_x + 10'd40 &&
                pixel_y >= card_y && pixel_y < card_y + 10'd64) begin
                in_card    = 1'b1;
                rel_x      = pixel_x - card_x;
                rel_y      = pixel_y - card_y;
                cur_rank   = cur_card[5:2];
                cur_suit   = cur_card[1:0];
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
    // 2. 圖層上色輸出 (越上面的條件優先權越高)
    // =========================================================================
    always @(*) begin
        if (!video_on) begin
            // 消隱區必須輸出純黑
            {vga_r, vga_g, vga_b} = 12'h000;
        end else if (in_card_border) begin
            // 卡片黑框
            {vga_r, vga_g, vga_b} = 12'h222;
        end else if ((in_rank_area || in_suit_area) && font_pixel_on) begin
            // 點數與花色筆畫：方塊/愛心為紅色，梅花/黑桃為黑色
            {vga_r, vga_g, vga_b} = cur_is_red ? 12'hE11 : 12'h111;
        end else if (in_card) begin
            // 卡片純白底色
            {vga_r, vga_g, vga_b} = 12'hFFF;
        end else if (pixel_x >= 10'd180 && pixel_x < 10'd460 &&
                     pixel_y >= 10'd170 && pixel_y < 10'd270) begin
            // 中央出牌區 (深綠色)
            {vga_r, vga_g, vga_b} = 12'h041;
        end else begin
            // 最底層背景：撲克牌桌綠色
            {vga_r, vga_g, vga_b} = 12'h162;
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

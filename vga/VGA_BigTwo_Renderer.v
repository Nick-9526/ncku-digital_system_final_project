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
    reg       in_ai_back;        // 是否落在 AI 牌背內部 (深藍底)
    reg       in_ai_back_border; // 是否落在 AI 牌背外框 (白框)
    reg       in_ai_num;         // 是否落在 AI 剩餘張數數字區
    reg [3:0] ai_digit;          // 目前要畫的單個數字 (0~9)
    reg [2:0] num_row;           //ai的張數會有2位數
    reg [2:0] num_col;
    
    reg       in_win_banner; // 是否落在勝利橫幅背景框 (黑底金框)
    reg       in_win_text;   // 是否落在 "P? WIN" 文字區域
    reg [2:0] win_char_idx;  // 0:'P', 1:'0'~'3', 2:' '(空白), 3:'W', 4:'I', 5:'N'
    reg [2:0] win_row;
    reg [2:0] win_col;
    reg       in_cursor_border; // 是否落在 cursor 指到的黃色游標框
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
        in_ai_back        = 1'b0;
        in_ai_back_border = 1'b0;
        in_ai_num         = 1'b0;
        ai_digit          = 4'd0;
        num_row           = 3'd0;
        num_col           = 3'd0;
        
        in_win_banner = 1'b0;
        in_win_text   = 1'b0;
        win_char_idx  = 3'd0;
        win_row       = 3'd0;
        win_col       = 3'd0;
        in_cursor_border = 1'b0;
        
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

                // 外框：如果是 cursor 指到的牌就畫 3px 亮黃框，否則畫 2px 黑框
                if (i == cursor) begin
                    if (rel_x < 10'd3 || rel_x >= 10'd37 ||
                        rel_y < 10'd3 || rel_y >= 10'd61) begin
                        in_cursor_border = 1'b1;
                    end
                end else if (rel_x < 10'd2 || rel_x >= 10'd38 ||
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
        // -----------------------------------------------------------------
        // 檢查 AI 2 (上方) 牌背：橫排，單張 24x36，間距 18px
        // -----------------------------------------------------------------
        for (i = 0; i < 13; i = i + 1) begin
            card_x = 10'd200 + i * 10'd18;
            card_y = 10'd20;
            if (i < p2_count &&
                pixel_x >= card_x && pixel_x < card_x + 10'd24 &&
                pixel_y >= card_y && pixel_y < card_y + 10'd36) begin
                in_ai_back = 1'b1;
                rel_x      = pixel_x - card_x;
                rel_y      = pixel_y - card_y;
                if (rel_x < 10'd2 || rel_x >= 10'd22 ||
                    rel_y < 10'd2 || rel_y >= 10'd34) begin
                    in_ai_back_border = 1'b1;
                end else begin
                    in_ai_back_border = 1'b0;
                end
            end
        end
        // AI 2 剩餘張數數字 (顯示在牌背右側 x=452~485, y=30~45)
        if (pixel_y >= 10'd30 && pixel_y < 10'd46) begin
            if (pixel_x >= 10'd452 && pixel_x < 10'd468) begin // 十位數
                in_ai_num = 1'b1;
                ai_digit  = (p2_count >= 4'd10) ? 4'd1 : 4'd0;
                num_col   = (pixel_x - 10'd452) >> 1;
                num_row   = (pixel_y - 10'd30)  >> 1;
            end else if (pixel_x >= 10'd470 && pixel_x < 10'd486) begin // 個位數
                in_ai_num = 1'b1;
                ai_digit  = (p2_count >= 4'd10) ? (p2_count - 4'd10) : p2_count;
                num_col   = (pixel_x - 10'd470) >> 1;
                num_row   = (pixel_y - 10'd30)  >> 1;
            end
        end

        // -----------------------------------------------------------------
        // 檢查 AI 3 (左側) 牌背：直排，單張 36x24，間距 16px
        // -----------------------------------------------------------------
        for (i = 0; i < 13; i = i + 1) begin
            card_x = 10'd20;
            card_y = 10'd112 + i * 10'd16;
            if (i < p3_count &&
                pixel_x >= card_x && pixel_x < card_x + 10'd36 &&
                pixel_y >= card_y && pixel_y < card_y + 10'd24) begin
                in_ai_back = 1'b1;
                rel_x      = pixel_x - card_x;
                rel_y      = pixel_y - card_y;
                if (rel_x < 10'd2 || rel_x >= 10'd34 ||
                    rel_y < 10'd2 || rel_y >= 10'd22) begin
                    in_ai_back_border = 1'b1;
                end else begin
                    in_ai_back_border = 1'b0;
                end
            end
        end
        // AI 3 剩餘張數數字 (顯示在牌背正上方 x=21~54, y=86~101)
        if (pixel_y >= 10'd86 && pixel_y < 10'd102) begin
            if (pixel_x >= 10'd21 && pixel_x < 10'd37) begin // 十位數
                in_ai_num = 1'b1;
                ai_digit  = (p3_count >= 4'd10) ? 4'd1 : 4'd0;
                num_col   = (pixel_x - 10'd21) >> 1;
                num_row   = (pixel_y - 10'd86) >> 1;
            end else if (pixel_x >= 10'd39 && pixel_x < 10'd55) begin // 個位數
                in_ai_num = 1'b1;
                ai_digit  = (p3_count >= 4'd10) ? (p3_count - 4'd10) : p3_count;
                num_col   = (pixel_x - 10'd39) >> 1;
                num_row   = (pixel_y - 10'd86) >> 1;
            end
        end

        // -----------------------------------------------------------------
        // 檢查 AI 1 (右側) 牌背：直排，單張 36x24，間距 16px
        // -----------------------------------------------------------------
        for (i = 0; i < 13; i = i + 1) begin
            card_x = 10'd584;
            card_y = 10'd112 + i * 10'd16;
            if (i < p1_count &&
                pixel_x >= card_x && pixel_x < card_x + 10'd36 &&
                pixel_y >= card_y && pixel_y < card_y + 10'd24) begin
                in_ai_back = 1'b1;
                rel_x      = pixel_x - card_x;
                rel_y      = pixel_y - card_y;
                if (rel_x < 10'd2 || rel_x >= 10'd34 ||
                    rel_y < 10'd2 || rel_y >= 10'd22) begin
                    in_ai_back_border = 1'b1;
                end else begin
                    in_ai_back_border = 1'b0;
                end
            end
        end
        // AI 1 剩餘張數數字 (顯示在牌背正上方 x=585~618, y=86~101)
        if (pixel_y >= 10'd86 && pixel_y < 10'd102) begin
            if (pixel_x >= 10'd585 && pixel_x < 10'd601) begin // 十位數
                in_ai_num = 1'b1;
                ai_digit  = (p1_count >= 4'd10) ? 4'd1 : 4'd0;
                num_col   = (pixel_x - 10'd585) >> 1;
                num_row   = (pixel_y - 10'd86)  >> 1;
            end else if (pixel_x >= 10'd603 && pixel_x < 10'd619) begin // 個位數
                in_ai_num = 1'b1;
                ai_digit  = (p1_count >= 4'd10) ? (p1_count - 4'd10) : p1_count;
                num_col   = (pixel_x - 10'd603) >> 1;
                num_row   = (pixel_y - 10'd86)  >> 1;
            end
        end
    // -----------------------------------------------------------------
        // 檢查遊戲結束勝利畫面：game_over == 1 時在正中央顯示 "P? WIN"
        // -----------------------------------------------------------------
        if (game_over) begin
            // 橫幅外框範圍 (置中於中央出牌區上方：x=180~460, y=184~256)
            if (pixel_x >= 10'd180 && pixel_x < 10'd460 &&
                pixel_y >= 10'd184 && pixel_y < 10'd256) begin
                in_win_banner = 1'b1;

                // 文字區域：6 個字元 (P, ?, 空白, W, I, N)，每字 32x32 + 間距 4px = 36px
                // 總寬 6*36 = 216px -> 起點 x=212, y=204
                if (pixel_x >= 10'd212 && pixel_x < 10'd428 &&
                    pixel_y >= 10'd204 && pixel_y < 10'd236) begin
                    // 用減法範圍判斷每個字元 (比除法省硬體資源)
                    if (pixel_x < 10'd244) begin
                        in_win_text  = 1'b1;
                        win_char_idx = 3'd0; // 'P'
                        win_col      = (pixel_x - 10'd212) >> 2;
                        win_row      = (pixel_y - 10'd204) >> 2;
                    end else if (pixel_x >= 10'd248 && pixel_x < 10'd280) begin
                        in_win_text  = 1'b1;
                        win_char_idx = 3'd1; // '0' ~ '3' (依 winner 決定)
                        win_col      = (pixel_x - 10'd248) >> 2;
                        win_row      = (pixel_y - 10'd204) >> 2;
                    end else if (pixel_x >= 10'd320 && pixel_x < 10'd352) begin
                        in_win_text  = 1'b1;
                        win_char_idx = 3'd3; // 'W'
                        win_col      = (pixel_x - 10'd320) >> 2;
                        win_row      = (pixel_y - 10'd204) >> 2;
                    end else if (pixel_x >= 10'd356 && pixel_x < 10'd388) begin
                        in_win_text  = 1'b1;
                        win_char_idx = 3'd4; // 'I'
                        win_col      = (pixel_x - 10'd356) >> 2;
                        win_row      = (pixel_y - 10'd204) >> 2;
                    end else if (pixel_x >= 10'd392 && pixel_x < 10'd424) begin
                        in_win_text  = 1'b1;
                        win_char_idx = 3'd5; // 'N'
                        win_col      = (pixel_x - 10'd392) >> 2;
                        win_row      = (pixel_y - 10'd204) >> 2;
                    end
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
   // -------------------------------------------------------------------------
    // AI 剩餘張數用 0~9 點陣字庫 (直排版，方便直接檢視字型)
    // -------------------------------------------------------------------------
    reg [7:0] num_row_bits;
    wire      num_pixel_on = num_row_bits[3'd7 - num_col];

    always @(*) begin
        num_row_bits = 8'b00000000;
        case (ai_digit)
            4'd0: begin // '0'
                case (num_row)
                    3'd0: num_row_bits = 8'b01111100;
                    3'd1: num_row_bits = 8'b10000010;
                    3'd2: num_row_bits = 8'b10000110;
                    3'd3: num_row_bits = 8'b10001010;
                    3'd4: num_row_bits = 8'b10010010;
                    3'd5: num_row_bits = 8'b10100010;
                    3'd6: num_row_bits = 8'b10000010;
                    3'd7: num_row_bits = 8'b01111100;
                endcase
            end
            4'd1: begin // '1'
                case (num_row)
                    3'd0: num_row_bits = 8'b00010000;
                    3'd1: num_row_bits = 8'b00110000;
                    3'd2: num_row_bits = 8'b00010000;
                    3'd3: num_row_bits = 8'b00010000;
                    3'd4: num_row_bits = 8'b00010000;
                    3'd5: num_row_bits = 8'b00010000;
                    3'd6: num_row_bits = 8'b00010000;
                    3'd7: num_row_bits = 8'b01111100;
                endcase
            end
            4'd2: begin // '2'
                case (num_row)
                    3'd0: num_row_bits = 8'b01111100;
                    3'd1: num_row_bits = 8'b10000010;
                    3'd2: num_row_bits = 8'b00000010;
                    3'd3: num_row_bits = 8'b00001100;
                    3'd4: num_row_bits = 8'b00110000;
                    3'd5: num_row_bits = 8'b01000000;
                    3'd6: num_row_bits = 8'b10000000;
                    3'd7: num_row_bits = 8'b11111110;
                endcase
            end
            4'd3: begin // '3'
                case (num_row)
                    3'd0: num_row_bits = 8'b01111100;
                    3'd1: num_row_bits = 8'b10000010;
                    3'd2: num_row_bits = 8'b00000010;
                    3'd3: num_row_bits = 8'b00111100;
                    3'd4: num_row_bits = 8'b00000010;
                    3'd5: num_row_bits = 8'b00000010;
                    3'd6: num_row_bits = 8'b10000010;
                    3'd7: num_row_bits = 8'b01111100;
                endcase
            end
            4'd4: begin // '4'
                case (num_row)
                    3'd0: num_row_bits = 8'b00001000;
                    3'd1: num_row_bits = 8'b00011000;
                    3'd2: num_row_bits = 8'b00101000;
                    3'd3: num_row_bits = 8'b01001000;
                    3'd4: num_row_bits = 8'b11111110;
                    3'd5: num_row_bits = 8'b00001000;
                    3'd6: num_row_bits = 8'b00001000;
                    3'd7: num_row_bits = 8'b00001000;
                endcase
            end
            4'd5: begin // '5'
                case (num_row)
                    3'd0: num_row_bits = 8'b11111110;
                    3'd1: num_row_bits = 8'b10000000;
                    3'd2: num_row_bits = 8'b10000000;
                    3'd3: num_row_bits = 8'b11111100;
                    3'd4: num_row_bits = 8'b00000010;
                    3'd5: num_row_bits = 8'b00000010;
                    3'd6: num_row_bits = 8'b10000010;
                    3'd7: num_row_bits = 8'b01111100;
                endcase
            end
            4'd6: begin // '6'
                case (num_row)
                    3'd0: num_row_bits = 8'b01111100;
                    3'd1: num_row_bits = 8'b10000010;
                    3'd2: num_row_bits = 8'b10000000;
                    3'd3: num_row_bits = 8'b11111100;
                    3'd4: num_row_bits = 8'b10000010;
                    3'd5: num_row_bits = 8'b10000010;
                    3'd6: num_row_bits = 8'b10000010;
                    3'd7: num_row_bits = 8'b01111100;
                endcase
            end
            4'd7: begin // '7'
                case (num_row)
                    3'd0: num_row_bits = 8'b11111110;
                    3'd1: num_row_bits = 8'b00000010;
                    3'd2: num_row_bits = 8'b00000100;
                    3'd3: num_row_bits = 8'b00001000;
                    3'd4: num_row_bits = 8'b00010000;
                    3'd5: num_row_bits = 8'b00100000;
                    3'd6: num_row_bits = 8'b00100000;
                    3'd7: num_row_bits = 8'b00100000;
                endcase
            end
            4'd8: begin // '8'
                case (num_row)
                    3'd0: num_row_bits = 8'b01111100;
                    3'd1: num_row_bits = 8'b10000010;
                    3'd2: num_row_bits = 8'b10000010;
                    3'd3: num_row_bits = 8'b01111100;
                    3'd4: num_row_bits = 8'b10000010;
                    3'd5: num_row_bits = 8'b10000010;
                    3'd6: num_row_bits = 8'b10000010;
                    3'd7: num_row_bits = 8'b01111100;
                endcase
            end
            4'd9: begin // '9'
                case (num_row)
                    3'd0: num_row_bits = 8'b01111100;
                    3'd1: num_row_bits = 8'b10000010;
                    3'd2: num_row_bits = 8'b10000010;
                    3'd3: num_row_bits = 8'b01111110;
                    3'd4: num_row_bits = 8'b00000010;
                    3'd5: num_row_bits = 8'b00000010;
                    3'd6: num_row_bits = 8'b10000010;
                    3'd7: num_row_bits = 8'b01111100;
                endcase
            end
            default: num_row_bits = 8'b00000000;
        endcase
    end
    // -------------------------------------------------------------------------
    // 勝利文字 "P? WIN" 專用 8x8 點陣字庫 (直排版)
    // -------------------------------------------------------------------------
    reg [7:0] win_row_bits;
    wire      win_pixel_on = win_row_bits[3'd7 - win_col];

    always @(*) begin
        win_row_bits = 8'b00000000;
        case (win_char_idx)
            3'd0: begin // 'P'
                case (win_row)
                    3'd0: win_row_bits = 8'b11111100;
                    3'd1: win_row_bits = 8'b10000010;
                    3'd2: win_row_bits = 8'b10000010;
                    3'd3: win_row_bits = 8'b11111100;
                    3'd4: win_row_bits = 8'b10000000;
                    3'd5: win_row_bits = 8'b10000000;
                    3'd6: win_row_bits = 8'b10000000;
                    3'd7: win_row_bits = 8'b10000000;
                endcase
            end
            3'd1: begin // 數字 '0' ~ '3' (對應 winner)
                case (winner)
                    2'd0: begin // '0'
                        case (win_row)
                            3'd0: win_row_bits = 8'b01111100;
                            3'd1: win_row_bits = 8'b10000010;
                            3'd2: win_row_bits = 8'b10000110;
                            3'd3: win_row_bits = 8'b10001010;
                            3'd4: win_row_bits = 8'b10010010;
                            3'd5: win_row_bits = 8'b10100010;
                            3'd6: win_row_bits = 8'b10000010;
                            3'd7: win_row_bits = 8'b01111100;
                        endcase
                    end
                    2'd1: begin // '1'
                        case (win_row)
                            3'd0: win_row_bits = 8'b00010000;
                            3'd1: win_row_bits = 8'b00110000;
                            3'd2: win_row_bits = 8'b00010000;
                            3'd3: win_row_bits = 8'b00010000;
                            3'd4: win_row_bits = 8'b00010000;
                            3'd5: win_row_bits = 8'b00010000;
                            3'd6: win_row_bits = 8'b00010000;
                            3'd7: win_row_bits = 8'b01111100;
                        endcase
                    end
                    2'd2: begin // '2'
                        case (win_row)
                            3'd0: win_row_bits = 8'b01111100;
                            3'd1: win_row_bits = 8'b10000010;
                            3'd2: win_row_bits = 8'b00000010;
                            3'd3: win_row_bits = 8'b00001100;
                            3'd4: win_row_bits = 8'b00110000;
                            3'd5: win_row_bits = 8'b01000000;
                            3'd6: win_row_bits = 8'b10000000;
                            3'd7: win_row_bits = 8'b11111110;
                        endcase
                    end
                    2'd3: begin // '3'
                        case (win_row)
                            3'd0: win_row_bits = 8'b01111100;
                            3'd1: win_row_bits = 8'b10000010;
                            3'd2: win_row_bits = 8'b00000010;
                            3'd3: win_row_bits = 8'b00111100;
                            3'd4: win_row_bits = 8'b00000010;
                            3'd5: win_row_bits = 8'b00000010;
                            3'd6: win_row_bits = 8'b10000010;
                            3'd7: win_row_bits = 8'b01111100;
                        endcase
                    end
                endcase
            end
            3'd3: begin // 'W'
                case (win_row)
                    3'd0: win_row_bits = 8'b10000010;
                    3'd1: win_row_bits = 8'b10000010;
                    3'd2: win_row_bits = 8'b10000010;
                    3'd3: win_row_bits = 8'b10010010;
                    3'd4: win_row_bits = 8'b10010010;
                    3'd5: win_row_bits = 8'b10101010;
                    3'd6: win_row_bits = 8'b11000110;
                    3'd7: win_row_bits = 8'b10000010;
                endcase
            end
            3'd4: begin // 'I'
                case (win_row)
                    3'd0: win_row_bits = 8'b01111100;
                    3'd1: win_row_bits = 8'b00010000;
                    3'd2: win_row_bits = 8'b00010000;
                    3'd3: win_row_bits = 8'b00010000;
                    3'd4: win_row_bits = 8'b00010000;
                    3'd5: win_row_bits = 8'b00010000;
                    3'd6: win_row_bits = 8'b00010000;
                    3'd7: win_row_bits = 8'b01111100;
                endcase
            end
            3'd5: begin // 'N'
                case (win_row)
                    3'd0: win_row_bits = 8'b10000010;
                    3'd1: win_row_bits = 8'b11000010;
                    3'd2: win_row_bits = 8'b10100010;
                    3'd3: win_row_bits = 8'b10010010;
                    3'd4: win_row_bits = 8'b10001010;
                    3'd5: win_row_bits = 8'b10000110;
                    3'd6: win_row_bits = 8'b10000010;
                    3'd7: win_row_bits = 8'b10000010;
                endcase
            end
            default: win_row_bits = 8'b00000000;
        endcase
    end
    // =========================================================================
    // 2. 圖層上色輸出 (越上面的條件優先權越高)
    // =========================================================================
    always @(*) begin
        if (!video_on) begin
            // 消隱區必須輸出純黑
            {vga_r, vga_g, vga_b} = 12'h000;
        end else if (in_win_text && win_pixel_on) begin
            // 勝利文字：亮金黃色
            {vga_r, vga_g, vga_b} = 12'hFE0;
        end else if (in_win_banner) begin
            // 勝利橫幅底色 (深黑底)
            {vga_r, vga_g, vga_b} = 12'h111;
        end else if (in_cursor_border) begin
            // 游標指到的手牌外框 (亮黃色)
            {vga_r, vga_g, vga_b} = 12'hFF0;
        end else if (in_card_border) begin
            // 卡片黑框
            {vga_r, vga_g, vga_b} = 12'h222;
        end else if ((in_rank_area || in_suit_area) && font_pixel_on) begin
            // 點數與花色筆畫：方塊/愛心為紅色，梅花/黑桃為黑色
            {vga_r, vga_g, vga_b} = cur_is_red ? 12'hE11 : 12'h111;
        end else if (in_card) begin
            // 卡片純白底色
            {vga_r, vga_g, vga_b} = 12'hFFF;
        end else if (in_ai_num && num_pixel_on) begin
            // AI 剩餘張數數字 (亮黃色，在綠桌上超清楚)
            {vga_r, vga_g, vga_b} = 12'hFF0;
        end else if (in_ai_back_border) begin
            // AI 牌背白色外框
            {vga_r, vga_g, vga_b} = 12'hEEE;
        end else if (in_ai_back) begin
            // AI 牌背深藍色底
            {vga_r, vga_g, vga_b} = 12'h138;
        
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

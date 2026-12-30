module BigTwo_Main_Controller #(
        parameter [31:0] AI_DELAY_CYCLES = 32'd40_000_000
)(
    input  wire clk,
    input  wire rst_n,
    // ---待修改---
    // --- 來自 BigTwo_Top (已去彈跳/同步) ---
    input  wire new_game_pulse,       // KEY[0]：重洗開新局
    input  wire confirm_pulse,        // KEY[1]：勾選 / 出牌 / PASS
    input  wire [9:0]  sw,            // SW[3:0]：游標 (0 ~ 12)
    // input  wire sw_play_mode,         // SW[8]：0=選牌, 1=出牌
    // input  wire sw_pass_mode,         // SW[9]：1=PASS
    input  wire [15:0] rand_in,

    // --- 對接洗牌模組 (譚嗣廷) ---
    output reg  shuffle_start,
    input  wire shuffle_done,
    input  wire [77:0] deal_p0_flat,         // 13 張 x 6-bit
    input  wire [77:0] deal_p1_flat,
    input  wire [77:0] deal_p2_flat,
    input  wire [77:0] deal_p3_flat,
    input  wire [1:0]  first_player,         // 誰有梅花 3  (player 0 ~ 3)

    // --- 對接牌型驗證 (朱明軒) ---
    output reg [2:0] val_count,            // 勾選張數 (0 ~ 5, 6=超過5張)
    output reg [29:0] val_cards_flat,       // 玩家勾選的 1 ~ 5 張牌
    input  wire val_is_legal,         // 1 = 合法且壓得過桌面

    // --- 對接 AI 模組 (朱明軒) ---
    output reg  ai_start,
    output reg  [77:0] ai_hand_flat,         // 3 家 AI 共用的手牌輸入
    input  wire ai_done,
    input  wire ai_pass,
    input  wire [12:0] ai_play_mask,
    input  wire [29:0] ai_play_cards_flat,
    input  wire [2:0]  ai_play_count,

    // --- 輸出給 VGA / SevenSeg / LED ---
    output wire [77:0] p0_hand_flat,
    output reg [12:0] sel_mask,
    output reg [29:0] table_cards_flat,
    output reg [2:0] table_count,
    output reg [1:0] current_player,
    output reg [3:0] p0_count,
    output reg [3:0] p1_count,
    output reg [3:0] p2_count,
    output reg [3:0] p3_count,
    output reg free_lead,
    output reg illegal_flag,
    output reg game_over,
    output reg [1:0] winner,
    output reg [1:0] last_player,
    output reg is_first_turn,
    output reg [1:0] pass_count,
    output reg [2:0] table_type
);

    wire [3:0] sw_cursor    = sw[3:0];
    wire       sw_play_mode = sw[8];
    wire       sw_pass_mode = sw[9];

    // 定義狀態
    localparam [2:0] S_IDLE = 3'd0,             // 回復剛開機狀態
                     S_DEAL = 3'd1,             // 誰拿梅花 3，先開始
                     S_PLAYER_TURN = 3'd2,      // KEY[1] 勾選牌、出牌或 PASS
                     S_AI_START = 3'd3,         // 送出 1 個 clock 的 ai_start 脈波叫 AI 開始算牌，下一拍立刻跳進 S_AI_WAIT
                     S_AI_WAIT = 3'd4,          // 等待，收到 ai_done 後更新手牌與桌面
                     S_CHECK_NEXT = 3'd5,       // 檢查有沒有人出完贏了、檢查是不是連續 3 家 PASS 要清理牌桌，沒結束就下一回合
                     S_GAME_OVER = 3'd6;        // 遊戲結束，畫面顯示贏家直到按 KEY[0] 重開新局。

    localparam [5:0] EMPTY_CARD = 6'd63;
    reg [2:0] state;
    reg [77:0] hand_p0, hand_p1, hand_p2, hand_p3;
    reg [24:0] alert_timer;

    integer i;
    assign p0_hand_flat = hand_p0;

    // 將玩家勾選的 sel_mask 打包成 val_cards_flat 與 val_count
    always @(*) begin
        val_cards_flat = {{EMPTY_CARD},{EMPTY_CARD},{EMPTY_CARD},{EMPTY_CARD},{EMPTY_CARD}};
        val_count = 3'd0;

        for (i = 0; i < 13; i = i + 1) begin
            if (sel_mask[i] && hand_p0[i*6 +: 6] != EMPTY_CARD) begin
                if(val_count < 3'd5) begin
                    val_cards_flat[val_count*6 +: 6] = hand_p0[i*6 +:6];
                    val_count = val_count +3'd1;
                end
                else begin  //玩家選取超過五張
                    val_count = 3'd6;
                end
            end
        end
    end

    // AI 共用 Solver
    always @(*) begin
        case (current_player)
            2'd1: ai_hand_flat = hand_p1;
            2'd2: ai_hand_flat = hand_p2;
            2'd3: ai_hand_flat = hand_p3;
            default: ai_hand_flat = {13{EMPTY_CARD}};
        endcase
    end

    // 主要邏輯、FSM
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin                   // 初始化
            state <= S_IDLE;                // 回復剛開機狀態
            shuffle_start <= 1'b0;
            ai_start <= 1'b0;
            hand_p0 <= {13{EMPTY_CARD}};    // 清空
            hand_p1 <= {13{EMPTY_CARD}};
            hand_p2 <= {13{EMPTY_CARD}};
            hand_p3 <= {13{EMPTY_CARD}};
            sel_mask <= 13'd0;
            table_cards_flat <= {5{EMPTY_CARD}};
            table_count <= 3'd0;
            current_player <= 2'd0;
            p0_count <= 4'd0;
            p1_count <= 4'd0;
            p2_count <= 4'd0;
            p3_count <= 4'd0;
            pass_count <= 2'd0;
            free_lead <= 1'b1;              // 預設自由出牌
            illegal_flag <= 1'b0;
            alert_timer <= 25'd0;
            game_over <= 1'b0;
            winner <= 2'd0;
            last_player <= 2'd0;
            is_first_turn <= 1'b1;
            table_type <= 3'd0;
        end
        else begin
            // 單週期脈波預設拉低，因為shuffle_start 和 ai_start 只需要觸發 1 個 clock 的高電位
            shuffle_start <= 1'b0;
            ai_start <= 1'b0;

            // 非法操作的警示燈
            if (alert_timer != 25'd0) begin
                alert_timer <= alert_timer - 25'd1;
                if (alert_timer == 25'd1)
                    illegal_flag <= 1'b0;
            end

            // 按 KEY[0] 重新開局
            if (new_game_pulse) begin
                shuffle_start <= 1'b1;
                game_over <= 1'b0;
                sel_mask <= 13'd0;
                state <= S_DEAL;        // 強制重新洗牌開局
            end
            else begin
                case (state)
                    S_IDLE: begin
                        shuffle_start <= 1'b1;
                        state <= S_DEAL;
                    end

                    S_DEAL: begin       // 初始化
                        if(shuffle_done) begin 
                            hand_p0 <= deal_p0_flat;
                            hand_p1 <= deal_p1_flat;
                            hand_p2 <= deal_p2_flat;
                            hand_p3 <= deal_p3_flat;
                            p0_count <= 4'd13;
                            p1_count <= 4'd13;
                            p2_count <= 4'd13;
                            p3_count <= 4'd13;
                            table_cards_flat <= {5{EMPTY_CARD}};
                            table_count <= 3'd0;
                            pass_count <= 2'd0;
                            free_lead <= 1'b1;
                            sel_mask <= 13'd0;
                            current_player <= first_player;
                            last_player <= first_player;
                            is_first_turn <= 1'b1;
                            table_type <= 3'd0;
                            // 如果 shuffle_done 還沒變 1，主控就會一直停在 S_DEAL 等待，一旦變 1，它會在同一個 clock pos_edge 把所有手牌收進來，並直接跳進該先出牌那家的狀態（0 去玩家、1~3 去 AI）。
                            if (first_player == 2'd0)
                                state <= S_PLAYER_TURN;
                            else
                                state <= S_AI_START;
                        end
                    end

                    S_PLAYER_TURN: begin
                        if(confirm_pulse) begin
                            // PASS
                            if(sw_pass_mode) begin
                                if(free_lead) begin
                                    illegal_flag <= 1'b1; 
                                    alert_timer <= 25'd25000000;
                                end
                                else begin
                                    sel_mask <= 13'd0;
                                    pass_count <= pass_count + 2'd1;
                                    state <= S_CHECK_NEXT;
                                end
                            end
                            // 出牌
                            else if (sw_play_mode) begin    
                                if(val_is_legal && (val_count >= 3'd1) && (val_count <= 3'd5)) begin
                                    for (i = 0; i < 13; i = i + 1) begin
                                        if(sel_mask[i])
                                        hand_p0[i * 6 +: 6] <= EMPTY_CARD;
                                    end

                                    p0_count         <= p0_count - {1'b0, val_count};
                                    table_cards_flat <= val_cards_flat;
                                    table_count      <= val_count;
                                    free_lead        <= 1'b0;
                                    pass_count       <= 2'd0;
                                    sel_mask         <= 13'd0;
                                    last_player      <= 2'd0;
                                    is_first_turn    <= 1'b0;
                                    state            <= S_CHECK_NEXT;
                               end 
                               else begin
                                    illegal_flag <= 1'b1;
                                    alert_timer  <= 25'd25_000_000;
                                end
                            end
                            else begin
                                // 選牌 / 取消勾選模式
                                if ((sw_cursor < 4'd13) && (hand_p0[sw_cursor*6 +: 6] != EMPTY_CARD)) begin
                                    sel_mask[sw_cursor] <= ~sel_mask[sw_cursor];
                                end
                            end
                        end
                    end

                    S_AI_START: begin
                        ai_start <= 1'b1;
                        state <= S_AI_WAIT;
                    end

                    S_AI_WAIT: begin
                        if (ai_done) begin
                            if (ai_pass) begin
                                pass_count <= pass_count + 2'd1;
                            end else begin
                                case (current_player)
                                    2'd1: begin
                                        for (i = 0; i < 13; i = i + 1) begin
                                            if (ai_play_mask[i])
                                                hand_p1[i*6 +: 6] <= EMPTY_CARD;
                                        end
                                        p1_count <= p1_count - {1'b0, ai_play_count};
                                    end
                                    2'd2: begin
                                        for (i = 0; i < 13; i = i + 1) begin
                                            if (ai_play_mask[i])
                                                hand_p2[i*6 +: 6] <= EMPTY_CARD;
                                        end
                                        p2_count <= p2_count - {1'b0, ai_play_count};
                                    end
                                    2'd3: begin
                                        for (i = 0; i < 13; i = i + 1) begin
                                            if (ai_play_mask[i])
                                                hand_p3[i*6 +: 6] <= EMPTY_CARD;
                                        end
                                        p3_count <= p3_count - {1'b0, ai_play_count};
                                    end
                                    default: ;
                                endcase

                                table_cards_flat <= ai_play_cards_flat;
                                table_count      <= ai_play_count;
                                free_lead        <= 1'b0;
                                pass_count       <= 2'd0;
                                last_player      <= current_player;
                                is_first_turn    <= 1'b0;
                            end
                            state <= S_CHECK_NEXT;
                        end
                    end

                    S_CHECK_NEXT: begin
                        // 勝負判定
                        if (p0_count == 4'd0) begin
                            game_over <= 1'b1;
                            winner    <= 2'd0;
                            state     <= S_GAME_OVER;
                        end else if (p1_count == 4'd0) begin
                            game_over <= 1'b1;
                            winner    <= 2'd1;
                            state     <= S_GAME_OVER;
                        end else if (p2_count == 4'd0) begin
                            game_over <= 1'b1;
                            winner    <= 2'd2;
                            state     <= S_GAME_OVER;
                        end else if (p3_count == 4'd0) begin
                            game_over <= 1'b1;
                            winner    <= 2'd3;
                            state     <= S_GAME_OVER;
                        end else begin
                            // 連續 3 家 PASS -> 清桌、自由出牌
                            if (pass_count == 2'd3) begin
                                table_cards_flat <= {5{EMPTY_CARD}};
                                table_count      <= 3'd0;
                                free_lead        <= 1'b1;
                                pass_count       <= 2'd0;
                                table_type       <= 3'd0;
                            end
                            current_player <= current_player + 2'd1;

                            // 因為上面用 <=，這一拍讀到的 current_player 還是「舊的值」
                            // 所以原本是 3 代表下一拍會變成 0 (輪到玩家)
                            if (current_player == 2'd3)
                                state <= S_PLAYER_TURN;
                            else
                                state <= S_AI_START;
                        end
                    end

                    S_GAME_OVER: begin
                        game_over <= 1'b1;
                    end

                    default: state <= S_IDLE;
                endcase
            end
        end
    end

endmodule
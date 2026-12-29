module BigTwo_Main_Controller (
    input  wire clk,
    input  wire rst_n,
    // ---待修改---
    // --- 來自 BigTwo_Top (已去彈跳/同步) ---
    input  wire key_deal_pulse,       // KEY[0]：重洗開新局
    input  wire key_ok_pulse,         // KEY[1]：勾選 / 出牌 / PASS
    input  wire [3:0]  sw_cursor,            // SW[3:0]：游標 (0 ~ 12)
    input  wire sw_play_mode,         // SW[8]：0=選牌, 1=出牌
    input  wire sw_pass_mode,         // SW[9]：1=PASS

    // --- 對接洗牌模組 (譚嗣廷) ---
    output reg  shuffle_start,
    input  wire shuffle_done,
    input  wire [77:0] deal_p0_flat,         // 13 張 x 6-bit
    input  wire [77:0] deal_p1_flat,
    input  wire [77:0] deal_p2_flat,
    input  wire [77:0] deal_p3_flat,
    input  wire [1:0]  first_player,         // 誰有梅花 3  (player 0 ~ 3)

    // --- 對接牌型驗證 (朱明軒) ---
    output reg  [29:0] val_cards_flat,       // 玩家勾選的 1 ~ 5 張牌
    output reg  [2:0]  val_count,            // 勾選張數 (0 ~ 5, 6=超過5張)
    input  wire val_is_legal,         // 1 = 合法且壓得過桌面

    // --- 對接 AI 模組 (朱明軒) ---
    output reg  ai_start,
    output reg  [77:0] ai_hand_flat,         // 3 家 AI 共用的手牌輸入
    input  wire ai_done,
    input  wire ai_pass,
    input  wire [12:0] ai_play_mask,
    input  wire [29:0] ai_play_cards_flat,
    input  wire [2:0]  ai_play_cnt,

    // --- 輸出給 VGA / SevenSeg / LED ---
    output wire [77:0] p0_hand_flat,
    output reg [12:0] sel_mask,
    output reg [29:0] table_cards_flat,
    output reg [2:0] table_cnt,
    output reg [1:0] current_player,
    output reg [3:0] p0_cnt,
    output reg [3:0] p1_cnt,
    output reg [3:0] p2_cnt,
    output reg [3:0] p3_cnt,
    output reg free_lead,
    output reg illegal_alert,
    output reg game_over,
    output reg [1:0] winner
);

    // 定義狀態
    localparam [2:0] S_IDLE = 3'd0,
                     S_DEAL = 3'd1,
                     S_PLAYER_TURN = 3'd2,
                     S_AI_START = 3'd3,
                     S_AI_WAIT = 3'd4,
                     S_CHECK_NEXT = 3'd5,
                     S_GAME_OVER = 3'd6;

    localparam [5:0] EMPTY_CARD = 6'd63;
    reg [2:0] state;
    reg [77:0] hand_p0, hand_p1, hand_p2, hand_p3;
    reg [1:0] pass_count;
    reg [24:0] alert_timer;

    integer i;
    assign p0_hand_flat = hand_p0;

    // 將玩家勾選的 sel_mask 打包成 val_cards_flat 與 val_count
    always @(*) begin
        val_cards_flat = {{EMPTY_CARD},{EMPTY_CARD},{EMPTY_CARD},{EMPTY_CARD},{EMPTY_CARD}};
        val_count = 3'd0;

        for (i = 0; i < 5; i++) begin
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
            illegal_alert <= 1'b0;
            alert_timer <= 25'd0;
            game_over <= 1'b0;
            winner <= 2'd0;
        end else begin
            // 單週期脈波預設拉低，因為shuffle_start 和 ai_start 只需要觸發 1 個 clock 的高電位
            shuffle_start <= 1'b0;
            ai_start <= 1'b0;

            // 非法操作的警示燈
            if (alert_timer != 25'd0) begin
                alert_timer <= alert_timer - 25'd1;
                if (alert_timer == 25'd1)
                    illegal_alert <= 1'b0;
            end

            // 按 KEY[0] 重新開局
            if (key_deal_pulse) begin
                shuffle_start <= 1'b1;
                game_over <= 1'b0;
                sel_mask <= 13'd0;
                state <= S_DEAL;        // 強制重新洗牌開局
            end else begin
                case (state)
                    S_IDLE: begin
                        shuffle_start <= 1'b1;
                        state <= S_DEAL;
                    end

                    S_DEAL: begin
                        
                    end

                    S_PLAYER_TURN: begin
                        
                    end

                    S_AI_START: begin
                        ai_start <= 1'b1;
                        state <= S_AI_WAIT;
                    end

                    S_AI_WAIT: begin

                    end

                    S_CHECK_NEXT: begin

                    end

                    S_GAME_OVER: begin

                    end

                    default: state <= S_IDLE;
                endcase
            end
        end
    end


endmodule
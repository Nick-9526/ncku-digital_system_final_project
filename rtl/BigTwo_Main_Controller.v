module BigTwo_Main_Controller (
    input  wire        clk,
    input  wire        rst_n,

    // --- 來自 BigTwo_Top (已去彈跳/同步) ---
    input  wire        key_deal_pulse,       // KEY[0]：重洗開新局
    input  wire        key_ok_pulse,         // KEY[1]：勾選 / 出牌 / PASS
    input  wire [3:0]  sw_cursor,            // SW[3:0]：游標 (0 ~ 12)
    input  wire        sw_play_mode,         // SW[8]：0=選牌, 1=出牌
    input  wire        sw_pass_mode,         // SW[9]：1=PASS

    // --- 對接洗牌模組 (譚嗣廷) ---
    output reg         shuffle_start,
    input  wire        shuffle_done,
    input  wire [77:0] deal_p0_flat,         // 13 張 x 6-bit
    input  wire [77:0] deal_p1_flat,
    input  wire [77:0] deal_p2_flat,
    input  wire [77:0] deal_p3_flat,
    input  wire [1:0]  first_player,         // 誰有梅花 3  (player 0 ~ 3)

    // --- 對接牌型驗證 (朱明軒) ---
    output reg  [29:0] val_cards_flat,       // 玩家勾選的 1 ~ 5 張牌
    output reg  [2:0]  val_count,              // 勾選張數 (0 ~ 5, 6=超過5張)
    input  wire        val_is_legal,         // 1 = 合法且壓得過桌面

    // --- 對接 AI 模組 (朱明軒) ---
    output reg         ai_start,
    output reg  [77:0] ai_hand_flat,         // 3 家 AI 共用的手牌輸入
    input  wire        ai_done,
    input  wire        ai_pass,
    input  wire [12:0] ai_play_mask,
    input  wire [29:0] ai_play_cards_flat,
    input  wire [2:0]  ai_play_cnt,

    // --- 輸出給 VGA / SevenSeg / LED ---
    output wire [77:0] p0_hand_flat,
    output reg  [12:0] sel_mask,
    output reg  [29:0] table_cards_flat,
    output reg  [2:0]  table_cnt,
    output reg  [1:0]  current_player,
    output reg  [3:0]  p0_cnt,
    output reg  [3:0]  p1_cnt,
    output reg  [3:0]  p2_cnt,
    output reg  [3:0]  p3_cnt,
    output reg         free_lead,
    output reg         illegal_alert,
    output reg         game_over,
    output reg  [1:0]  winner
);

endmodule
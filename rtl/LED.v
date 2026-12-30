module LED (
    input  wire [1:0] current_player, // 0=玩家, 1=AI1, 2=AI2, 3=AI3
    input  wire sw_play_mode,         // SW[8]
    input  wire sw_pass_mode,         // SW[9]
    input  wire free_lead,            // 1=桌面清空可自由出牌
    input  wire illegal_alert,        // 1=非法操作警示
    input  wire game_over,            // 1=遊戲結束
    input  wire [1:0] winner,         // 勝者編號 (0..3)
    output reg  [9:0] ledr            // 接到 DE10-Lite 的 LEDR[9:0]
);

    always @(*) begin
        // 1. 先給預設值，避免組合邏輯產生 Latch
        ledr = 10'd0;

        // 2. TODO: 用 case(current_player) 設定 ledr[3:0] 的 One-hot
        //    例如 2'd0 -> 4'b0001, 2'd1 -> 4'b0010 ...
        //    (思考：如果 game_over == 1 時，ledr[3:0] 要亮還是全滅？)
        
        if (!game_over) begin
            case (current_player)
                2'd0:    ledr[3:0] = 4'b0001;
                2'd1:    ledr[3:0] = 4'b0010;
                2'd2:    ledr[3:0] = 4'b0100;
                2'd3:    ledr[3:0] = 4'b1000;
                default: ledr[3:0] = 4'b0000;
            endcase
        end
        // 3. TODO: 設定 ledr[4] (出牌或 PASS 模式任一開啟就亮)
        ledr[4] = sw_play_mode | sw_pass_mode;

        // 4. 設定 ledr[5] (free_lead) 與 ledr[6] (illegal_alert)
        ledr[5] = free_lead;
        ledr[6] = illegal_alert;

        // 5. 設定 ledr[8:7] (遊戲結束時顯示 winner，否則 2'b00) 與 ledr[9] (game_over)
        if (game_over)
            ledr[8:7] = winner;
        else
            ledr[8:7] = 2'b00;
        ledr[9] = game_over;
    end
endmodule
module BigTwo_AI_Solver (
    input wire clk,
    input wire rst_n,
	 //外部輸入
    input wire ai_start,
    input wire [77:0] ai_hand_flat,
    input wire [29:0] table_cards_flat,
    input wire [2:0] table_cnt,
    input wire free_lead,//1為free
    // 輸出
    output reg ai_done,
    output reg ai_pass,
    output reg [12:0] ai_play_mask, // 選取
    output reg [29:0] ai_play_cards_flat,
    output reg [2:0] ai_play_cnt
);
    localparam [5:0] EMPTY = 6'd63;
    localparam signed [15:0] NEG_INF = -16'sd32768;
    localparam [1:0] S_IDLE = 2'd0,
                     S_SCAN = 2'd1,
                     S_DONE = 2'd2;
    reg [1:0] state;
    reg [5:0] hand [0:12];
    reg [29:0] table_flat_r;
    reg [2:0] table_cnt_r;
    reg free_lead_r;
    // 出牌模式
    reg [1:0] cand_mode;
    reg [3:0] idx_a;
    reg [3:0] idx_b;
	 // 權重分配結果
    reg signed [15:0] best_score;
    reg [12:0] best_mask;
    reg [29:0] best_cards_flat;
    reg [2:0] best_cnt;
    reg found_legal;
    reg [29:0] cand_cards_flat;
    reg [2:0] cand_cnt;
    reg [12:0] cand_mask;
    wire cand_legal;
    Hand_Type_Validator u_validator (
        .val_cards_flat (cand_cards_flat),
        .val_cnt (cand_cnt),
        .table_cards_flat (table_flat_r),
        .table_cnt (table_cnt_r),
        .free_lead (free_lead_r),
        .val_is_legal (cand_legal)
    );
    integer k;
    reg [5:0] c0, c1, c2, c3, c4;
    always @(*) begin
        cand_cards_flat = {5{EMPTY}};
        cand_cnt = 3'd0;
        cand_mask = 13'd0;
        c0 = EMPTY; c1 = EMPTY; c2 = EMPTY; c3 = EMPTY; c4 = EMPTY;
        if (cand_mode == 2'd0) begin
            if (idx_a <= 4'd8) begin
                c0 = hand[idx_a + 0];
                c1 = hand[idx_a + 1];
                c2 = hand[idx_a + 2];
                c3 = hand[idx_a + 3];
                c4 = hand[idx_a + 4];
                if (c0 != EMPTY && c1 != EMPTY && c2 != EMPTY && c3 != EMPTY && c4 != EMPTY) begin
                    cand_cards_flat = {c4, c3, c2, c1, c0};
                    cand_cnt = 3'd5;
                    cand_mask = (13'b11111 << idx_a);
                end
            end
        end else if (cand_mode == 2'd1) begin
            if (idx_a < 4'd13 && idx_b < 4'd13 && idx_a < idx_b) begin
                c0 = hand[idx_a];
                c1 = hand[idx_b];
                if (c0 != EMPTY && c1 != EMPTY) begin
                    cand_cards_flat = {EMPTY, EMPTY, EMPTY, c1, c0};
                    cand_cnt = 3'd2;
                    cand_mask = (13'b1 << idx_a) | (13'b1 << idx_b);
                end
            end
        end else begin
            if (idx_a < 4'd13) begin
                c0 = hand[idx_a];
                if (c0 != EMPTY) begin
                    cand_cards_flat = {EMPTY, EMPTY, EMPTY, EMPTY, c0};
                    cand_cnt = 3'd1;
                    cand_mask = (13'b1 << idx_a);
                end
            end
        end
    end
    reg signed [15:0] cand_score;
    reg has_two_penalty;
    reg break_pair_pen;
    always @(*) begin
        cand_score = 16'sd0;
        has_two_penalty = 1'b0;
        break_pair_pen = 1'b0;
        case (cand_cnt)
            3'd5: cand_score = cand_score + 16'sd120;
            3'd2: cand_score = cand_score + 16'sd45;
            3'd1: cand_score = cand_score + 16'sd20;
            default: cand_score = cand_score - 16'sd500;
        endcase
        if (c0 != EMPTY) begin
            cand_score = cand_score + (16'sd15 - {12'd0, c0[3:0]}) * 16'sd4;
            if (c0[3:0] == 4'd12) has_two_penalty = 1'b1;
        end
        if (cand_cnt >= 3'd2 && c1 != EMPTY) begin
            cand_score = cand_score + (16'sd15 - {12'd0, c1[3:0]}) * 16'sd4;
            if (c1[3:0] == 4'd12) has_two_penalty = 1'b1;
        end
        if (cand_cnt == 3'd5) begin
            cand_score = cand_score + (16'sd15 - {12'd0, c4[3:0]}) * 16'sd2;
        end

        if (has_two_penalty && cand_cnt != 3'd5) begin
            cand_score = cand_score - 16'sd55;
        end

        if (cand_cnt == 3'd1 && idx_a < 4'd13) begin
            if ((idx_a > 4'd0 && hand[idx_a - 1] != EMPTY && hand[idx_a - 1][3:0] == c0[3:0]) ||
                (idx_a < 4'd12 && hand[idx_a + 1] != EMPTY && hand[idx_a + 1][3:0] == c0[3:0])) begin
                break_pair_pen = 1'b1;
            end
        end
        if (break_pair_pen) begin
            cand_score = cand_score - 16'sd25;
        end
    end
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
            ai_done <= 1'b0;
            ai_pass <= 1'b0;
            ai_play_mask <= 13'd0;
            ai_play_cards_flat <= {5{EMPTY}};
            ai_play_cnt <= 3'd0;
            best_score <= NEG_INF;
            best_mask <= 13'd0;
            best_cards_flat <= {5{EMPTY}};
            best_cnt <= 3'd0;
            found_legal <= 1'b0;
            cand_mode <= 2'd0;
            idx_a <= 4'd0;
            idx_b <= 4'd1;
            table_flat_r <= {5{EMPTY}};
            table_cnt_r <= 3'd0;
            free_lead_r <= 1'b0;
            for (k = 0; k < 13; k = k + 1)
                hand[k] <= EMPTY;
        end else begin
            ai_done <= 1'b0;
            case (state)
                S_IDLE: begin
                    if (ai_start) begin
                        for (k = 0; k < 13; k = k + 1)
                            hand[k] <= ai_hand_flat[k*6 +: 6];
                        table_flat_r <= table_cards_flat;
                        table_cnt_r <= table_cnt;
                        free_lead_r <= free_lead;
                        best_score <= NEG_INF;
                        best_mask <= 13'd0;
                        best_cards_flat <= {5{EMPTY}};
                        best_cnt <= 3'd0;
                        found_legal <= 1'b0;
                        cand_mode <= 2'd0;
                        idx_a <= 4'd0;
                        idx_b <= 4'd1;
                        state <= S_SCAN;
                    end
                end
                S_SCAN: begin
                    if (cand_cnt != 3'd0 && cand_legal) begin
                        if (!found_legal || cand_score > best_score) begin
                            found_legal <= 1'b1;
                            best_score <= cand_score;
                            best_mask <= cand_mask;
                            best_cards_flat <= cand_cards_flat;
                            best_cnt <= cand_cnt;
                        end
                    end
                    if (cand_mode == 2'd0) begin
                        if (idx_a < 4'd8) begin
                            idx_a <= idx_a + 4'd1;
                        end else begin
                            cand_mode <= 2'd1;
                            idx_a <= 4'd0;
                            idx_b <= 4'd1;
                        end
                    end else if (cand_mode == 2'd1) begin
                        if (idx_b < 4'd12) begin
                            idx_b <= idx_b + 4'd1;
                        end else if (idx_a < 4'd11) begin
                            idx_a <= idx_a + 4'd1;
                            idx_b <= idx_a + 4'd2;
                        end else begin
                            cand_mode <= 2'd2;
                            idx_a <= 4'd0;
                        end
                    end else begin
                        if (idx_a < 4'd12) begin
                            idx_a <= idx_a + 4'd1;
                        end else begin
                            state <= S_DONE;
                        end
                    end
                end
                S_DONE: begin
                    ai_done <= 1'b1;
                    if (found_legal) begin
                        ai_pass <= 1'b0;
                        ai_play_mask <= best_mask;
                        ai_play_cards_flat <= best_cards_flat;
                        ai_play_cnt <= best_cnt;
                    end else begin
                        ai_pass <= 1'b1;
                        ai_play_mask <= 13'd0;
                        ai_play_cards_flat <= {5{EMPTY}};
                        ai_play_cnt <= 3'd0;
                    end
                    state <= S_IDLE;
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
// 除錯中,目前只有在引用時有誤
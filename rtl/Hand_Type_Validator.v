module Hand_Type_Validator (
    input wire [29:0] val_cards_flat,
    input wire [2:0] val_cnt,
    input wire [29:0] table_cards_flat,
    input wire [2:0] table_cnt,
    input wire free_lead,
    output reg val_is_legal
);
    localparam [5:0] EMPTY = 6'd63;
    wire [5:0] v [0:4];
    wire [5:0] t [0:4];
    assign v[0] = val_cards_flat[5:0];
    assign v[1] = val_cards_flat[11:6];
    assign v[2] = val_cards_flat[17:12];
    assign v[3] = val_cards_flat[23:18];
    assign v[4] = val_cards_flat[29:24];
    assign t[0] = table_cards_flat[5:0];
    assign t[1] = table_cards_flat[11:6];
    assign t[2] = table_cards_flat[17:12];
    assign t[3] = table_cards_flat[23:18];
    assign t[4] = table_cards_flat[29:24];
    wire [3:0] vr0 = v[0][3:0], vr1 = v[1][3:0], vr2 = v[2][3:0], vr3 = v[3][3:0], vr4 = v[4][3:0];
    wire [1:0] vs0 = v[0][5:4], vs1 = v[1][5:4], vs2 = v[2][5:4], vs3 = v[3][5:4], vs4 = v[4][5:4];
    wire [3:0] tr0 = t[0][3:0], tr1 = t[1][3:0], tr2 = t[2][3:0], tr3 = t[3][3:0], tr4 = t[4][3:0];
    wire [1:0] ts0 = t[0][5:4], ts1 = t[1][5:4], ts2 = t[2][5:4], ts3 = t[3][5:4], ts4 = t[4][5:4];
    // 1.數空格
    reg slots_valid;
    reg no_dup_val;
    integer i, j;
    always @(*) begin
        slots_valid = 1'b1;
        if (val_cnt == 3'd0 || val_cnt > 3'd5)
            slots_valid = 1'b0;
        for (i = 0; i < 5; i = i + 1) begin
            if (i < val_cnt) begin
                if (v[i] == EMPTY || v[i] > 6'd51)
                    slots_valid = 1'b0;
            end else begin
                if (v[i] != EMPTY)
                    slots_valid = 1'b0;
            end
        end

        no_dup_val = 1'b1;
        for (i = 0; i < 5; i = i + 1) begin
            for (j = i + 1; j < 5; j = j + 1) begin
                if (v[i] != EMPTY && v[j] != EMPTY && v[i] == v[j])
                    no_dup_val = 1'b0;
            end
        end
    end
    // 2. 牌型分類(val)
    // 0 = invalid,1 = 順子,2 = 葫蘆,3 = 鐵支,4 = 同花順
    wire v_same_suit_5 = (vs0 == vs1) && (vs1 == vs2) && (vs2 == vs3) && (vs3 == vs4);
    // 順子
    wire v_no_two_5 = (vr0 != 4'd12) && (vr1 != 4'd12) && (vr2 != 4'd12) && (vr3 != 4'd12) && (vr4 != 4'd12);
    wire v_is_seq_5 = v_no_two_5 &&
                         (vr1 == vr0 + 4'd1) &&
                         (vr2 == vr1 + 4'd1) &&
                         (vr3 == vr2 + 4'd1) &&
                         (vr4 == vr3 + 4'd1);
    // 葫蘆
    wire v_fh_low = (vr0 == vr1) && (vr1 == vr2) && (vr3 == vr4) && (vr2 != vr3);
    wire v_fh_high = (vr0 == vr1) && (vr2 == vr3) && (vr3 == vr4) && (vr1 != vr2);
    wire v_is_fh = v_fh_low || v_fh_high;
    wire [3:0] v_fh_trip_rank = v_fh_high ? vr2 : vr0;
    // 鐵支
    wire v_fk_low = (vr0 == vr1) && (vr1 == vr2) && (vr2 == vr3) && (vr3 != vr4);
    wire v_fk_high = (vr1 == vr2) && (vr2 == vr3) && (vr3 == vr4) && (vr0 != vr1);
    wire v_is_fk = v_fk_low || v_fk_high;
    wire [3:0] v_fk_quad_rank = v_fk_high ? vr1 : vr0;
    reg [2:0] v_type5;
    reg [5:0] v_key5;
    always @(*) begin
        v_type5 = 3'd0;
        v_key5 = 6'd0;
        if (val_cnt == 3'd5 && slots_valid && no_dup_val) begin
            if (v_is_seq_5 && v_same_suit_5) begin
                v_type5 = 3'd4;
                v_key5 = v[4];
            end else if (v_is_fk) begin
                v_type5 = 3'd3;
                v_key5 = {2'b00, v_fk_quad_rank};
            end else if (v_is_fh) begin
                v_type5 = 3'd2;
                v_key5 = {2'b00, v_fh_trip_rank};
            end else if (v_is_seq_5) begin
                v_type5 = 3'd1;
                v_key5 = v[4];
            end
        end
    end
    // 3.手牌
    wire t_same_suit_5 = (ts0 == ts1) && (ts1 == ts2) && (ts2 == ts3) && (ts3 == ts4);
    wire t_no_two_5 = (tr0 != 4'd12) && (tr1 != 4'd12) && (tr2 != 4'd12) && (tr3 != 4'd12) && (tr4 != 4'd12);
    wire t_is_seq_5 = t_no_two_5 &&
                         (tr1 == tr0 + 4'd1) &&
                         (tr2 == tr1 + 4'd1) &&
                         (tr3 == tr2 + 4'd1) &&
                         (tr4 == tr3 + 4'd1);
    wire t_fh_low = (tr0 == tr1) && (tr1 == tr2) && (tr3 == tr4) && (tr2 != tr3);
    wire t_fh_high = (tr0 == tr1) && (tr2 == tr3) && (tr3 == tr4) && (tr1 != tr2);
    wire t_is_fh = t_fh_low || t_fh_high;
    wire [3:0] t_fh_trip_rank = t_fh_high ? tr2 : tr0;
    wire t_fk_low = (tr0 == tr1) && (tr1 == tr2) && (tr2 == tr3) && (tr3 != tr4);
    wire t_fk_high = (tr1 == tr2) && (tr2 == tr3) && (tr3 == tr4) && (tr0 != tr1);
    wire t_is_fk = t_fk_low || t_fk_high;
    wire [3:0] t_fk_quad_rank = t_fk_high ? tr1 : tr0;
    reg [2:0] t_type5;
    reg [5:0] t_key5;
    always @(*) begin
        t_type5 = 3'd0;
        t_key5 = 6'd0;
        if (table_cnt == 3'd5) begin
            if (t_is_seq_5 && t_same_suit_5) begin
                t_type5 = 3'd4;
                t_key5 = t[4];
            end else if (t_is_fk) begin
                t_type5 = 3'd3;
                t_key5 = {2'b00, t_fk_quad_rank};
            end else if (t_is_fh) begin
                t_type5 = 3'd2;
                t_key5 = {2'b00, t_fh_trip_rank};
            end else if (t_is_seq_5) begin
                t_type5 = 3'd1;
                t_key5 = t[4];
            end
        end
    end
    // 4. 單 對
    wire v_single_ok = (val_cnt == 3'd1) && slots_valid && no_dup_val;
    wire v_pair_ok = (val_cnt == 3'd2) && slots_valid && no_dup_val && (vr0 == vr1);
    wire v_five_ok = (val_cnt == 3'd5) && (v_type5 != 3'd0);

    wire v_any_valid = v_single_ok || v_pair_ok || v_five_ok;
    // 5.比點
    reg beats_table;
    always @(*) begin
        beats_table = 1'b0;
        if (free_lead || table_cnt == 3'd0) begin
            beats_table = v_any_valid;
        end else begin
            case (table_cnt)
                3'd1: begin
                    if (v_single_ok && (v[0] > t[0]))
                        beats_table = 1'b1;
                end
                3'd2: begin
                    if (v_pair_ok && (v[1] > t[1]))
                        beats_table = 1'b1;
                end
                3'd5: begin
                    if (v_five_ok && (t_type5 != 3'd0)) begin
                        if (v_type5 > t_type5)
                            beats_table = 1'b1;
                        else if (v_type5 == t_type5 && v_key5 > t_key5)
                            beats_table = 1'b1;
                    end
                end
                default: beats_table = 1'b0;
            endcase
        end
    end
    always @(*) begin
        val_is_legal = v_any_valid && beats_table;
    end
endmodule

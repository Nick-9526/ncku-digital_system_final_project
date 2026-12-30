module BigTwo_Top #(
    parameter [19:0] DEBOUNCE_MAX    = 20'd1_000_000, // 20 ms
    parameter [31:0] AI_DELAY_CYCLES = 32'd40_000_000 // 0.8 s
)(
    input  wire MAX10_CLK1_50,
    input  wire [1:0] KEY,
    input  wire [9:0] SW,
    output wire [9:0] LEDR,
    output wire [6:0] HEX0,
    output wire [6:0] HEX1,
    output wire [6:0] HEX2,
    output wire [6:0] HEX3,
    output wire [6:0] HEX4,
    output wire [6:0] HEX5,
    output wire [3:0] VGA_R,
    output wire [3:0] VGA_G,
    output wire [3:0] VGA_B,
    output wire VGA_HS,
    output wire VGA_VS
);
    // Power-on reset (holds rst_n low for 15 clock cycles after FPGA config)
    reg [3:0] por_count = 4'd0;
    wire rst_n = (por_count == 4'd15);

    always @(posedge MAX10_CLK1_50) begin
        if(por_count < 4'd15)
            por_count <= por_count + 4'd1;
    end

    wire clk_25m;
    VGA_Clock_Divider u_clk_div (
        .clk_50m (MAX10_CLK1_50),
        .rst_n   (rst_n),
        .clk_25m (clk_25m)
    );

    // Debounce KEY[1:0] & synchronize SW[9:0]
    wire [1:0] key_pulse;
    wire [9:0] sw_sync;
    Key_Debounce #(
        .DEBOUNCE_MAX (DEBOUNCE_MAX)
    ) u_debounce (
        .clk       (MAX10_CLK1_50),
        .rst_n     (rst_n),
        .key_in    (KEY),
        .sw_in     (SW),
        .key_pulse (key_pulse),
        .sw_sync   (sw_sync)
    );

    // 16-bit LFSR random number generator
    wire [15:0] rand_val;
    LFSR_Random_Generator u_lfsr (
        .clk      (MAX10_CLK1_50),
        .rst_n    (rst_n),
        .rand_out (rand_val)
    );

    // Main 4-player Big Two game controller
    wire [1:0] current_player;
    wire [1:0] last_player;
    wire [1:0] winner;
    wire game_over;
    wire illegal_flag;
    wire is_first_turn;
    wire [1:0] pass_count;
    wire [12:0] sel_mask;
    wire [13*6-1:0] p0_hand_flat;
    wire [3:0] p0_count, p1_count, p2_count, p3_count;
    wire [5*6-1:0] table_cards_flat;
    wire [2:0] table_count;
    wire [2:0] table_type;

    BigTwo_Main_Controller #(
        .AI_DELAY_CYCLES (AI_DELAY_CYCLES)
    ) u_main_ctrl (
        .clk (MAX10_CLK1_50),
        .rst_n (rst_n),
        .new_game_pulse (key_pulse[0]),
        .confirm_pulse (key_pulse[1]),
        .sw (sw_sync),
        .rand_in (rand_val),
        .current_player (current_player),
        .last_player (last_player),
        .winner (winner),
        .game_over (game_over),
        .illegal_flag (illegal_flag),
        .is_first_turn (is_first_turn),
        .pass_count (pass_count),
        .sel_mask (sel_mask),
        .p0_hand_flat (p0_hand_flat),
        .p0_count (p0_count),
        .p1_count (p1_count),
        .p2_count (p2_count),
        .p3_count (p3_count),
        .table_cards_flat (table_cards_flat),
        .table_count (table_count),
        .table_type (table_type)
    );

    SevenSeg_Display_Driver u_sevenseg (
        .current_player (current_player),
        .game_over (game_over),
        .cursor (sw_sync[3:0]),
        .p0_count (p0_count),
        .p1_count (p1_count),
        .p2_count (p2_count),
        .p3_count (p3_count),
        .hex5 (HEX5),
        .hex4 (HEX4),
        .hex3 (HEX3),
        .hex2 (HEX2),
        .hex1 (HEX1),
        .hex0 (HEX0)
    );

    // LED Status Controller
    LED_Status_Controller u_led (
        .current_player (current_player),
        .winner (winner),
        .game_over (game_over),
        .illegal_flag (illegal_flag),
        .free_lead (table_type == 3'd0),
        .mode_action (sw_sync[8] | sw_sync[9]),
        .ledr (LEDR)
    );

    // VGA Timing Generator
    wire [9:0] pixel_x, pixel_y;
    wire       video_on;
    VGA_Timing_Generator u_vga_timing (
        .clk_25m (clk_25m),
        .rst_n (rst_n),
        .vga_hs (VGA_HS),
        .vga_vs (VGA_VS),
        .pixel_x (pixel_x),
        .pixel_y (pixel_y),
        .video_on (video_on)
    );

    // VGA Big Two Table Renderer
    VGA_BigTwo_Renderer u_vga_renderer (
        .clk_25m (clk_25m),
        .rst_n (rst_n),
        .video_on (video_on),
        .pixel_x (pixel_x),
        .pixel_y (pixel_y),
        .p0_hand_flat (p0_hand_flat),
        .sel_mask (sel_mask),
        .cursor (sw_sync[3:0]),
        .table_cards_flat (table_cards_flat),
        .table_count (table_count),
        .current_player (current_player),
        .p1_count (p1_count),
        .p2_count (p2_count),
        .p3_count (p3_count),
        .game_over (game_over),
        .winner (winner),
        .vga_r (VGA_R),
        .vga_g (VGA_G),
        .vga_b (VGA_B)
    );
endmodule

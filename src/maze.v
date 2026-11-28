`default_nettype none

module tt_um_vulkos_player (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

    // ========================================================================
    // 1. SETTINGS
    // ========================================================================

    localparam [5:0] TROPHY_COLOUR     = 6'b111100;   // yellow
    localparam [5:0] PLAYER_COLOUR     = 6'b001111;   // cyan
    localparam [5:0] WALL_COLOUR       = 6'b111111;   // white
    localparam [5:0] GRID_COLOUR       = 6'b000101;   // faint lines behind the game
    localparam [5:0] BACKGROUND_COLOUR = 6'b000001;   // deep blue
    localparam [5:0] SCORE_COLOUR      = 6'b001100;   // green

    localparam [9:0] TROPHY_SIZE = 10'd12;
    localparam [9:0] PLAYER_SIZE = 10'd5;

    localparam [9:0] PLAYER_STEP = 10'd6;
    localparam [7:0] TURN_STEP   = 8'd4;

    localparam [9:0] SCREEN_W    = 10'd640;
    localparam [9:0] SCREEN_H    = 10'd480;

    // ========================================================================
    // 2. WIRING
    // ========================================================================

    wire       hsync;
    wire       vsync;
    wire       video_active;
    wire [9:0] pix_x;
    wire [9:0] pix_y;

    hvsync_generator hvsync_gen (
        .clk(clk),
        .reset(~rst_n),
        .hsync(hsync),
        .vsync(vsync),
        .display_on(video_active),
        .hpos(pix_x),
        .vpos(pix_y)
    );

    wire move_left  = ui_in[0] & ~ui_in[1];
    wire move_right = ui_in[1] & ~ui_in[0];
    wire move_up    = ui_in[2] & ~ui_in[3];
    wire move_down  = ui_in[3] & ~ui_in[2];

    reg  vsync_q;
    wire new_frame = vsync_q & ~vsync;

    // ========================================================================
    // 3. THE GAME (RUN 1: UNOPTIMIZED COLLISION + UNOPTIMIZED TRIG/MULTIPLIERS)
    // ========================================================================

    reg [9:0] trophy_x;
    reg [9:0] trophy_y;

    reg [9:0] player_x;
    reg [9:0] player_y;
    reg [7:0] player_angle;
    reg [5:0] score;

    localparam [9:0] PLAYER_MAX_X   = SCREEN_W - PLAYER_SIZE;
    localparam [9:0] PLAYER_MAX_Y   = SCREEN_H - PLAYER_SIZE;
    localparam [9:0] PLAYER_START_X = (SCREEN_W - PLAYER_SIZE) >> 1;
    localparam [9:0] PLAYER_START_Y = (SCREEN_H - PLAYER_SIZE) >> 2;
    localparam [9:0] TROPHY_START_X = (SCREEN_W - TROPHY_SIZE) >> 1;
    localparam [9:0] TROPHY_START_Y = (SCREEN_H - TROPHY_SIZE) >> 1;
    localparam [9:0] PLAYER_HALF    = PLAYER_SIZE >> 1;

    // ---- Maze ROM (20 columns x 15 rows of 32x32 pixel tiles)
    function is_wall_tile;
        input       maze_id;
        input [4:0] tx;
        input [3:0] ty;
        reg  [19:0] row_bits;
        begin
            if (maze_id == 1'b0) begin
                case (ty)
                    4'd0:    row_bits = 20'b11111111111111111111;
                    4'd1:    row_bits = 20'b10000000000000000001;
                    4'd2:    row_bits = 20'b10000000000000000001;
                    4'd3:    row_bits = 20'b10000000000000000001;
                    4'd4:    row_bits = 20'b10000000000000000001;
                    4'd5:    row_bits = 20'b10000000000000000001;
                    4'd6:    row_bits = 20'b10000000000000000001;
                    4'd7:    row_bits = 20'b10000000000000000001;
                    4'd8:    row_bits = 20'b10000000000000000001;
                    4'd9:    row_bits = 20'b10000000000000000001;
                    4'd10:   row_bits = 20'b10000000000000000001;
                    4'd11:   row_bits = 20'b10000000000000000001;
                    4'd12:   row_bits = 20'b10000000000000000001;
                    4'd13:   row_bits = 20'b10000000000000000001;
                    4'd14:   row_bits = 20'b11111111111111111111;
                    default: row_bits = 20'b11111111111111111111;
                endcase
            end else begin
                case (ty)
                    4'd0:    row_bits = 20'b11111111111111111111;
                    4'd1:    row_bits = 20'b10000000000000000001;
                    4'd2:    row_bits = 20'b10000000000000000001;
                    4'd3:    row_bits = 20'b10000000000000000001;
                    4'd4:    row_bits = 20'b10000000000000000001;
                    4'd5:    row_bits = 20'b10000000000000000001;
                    4'd6:    row_bits = 20'b10000000000000000001;
                    4'd7:    row_bits = 20'b10000000000000000001;
                    4'd8:    row_bits = 20'b10000000000000000001;
                    4'd9:    row_bits = 20'b10000000000000000001;
                    4'd10:   row_bits = 20'b10000000000000000001;
                    4'd11:   row_bits = 20'b10000000000000000001;
                    4'd12:   row_bits = 20'b10000000000000000001;
                    4'd13:   row_bits = 20'b10000000000000000001;
                    4'd14:   row_bits = 20'b11111111111111111111;
                    default: row_bits = 20'b11111111111111111111;
                endcase
            end
            is_wall_tile = (tx < 5'd20) ? row_bits[5'd19 - tx] : 1'b1;
        end
    endfunction

    // UNOPTIMIZED COLLISION: 4-corner bounding-box check
    function box_hits_wall;
        input       maze_id;
        input [9:0] px;
        input [9:0] py;
        reg   [9:0] px_right;
        reg   [9:0] py_bottom;
        begin
            px_right  = px + PLAYER_SIZE - 10'd1;
            py_bottom = py + PLAYER_SIZE - 10'd1;
            box_hits_wall = is_wall_tile(maze_id, px[9:5],       py[8:5])        ||
                            is_wall_tile(maze_id, px_right[9:5], py[8:5])        ||
                            is_wall_tile(maze_id, px[9:5],       py_bottom[8:5]) ||
                            is_wall_tile(maze_id, px_right[9:5], py_bottom[8:5]);
        end
    endfunction

    wire current_maze = score[0];

    // UNOPTIMIZED TRIG: 65-entry 8-bit quarter-wave sine table
    function signed [7:0] sin_quarter;
        input [6:0] i;
        begin
            case (i)
                7'd0  : sin_quarter =  8'sd0;     7'd1  : sin_quarter =  8'sd3;
                7'd2  : sin_quarter =  8'sd6;     7'd3  : sin_quarter =  8'sd9;
                7'd4  : sin_quarter =  8'sd12;    7'd5  : sin_quarter =  8'sd16;
                7'd6  : sin_quarter =  8'sd19;    7'd7  : sin_quarter =  8'sd22;
                7'd8  : sin_quarter =  8'sd25;    7'd9  : sin_quarter =  8'sd28;
                7'd10 : sin_quarter =  8'sd31;    7'd11 : sin_quarter =  8'sd34;
                7'd12 : sin_quarter =  8'sd37;    7'd13 : sin_quarter =  8'sd40;
                7'd14 : sin_quarter =  8'sd43;    7'd15 : sin_quarter =  8'sd46;
                7'd16 : sin_quarter =  8'sd49;    7'd17 : sin_quarter =  8'sd51;
                7'd18 : sin_quarter =  8'sd54;    7'd19 : sin_quarter =  8'sd57;
                7'd20 : sin_quarter =  8'sd60;    7'd21 : sin_quarter =  8'sd63;
                7'd22 : sin_quarter =  8'sd65;    7'd23 : sin_quarter =  8'sd68;
                7'd24 : sin_quarter =  8'sd71;    7'd25 : sin_quarter =  8'sd73;
                7'd26 : sin_quarter =  8'sd76;    7'd27 : sin_quarter =  8'sd78;
                7'd28 : sin_quarter =  8'sd81;    7'd29 : sin_quarter =  8'sd83;
                7'd30 : sin_quarter =  8'sd85;    7'd31 : sin_quarter =  8'sd88;
                7'd32 : sin_quarter =  8'sd90;    7'd33 : sin_quarter =  8'sd92;
                7'd34 : sin_quarter =  8'sd94;    7'd35 : sin_quarter =  8'sd96;
                7'd36 : sin_quarter =  8'sd98;    7'd37 : sin_quarter =  8'sd100;
                7'd38 : sin_quarter =  8'sd102;   7'd39 : sin_quarter =  8'sd104;
                7'd40 : sin_quarter =  8'sd106;   7'd41 : sin_quarter =  8'sd107;
                7'd42 : sin_quarter =  8'sd109;   7'd43 : sin_quarter =  8'sd111;
                7'd44 : sin_quarter =  8'sd112;   7'd45 : sin_quarter =  8'sd113;
                7'd46 : sin_quarter =  8'sd115;   7'd47 : sin_quarter =  8'sd116;
                7'd48 : sin_quarter =  8'sd117;   7'd49 : sin_quarter =  8'sd118;
                7'd50 : sin_quarter =  8'sd120;   7'd51 : sin_quarter =  8'sd121;
                7'd52 : sin_quarter =  8'sd122;   7'd53 : sin_quarter =  8'sd122;
                7'd54 : sin_quarter =  8'sd123;   7'd55 : sin_quarter =  8'sd124;
                7'd56 : sin_quarter =  8'sd125;   7'd57 : sin_quarter =  8'sd125;
                7'd58 : sin_quarter =  8'sd126;   7'd59 : sin_quarter =  8'sd126;
                7'd60 : sin_quarter =  8'sd126;   7'd61 : sin_quarter =  8'sd127;
                7'd62 : sin_quarter =  8'sd127;   7'd63 : sin_quarter =  8'sd127;
                7'd64 : sin_quarter =  8'sd127;
                default: sin_quarter = 8'sd0;
            endcase
        end
    endfunction

    function signed [7:0] sine8;
        input [7:0] a;
        reg   [6:0] idx;
        begin
            idx = {1'b0, a[5:0]};
            case (a[7:6])
                2'd0:    sine8 =  sin_quarter(idx);
                2'd1:    sine8 =  sin_quarter(7'd64 - idx);
                2'd2:    sine8 = -sin_quarter(idx);
                default: sine8 = -sin_quarter(7'd64 - idx);
            endcase
        end
    endfunction

    wire signed [7:0] facing_x = sine8(player_angle + 8'd64);
    wire signed [7:0] facing_y = sine8(player_angle);

    // UNOPTIMIZED ARITHMETIC: Two 18-bit signed hardware multipliers + rounding adders
    wire signed [17:0] drive_full_x = facing_x * $signed({1'b0, PLAYER_STEP});
    wire signed [17:0] drive_full_y = facing_y * $signed({1'b0, PLAYER_STEP});
    wire signed [17:0] drive_x_raw  = (drive_full_x + 18'sd64) >>> 7;
    wire signed [17:0] drive_y_raw  = (drive_full_y + 18'sd64) >>> 7;
    wire signed [15:0] drive_x      = $signed(drive_x_raw[15:0]);
    wire signed [15:0] drive_y      = $signed(drive_y_raw[15:0]);

    wire signed [15:0] pos_x  = $signed({6'b0, player_x});
    wire signed [15:0] pos_y  = $signed({6'b0, player_y});
    wire signed [15:0] next_x = pos_x + drive_x;
    wire signed [15:0] next_y = pos_y + drive_y;
    wire signed [15:0] back_x = pos_x - drive_x;
    wire signed [15:0] back_y = pos_y - drive_y;

    function [9:0] keep_on_screen_x;
        input signed [15:0] v;
        begin
            if (v < 16'sd0)                              keep_on_screen_x = 10'd0;
            else if (v > $signed({6'b0, PLAYER_MAX_X}))  keep_on_screen_x = PLAYER_MAX_X;
            else                                         keep_on_screen_x = v[9:0];
        end
    endfunction

    function [9:0] keep_on_screen_y;
        input signed [15:0] v;
        begin
            if (v < 16'sd0)                              keep_on_screen_y = 10'd0;
            else if (v > $signed({6'b0, PLAYER_MAX_Y}))  keep_on_screen_y = PLAYER_MAX_Y;
            else                                         keep_on_screen_y = v[9:0];
        end
    endfunction

    wire [9:0] cand_up_x   = keep_on_screen_x(next_x);
    wire [9:0] cand_up_y   = keep_on_screen_y(next_y);
    wire [9:0] cand_down_x = keep_on_screen_x(back_x);
    wire [9:0] cand_down_y = keep_on_screen_y(back_y);

    // UNOPTIMIZED COLLISION: 4 parallel box_hits_wall calls (16 ROM copies)
    wire hit_up_x   = box_hits_wall(current_maze, cand_up_x,   player_y);
    wire hit_up_y   = box_hits_wall(current_maze, player_x,    cand_up_y);
    wire hit_down_x = box_hits_wall(current_maze, cand_down_x, player_y);
    wire hit_down_y = box_hits_wall(current_maze, player_x,    cand_down_y);

    wire signed [7:0]  nose_dx    = facing_x >>> 4;
    wire signed [7:0]  nose_dy    = facing_y >>> 4;
    wire signed [15:0] nose_dx_16 = {{8{nose_dx[7]}}, nose_dx};
    wire signed [15:0] nose_dy_16 = {{8{nose_dy[7]}}, nose_dy};

    wire [9:0] nose_x = keep_on_screen_x($signed({6'b0, player_x}) + $signed({6'b0, PLAYER_HALF}) + nose_dx_16);
    wire [9:0] nose_y = keep_on_screen_y($signed({6'b0, player_y}) + $signed({6'b0, PLAYER_HALF}) + nose_dy_16);
    wire in_nose = (pix_x + 10'd2 >= nose_x) && (pix_x <= nose_x + 10'd2) &&
                   (pix_y + 10'd2 >= nose_y) && (pix_y <= nose_y + 10'd2);

    wire hit_trophy = (player_x + PLAYER_SIZE > trophy_x) && (player_x < trophy_x + TROPHY_SIZE) &&
                      (player_y + PLAYER_SIZE > trophy_y) && (player_y < trophy_y + TROPHY_SIZE);

    always @(posedge clk) begin
        vsync_q <= vsync;

        if (~rst_n) begin
            trophy_x     <= TROPHY_START_X;
            trophy_y     <= TROPHY_START_Y;
            player_x     <= PLAYER_START_X;
            player_y     <= PLAYER_START_Y;
            player_angle <= 8'd192;
            score        <= 6'd0;
        end else if (new_frame) begin
            if (move_left)  player_angle <= player_angle - TURN_STEP;
            if (move_right) player_angle <= player_angle + TURN_STEP;

            if (move_up) begin
                if (!hit_up_x) player_x <= cand_up_x;
                if (!hit_up_y) player_y <= cand_up_y;
            end
            if (move_down) begin
                if (!hit_down_x) player_x <= cand_down_x;
                if (!hit_down_y) player_y <= cand_down_y;
            end

            if (hit_trophy) begin
                score    <= score + 6'd1;
                player_x <= PLAYER_START_X;
                player_y <= PLAYER_START_Y;
            end
        end
    end

    // ========================================================================
    // 4. DRAWING
    // ========================================================================

    wire in_trophy = (pix_x >= trophy_x) && (pix_x < trophy_x + TROPHY_SIZE) &&
                     (pix_y >= trophy_y) && (pix_y < trophy_y + TROPHY_SIZE);
    wire in_player = (pix_x >= player_x) && (pix_x < player_x + PLAYER_SIZE) &&
                     (pix_y >= player_y) && (pix_y < player_y + PLAYER_SIZE);

    wire in_wall   = is_wall_tile(current_maze, pix_x[9:5], pix_y[8:5]);

    wire in_score  = (pix_y >= 10'd8) && (pix_y < 10'd16) &&
                     (pix_x >= 10'd8) && (pix_x < 10'd8 + {1'b0, score, 3'b000});

    wire in_grid   = (pix_x[4:0] == 5'd0) || (pix_y[4:0] == 5'd0);

    reg [5:0] colour;
    always @(*) begin
        if (~video_active)  colour = 6'b000000;
        else if (in_score)  colour = SCORE_COLOUR;
        else if (in_trophy) colour = TROPHY_COLOUR;
        else if (in_player) colour = PLAYER_COLOUR;
        else if (in_nose)   colour = WALL_COLOUR;
        else if (in_wall)   colour = WALL_COLOUR;
        else if (in_grid)   colour = GRID_COLOUR;
        else                colour = BACKGROUND_COLOUR;
    end

    wire [1:0] R = colour[5:4];
    wire [1:0] G = colour[3:2];
    wire [1:0] B = colour[1:0];

    assign uo_out  = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};
    assign uio_out = 8'h00;
    assign uio_oe  = 8'h00;

    wire _unused_ok = &{ena, uio_in, ui_in[7:4], drive_x_raw[17:16], drive_y_raw[17:16]};

endmodule

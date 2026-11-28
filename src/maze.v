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
    // 3. THE GAME (RUN 3: UNOPTIMIZED COLLISION + OPTIMIZED TRIG/MOVEMENT)
    // ========================================================================

    reg [9:0] trophy_x;
    reg [9:0] trophy_y;

    reg [9:0] player_x;
    reg [9:0] player_y;
    reg [7:0] player_angle;
    reg [5:0] score;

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

    // OPTIMIZED TRIG: 16-step pre-scaled sine table (zero multipliers)
    function signed [3:0] sin_step_quarter;
        input [4:0] i;
        begin
            case (i)
                5'd0:    sin_step_quarter = 4'sd0;
                5'd1:    sin_step_quarter = 4'sd1;
                5'd2:    sin_step_quarter = 4'sd1;
                5'd3:    sin_step_quarter = 4'sd2;
                5'd4:    sin_step_quarter = 4'sd2;
                5'd5:    sin_step_quarter = 4'sd3;
                5'd6:    sin_step_quarter = 4'sd3;
                5'd7:    sin_step_quarter = 4'sd4;
                5'd8:    sin_step_quarter = 4'sd4;
                5'd9:    sin_step_quarter = 4'sd5;
                5'd10:   sin_step_quarter = 4'sd5;
                5'd11:   sin_step_quarter = 4'sd5;
                5'd12:   sin_step_quarter = 4'sd6;
                5'd13:   sin_step_quarter = 4'sd6;
                5'd14:   sin_step_quarter = 4'sd6;
                5'd15:   sin_step_quarter = 4'sd6;
                5'd16:   sin_step_quarter = 4'sd6;
                default: sin_step_quarter = 4'sd0;
            endcase
        end
    endfunction

    function signed [3:0] sine_step;
        input [5:0] a;
        reg   [4:0] idx;
        begin
            idx = {1'b0, a[3:0]};
            case (a[5:4])
                2'd0:    sine_step =  sin_step_quarter(idx);
                2'd1:    sine_step =  sin_step_quarter(5'd16 - idx);
                2'd2:    sine_step = -sin_step_quarter(idx);
                default: sine_step = -sin_step_quarter(5'd16 - idx);
            endcase
        end
    endfunction

    wire [5:0] angle6 = player_angle[7:2];
    wire signed [3:0] step_x = sine_step(angle6 + 6'd16);
    wire signed [3:0] step_y = sine_step(angle6);

    wire [9:0] step_x_ext = {{6{step_x[3]}}, step_x};
    wire [9:0] step_y_ext = {{6{step_y[3]}}, step_y};

    wire [9:0] cand_up_x   = player_x + step_x_ext;
    wire [9:0] cand_up_y   = player_y + step_y_ext;
    wire [9:0] cand_down_x = player_x - step_x_ext;
    wire [9:0] cand_down_y = player_y - step_y_ext;

    // UNOPTIMIZED COLLISION: 4 parallel box_hits_wall calls (16 ROM copies)
    wire hit_up_x   = box_hits_wall(current_maze, cand_up_x,   player_y);
    wire hit_up_y   = box_hits_wall(current_maze, player_x,    cand_up_y);
    wire hit_down_x = box_hits_wall(current_maze, cand_down_x, player_y);
    wire hit_down_y = box_hits_wall(current_maze, player_x,    cand_down_y);

    wire [9:0] center_curr_x = player_x + PLAYER_HALF;
    wire [9:0] center_curr_y = player_y + PLAYER_HALF;
    wire [9:0] nose_x = center_curr_x + step_x_ext;
    wire [9:0] nose_y = center_curr_y + step_y_ext;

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

    wire _unused_ok = &{ena, uio_in, ui_in[7:4]};

endmodule

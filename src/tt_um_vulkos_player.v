/*
 * Maze game: get to the finish fast!
 *
 * 2D maze game - use WASD (S wont work in simulation) to move (tank controls).
 * A second player can play from a seperate chip via SPI on uio_in[3,4,5] and uio_out[4:0]
 */

`default_nettype none // disables automatic creation of wires for lose variables

// default module setup 
module tt_um_redcount3_vga_maze (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

    // --- Settings ---
    localparam [5:0] TROPHY_COLOUR     = 6'b111100;   // yellow
    localparam [5:0] PLAYER_COLOUR     = 6'b001111;   // cyan
    localparam [5:0] PLAYER2_COLOUR    = 6'b110011;   // magenta
    localparam [5:0] WALL_COLOUR       = 6'b111111;   // white
    localparam [5:0] GRID_COLOUR       = 6'b000101;   // faint lines behind the game
    localparam [5:0] BACKGROUND_COLOUR = 6'b000001;   // deep blue
    localparam [5:0] SCORE_COLOUR      = 6'b001100;   // green

    localparam [9:0] TROPHY_SIZE = 10'd12; // arbitrary
    // large player looks weird as we use centre for collisions so will clip.
    localparam [9:0] PLAYER_SIZE = 10'd5; 

    // per frame turn step - 256 (11111111) is a full turn
    localparam [7:0] TURN_STEP   = 8'd4;

    // used for placing player (hangover from pong method)
    localparam [9:0] SCREEN_W    = 10'd640;
    localparam [9:0] SCREEN_H    = 10'd480;

    // --- Wiring ---

    // VGA wires - taken from pong
    wire       hsync;
    wire       vsync;
    wire       video_active;
    wire [9:0] pix_x;
    wire [9:0] pix_y;

    // initialising instance of VGA module
    hvsync_generator hvsync_gen (
        .clk(clk),
        .reset(~rst_n),
        .hsync(hsync),
        .vsync(vsync), // current vsync value
        .display_on(video_active),
        .hpos(pix_x),
        .vpos(pix_y)
    );

    // movement wiring
    wire move_left  = ui_in[0] & ~ui_in[1];
    wire move_right = ui_in[1] & ~ui_in[0];
    // renamed from up and down to better reflect tank controls
    wire move_forward    = ui_in[2] & ~ui_in[3]; 
    wire move_backwards  = ui_in[3] & ~ui_in[2]; // can cut reversing if needed

    reg  vsync_q; // pervious vsync value
    wire new_frame = vsync_q & ~vsync; // falling edge detector 
    // becomes 1 for 1 clock cycle when a new frame is counted
    // happens 1/420,000 clock cycles at start of VGA vertical blanking

    // --- The Game Logic ---

    // coordinate registers
    reg [9:0] trophy_x;
    reg [9:0] trophy_y;

    reg [9:0] player_x; // need 10 bits to store 640 (screen width)
    reg [9:0] player_y;

    // 256 possible angles
    reg [7:0] player_angle; // 256 possible angles
    // NOTE: top 2 bits give us the quadrant 
    // the lower 6 bits [5:0] are used for sine wave indexing
    // UPDATE: sine wave now only 16 bits so only [5:2] used.
    // keeping lower bits to allow rotation tuning and stopping player turning too fast
    // TODO - if player speed stays at 4 then bottom bits are unused and can be cut - likely optimised out anyway

    reg [5:0] score; // Simple counter for mazes completed

    // start positions as params - TODO swap for hardcoded values
    localparam [9:0] PLAYER_START_X = (SCREEN_W - PLAYER_SIZE) >> 1;
    localparam [9:0] PLAYER_START_Y = (SCREEN_H - PLAYER_SIZE) >> 2;
    localparam [9:0] TROPHY_START_X = (SCREEN_W - TROPHY_SIZE) >> 1;
    localparam [9:0] TROPHY_START_Y = (SCREEN_H - TROPHY_SIZE) >> 1;
    localparam [9:0] PLAYER_HALF    = PLAYER_SIZE >> 1; //used to find player centre

    // Hardcoded Mazes
    function is_wall_tile;
        input       maze_id;
        input [4:0] tx; // 0 to 19
        input [3:0] ty; // 0 to 14
        reg  [19:0] row_bits;
        begin
            if (maze_id == 1'b0) begin
                case (ty)
                    4'd0:    row_bits = 20'b11111111111111111111;
                    4'd1:    row_bits = 20'b10000000000000000001;
                    4'd2:    row_bits = 20'b10111111111111111101;
                    4'd3:    row_bits = 20'b10000000001000000101;
                    4'd4:    row_bits = 20'b10011111111101010101;
                    4'd5:    row_bits = 20'b10100000000101010101;
                    4'd6:    row_bits = 20'b10010000000101010001;
                    4'd7:    row_bits = 20'b10001000000101010001;
                    4'd8:    row_bits = 20'b10000100000010110001;
                    4'd9:    row_bits = 20'b11111111111000010001;
                    4'd10:   row_bits = 20'b10000000000000010001;
                    4'd11:   row_bits = 20'b10010011111111110001;
                    4'd12:   row_bits = 20'b10010000010000010001;
                    4'd13:   row_bits = 20'b10000100000010000001;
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
            // If we're in bounds return the result of the lookup. else 1.
            is_wall_tile = (tx < 5'd20) ? row_bits[5'd19 - tx] : 1'b1;
            // TODO if we always want walls then our Maze can be 1 smaller :o
        end
    endfunction

    wire current_maze = score[0]; // cheeky as we only have 2 mazes ;)

    /* 17-step 4-bit sin Lookup Table - was previously 65 * 8 bit values
    This lookup table was initially a detailed full sin wave that was then taken and multiplied by the player speed.
    Now the values (for a speed of 6) are hardcoded into the quater wave LUT.
    The low fidelity of the sin wave means that the player travels faster or slower at certain angles:
    index 4  -> 22.5 deg  -> (2^2 + 6^2)^0.5 = 6.32 px/frame 
    index 8  -> 45.0 deg  -> (4^2 + 4^2)^0.5 = 5.66 px/frame
    This is acceptable for the savings!
    Moving to a quater wave lookup was not an original idea:
    https://projectf.io/posts/fpga-sine-table/
    https://zipcpu.com/dsp/2017/08/26/quarterwave.html
    and Gemini to hardcode the values. 
    */
    function signed [3:0] sin_step_quarter;
        input [4:0] i; // 0 to 16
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

    // Input the player angle and receive back the appropriate size of step
    // Top 2 bits give us the quadrant
    // Bottom 4 bits give us how far into the quadrant we have progressed
    function signed [3:0] sine_step;
        input [5:0] input_angle; // was previously all bits - now only use [7:2] giving just 64 steps
        reg   [4:0] idx;
        begin
            idx = {1'b0, input_angle[3:0]}; // pad bottom bits so we have room to do maths (do 16 minus idx)
            case (input_angle[5:4]) // top two bits select the quadrant
                2'd0:    sine_step =  sin_step_quarter(idx);         // positive rising (0-90)
                2'd1:    sine_step =  sin_step_quarter(5'd16 - idx); // positive falling (90-180)
                2'd2:    sine_step = -sin_step_quarter(idx); // negative falling (180-270)
                default: sine_step = -sin_step_quarter(5'd16 - idx); // negative rising (270-360)
            endcase
        end
    endfunction

    wire [5:0] angle6 = player_angle[7:2]; 
    wire signed [3:0] step_x = sine_step(angle6 + 6'd16); // cosine (-6 to +6)
    wire signed [3:0] step_y = sine_step(angle6);         // sine   (-6 to +6)

    // +step when driving forward, -step when reversing
    wire signed [3:0] dx = move_backwards ? -step_x : step_x; 
    wire signed [3:0] dy = move_backwards ? -step_y : step_y;
    // negating the step is much more efficient than a second lookup: sine_step(angle6 + 6'd32) 

    // AI suggestion to remove warning (x+dx but dx was fewer bits than x): extend signed 4-bit to signed 10-bit 
    wire [9:0] dx_ext = {{6{dx[3]}}, dx}; // just padding with 1s or 0s depending on sign
    wire [9:0] dy_ext = {{6{dy[3]}}, dy}; // as negative numbers start with 1s: -4 is 1111111100

    // caluculate next x and y position (corner of sprite)
    wire [9:0] next_x = player_x + dx_ext;
    wire [9:0] next_y = player_y + dy_ext;

    // player centre collision check (uses only 2 ROM lookups)
    wire [9:0] center_next_x = next_x + PLAYER_HALF;
    wire [9:0] center_next_y = next_y + PLAYER_HALF;
    wire [9:0] center_curr_x   = player_x + PLAYER_HALF;
    wire [9:0] center_curr_y   = player_y + PLAYER_HALF;

    /* 
    Now this is a real bit of bitwise optimisation for the collisions!
    the maze is made out of 32x32 pixel walls... 
    so if we drop the last 4 bits of an x or y position (dividing by 32) we get the grid index for free!
    note, top bit of y position is never used as explained elsewhere (only 480 pix tall - 15 rows)
    */

    wire hit_x = is_wall_tile(
        current_maze,
        center_next_x[9:5],
        center_curr_y[8:5]);

    wire hit_y = is_wall_tile(
        current_maze,
        center_curr_x[9:5],
        center_next_y[8:5]);

    // Nose marker ahead of the player - same bit extention to avoid warning
    wire [9:0] step_x_ext = {{6{step_x[3]}}, step_x};
    wire [9:0] step_y_ext = {{6{step_y[3]}}, step_y};


    // wire [9:0] nose_x = center_curr_x + step_x_ext;
    // wire [9:0] nose_y = center_curr_y + step_y_ext;

    // wire in_nose = (pix_x + 10'd2 >= nose_x) && (pix_x <= nose_x + 10'd2) &&
    //                (pix_y + 10'd2 >= nose_y) && (pix_y <= nose_y + 10'd2);


    // Check if the player touches the trophy
    wire hit_trophy = (player_x + PLAYER_SIZE > trophy_x) && (player_x < trophy_x + TROPHY_SIZE) &&
                      (player_y + PLAYER_SIZE > trophy_y) && (player_y < trophy_y + TROPHY_SIZE);

    // The logic loop - only handles player 1's movement and collision - other chip will do P2's
    always @(posedge clk) begin
        vsync_q <= vsync;

        if (~rst_n) begin
            // handle reset first
            trophy_x     <= TROPHY_START_X;
            trophy_y     <= TROPHY_START_Y;
            player_x     <= PLAYER_START_X;
            player_y     <= PLAYER_START_Y;
            player_angle <= 8'd192;    // 270deg -> facing up the screen (0 is right)
            score        <= 6'd0;
        
        // logic from pong and other examples - new frame every 420,000 clock cycles
        // this correlates to the start of the VGA vertical blanking which lasts 36,000 clock cycles
        end else if (new_frame) begin
            if (move_left)  player_angle <= player_angle - TURN_STEP;
            if (move_right) player_angle <= player_angle + TURN_STEP;

            if (move_forward || move_backwards) begin
                if (!hit_x) player_x <= next_x;
                if (!hit_y) player_y <= next_y;
            end

            if (hit_trophy) begin
                score    <= score + 6'd1;
                player_x <= PLAYER_START_X;
                player_y <= PLAYER_START_Y;
            end
        end
    end

    /* Verilog SPI implementation.
    We want to send and receive coordinates during the 36,000 clock cycles of vertical blanking: 'new_frame' signifies the start of this window.
    tx_cs_n : Signals start and end of a packet (drops to 0 when sending)
    tx_sclk : Oversampled clock for SPI (32 fast clock cycles in each slow SPI one)
    tx_mosi : MasterOutSlaveIN actual serial line carrying the data
    */

    // build packet to send. IMPORTANT NOTE: player_x and y update as new_frame rises.
    // SPI wont start clocking this out until new frame has fallen to 0.
    // this ensures data doesnt change whilst spi transfer is underway. 
    // SPI transfer completed LONG before next frame (only takes 16 bits*32 ClockCyclesPerSPIClockCycle = 512 clock cycles)
    wire [15:0] p1_packet = {player_x[9:2], player_y[8:2], 1'b1};
    wire        tx_cs_n, tx_sclk, tx_mosi;

    // create instance of spi_tx module (pass it the clock and implement protocol in other file for neatness)
    spi_tx_16 spi_tx (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (new_frame),
        .tx_data  (p1_packet),
        .spi_cs_n (tx_cs_n),
        .spi_sclk (tx_sclk),
        .spi_mosi (tx_mosi)
    );

    wire rx_cs_n, rx_sclk, rx_mosi; // These are driven high and low by OTHER board

    // Prove multiplayer rendering works by feeding tx data onto rx lines
    wire [7:0]  sim_x      = 8'd159 - player_x[9:2];
    wire [6:0]  sim_y      = 7'd119 - player_y[8:2];
    wire [15:0] sim_packet = {sim_x, sim_y, 1'b1};

    spi_tx_16 sim_p2_tx (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (new_frame),
        .tx_data  (sim_packet),
        .spi_cs_n (rx_cs_n),
        .spi_sclk (rx_sclk),
        .spi_mosi (rx_mosi)
    );
    
    // REAL HARDWARE RX PINS 
    // assign rx_cs_n = uio_in[3];
    // assign rx_sclk = uio_in[4];
    // assign rx_mosi = uio_in[5];



    // Received packet from secondary board on rx_lines
    wire [15:0] p2_packet;

    spi_rx_16 spi_rx (
        .clk      (clk),
        .rst_n    (rst_n),
        .spi_cs_n (rx_cs_n),
        .spi_sclk (rx_sclk),
        .spi_mosi (rx_mosi),
        .rx_data  (p2_packet)
    );

    // disentangle data from packet
    wire [7:0] p2_x       = p2_packet[15:8];
    wire [6:0] p2_y       = p2_packet[7:1];
    wire       p2_present = p2_packet[0];

    // ========================================================================
    // DRAWING - method adapted only slightly from orininal pong game
    // ========================================================================

    wire in_trophy  = (pix_x >= trophy_x) && (pix_x < trophy_x + TROPHY_SIZE) &&
                      (pix_y >= trophy_y) && (pix_y < trophy_y + TROPHY_SIZE);

    wire [9:0] p1_dx = pix_x - player_x;
    wire [9:0] p1_dy = pix_y - player_y;
    wire in_player   = (p1_dx[9:2] == 8'd0) && (p1_dy[9:2] == 8'd0);

    wire [9:0] nose_x = player_x + step_x_ext;
    wire [9:0] nose_y = player_y + step_y_ext;
    wire [9:0] n_dx   = pix_x - nose_x;
    wire [9:0] n_dy   = pix_y - nose_y;
    wire in_nose      = (n_dx[9:2] == 8'd0) && (n_dy[9:2] == 8'd0);

    wire in_player2  = p2_present && (pix_x[9:2] == p2_x) && (pix_y[8:2] == p2_y);

    wire in_wall     = is_wall_tile(current_maze, pix_x[9:5], pix_y[8:5]);

    wire in_score    = (pix_y >= 10'd8) && (pix_y < 10'd16) &&
                       (pix_x >= 10'd8) && (pix_x < 10'd8 + {1'b0, score, 3'b000});

    wire in_grid     = (pix_x[4:0] == 5'd0) || (pix_y[4:0] == 5'd0);

    reg [5:0] colour;
    always @(*) begin
        if (~video_active)   colour = 6'b000000;
        else if (in_score)   colour = SCORE_COLOUR;
        else if (in_trophy)  colour = TROPHY_COLOUR;
        else if (in_player)  colour = PLAYER_COLOUR;
        else if (in_nose)    colour = WALL_COLOUR;
        else if (in_player2) colour = PLAYER2_COLOUR;
        else if (in_wall)    colour = WALL_COLOUR;
        else if (in_grid)    colour = GRID_COLOUR;
        else                 colour = BACKGROUND_COLOUR;
    end

    wire [1:0] R = colour[5:4];
    wire [1:0] G = colour[3:2];
    wire [1:0] B = colour[1:0];

    assign uo_out  = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};
    assign uio_out = {5'b00000, tx_mosi, tx_sclk, tx_cs_n};
    assign uio_oe  = 8'b0000_0111;

    wire _unused_ok = &{
        ena,
        ui_in[7:4],
        uio_in[7:6],
        uio_in[2:0],
        center_next_x[4:0],
        center_next_y[9],
        center_next_y[4:0],
        p1_dx[1:0],
        p1_dy[1:0],
        n_dx[1:0],
        n_dy[1:0]
    };

endmodule

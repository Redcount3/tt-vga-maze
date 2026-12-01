`default_nettype none

module spi_tx_32 (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,      // Pulse high for 1 clk (e.g. new_frame)
    input  wire [31:0] tx_data,
    output reg         spi_cs_n,   // Active-low chip select (idles high)
    output reg         spi_sclk,   // ~393 kHz serial clock (idles low)
    output wire        spi_mosi
);

    localparam [1:0] ST_IDLE   = 2'd0;
    localparam [1:0] ST_ACTIVE = 2'd1;
    localparam [1:0] ST_FINISH = 2'd2;

    reg [1:0]  state;
    reg [4:0]  div_cnt;   // Half-bit divider: 32 clocks per half-bit (64 per bit)
    reg [4:0]  bit_cnt;   // 0..31
    reg [31:0] shift_reg;

    assign spi_mosi = shift_reg[31];

    always @(posedge clk) begin
        if (~rst_n) begin
            state     <= ST_IDLE;
            div_cnt   <= 5'd0;
            bit_cnt   <= 5'd0;
            shift_reg <= 32'd0;
            spi_cs_n  <= 1'b1;
            spi_sclk  <= 1'b0;
        end else begin
            case (state)
                ST_IDLE: begin
                    spi_cs_n <= 1'b1;
                    spi_sclk <= 1'b0;
                    if (start) begin
                        shift_reg <= tx_data;
                        div_cnt   <= 5'd0;
                        bit_cnt   <= 5'd0;
                        spi_cs_n  <= 1'b0;
                        state     <= ST_ACTIVE;
                    end
                end

                ST_ACTIVE: begin
                    if (div_cnt == 5'd31) begin
                        div_cnt <= 5'd0;
                        if (~spi_sclk) begin
                            // Rising edge: receiver samples stable spi_mosi
                            spi_sclk <= 1'b1;
                        end else begin
                            // Falling edge: advance to next bit or finish
                            spi_sclk <= 1'b0;
                            if (bit_cnt == 5'd31) begin
                                state <= ST_FINISH;
                            end else begin
                                bit_cnt   <= bit_cnt + 5'd1;
                                shift_reg <= {shift_reg[30:0], 1'b0};
                            end
                        end
                    end else begin
                        div_cnt <= div_cnt + 5'd1;
                    end
                end

                ST_FINISH: begin
                    // Hold cs_n low for 32 clocks after final sclk falling edge
                    if (div_cnt == 5'd31) begin
                        div_cnt  <= 5'd0;
                        spi_cs_n <= 1'b1;
                        state    <= ST_IDLE;
                    end else begin
                        div_cnt <= div_cnt + 5'd1;
                    end
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

endmodule

`default_nettype none

module spi_tx_16 (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,      // 1-clk pulse (new_frame)
    input  wire [15:0] tx_data,    // Must remain stable for ~530 clks after start
    output reg         spi_cs_n,
    output reg         spi_sclk,
    output wire        spi_mosi
);

    localparam [1:0] ST_IDLE   = 2'd0;
    localparam [1:0] ST_ACTIVE = 2'd1;
    localparam [1:0] ST_FINISH = 2'd2;

    reg [1:0] state;
    reg [3:0] div_cnt;   // 16 clks per half-bit (32 clks per bit = ~787 kHz)
    reg [3:0] bit_cnt;   // 0..15

    assign spi_mosi = tx_data[4'd15 - bit_cnt];

    always @(posedge clk) begin
        if (~rst_n) begin
            state    <= ST_IDLE;
            div_cnt  <= 4'd0;
            bit_cnt  <= 4'd0;
            spi_cs_n <= 1'b1;
            spi_sclk <= 1'b0;
        end else begin
            case (state)
                ST_IDLE: begin
                    spi_cs_n <= 1'b1;
                    spi_sclk <= 1'b0;
                    if (start) begin
                        div_cnt  <= 4'd0;
                        bit_cnt  <= 4'd0;
                        spi_cs_n <= 1'b0;
                        state    <= ST_ACTIVE;
                    end
                end

                ST_ACTIVE: begin
                    if (div_cnt == 4'd15) begin
                        div_cnt <= 4'd0;
                        if (~spi_sclk) begin
                            spi_sclk <= 1'b1;
                        end else begin
                            spi_sclk <= 1'b0;
                            if (bit_cnt == 4'd15)
                                state <= ST_FINISH;
                            else
                                bit_cnt <= bit_cnt + 4'd1;
                        end
                    end else begin
                        div_cnt <= div_cnt + 4'd1;
                    end
                end

                ST_FINISH: begin
                    if (div_cnt == 4'd15) begin
                        div_cnt  <= 4'd0;
                        spi_cs_n <= 1'b1;
                        state    <= ST_IDLE;
                    end else begin
                        div_cnt <= div_cnt + 4'd1;
                    end
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

endmodule

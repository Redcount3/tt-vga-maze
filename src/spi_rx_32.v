`default_nettype none

module spi_rx_32 (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        spi_cs_n,
    input  wire        spi_sclk,
    input  wire        spi_mosi,
    output reg  [31:0] rx_data,    // Tear-free latched packet
    output reg         rx_valid    // Pulses high for 1 clk on valid packet
);

    // 2-FF CDC synchronizers (+1 stage for edge detection on cs_n and sclk)
    reg [2:0]  cs_sync;
    reg [2:0]  sclk_sync;
    reg [1:0]  mosi_sync;

    reg [31:0] shift_reg;
    reg [5:0]  bit_cnt;            // Counts 0..32 (saturates at 33 on glitch)

    wire cs_active = ~cs_sync[1];
    wire cs_fall   =  cs_sync[2] & ~cs_sync[1];
    wire cs_rise   = ~cs_sync[2] &  cs_sync[1];
    wire sclk_rise = ~sclk_sync[2] & sclk_sync[1];
    wire mosi_val  =  mosi_sync[1];

    always @(posedge clk) begin
        if (~rst_n) begin
            cs_sync   <= 3'b111;   // Idle high prevents false edge on reset
            sclk_sync <= 3'b000;
            mosi_sync <= 2'b00;
            shift_reg <= 32'd0;
            bit_cnt   <= 6'd0;
            rx_data   <= 32'd0;
            rx_valid  <= 1'b0;
        end else begin
            cs_sync   <= {cs_sync[1:0],   spi_cs_n};
            sclk_sync <= {sclk_sync[1:0], spi_sclk};
            mosi_sync <= {mosi_sync[0],   spi_mosi};
            rx_valid  <= 1'b0;

            if (cs_fall) begin
                bit_cnt <= 6'd0;
            end else if (cs_active && sclk_rise) begin
                shift_reg <= {shift_reg[30:0], mosi_val};
                if (bit_cnt < 6'd33)
                    bit_cnt <= bit_cnt + 6'd1;
            end else if (cs_rise) begin
                if (bit_cnt == 6'd32) begin
                    rx_data  <= shift_reg;
                    rx_valid <= 1'b1;
                end
            end
        end
    end

endmodule

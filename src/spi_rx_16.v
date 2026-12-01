`default_nettype none

module spi_rx_16 (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        spi_cs_n,
    input  wire        spi_sclk,
    input  wire        spi_mosi,
    output reg  [15:0] rx_data
);

    reg [2:0]  cs_sync;
    reg [2:0]  sclk_sync;
    reg [1:0]  mosi_sync;
    reg [15:0] shift_reg;
    reg [4:0]  bit_cnt;

    wire cs_active = ~cs_sync[1];
    wire cs_fall   =  cs_sync[2] & ~cs_sync[1];
    wire cs_rise   = ~cs_sync[2] &  cs_sync[1];
    wire sclk_rise = ~sclk_sync[2] & sclk_sync[1];
    wire mosi_val  =  mosi_sync[1];

    always @(posedge clk) begin
        if (~rst_n) begin
            cs_sync   <= 3'b111;
            sclk_sync <= 3'b000;
            mosi_sync <= 2'b00;
            shift_reg <= 16'd0;
            bit_cnt   <= 5'd0;
            rx_data   <= 16'd0;
        end else begin
            cs_sync   <= {cs_sync[1:0],   spi_cs_n};
            sclk_sync <= {sclk_sync[1:0], spi_sclk};
            mosi_sync <= {mosi_sync[0],   spi_mosi};

            if (cs_fall) begin
                bit_cnt <= 5'd0;
            end else if (cs_active && sclk_rise) begin
                shift_reg <= {shift_reg[14:0], mosi_val};
                if (bit_cnt < 5'd17)
                    bit_cnt <= bit_cnt + 5'd1;
            end else if (cs_rise) begin
                if (bit_cnt == 5'd16)
                    rx_data <= shift_reg;
            end
        end
    end

endmodule

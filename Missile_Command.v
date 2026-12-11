// Layout constants
`define IMPACT_Y      440
`define CITY0_X       100
`define CITY_SPACING  200
`define CITY_W        44

module Missile_Command (
    input         CLOCK_50,
    input         PS2_CLK, PS2_DAT, PS2_CLK2, PS2_DAT2,
    output [9:0]  LEDR,
    output [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5,
    output reg [7:0] VGA_R, VGA_G, VGA_B,
    output        VGA_CLK,
    output reg    VGA_HS, VGA_VS, VGA_BLANK_N,
    output        VGA_SYNC_N
);
    localparam GROUND_Y = 460;
    localparam SC_X = 12, SC_Y = 12;

    //  keyboard
    wire [5:0] kb1, kb2;
    ps2_keyboard k1 (.clk(CLOCK_50), .ps2_clk(PS2_CLK),  .ps2_dat(PS2_DAT),  .keys(kb1));
    ps2_keyboard k2 (.clk(CLOCK_50), .ps2_clk(PS2_CLK2), .ps2_dat(PS2_DAT2), .keys(kb2));
    wire [5:0] kb = kb1 | kb2;
    wire left = kb[0], right = kb[1], up = kb[2], down = kb[3], space = kb[4], rst = kb[5];

    // 25 MHz pixel clock + VGA timing
    reg vga_clk = 0;
    always @(posedge CLOCK_50) vga_clk <= ~vga_clk;
    wire pix_ce = vga_clk;
    assign VGA_CLK    = vga_clk;
    assign VGA_SYNC_N = 1'b0;

    reg [9:0] px = 0, py = 0;
    always @(posedge CLOCK_50) if (pix_ce) begin
        if (px == 799) begin
            px <= 0;
            py <= (py == 524) ? 0 : py + 1;
        end else
            px <= px + 1;
    end
    wire hs       = ~(px >= 656 && px < 752);
    wire vs       = ~(py >= 490 && py < 492);
    wire video_on = (px < 640) && (py < 480);

    //  title screen
    reg started = 0;
    always @(posedge CLOCK_50) begin
        if (rst)        started <= 0;
        else if (space) started <= 1;
    end

    // slow blink for the "PRESS"
    reg [5:0] blink = 0;
    always @(posedge CLOCK_50)
        if (pix_ce && px == 0 && py == 480) blink <= blink + 1;

    //  game tick: one pulse per frame
    wire game_over;
    wire tick = pix_ce && px == 0 && py == 480 && !game_over && started;

    //  player: crosshair + explosion 
    reg [9:0] cur_x = 320, cur_y = 220;
    reg       exp_active = 0, exp_grow;
    reg [9:0] exp_x, exp_y;
    reg [5:0] exp_r;

    // Fire input
    reg space_d = 0, fire = 0;
    always @(posedge CLOCK_50) begin
        space_d <= space;
        if (rst)                             fire <= 0;
        else if (space & ~space_d & started) fire <= 1;
        else if (tick)                       fire <= 0;
    end

    always @(posedge CLOCK_50) begin
        if (rst) begin
            cur_x <= 320;  cur_y <= 220;  exp_active <= 0;
        end else if (tick) begin
            // Crosshair movement
            if      (left  && cur_x >= 20)  cur_x <= cur_x - 4;
            else if (right && cur_x <= 619) cur_x <= cur_x + 4;
            if      (up    && cur_y >= 20)  cur_y <= cur_y - 4;
            else if (down  && cur_y <= 419) cur_y <= cur_y + 4;

            // Explosion control
            if (!exp_active) begin
                if (fire) begin
                    exp_active <= 1;  exp_grow <= 1;
                    exp_x <= cur_x;   exp_y <= cur_y;  exp_r <= 1;
                end
            end else if (exp_grow) begin
                if (exp_r == 32) exp_grow <= 0;
                else             exp_r <= exp_r + 1;
            end else begin
                if (exp_r == 0)  exp_active <= 0;
                else             exp_r <= exp_r - 1;
            end
        end
    end

    //  enemies, cities, score 
    reg  [9:0] score = 0;
    wire [1:0] speed = (score < 10) ? 1 : (score < 30) ? 2 : 3;

    wire [3:0]  en_draw, en_killed;
    wire [11:0] en_hit;
    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : enemies
            enemy #(16'hACE1 + i * 16'h2D5B) u_enemy (
                .clk(CLOCK_50), .rst(rst), .tick(tick), .speed(speed),
                .exp_active(exp_active), .exp_x(exp_x), .exp_y(exp_y), .exp_r(exp_r),
                .px(px), .py(py),
                .draw(en_draw[i]), .killed(en_killed[i]), .city_hit(en_hit[i*3 +: 3])
            );
        end
    endgenerate

    reg  [2:0] cities_alive = 3'b111;
    assign game_over = (cities_alive == 0);

    wire [2:0]  hit_now    = en_hit[2:0] | en_hit[5:3] | en_hit[8:6] | en_hit[11:9];
    wire [2:0]  kills      = en_killed[0] + en_killed[1] + en_killed[2] + en_killed[3];
    wire [10:0] score_next = score + kills;

    always @(posedge CLOCK_50) begin
        if (rst) begin
            cities_alive <= 3'b111;
            score        <= 0;
        end else begin
            cities_alive <= cities_alive & ~hit_now;
            score        <= (score_next > 999) ? 999 : score_next[9:0];
        end
    end

    //  board outputs 
    assign {HEX5, HEX4, HEX3, HEX2, HEX1, HEX0} = {42{1'b1}};
    assign LEDR = {{7{game_over}}, cities_alive};

    // score text (top-left) 
    wire [3:0]  hundreds = score / 100, tens = (score / 10) % 10, ones = score % 10;
    wire [11:0] digits   = {hundreds, tens, ones};

    function [34:0] glyph;
        input [3:0] d;
        case (d)
            0: glyph = {5'b01110,5'b10001,5'b10011,5'b10101,5'b11001,5'b10001,5'b01110};
            1: glyph = {5'b00100,5'b01100,5'b00100,5'b00100,5'b00100,5'b00100,5'b01110};
            2: glyph = {5'b01110,5'b10001,5'b00001,5'b00010,5'b00100,5'b01000,5'b11111};
            3: glyph = {5'b11110,5'b00001,5'b00001,5'b01110,5'b00001,5'b00001,5'b11110};
            4: glyph = {5'b00010,5'b00110,5'b01010,5'b10010,5'b11111,5'b00010,5'b00010};
            5: glyph = {5'b11111,5'b10000,5'b11110,5'b00001,5'b00001,5'b10001,5'b01110};
            6: glyph = {5'b00110,5'b01000,5'b10000,5'b11110,5'b10001,5'b10001,5'b01110};
            7: glyph = {5'b11111,5'b00001,5'b00010,5'b00100,5'b01000,5'b01000,5'b01000};
            8: glyph = {5'b01110,5'b10001,5'b10001,5'b01110,5'b10001,5'b10001,5'b01110};
            9: glyph = {5'b01110,5'b10001,5'b10001,5'b01111,5'b00001,5'b00010,5'b01100};
            default: glyph = 0;
        endcase
    endfunction

    wire [9:0]  rx = px - SC_X, ry = py - SC_Y;
    wire        in_score = (rx < 72) && (ry < 28);
    wire [1:0]  dig  = (rx >= 24) + (rx >= 48);
    wire [9:0]  dig_x = rx - dig * 24;
    wire [2:0]  fcol = dig_x[4:2], frow = ry[4:2];
    wire [34:0] g    = glyph(digits[(2 - dig) * 4 +: 4]);
    wire        score_on = in_score && fcol < 5 && g[(6 - frow) * 5 + 4 - fcol];

    //  game over
    wire title_on, press_on, over_on, hint_on;
    text_line #(.N(15), .S(5), .STR("MISSILE COMMAND")) t_title (
        .px(px), .py(py), .ox(10'd95),  .oy(10'd150), .on(title_on));
    text_line #(.N(11), .S(3), .STR("PRESS SPACE"))    t_press (
        .px(px), .py(py), .ox(10'd221), .oy(10'd260), .on(press_on));
    text_line #(.N(9),  .S(8), .STR("GAME OVER"))      t_over (
        .px(px), .py(py), .ox(10'd104), .oy(10'd200), .on(over_on));
    text_line #(.N(7),  .S(3), .STR("PRESS R"))        t_hint (
        .px(px), .py(py), .ox(10'd257), .oy(10'd280), .on(hint_on));

    //  drawing: one colour per pixel 
    function in_rect;
        input [9:0] x, y, x0, y0, w, h;
        in_rect = (x >= x0) && (x < x0 + w) && (y >= y0) && (y < y0 + h);
    endfunction

    wire exp_in_circ;
    in_circle exp_shape (.px(px), .py(py), .cx(exp_x), .cy(exp_y), .r(exp_r), .in_circ(exp_in_circ));

    reg [23:0] rgb;
    reg [9:0]  cx;
    integer    j;
    always @* begin
        rgb = game_over ? 24'h300000 : 24'h000018;
        if (py >= GROUND_Y) rgb = 24'h007000;

        for (j = 0; j < 3; j = j + 1) begin
            cx = `CITY0_X + j * `CITY_SPACING;
            if (cities_alive[j]) begin
                if (in_rect(px, py, cx,    GROUND_Y - 13, 11, 13) ||
                    in_rect(px, py, cx+11, GROUND_Y - 23, 10, 23) ||
                    in_rect(px, py, cx+21, GROUND_Y - 17, 12, 17) ||
                    in_rect(px, py, cx+33, GROUND_Y - 10, 11, 10))
                    rgb = 24'h28A0FF;
                if (in_rect(px, py, cx+4,  GROUND_Y - 8,  3, 3) ||
                    in_rect(px, py, cx+14, GROUND_Y - 18, 3, 3) ||
                    in_rect(px, py, cx+24, GROUND_Y - 12, 3, 3))
                    rgb = 24'hFFE664;
            end else if (in_rect(px, py, cx, GROUND_Y - 6, `CITY_W, 6))
                rgb = 24'h606060;
        end

        if (|en_draw)                    rgb = 24'hFF2020;
        if (exp_active && exp_in_circ)   rgb = exp_r[1] ? 24'hFFFF00 : 24'hFF8000;
        if (score_on)                    rgb = 24'h80FF80;
        if (!game_over && started &&
            (in_rect(px, py, cur_x - 12, cur_y - 1,  24, 2) ||
             in_rect(px, py, cur_x - 1,  cur_y - 12, 2,  24)))
            rgb = 24'hFFFFFF;

        // title screen overlay
        if (!started && title_on)                rgb = 24'hFFE000;
        if (!started && blink[5] && press_on)    rgb = 24'hFFFFFF;

        // game over overlay
        if (game_over && over_on)                rgb = 24'hFF4040;
        if (game_over && blink[5] && hint_on)    rgb = 24'hFFFFFF;
    end

    // VGA output
    always @(posedge CLOCK_50) if (pix_ce) begin
        VGA_HS      <= hs;
        VGA_VS      <= vs;
        VGA_BLANK_N <= video_on;
        {VGA_R, VGA_G, VGA_B} <= video_on ? rgb : 24'h000000;
    end
endmodule

// text
module text_line #(
    parameter N = 15,
    parameter S = 5,
    parameter [8*N-1:0] STR = "A"
) (
    input  [9:0] px, py, ox, oy,
    output       on
);
    function [34:0] font;
        input [7:0] c;
        case (c)
            "A": font = {5'b01110,5'b10001,5'b10001,5'b11111,5'b10001,5'b10001,5'b10001};
            "C": font = {5'b01110,5'b10001,5'b10000,5'b10000,5'b10000,5'b10001,5'b01110};
            "D": font = {5'b11110,5'b10001,5'b10001,5'b10001,5'b10001,5'b10001,5'b11110};
            "E": font = {5'b11111,5'b10000,5'b10000,5'b11110,5'b10000,5'b10000,5'b11111};
            "G": font = {5'b01110,5'b10001,5'b10000,5'b10111,5'b10001,5'b10001,5'b01111};
            "I": font = {5'b01110,5'b00100,5'b00100,5'b00100,5'b00100,5'b00100,5'b01110};
            "L": font = {5'b10000,5'b10000,5'b10000,5'b10000,5'b10000,5'b10000,5'b11111};
            "M": font = {5'b10001,5'b11011,5'b10101,5'b10101,5'b10001,5'b10001,5'b10001};
            "N": font = {5'b10001,5'b11001,5'b10101,5'b10101,5'b10011,5'b10001,5'b10001};
            "O": font = {5'b01110,5'b10001,5'b10001,5'b10001,5'b10001,5'b10001,5'b01110};
            "P": font = {5'b11110,5'b10001,5'b10001,5'b11110,5'b10000,5'b10000,5'b10000};
            "R": font = {5'b11110,5'b10001,5'b10001,5'b11110,5'b10100,5'b10010,5'b10001};
            "S": font = {5'b01111,5'b10000,5'b10000,5'b01110,5'b00001,5'b00001,5'b11110};
            "V": font = {5'b10001,5'b10001,5'b10001,5'b10001,5'b10001,5'b01010,5'b00100};
            default: font = 35'd0;
        endcase
    endfunction

    wire [9:0] rx     = px - ox;
    wire [9:0] ry     = py - oy;
    wire       inside = (px >= ox) && (py >= oy) && (rx < N*6*S) && (ry < 7*S);
    wire [9:0] ci     = rx / (6*S);
    wire [9:0] cr     = rx - ci * (6*S);
    wire [9:0] col    = cr / S;
    wire [9:0] row    = ry / S;
    wire [7:0] chr    = STR[(N-1-ci)*8 +: 8];
    wire [34:0] gl    = font(chr);

    assign on = inside && (col < 5) && gl[(6 - row) * 5 + 4 - col];
endmodule

// ENEMY MISSILE
module enemy #(parameter [15:0] SEED = 16'hACE1) (
    input        clk, rst, tick,
    input  [1:0] speed,
    input        exp_active,
    input  [9:0] exp_x, exp_y,
    input  [5:0] exp_r,
    input  [9:0] px, py,
    output       draw,
    output reg   killed = 0,
    output reg [2:0] city_hit = 0
);
    reg        active = 0, par = 0, drift_en, drift_right;
    reg [9:0]  x, y;

    // LFSR
    reg [15:0] lfsr = SEED;
    wire [9:0] spawn_x = 64 + lfsr[15:7];

    wire shot;
    in_circle c (.px(x), .py(y), .cx(exp_x), .cy(exp_y), .r(exp_r), .in_circ(shot));

    wire [2:0] over = {
        x >= `CITY0_X + 2*`CITY_SPACING && x < `CITY0_X + 2*`CITY_SPACING + `CITY_W,
        x >= `CITY0_X +   `CITY_SPACING && x < `CITY0_X +   `CITY_SPACING + `CITY_W,
        x >= `CITY0_X                   && x < `CITY0_X                   + `CITY_W };

    assign draw = active && px >= x - 3 && px < x + 3 && py >= y - 3 && py < y + 3;

    always @(posedge clk) begin
        lfsr     <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
        killed   <= 0;
        city_hit <= 0;

        if (rst) begin
            active <= 0;  par <= 0;
        end else if (tick) begin
            par <= ~par;
            if (!active) begin
                if (lfsr[5:0] == 0) begin
                    active      <= 1;
                    x           <= spawn_x;
                    y           <= 4;
                    drift_en    <= (lfsr[7:6] != 0);
                    drift_right <= (spawn_x < 320);
                end
            end else if (exp_active && shot) begin
                active <= 0;  killed <= 1;
            end else if (y >= `IMPACT_Y) begin
                active <= 0;  city_hit <= over;
            end else begin
                y <= y + speed;
                if (par && drift_en) x <= drift_right ? x + 1 : x - 1;
            end
        end
    end
endmodule

// IN_CIRCLE
module in_circle (
    input  [9:0] px, py, cx, cy,
    input  [5:0] r,
    output       in_circ
);
    wire signed [11:0] dx = $signed({2'b00, px}) - $signed({2'b00, cx});
    wire signed [11:0] dy = $signed({2'b00, py}) - $signed({2'b00, cy});
    wire [23:0] dx2 = dx * dx;
    wire [23:0] dy2 = dy * dy;
    wire [11:0] r2  = r * r;
    assign in_circ = (dx2 + dy2) <= r2;
endmodule

// PS2_KEYBOARD
module ps2_keyboard (
    input        clk, ps2_clk, ps2_dat,
    output reg [5:0] keys = 0
);
    // Keyboard synchronization
    reg [2:0] c = 3'b111;
    reg [1:0] d = 2'b11;
    always @(posedge clk) begin
        c <= {c[1:0], ps2_clk};
        d <= {d[0],   ps2_dat};
    end
    wire fall = (c[2:1] == 2'b10);

    reg [10:0] sh;
    reg [3:0]  cnt = 0;
    reg [15:0] quiet = 0;
    reg        ext = 0, brk = 0;
    wire [10:0] frame = {d[1], sh[10:1]};

    always @(posedge clk) begin
        if (fall) begin
            sh <= frame;  quiet <= 0;
            if (cnt != 10) cnt <= cnt + 1;
            else begin
                cnt <= 0;
                if (!frame[0] && frame[10] && ^frame[9:1])
                    if      (frame[8:1] == 8'hE0) ext <= 1;
                    else if (frame[8:1] == 8'hF0) brk <= 1;
                    else begin
                        case ({ext, frame[8:1]})
                            9'h16B, 9'h01C: keys[0] <= !brk;
                            9'h174, 9'h023: keys[1] <= !brk;
                            9'h175, 9'h01D: keys[2] <= !brk;
                            9'h172, 9'h01B: keys[3] <= !brk;
                            9'h029:         keys[4] <= !brk;
                            9'h02D:         keys[5] <= !brk;
                        endcase
                        ext <= 0;  brk <= 0;
                    end
            end
        end else if (quiet == 50000) cnt <= 0;
        else                         quiet <= quiet + 1;
    end
endmodule
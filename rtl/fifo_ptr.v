// Binary write/read pointers and occupancy count for a sync queue.
// FULL_POP_ADMIT 只裁决“顶满那一拍同拍叠弹出+新写”的净效果：
//   0 = 硬拒写：写被拒，水位只随弹出下降，队尾不出现新字节
//   1 = 准入：  同拍弹出腾出槽位，写准入，水位守满，队尾核到新字节
// 分开做的满拒写 / 空拒读维持原样；非满同拍读写两档一致。
module fifo_ptr #(
    parameter integer DEPTH          = 16,
    parameter integer ADDR_W         = 4,
    parameter integer FULL_POP_ADMIT = 0
) (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 push,
    input  wire                 pop,
    output reg  [ADDR_W-1:0]    wptr,
    output reg  [ADDR_W-1:0]    rptr,
    output reg  [ADDR_W:0]      count,
    output wire                 full,
    output wire                 empty,
    output wire                 push_fire
);
    assign full  = (count == DEPTH[ADDR_W:0]);
    assign empty = (count == {(ADDR_W+1){1'b0}});

    wire do_pop = pop & ~empty;
    // 准入档仅在“满且同拍有有效弹出”时放行这一记写；其余情形与硬拒写一致。
    wire do_push = push & (~full | ((FULL_POP_ADMIT != 0) & do_pop));

    // 存储体写使能的唯一权威来源：指针推进与写存储体永远同一裁决。
    assign push_fire = do_push;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wptr  <= {ADDR_W{1'b0}};
            rptr  <= {ADDR_W{1'b0}};
            count <= {(ADDR_W+1){1'b0}};
        end else begin
            if (do_push)
                wptr <= wptr + {{(ADDR_W-1){1'b0}}, 1'b1};
            if (do_pop)
                rptr <= rptr + {{(ADDR_W-1){1'b0}}, 1'b1};

            case ({do_push, do_pop})
                2'b10: count <= count + {{ADDR_W{1'b0}}, 1'b1};
                2'b01: count <= count - {{ADDR_W{1'b0}}, 1'b1};
                default: count <= count;
            endcase
        end
    end
endmodule

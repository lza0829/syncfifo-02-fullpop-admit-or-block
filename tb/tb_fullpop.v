`timescale 1ns/1ps
`include "../rtl/fifo_params.vh"

`ifndef FULLPOP_ADMIT
`define FULLPOP_ADMIT 0
`endif

// 顶满同拍夹具：甲队列顶满那一拍同拍叠一记弹出一记新写，按档位核净效果。
//   准入档（FULLPOP_ADMIT=1）：拍后队尾必须核到新字节，水位守满（DEPTH）。
//   硬拒档（FULLPOP_ADMIT=0）：拍后队尾不得出现新字节，水位只随弹出降一。
// 同一夹具编两版对跑（权威翻面），队尾有无与水位高低必须一起对调。
// 非满同拍读写两档不得被带偏；顶满后连叠写不得二次污染队形；
// 乙队列静置作隔离对照，队尾与水位不得因甲这次顶满同拍被改写。
module tb_fullpop;
    localparam integer DATA_W = `FIFO_DATA_W;
    localparam integer DEPTH  = `FIFO_DEPTH;
    localparam integer ADDR_W = `FIFO_ADDR_W;
    localparam integer AF_LVL = `FIFO_AF_LEVEL;
    localparam integer AE_LVL = `FIFO_AE_LEVEL;
    localparam integer ADMIT  = `FULLPOP_ADMIT;

    // 新写字节走全夹具唯一值，队尾“有无”才不含糊
    localparam [DATA_W-1:0] NEW_BYTE = 8'hA9;

    reg                  clk;
    reg                  rst_n;

    // 甲队列：顶满同拍当事队列
    reg                  wr_en;
    reg  [DATA_W-1:0]    wr_data;
    reg                  rd_en;
    wire [DATA_W-1:0]    rd_data;
    wire                 full;
    wire                 empty;
    wire                 almost_full;
    wire                 almost_empty;
    wire [ADDR_W:0]      level;

    // 乙队列：静置隔离对照
    reg                  b_wr_en;
    reg  [DATA_W-1:0]    b_wr_data;
    reg                  b_rd_en;
    wire [DATA_W-1:0]    b_rd_data;
    wire                 b_full;
    wire                 b_empty;
    wire                 b_almost_full;
    wire                 b_almost_empty;
    wire [ADDR_W:0]      b_level;

    integer              errors;
    integer              i;
    reg [DATA_W-1:0]     model [0:4095];
    integer              m_head;
    integer              m_tail;
    integer              m_count;
    integer              seen_new;
    integer              level_snap;
    reg [DATA_W-1:0]     got;

    sync_fifo #(
        .DATA_W(DATA_W),
        .DEPTH(DEPTH),
        .ADDR_W(ADDR_W),
        .AF_LEVEL(AF_LVL),
        .AE_LEVEL(AE_LVL),
        .FULL_POP_ADMIT(ADMIT)
    ) dut_a (
        .clk(clk),
        .rst_n(rst_n),
        .wr_en(wr_en),
        .wr_data(wr_data),
        .rd_en(rd_en),
        .rd_data(rd_data),
        .full(full),
        .empty(empty),
        .almost_full(almost_full),
        .almost_empty(almost_empty),
        .level(level)
    );

    sync_fifo #(
        .DATA_W(DATA_W),
        .DEPTH(DEPTH),
        .ADDR_W(ADDR_W),
        .AF_LEVEL(AF_LVL),
        .AE_LEVEL(AE_LVL),
        .FULL_POP_ADMIT(ADMIT)
    ) dut_b (
        .clk(clk),
        .rst_n(rst_n),
        .wr_en(b_wr_en),
        .wr_data(b_wr_data),
        .rd_en(b_rd_en),
        .rd_data(b_rd_data),
        .full(b_full),
        .empty(b_empty),
        .almost_full(b_almost_full),
        .almost_empty(b_almost_empty),
        .level(b_level)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    // 每一拍都核：水位与四灯必须跟黄金模型自洽
    task automatic check_lamps;
        begin
            if (level != m_count) begin
                $display("FAIL policy=%0d level=%0d model=%0d", ADMIT, level, m_count);
                errors = errors + 1;
            end
            if (full !== (m_count == DEPTH)) begin
                $display("FAIL policy=%0d full=%b exp=%0d level=%0d", ADMIT, full, (m_count == DEPTH), m_count);
                errors = errors + 1;
            end
            if (empty !== (m_count == 0)) begin
                $display("FAIL policy=%0d empty=%b exp=%0d level=%0d", ADMIT, empty, (m_count == 0), m_count);
                errors = errors + 1;
            end
            if (almost_full !== (m_count >= AF_LVL)) begin
                $display("FAIL policy=%0d af=%b exp=%0d level=%0d", ADMIT, almost_full, (m_count >= AF_LVL), m_count);
                errors = errors + 1;
            end
            if (almost_empty !== (m_count <= AE_LVL)) begin
                $display("FAIL policy=%0d ae=%b exp=%0d level=%0d", ADMIT, almost_empty, (m_count <= AE_LVL), m_count);
                errors = errors + 1;
            end
        end
    endtask

    // 甲队列驱动一拍：拍中采样读出，沿后核水位灯位，黄金模型按档位同步裁决
    task automatic cycle_a(input do_wr, input do_rd, input [DATA_W-1:0] d);
        reg acc_w;
        reg acc_r;
        begin
            @(posedge clk); #1;
            wr_en   = do_wr;
            rd_en   = do_rd;
            wr_data = d;
            #1;
            got = rd_data;
            // 空拒读维持原样；满拒写分档：准入档满且同拍有效弹出时写准入
            acc_r = do_rd && (m_count > 0);
            acc_w = do_wr && ((m_count < DEPTH) || ((ADMIT != 0) && acc_r));
            if (acc_r) begin
                if (got !== model[m_head]) begin
                    $display("FAIL policy=%0d pop got=%h exp=%h mcount=%0d", ADMIT, got, model[m_head], m_count);
                    errors = errors + 1;
                end
                if (got === NEW_BYTE)
                    seen_new = seen_new + 1;
                m_head  = m_head + 1;
                m_count = m_count - 1;
            end
            if (acc_w) begin
                model[m_tail] = d;
                m_tail        = m_tail + 1;
                m_count       = m_count + 1;
            end
            @(posedge clk); #1;
            wr_en = 1'b0;
            rd_en = 1'b0;
            check_lamps;
        end
    endtask

    task automatic b_push(input [DATA_W-1:0] d);
        begin
            @(posedge clk); #1;
            b_wr_en   = 1'b1;
            b_wr_data = d;
            @(posedge clk); #1;
            b_wr_en   = 1'b0;
        end
    endtask

    task automatic b_pop_check(input [DATA_W-1:0] exp);
        begin
            @(posedge clk); #1;
            b_rd_en = 1'b1;
            #1;
            if (b_rd_data !== exp) begin
                $display("FAIL policy=%0d b pop got=%h exp=%h", ADMIT, b_rd_data, exp);
                errors = errors + 1;
            end
            @(posedge clk); #1;
            b_rd_en = 1'b0;
        end
    endtask

    initial begin
        errors    = 0;
        seen_new  = 0;
        level_snap = -1;
        wr_en     = 0;
        rd_en     = 0;
        wr_data   = 0;
        b_wr_en   = 0;
        b_rd_en   = 0;
        b_wr_data = 0;
        m_head    = 0;
        m_tail    = 0;
        m_count   = 0;
        rst_n     = 0;
        repeat (4) @(posedge clk);
        rst_n = 1;
        @(posedge clk); #1;
        check_lamps;

        // 乙队列先灌 5 拍，之后全程静置
        for (i = 0; i < 5; i = i + 1)
            b_push(8'h60 + i[7:0]);

        // 甲队列灌到顶满
        for (i = 0; i < DEPTH; i = i + 1)
            cycle_a(1'b1, 1'b0, i[7:0] ^ 8'h3C);
        if (!full) begin
            $display("FAIL policy=%0d not full before edge level=%0d", ADMIT, level);
            errors = errors + 1;
        end

        // 同沿前后多看几拍：沿前两拍，水位灯位不得漂
        cycle_a(1'b0, 1'b0, 8'h00);
        $display("FULLPOP_TRACE policy=%0d edge-2 level=%0d full=%b", ADMIT, level, full);
        cycle_a(1'b0, 1'b0, 8'h00);
        $display("FULLPOP_TRACE policy=%0d edge-1 level=%0d full=%b", ADMIT, level, full);

        // 顶满同拍：一记弹出 + 一记新写
        cycle_a(1'b1, 1'b1, NEW_BYTE);
        level_snap = level;
        $display("FULLPOP_TRACE policy=%0d edge   level=%0d full=%b", ADMIT, level, full);

        // 沿后再看两拍，拍后水位不得再变
        cycle_a(1'b0, 1'b0, 8'h00);
        $display("FULLPOP_TRACE policy=%0d edge+1 level=%0d full=%b", ADMIT, level, full);
        cycle_a(1'b0, 1'b0, 8'h00);
        $display("FULLPOP_TRACE policy=%0d edge+2 level=%0d full=%b", ADMIT, level, full);

        // 拍后水位档核：准入守满，硬拒只随弹出降一
        if (ADMIT != 0) begin
            if (level_snap != DEPTH) begin
                $display("FAIL policy=%0d level_snap=%0d exp=%0d", ADMIT, level_snap, DEPTH);
                errors = errors + 1;
            end
        end else begin
            if (level_snap != DEPTH - 1) begin
                $display("FAIL policy=%0d level_snap=%0d exp=%0d", ADMIT, level_snap, DEPTH - 1);
                errors = errors + 1;
            end
        end

        // 乙队列水位不得因甲这次顶满同拍被改写
        if (b_level != 5) begin
            $display("FAIL policy=%0d b_level=%0d exp=5", ADMIT, b_level);
            errors = errors + 1;
        end

        // 第一次排空：整队对拍，队尾有无新字节在此定论
        while (m_count > 0)
            cycle_a(1'b0, 1'b1, 8'h00);
        if (ADMIT != 0) begin
            if (seen_new != 1) begin
                $display("FAIL policy=%0d tail seen_new=%0d exp=1", ADMIT, seen_new);
                errors = errors + 1;
            end
        end else begin
            if (seen_new != 0) begin
                $display("FAIL policy=%0d tail seen_new=%0d exp=0", ADMIT, seen_new);
                errors = errors + 1;
            end
        end

        // 翻面核对用可观测行：队尾有无 + 拍后水位
        if (ADMIT != 0)
            $display("FULLPOP_OBSERVE policy=admit tail_has_new=%0d level_after_edge=%0d",
                     (seen_new != 0), level_snap);
        else
            $display("FULLPOP_OBSERVE policy=block tail_has_new=%0d level_after_edge=%0d",
                     (seen_new != 0), level_snap);

        // 非满同拍读写不得被带偏：垫 4 拍后同拍 6 拍，两档净效果一致
        for (i = 0; i < 4; i = i + 1)
            cycle_a(1'b1, 1'b0, 8'h50 + i[7:0]);
        for (i = 0; i < 6; i = i + 1)
            cycle_a(1'b1, 1'b1, 8'h90 + i[7:0]);

        // 再灌到顶满，连叠写不得二次污染已选定队形
        i = 0;
        while (m_count < DEPTH) begin
            cycle_a(1'b1, 1'b0, 8'hC0 + i[7:0]);
            i = i + 1;
        end
        for (i = 0; i < 4; i = i + 1)
            cycle_a(1'b1, 1'b0, 8'hD0 + i[7:0]);
        if (!full) begin
            $display("FAIL policy=%0d not full after restack level=%0d", ADMIT, level);
            errors = errors + 1;
        end

        // 第二次排空：连叠写后队形整体验
        while (m_count > 0)
            cycle_a(1'b0, 1'b1, 8'h00);
        if (!empty) begin
            $display("FAIL policy=%0d not empty at end level=%0d", ADMIT, level);
            errors = errors + 1;
        end

        // 乙队列收尾：水位与逐字节对拍
        if (b_level != 5) begin
            $display("FAIL policy=%0d b_level end=%0d exp=5", ADMIT, b_level);
            errors = errors + 1;
        end
        for (i = 0; i < 5; i = i + 1)
            b_pop_check(8'h60 + i[7:0]);
        if (!b_empty) begin
            $display("FAIL policy=%0d b not empty", ADMIT);
            errors = errors + 1;
        end

        if (errors == 0) begin
            if (ADMIT != 0)
                $display("FULLPOP_PASS policy=admit");
            else
                $display("FULLPOP_PASS policy=block");
        end else begin
            if (ADMIT != 0)
                $display("FULLPOP_FAIL policy=admit errors=%0d", errors);
            else
                $display("FULLPOP_FAIL policy=block errors=%0d", errors);
        end
        $finish;
    end
endmodule

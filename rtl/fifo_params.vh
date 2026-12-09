// Shared sizing for the synchronous queue stack.
`ifndef FIFO_PARAMS_VH
`define FIFO_PARAMS_VH
`define FIFO_DATA_W   8
`define FIFO_DEPTH    16
`define FIFO_ADDR_W   4
`define FIFO_AF_LEVEL 12
`define FIFO_AE_LEVEL 4
// 顶满同拍（满载时同拍弹出+新写）净效果档位：
//   0 = 硬拒写：写被拒，水位只随弹出下降（默认，维持原样）
//   1 = 准入：  同拍弹出腾出槽位，写准入，水位守满，队尾核到新字节
`define FIFO_FULL_POP_ADMIT 0
`endif

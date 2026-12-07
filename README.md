# Ti60 FPGA EdgeVision: Real-Time Image Edge Detection & Shape Recognition

![Language](https://img.shields.io/badge/HDL-Verilog%20%2F%20SystemVerilog-blue)
![FPGA](https://img.shields.io/badge/FPGA-Efinix%20Ti60F225-orange)
![Verification](https://img.shields.io/badge/Test%20Suites-21%20Automated%20SV%20%2B%20Python%20Ref-brightgreen)
![Optimization](https://img.shields.io/badge/Canny%20Cycle%20Reduction-66.66%25%20%2F%2012.63%25-success)
![Timing](https://img.shields.io/badge/Pixel%20Domain%20Slack-%2B2.970ns-success)

基于 **易灵思 Efinix Ti60F225 FPGA**、**SC1336 1280×720 DVP 摄像头**、**DDR3 四帧缓存** 与 **HDMI 显示输出** 构建的实时图像边缘检测与五类轮廓识别硬件系统。

> 本项目为全国大学生 FPGA 创新设计竞赛工程作品。本公开仓库聚焦于**自研算法流水线 RTL、DDR3/AXI4 调度与冻结控制、21 组自动化 SystemVerilog 验证平台、Python 逐像素参考模型及设计文档**；原厂加密/板级 IP 及位流文件未包含在本仓库中。

---

## 1. 系统硬件流水线架构

```mermaid
flowchart LR
    CAM["SC1336 DVP<br/>1280×720 RAW8"] --> CDC["RAW 采集 &<br/>跨时钟域异步 FIFO"]
    CDC --> DDR["DDR3 四帧缓冲<br/>AXI4 调度 & 冻结保护"]
    DDR --> ISP["720p 读出 &<br/>Bayer → RGB888"]
    ISP --> GRAY["整数灰度化<br/>(77R+150G+29B+128)>>8"]
    GRAY --> MED["3×3 中值滤波<br/>9级奇偶并行排序流水线"]
    MED --> GAUSS["3×3 高斯平滑<br/>(Canny 支路)"]
    GAUSS --> SOBEL["3×3 Sobel 梯度<br/>11-bit 有符号 & 4方向量化"]
    SOBEL --> NMS["Sobel 阈值 /<br/>Canny NMS & 双阈值"]
    NMS --> HYST["640×480 ROI<br/>八邻域迭代滞后连接<br/>+ 快速路径 & 邻域缓存"]
    HYST --> DBUF["双显示缓冲"]
    NMS --> DISP["8 模式显示合成<br/>& 8 帧平滑渐变切换"]
    DBUF --> DISP
    SOBEL --> SHAPE["五类轮廓识别<br/>圆/矩形/正方/三角/五角星<br/>+ 绿框防抖状态机"]
    SHAPE --> HUD["中英文 HUD 叠加"]
    DISP --> HUD
    HUD --> HDMI["TMDS 编码 /<br/>10:1 串化 / HDMI 输出"]
    CTRL["消抖按键 &<br/>UART 115200 串口面板"] --> DISP
    CTRL --> DDR
```

---

## 2. 核心技术亮点

### (1) 实时边缘检测与 Canny 周期优化（无额外帧缓存开销）
- **完整硬件流水线**：实现同步行缓存（`edge_window.v`）、9 像素 9 级奇偶并行排序中值滤波（`edge_median.v`）、11 位有符号 Sobel 梯度与四方向量化（`edge_sobel.v`）、NMS 与双阈值（`edge_pipeline.v`），以及中央 640×480 ROI 打包 BRAM 完整八邻域滞后连接（`edge_canny_link.v`）。
- **两阶段性能优化**（与独立 Python 队列洪水填充参考模型逐像素 100% 一致，未增加帧缓存 BRAM）：
  1. **无弱边快速路径 + 候选像素邻域字缓存**：跳过不含弱边缘的对齐 16 像素打包字，复用当前字与最近邻域字，减少重复 BRAM 访问。
  2. **同步读提前安排 + 结果流水复制**：在扫描推进时提前发起下一次同步 RAM 读请求，并以每拍 16 像素的流水方式连续写入后显示缓冲。

| 仿真基准用例 | 优化前周期 | 优化后周期 | 周期降幅 | 算法输出一致性 |
| :--- | :---: | :---: | :---: | :---: |
| 640×480 全背景 ROI（处理 + 复制） | 57,600 周期 | **19,202 周期** | **-66.66%** | 307,200 像素全一致 |
| 128 像素弯折弱边链（44 连接像素 / 5 遍收敛） | 2,795 周期 | **2,442 周期** | **-12.63%** | 与 Python BFS 参考 100% 一致 |

> 注：上述周期仅计 Canny 处理与结果复制阶段（不含采集与场边界发布等待），用于衡量硬件处理内核效率。

### (2) 五类轮廓识别与显示稳定性控制
- 基于 Sobel 二值边缘的外接框、四边/角部覆盖率、径向与象限特征，在 `edge_shape.v` 中实现 **圆形、矩形、正方形、三角形（8 方向）、正立五角星** 五类轮廓识别。
- 设计时序防抖与跟踪模块（`edge_shape_track.v`）：新类别连续确认机制、1~2 像素绿框小抖动抑制（6 帧抖动输入 → 绿框坐标变化 `0` 次），内置 16×16 中文点阵字模独立渲染（`edge_shape_caption.v`）。
- 8 种显示模式支持按键及 Python 串口控制面板（115200 8N1）实时切换，内置 **8 帧权重渐变平滑切换**（`edge_mode_transition.v`）。

### (3) DDR3 四缓冲帧冻结与 AXI4 边界修复
- 在 `rtl/axi/axi4_ctrl.v` 中实现四缓冲区读写指针所有权隔离与帧冻结保护：修复同时发生读写换帧时遗漏更新 `last-completed` 指针的问题，并通过 `tb_axi_protocol.sv`、`tb_freeze.sv`、`tb_ddr_startup.sv` 完成校准前假握手与突发边界回归测试。

---

## 3. 八种显示模式

| 模式编号 | 模式名称 | 功能说明 |
| :---: | :--- | :--- |
| `0` | `SPLIT` | 左右同坐标系分屏：左原始灰度，右 Sobel 边缘 |
| `1` | `SOBEL` | 全屏 Sobel 二值边缘（支持阈值 8~1023 实时调节） |
| `2` | `OVERLAY` | 75% 亮度原图 + 纯红细线边缘叠加 + 绿色目标框 |
| `3` | `CANNY` | 中央 640×480 ROI 完整 Canny 边缘检测 |
| `4` | `RGB` | 原始彩色视频与目标框 |
| `5` | `GRAY` | 整数运算灰度图 |
| `6` | `MEDIAN` | 3×3 中值滤波后灰度图 |
| `7` | `SHAPE` | 五类轮廓识别 + 蓝色 ROI + 绿色识别框 + 中文结果 HUD |

---

## 4. 仿真效果预览（RTL 视频仿真输出）

> 以下三张图像由完整 RTL 视频测试平台（`sim/tb_video.sv`、`sim/tb_shape_labels.sv`）生成，用于核对叠加颜色、ROI 坐标、绿框与中文点阵渲染正确性（非相机实拍图）。

| 红边叠加模式 (`OVERLAY`) | 五类轮廓识别 (`SHAPE`) | 中英文 HUD 标签渲染 |
| :---: | :---: | :---: |
| ![Overlay Preview](./docs/images/preview_overlay.png) | ![Shape Preview](./docs/images/preview_shape.png) | ![Labels Preview](./docs/images/preview_shape_labels.png) |

---

## 5. Efinity 综合资源、时序与自动化验证汇总

目标器件：**Efinix Ti60F225 (C4)** ｜ 工具：**Efinity 2025.1.110**

| 类别 | 指标 | 实测结果 |
| :--- | :--- | :--- |
| **静态时序分析（STA）** | 全局最小 Setup / Hold 裕量 | **Setup +0.286 ns** / **Hold +0.026 ns**（无负裕量） |
| **图像处理像素域** | 目标约 74.4 MHz Setup 裕量 | **+2.970 ns** |
| **片上资源占用** | RAM10 / LUT4 / FF / DSP | **RAM10: 246/256**，LUT4: 13,203，FF: 7,448，DSP48: 36，DSP24: 10 |
| **自动化验证套件** | SystemVerilog + Python 参考模型 | **21 组自动化仿真全部 PASS**（含 34 场景轮廓正反例、24 项显示稳定检查、12,288 像素 Canny 逐像素对拍） |

完整验证日志与对比数据见：
- [`reports/VALIDATION.md`](./reports/VALIDATION.md)
- [`reports/tests_summary.log`](./reports/tests_summary.log)
- [`reports/edge_processing_comparison.json`](./reports/edge_processing_comparison.json)

---

## 6. 仓库目录结构

```text
ti60-fpga-edge-vision/
├── rtl/
│   ├── example_top.v              # 系统顶层集成
│   ├── edge/                      # 核心图像处理与控制 RTL（11 个模块）
│   │   ├── edge_window.v          # 3×3 同步行缓存窗口
│   │   ├── edge_median.v          # 9 像素 9 级并行中值滤波流水线
│   │   ├── edge_sobel.v           # 11-bit 有符号 Sobel 梯度与方向量化
│   │   ├── edge_pipeline.v        # 高斯平滑、NMS、多支路延迟对齐与叠加
│   │   ├── edge_canny_link.v      # 打包 BRAM 八邻域滞后连接、快速路径与双缓冲
│   │   ├── edge_shape.v           # 五类几何轮廓分类器
│   │   ├── edge_shape_track.v     # 识别结果连续确认与绿框防抖状态机
│   │   ├── edge_shape_caption.v   # 16×16 中文点阵字模渲染
│   │   ├── edge_mode_transition.v # 8 帧平滑渐变切换状态机
│   │   ├── edge_control.v         # 按键消抖与 UART 115200 命令解析
│   │   └── edge_hud.v             # 阈值与系统状态 HUD
│   └── axi/
│       ├── axi4_ctrl.v            # DDR3 四帧缓冲所有权管理与冻结调度
│       └── AXI4_AWARMux.v         # AXI4 读写地址通道仲裁器
├── sim/                           # 21 组 SystemVerilog 单元测试与集成测试平台
├── scripts/                       # Python 黄金参考模型、串口控制面板与回归脚本
│   ├── canny_reference.py         # 独立 Python Canny / 队列洪水填充参考实现
│   ├── shape_reference.py         # 几何形状测试激励生成器与参考判据
│   ├── serial_panel.py            # 中文 GUI 串口调试与模式切换面板
│   ├── serial_control.py          # 命令行串口控制工具
│   └── test.ps1                   # 自动化回归测试入口
├── docs/                          # 架构说明、优化分析、形状识别与稳定显示文档
└── reports/                       # 时序/资源验证报告与仿真汇总日志
```

---

## 7. 开源与版权声明

本工程基于易灵思 Ti60F225 开发板官方显示框架进行二次系统集成与算法开发。为遵循第三方 IP 许可要求，本仓库仅公开自研图像处理流水线、控制/调度逻辑、仿真测试平台、Python 参考模型与设计文档，不包含原厂加密 IP 与编译产物。

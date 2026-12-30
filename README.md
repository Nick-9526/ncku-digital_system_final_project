# Final-Project Big Two Card Game on DE10-Site (1 玩家 vs 3 規則型 AI)

## 1. 分工表

- **1. 譚嗣廷**
  - 負責模組：`LFSR_Random_Generator.v`、`Deck_Shuffler_and_Sorter.v`、`SevenSeg`
  - 負責內容：16-bit 亂數、52 張不重複發牌與 13 張排序 FSM、七段顯示器解碼
- **2. 朱明軒**
  - 負責模組：`Hand_Type_Validator.v`、`BigTwo_AI_Solver.v`
  - 負責內容：單張／對子／順子／葫蘆等牌型判斷與比大小、AI 最小合法壓制搜尋 FSM 與 0.8 秒停頓
- **3. 莊中鋕**
  - 負責模組：`BigTwo_Top.v`、`BigTwo_Main_Controller.v`、`LED`
  - 負責內容：4 人輪轉 FSM、連續 3 家 PASS 清桌與勝負判定、頂層接線（含按鍵去彈跳）與 Quartus 腳位整合、LED 狀態指示
- **4. 何卓倫**
  - 負責模組：`VGA_BigTwo_Renderer.v`
  - 負責內容：25 MHz 除頻與 640×480 同步時序、牌桌與手牌浮起、游標與 8×8 點陣字模／花色繪製

## 2. 專案目錄結構

```text
BigTwo_Verilog/
├── rtl/
│   ├── LFSR_Random_Generator.v       
│   ├── Deck_Shuffler_and_Sorter.v    
│   ├── SevenSeg.v                    
│   ├── Hand_Type_Validator.v         
│   ├── BigTwo_AI_Solver.v            
│   ├── BigTwo_Top.v                  
│   ├── BigTwo_Main_Controller.v      
│   ├── LED.v                         
│   └── VGA_BigTwo_Renderer.v         
├── tb/
│   ├── tb_Deck_Shuffler_and_Sorter.v 
│   ├── tb_Hand_Type_Validator.v      
│   ├── tb_BigTwo_AI_Solver.v         
│   └── tb_BigTwo_Top.v               
└── constraints/
    ├── DE10_Lite_BigTwo.qpf          # Quartus 專案檔
    ├── DE10_Lite_BigTwo.qsf          # DE10-Lite 腳位與裝置設定
    └── DE10_Lite_BigTwo.sdc          # 50 MHz / 25 MHz 時序約束
```

## 3. 統一 6-bit 撲克牌編碼

每張牌使用 6-bit 表示，數值大小直接對應大老二牌力順序：
- `[5:2]` 點數 ：`0=3, 1=4, 2=5, 3=6, 4=7, 5=8, 6=9, 7=10, 8=J, 9=Q, 10=K, 11=A, 12=2`
- `[1:0]` 花色 ：`0=♣ 梅花, 1=♦ 方塊, 2=♥ 紅心, 3=♠ 黑桃`
- `6'd0` = ♣3 (最小)、`6'd51` = ♠2 (最大)、`6'd63` = 空牌槽 (排序後自動靠右)

## 4. 板上 I/O 操作說明

- **開關 `SW[9:0]`**：
  - `SW[3:0]`：選擇手牌游標位置 (`0`~`12`)
  - `SW[8]`：`0` = 選牌模式（按 `KEY[1]` 勾選/取消該張牌）；`1` = 出牌模式（按 `KEY[1]` 送出已勾選牌組）
  - `SW[9]`：`1` = PASS 模式（按 `KEY[1]` 執行 PASS，自由出牌時不可 PASS）
- **按鍵 `KEY[1:0]`**：
  - `KEY[0]`：重新洗牌開新局
  - `KEY[1]`：確認勾選 / 出牌 / PASS
- **七段顯示器 `HEX5..HEX0`**：
  - `HEX5`：當前回合玩家 (`0`=玩家, `1..3`=AI, `E`=結束)
  - `HEX4`：游標位置 (`0`~`C`)
  - `HEX3..HEX0`：玩家 0 與 AI 1\~3 剩餘手牌數 (`0`\~`D`)
- **指示燈 `LEDR[9:0]`**：
  - `LEDR[3:0]`：當前回合座位 (One-hot)
  - `LEDR[4]`：出牌/PASS 模式指示
  - `LEDR[5]`：Free Lead (桌面清空可自由出牌)
  - `LEDR[6]`：非法操作警示
  - `LEDR[9]` / `LEDR[8:7]`：遊戲結束旗標 / 勝者編號

## 5. Quartus Prime 編譯與模擬步驟

1. 開啟 Quartus Prime，建立新專案並選擇 `MAX 10 (10M50DAF484C7G)`，匯入 `rtl/*.v` 與 `constraints/DE10_Lite_BigTwo.qsf`。
2. 確認 Top-Level Entity 設為 `BigTwo_Top`。
3. 執行 **Compile Design**，於 TimeQuest Timing Analyzer 確認無 Timing Violation 後燒錄 `.sof` 至 DE10-Lite。
4. ModelSim 單元模擬請將 `rtl/*.v` 與對應 `tb/*.v` 加入測試環境執行。

## 6. 模組間介面規格（Port 對齊參考）

全系統使用單一 50 MHz 時脈 `clk` 與低態重置 `rst_n`，手牌統一壓平為 `78-bit`（13 張 × 6-bit，第 0 張在 `[5:0]`），桌面/待測牌組壓平為 `30-bit`（5 張 × 6-bit）：

- **洗牌模組 (`Deck_Shuffler_and_Sorter`) ↔ 主控 (`BigTwo_Main_Controller`)**
  - 主控送出：`shuffle_start` (1-bit pulse)
  - 洗牌回傳：`shuffle_done` (1-bit)、`deal_p0_flat..deal_p3_flat` (各 78-bit)、`first_player` (2-bit，梅花 3 持有者)
- **牌型驗證 (`Hand_Type_Validator`) ↔ 主控**
  - 主控送出：`val_cards_flat` (30-bit)、`val_cnt` (3-bit)、`table_cards_flat` (30-bit)、`table_cnt` (3-bit)、`free_lead` (1-bit)
  - 驗證回傳：`val_is_legal` (1-bit，合法且壓得過桌面為 1)
- **AI 搜尋 (`BigTwo_AI_Solver`) ↔ 主控**
  - 主控送出：`ai_start` (1-bit pulse)、`ai_hand_flat` (78-bit)、`table_cards_flat` (30-bit)、`table_cnt` (3-bit)、`free_lead` (1-bit)
  - AI 回傳：`ai_done` (1-bit)、`ai_pass` (1-bit)、`ai_play_mask` (13-bit)、`ai_play_cards_flat` (30-bit)、`ai_play_cnt` (3-bit)
- **顯示模組 (`VGA_BigTwo_Renderer` / `SevenSeg` / `LED`) ← 主控**
  - 主控輸出：`p0_hand_flat` (78-bit)、`sel_mask` (13-bit)、`table_cards_flat` (30-bit)、`table_cnt` (3-bit)、`current_player` (2-bit)、`p0_cnt..p3_cnt` (各 4-bit)、`free_lead`、`illegal_alert`、`game_over`、`winner` (2-bit)

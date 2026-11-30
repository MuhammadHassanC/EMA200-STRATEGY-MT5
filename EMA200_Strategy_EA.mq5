//+------------------------------------------------------------------+
//|                                         EMA200_Strategy_EA.mq5   |
//|                            1-Minute 200 EMA Trading Strategy     |
//|                                                                  |
//|  Fully automated MT5 Expert Advisor implementing:                |
//|  - 200 EMA crossover with Conditions A, B, C                    |
//|  - Special candlestick patterns (Hammer, Inv Hammer, Shooting)  |
//|  - Dynamic SL buffer based on candle size                       |
//|  - Fixed monetary risk with auto lot sizing                     |
//|  - Cost-to-Cost (CTC) breakeven on candle close                 |
//|  - Automatic Support & Resistance detection                     |
//|  - 5-stage trading cycle with recovery logic                    |
//|  - Multiple configurable trading time windows                   |
//|  - State persistence across restarts                            |
//+------------------------------------------------------------------+
#property copyright "Muhammad Hassan"
#property link      "https://github.com/MuhammadHassanC/EMA200-STRATEGY-MT5"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>
#include <Trade\DealInfo.mqh>

//+------------------------------------------------------------------+
//| ENUMS                                                            |
//+------------------------------------------------------------------+
enum ENUM_CYCLE_STAGE
{
   STAGE_NORMAL_EMA    = 1,  // Stage 1: Normal EMA Trading (1:10 RR)
   STAGE_RECOVERY      = 2,  // Stage 2: Recovery Attempts
   STAGE_SR_TRADING    = 3,  // Stage 3: S/R Breakout Trading (1:5 RR)
   STAGE_SR_SUCCESS    = 4,  // Stage 4: S/R Won - Wait for EMA return
   STAGE_SR_FAIL       = 5   // Stage 5: S/R Failed - Wait for directional move
};

enum ENUM_RECOVERY_ORDER
{
   RECOVERY_ANY_ORDER  = 0,  // Whichever Signal Comes First (1 BUY + 1 SELL)
   RECOVERY_BUY_FIRST  = 1,  // BUY first, then SELL
   RECOVERY_SELL_FIRST = 2,  // SELL first, then BUY
   RECOVERY_OFF        = 3   // OFF (Disable Recovery)
};

enum ENUM_ENTRY_TYPE
{
   ENTRY_NONE          = 0,
   ENTRY_EMA_COND_A    = 1,
   ENTRY_EMA_COND_B    = 2,
   ENTRY_COND_C        = 3,
   ENTRY_SR_BREAKOUT   = 4,
   ENTRY_RECOVERY      = 5
};

enum ENUM_SIGNAL_DIR
{
   SIGNAL_NONE = 0,
   SIGNAL_BUY  = 1,
   SIGNAL_SELL = -1
};

//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                 |
//+------------------------------------------------------------------+

//--- General
input string         Sep0                = "=== General ===";              // ─────────────
input int            InpMagicNumber      = 200100;                         // Magic Number
input bool           InpEnableTrading    = true;                           // Enable Trading (ON/OFF)
input bool           InpShowSignalLabels = true;                           // Show BUY/SELL Signal Labels (ON/OFF)

//--- EMA
input string         Sep1                = "=== EMA Settings ===";         // ─────────────
input bool           InpEnableNormalEMA  = true;                           // Enable EMA Crossover (ON/OFF)
input bool           InpEnableCondA      = true;                           // Enable Condition A (ON/OFF)
input bool           InpEnableCondB      = true;                           // Enable Condition B (ON/OFF)
input bool           InpEnableBodyCrossRule = true;                        // Enable Body-EMA Cross Filter (ON/OFF)
input int            InpEMAPeriod        = 200;                            // EMA Period
input bool           InpShowEMAOnChart   = true;                           // Show 200 EMA On Chart (ON/OFF)

//--- Risk Management
input string         Sep2                = "=== Risk Management ===";      // ─────────────
input bool           InpEnableFixedRisk  = true;                           // Enable Fixed $ Risk Lot Sizing (ON/OFF)
input double         InpRiskAmount       = 10.0;                           // Fixed Risk Amount ($)
input double         InpFixedLotSize     = 0.01;                           // Fixed Lot Size (if Fixed Risk OFF)
input double         InpMaxLotSize       = 10.0;                           // Maximum Lot Size
input bool           InpSkipExceedingMinLot = true;                        // Skip Trade if Min Lot Exceeds Risk (ON/OFF)

//--- Stop Loss Buffer
input string         Sep3                = "=== SL Dynamic Buffer ===";    // ─────────────
input bool           InpEnableSLBuffer   = true;                           // Enable Dynamic SL Buffer (ON/OFF)
input double         InpSmallCandlePts   = 50.0;                           // Small Candle Threshold (points)
input double         InpLargeCandlePts   = 200.0;                          // Large Candle Threshold (points)
input double         InpBufferPctSmall   = 20.0;                           // Buffer % - Very Small Candle
input double         InpBufferPctMedium  = 10.0;                           // Buffer % - Medium Candle
input double         InpBufferPctLarge   = 5.0;                            // Buffer % - Very Large Candle

//--- CTC Breakeven
input string         Sep4                = "=== CTC Breakeven ===";        // ─────────────
input bool           InpEnableCTC        = true;                           // Enable CTC Breakeven (ON/OFF)
input double         InpCTC_RR           = 1.0;                            // CTC Trigger Risk-Reward Ratio

//--- Take Profit
input string         Sep5                = "=== Take Profit ===";          // ─────────────
input bool           InpEnableTP         = true;                           // Enable Take Profit (ON/OFF)
input double         InpNormalRR         = 10.0;                           // Normal EMA RR Target
input double         InpSR_RR            = 5.0;                            // S/R Breakout RR Target

//--- Candlestick Pattern Recognition
input string         Sep6                = "=== Candlestick Patterns ==="; // ─────────────
input bool           InpEnableCondC      = true;                           // Enable Condition C Patterns (ON/OFF)
input double         InpMinWickBodyRatio = 2.0;                            // Min Wick-to-Body Ratio
input double         InpMaxSmallWickPct  = 30.0;                           // Max Opposite Wick (% of range)
input double         InpMaxBodyPctRange  = 40.0;                           // Max Body (% of range) for pattern

//--- Support & Resistance
input string         Sep7                = "=== S/R Detection ===";        // ─────────────
input bool           InpEnableSR         = true;                           // Enable S/R Breakout Mode (ON/OFF)
input bool           InpEnableSRVolFilter= true;                           // Enable S/R Volume Filter (ON/OFF)
input int            InpSwingStrength    = 5;                              // Swing Lookback Bars (each side)
input int            InpSR_Lookback      = 200;                            // S/R Detection Lookback Bars
input double         InpSR_ClusterPts    = 50.0;                           // Cluster Distance (points)
input int            InpMinTouches       = 2;                              // Min Touches for S/R Level
input double         InpBreakoutBodyPct  = 60.0;                           // Min Body % for Breakout Candle
input double         InpVolMultiplier    = 1.5;                            // Volume Multiplier for Breakout
input int            InpVolAvgPeriod     = 20;                             // Volume Average Period

//--- Recovery
input string         Sep8                = "=== Recovery Settings ===";    // ─────────────
input bool           InpEnableRecovery   = false;                          // Enable Recovery Mode (ON/OFF)
input ENUM_RECOVERY_ORDER InpRecoveryOrder = RECOVERY_ANY_ORDER;           // Recovery Order

//--- Trading Time Windows
input string         Sep9                = "=== Time Window Master ===";   // ─────────────
input bool           InpEnableTimeWindows= false;                          // Enable Time Windows Filter (ON/OFF)
input string         Sep9_1              = "=== Time Window 1 ===";        // ─────────────
input bool           InpWin1Enable       = false;                          // Window 1 Enable (ON/OFF)
input int            InpWin1StartHour    = 6;                              // Window 1 Start Hour
input int            InpWin1StartMin     = 0;                              // Window 1 Start Minute
input int            InpWin1EndHour      = 10;                             // Window 1 End Hour
input int            InpWin1EndMin       = 0;                              // Window 1 End Minute

input string         Sep10               = "=== Time Window 2 ===";        // ─────────────
input bool           InpWin2Enable       = false;                          // Window 2 Enable (ON/OFF)
input int            InpWin2StartHour    = 13;                             // Window 2 Start Hour
input int            InpWin2StartMin     = 0;                              // Window 2 Start Minute
input int            InpWin2EndHour      = 15;                             // Window 2 End Hour
input int            InpWin2EndMin       = 0;                              // Window 2 End Minute

input string         Sep11               = "=== Time Window 3 ===";        // ─────────────
input bool           InpWin3Enable       = false;                          // Window 3 Enable (ON/OFF)
input int            InpWin3StartHour    = 20;                             // Window 3 Start Hour
input int            InpWin3StartMin     = 0;                              // Window 3 Start Minute
input int            InpWin3EndHour      = 22;                             // Window 3 End Hour
input int            InpWin3EndMin       = 0;                              // Window 3 End Minute

//--- Directional Move Detection (Stage 5)
input string         Sep12               = "=== Directional Detection ===";// ─────────────
input bool           InpEnableDirDetection = true;                         // Enable Directional Detection (ON/OFF)
input int            InpDirSwingLookback = 3;                              // Swing Lookback for Direction
input int            InpDirMinSwings     = 3;                              // Min Consecutive Swing Points
input int            InpDirScanBars      = 50;                             // Bars to Scan for Direction

//--- Time Reference
input string         Sep13               = "=== Time Reference ===";       // ─────────────
input bool           InpUseServerTime    = true;                           // Use Server Time (true=Server, false=Local)

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                 |
//+------------------------------------------------------------------+

//--- Indicator handle
int g_emaHandle = INVALID_HANDLE;

//--- Trade objects
CTrade         g_trade;
CPositionInfo  g_posInfo;
CSymbolInfo    g_symInfo;
CDealInfo      g_dealInfo;

//--- Bar tracking
datetime g_lastBarTime = 0;

//--- Cycle state
ENUM_CYCLE_STAGE g_cycleStage = STAGE_NORMAL_EMA;

//--- Recovery state
bool g_recoveryBuyDone    = false;
bool g_recoverySellDone   = false;
bool g_recoveryBuySuccess = false;
bool g_recoverySellSuccess= false;

//--- Condition C state machine
int      g_condC_state     = 0;    // 0=idle, 1=pattern found, 2=cross candle, 3=ready
int      g_condC_direction = 0;    // 1=buy, -1=sell
datetime g_condC_patternTime = 0;
datetime g_condC_crossTime   = 0;

//--- Current position tracking
ulong    g_currentTicket   = 0;
ulong    g_currentPosId    = 0;
double   g_entryPrice      = 0;
double   g_currentSL       = 0;
double   g_currentTP       = 0;
bool     g_ctcApplied      = false;
ENUM_ENTRY_TYPE g_entryType = ENTRY_NONE;
double   g_slDistance       = 0;   // SL distance at entry for RR calculations

//--- Signal dedup
datetime g_lastSignalBar   = 0;
datetime g_lastCtcCheckBar = 0;

//--- S/R levels
double   g_resistanceLevel = 0;
double   g_supportLevel    = 0;
bool     g_srLevelsValid   = false;

//--- S/R trade tracking for Stage 4/5
double   g_srTradeEntry    = 0;

//--- State file name
string   g_stateFile       = "";

//--- Symbol specs cached
double   g_point     = 0;
double   g_tickSize  = 0;
double   g_tickValue = 0;
double   g_lotMin    = 0;
double   g_lotMax    = 0;
double   g_lotStep   = 0;
int      g_digits    = 0;

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Create EMA handle on M1
   g_emaHandle = iMA(_Symbol, PERIOD_M1, InpEMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(g_emaHandle == INVALID_HANDLE)
   {
      PrintFormat("ERROR: Failed to create EMA(%d) handle. Error=%d", InpEMAPeriod, GetLastError());
      return INIT_FAILED;
   }

   //--- Display EMA on chart
   if(InpShowEMAOnChart)
   {
      if(!ChartIndicatorAdd(0, 0, g_emaHandle))
         PrintFormat("NOTICE: Could not attach EMA to chart (Error=%d).", GetLastError());
      else
         Print("200 EMA successfully attached to chart.");
   }

   //--- Initialize trade object
   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(10);
   g_trade.SetTypeFilling(GetSupportedFillingMode());

   //--- Cache symbol info
   if(!g_symInfo.Name(_Symbol))
   {
      Print("ERROR: Failed to initialize symbol info");
      return INIT_FAILED;
   }
   g_symInfo.Refresh();

   g_point    = g_symInfo.Point();
   g_tickSize = g_symInfo.TickSize();
   g_tickValue= g_symInfo.TickValue();
   g_lotMin   = g_symInfo.LotsMin();
   g_lotMax   = g_symInfo.LotsMax();
   g_lotStep  = g_symInfo.LotsStep();
   g_digits   = g_symInfo.Digits();

   if(g_tickSize <= 0 || g_tickValue <= 0 || g_lotMin <= 0)
   {
      PrintFormat("ERROR: Invalid symbol specs. TickSize=%.8f TickValue=%.5f LotMin=%.4f",
                  g_tickSize, g_tickValue, g_lotMin);
      return INIT_FAILED;
   }

   //--- Clamp max lot
   if(InpMaxLotSize > 0 && InpMaxLotSize < g_lotMax)
      g_lotMax = InpMaxLotSize;

   //--- State file name (unique per magic + symbol)
   g_stateFile = StringFormat("EMA200_STATE_%d_%s.txt", InpMagicNumber, _Symbol);

   //--- Load persisted state (skip in Strategy Tester so each test starts clean)
   if(!MQLInfoInteger(MQL_TESTER))
      LoadState();

   //--- If Recovery was turned OFF, do not stay stuck in Recovery stage
   if((!InpEnableRecovery || InpRecoveryOrder == RECOVERY_OFF) && g_cycleStage == STAGE_RECOVERY)
      g_cycleStage = STAGE_NORMAL_EMA;

   //--- If S/R mode was turned OFF, reset S/R stages to Normal EMA
   if(!InpEnableSR && (g_cycleStage == STAGE_SR_TRADING || g_cycleStage == STAGE_SR_SUCCESS || g_cycleStage == STAGE_SR_FAIL))
      g_cycleStage = STAGE_NORMAL_EMA;

   //--- Check for existing open position
   ScanExistingPosition();

   //--- Timeframe warning
   if(Period() != PERIOD_M1)
      Print("WARNING: Chart timeframe is not M1. EA uses M1 data internally.");

   //--- Set timer for periodic state saves (every 60 seconds)
   EventSetTimer(60);

   PrintFormat("EMA200 EA initialized. Magic=%d Symbol=%s Stage=%d",
               InpMagicNumber, _Symbol, (int)g_cycleStage);

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   SaveState();
   EventKillTimer();

   //--- Remove EMA from chart if attached
   if(InpShowEMAOnChart)
   {
      int total = ChartIndicatorsTotal(0, 0);
      for(int i = total - 1; i >= 0; i--)
      {
         string name = ChartIndicatorName(0, 0, i);
         if(StringFind(name, "EMA(" + IntegerToString(InpEMAPeriod) + ")") >= 0 ||
            StringFind(name, "Moving Average") >= 0)
         {
            ChartIndicatorDelete(0, 0, name);
            break;
         }
      }
   }

   if(g_emaHandle != INVALID_HANDLE)
   {
      IndicatorRelease(g_emaHandle);
      g_emaHandle = INVALID_HANDLE;
   }

   if(reason == REASON_REMOVE && !MQLInfoInteger(MQL_TESTER))
      ObjectsDeleteAll(0, StringFormat("EMA200_SIG_%d_", InpMagicNumber));

   Comment("");
   PrintFormat("EMA200 EA deinitialized. Reason=%d Stage=%d", reason, (int)g_cycleStage);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!InpEnableTrading) return;

   //--- Refresh symbol data
   g_symInfo.Refresh();
   g_symInfo.RefreshRates();

   //--- Always manage existing positions (even outside time windows)
   if(g_currentTicket > 0)
   {
      ManageOpenPosition();
   }

   //--- Check if the previously tracked position has closed
   if(g_currentTicket > 0 && !IsPositionOpen(g_currentTicket))
   {
      OnPositionClosed();
   }

   //--- Process signals only on new completed bar
   if(!IsNewBar()) return;

   //--- If we have an open position, skip new signals
   if(g_currentTicket > 0) return;

   //--- Get M1 candle data and EMA values
   MqlRates rates[];
   double   emaValues[];
   int barsNeeded = MathMax(InpSR_Lookback + InpSwingStrength + 20, InpEMAPeriod + 100);

   ArraySetAsSeries(rates, true);
   ArraySetAsSeries(emaValues, true);

   int copied = CopyRates(_Symbol, PERIOD_M1, 0, barsNeeded, rates);
   if(copied < barsNeeded)
   {
      PrintFormat("WARNING: Only %d bars copied, need %d", copied, barsNeeded);
      if(copied < InpEMAPeriod + 10) return;
   }

   int emaCopied = CopyBuffer(g_emaHandle, 0, 0, barsNeeded, emaValues);
   if(emaCopied < 10)
   {
      Print("WARNING: EMA buffer not ready");
      return;
   }

   //--- Update S/R levels periodically if enabled
   if(InpEnableSR)
      UpdateSRLevels(rates, emaValues, copied);

   //--- Route based on cycle stage
   switch(g_cycleStage)
   {
      case STAGE_NORMAL_EMA:
      case STAGE_RECOVERY:
         ProcessEMASignals(rates, emaValues, copied);
         break;

      case STAGE_SR_TRADING:
         ProcessSRBreakout(rates, emaValues, copied);
         break;

      case STAGE_SR_SUCCESS:
         CheckPriceReturnToEMA(rates, emaValues);
         break;

      case STAGE_SR_FAIL:
         CheckDirectionalMove(rates, emaValues, copied);
         break;
   }

   //--- Update chart display
   UpdateChartComment();
}

//+------------------------------------------------------------------+
//| NEW BAR DETECTION                                                |
//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime currentBarTime = 0;
   datetime barTimes[];
   ArraySetAsSeries(barTimes, true);

   if(CopyTime(_Symbol, PERIOD_M1, 0, 1, barTimes) < 1)
      return false;

   currentBarTime = barTimes[0];

   if(currentBarTime == g_lastBarTime)
      return false;

   g_lastBarTime = currentBarTime;
   return true;
}

//+------------------------------------------------------------------+
//| TIME WINDOW CHECK                                                |
//+------------------------------------------------------------------+
bool IsWithinTradingWindow()
{
   if(!InpEnableTimeWindows) return true;

   MqlDateTime dt;
   if(InpUseServerTime)
      TimeToStruct(TimeCurrent(), dt);
   else
      TimeToStruct(TimeLocal(), dt);

   int currentMinutes = dt.hour * 60 + dt.min;

   //--- Check each enabled window
   if(InpWin1Enable && IsInWindow(currentMinutes, InpWin1StartHour, InpWin1StartMin, InpWin1EndHour, InpWin1EndMin))
      return true;

   if(InpWin2Enable && IsInWindow(currentMinutes, InpWin2StartHour, InpWin2StartMin, InpWin2EndHour, InpWin2EndMin))
      return true;

   if(InpWin3Enable && IsInWindow(currentMinutes, InpWin3StartHour, InpWin3StartMin, InpWin3EndHour, InpWin3EndMin))
      return true;

   //--- If no windows are enabled, allow trading always
   if(!InpWin1Enable && !InpWin2Enable && !InpWin3Enable)
      return true;

   return false;
}

//+------------------------------------------------------------------+
//| Check if time is within a window (supports midnight crossing)    |
//+------------------------------------------------------------------+
bool IsInWindow(int currentMin, int startH, int startM, int endH, int endM)
{
   int startMin = startH * 60 + startM;
   int endMin   = endH * 60 + endM;

   if(startMin <= endMin)
   {
      //--- Normal window (e.g., 06:00 - 10:00)
      return (currentMin >= startMin && currentMin < endMin);
   }
   else
   {
      //--- Midnight crossing (e.g., 22:00 - 02:00)
      return (currentMin >= startMin || currentMin < endMin);
   }
}

//+------------------------------------------------------------------+
//| CHECK IF OUR POSITION IS OPEN                                    |
//+------------------------------------------------------------------+
bool IsPositionOpen(ulong ticket)
{
   if(ticket == 0) return false;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(g_posInfo.SelectByIndex(i))
      {
         if(g_posInfo.Ticket() == ticket &&
            g_posInfo.Magic()  == InpMagicNumber &&
            g_posInfo.Symbol() == _Symbol)
         {
            return true;
         }
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| SCAN FOR EXISTING POSITION ON INIT                               |
//+------------------------------------------------------------------+
void ScanExistingPosition()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(g_posInfo.SelectByIndex(i))
      {
         if(g_posInfo.Magic()  == InpMagicNumber &&
            g_posInfo.Symbol() == _Symbol)
         {
            g_currentTicket = g_posInfo.Ticket();
            g_currentPosId  = (ulong)g_posInfo.Identifier();
            g_entryPrice    = g_posInfo.PriceOpen();
            g_currentSL     = g_posInfo.StopLoss();
            g_currentTP     = g_posInfo.TakeProfit();

            //--- Determine if CTC was already applied
            if(g_currentSL > 0)
            {
               double diff = MathAbs(g_currentSL - g_entryPrice);
               if(diff < g_point * 2)
                  g_ctcApplied = true;
            }

            PrintFormat("Found existing position. Ticket=%I64u PosID=%I64u Entry=%.5f SL=%.5f TP=%.5f",
                        g_currentTicket, g_currentPosId, g_entryPrice, g_currentSL, g_currentTP);
            return;
         }
      }
   }

   //--- No existing position
   g_currentTicket = 0;
   g_currentPosId  = 0;
}

//+------------------------------------------------------------------+
//| MANAGE OPEN POSITION (CTC, monitoring)                           |
//+------------------------------------------------------------------+
void ManageOpenPosition()
{
   //--- Verify position still exists
   if(!IsPositionOpen(g_currentTicket)) return;

   //--- Select position
   if(!PositionSelectByTicket(g_currentTicket)) return;

   //--- CTC Breakeven Management
   if(InpEnableCTC && !g_ctcApplied && g_slDistance > 0)
   {
      CheckCTCBreakeven();
   }
}

//+------------------------------------------------------------------+
//| CTC BREAKEVEN CHECK                                              |
//+------------------------------------------------------------------+
void CheckCTCBreakeven()
{
   if(!PositionSelectByTicket(g_currentTicket)) return;

   long posType = PositionGetInteger(POSITION_TYPE);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentSL = PositionGetDouble(POSITION_SL);
   double currentTP = PositionGetDouble(POSITION_TP);

   //--- Calculate CTC target price
   double ctcDistance = g_slDistance * InpCTC_RR;
   double ctcTarget = 0;

   if(posType == POSITION_TYPE_BUY)
      ctcTarget = openPrice + ctcDistance;
   else
      ctcTarget = openPrice - ctcDistance;

   //--- Check completed candle (bar[1]) close against CTC target (evaluate once per bar)
   MqlRates bar[];
   ArraySetAsSeries(bar, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, 2, bar) < 2) return;

   if(bar[1].time == g_lastCtcCheckBar) return;
   g_lastCtcCheckBar = bar[1].time;

   bool ctcTriggered = false;

   if(posType == POSITION_TYPE_BUY)
      ctcTriggered = (bar[1].close >= ctcTarget);
   else
      ctcTriggered = (bar[1].close <= ctcTarget);

   if(!ctcTriggered) return;

   //--- Move SL to entry price (never backwards)
   double newSL = NormalizeDouble(openPrice, g_digits);

   //--- Ensure we never move SL backwards
   if(posType == POSITION_TYPE_BUY)
   {
      if(currentSL > 0 && newSL < currentSL) return; // Don't move backwards
   }
   else
   {
      if(currentSL > 0 && newSL > currentSL) return; // Don't move backwards
   }

   //--- Modify position
   if(g_trade.PositionModify(g_currentTicket, newSL, currentTP))
   {
      g_ctcApplied = true;
      g_currentSL = newSL;
      PrintFormat("CTC Breakeven applied. Ticket=%d NewSL=%.5f", g_currentTicket, newSL);
      SaveState();
   }
   else
   {
      PrintFormat("ERROR: CTC modify failed. Error=%d", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| ON POSITION CLOSED                                               |
//+------------------------------------------------------------------+
void OnPositionClosed()
{
   PrintFormat("Position closed. Ticket=%I64u PosID=%I64u Entry=%.5f Stage=%d",
               g_currentTicket, g_currentPosId, g_entryPrice, (int)g_cycleStage);

   //--- Determine how the position closed
   bool closedBySL = false;
   bool closedByTP = false;
   DetermineCloseReason(g_currentPosId, closedBySL, closedByTP);

   //--- Determine success/failure
   bool isFailure = false;
   bool isSuccess = false;

   if(closedByTP)
   {
      isSuccess = true;
      PrintFormat("Position closed by TP. Success.");
   }
   else if(closedBySL)
   {
      if(g_ctcApplied)
      {
         //--- CTC exit is NOT classified as a failed SL trade
         PrintFormat("Position closed by CTC breakeven SL. Neutral.");
         isFailure = false;
         isSuccess = false;
      }
      else
      {
         isFailure = true;
         PrintFormat("Position closed by SL. Failure.");
      }
   }
   else
   {
      //--- Closed by other means (manual, etc.)
      PrintFormat("Position closed by other means. Neutral.");
   }

   //--- Update cycle stage based on result
   UpdateCycleOnClose(isSuccess, isFailure);

   //--- Reset position tracking
   g_currentTicket = 0;
   g_currentPosId  = 0;
   g_entryPrice    = 0;
   g_currentSL     = 0;
   g_currentTP     = 0;
   g_ctcApplied    = false;
   g_slDistance     = 0;
   g_entryType     = ENTRY_NONE;
   g_lastSignalBar = 0;
   g_lastCtcCheckBar = 0;

   SaveState();
}

//+------------------------------------------------------------------+
//| DETERMINE CLOSE REASON FROM DEAL HISTORY                         |
//+------------------------------------------------------------------+
void DetermineCloseReason(ulong posId, bool &bySL, bool &byTP)
{
   bySL = false;
   byTP = false;

   bool selected = false;
   if(posId > 0)
      selected = HistorySelectByPosition(posId);

   if(!selected)
   {
      datetime from = TimeCurrent() - 86400; // Last 24 hours
      datetime to   = TimeCurrent() + 60;
      HistorySelect(from, to);
   }

   int totalDeals = HistoryDealsTotal();

   for(int i = totalDeals - 1; i >= 0; i--)
   {
      ulong dealTicket = HistoryDealGetTicket(i);
      if(dealTicket == 0) continue;

      //--- Check if this deal is related to our EA
      long dealMagic = HistoryDealGetInteger(dealTicket, DEAL_MAGIC);
      string dealSymbol = HistoryDealGetString(dealTicket, DEAL_SYMBOL);
      long dealEntry = HistoryDealGetInteger(dealTicket, DEAL_ENTRY);

      if(dealMagic != InpMagicNumber || dealSymbol != _Symbol) continue;
      if(dealEntry != DEAL_ENTRY_OUT && dealEntry != DEAL_ENTRY_INOUT) continue;

      long reason = HistoryDealGetInteger(dealTicket, DEAL_REASON);

      if(reason == DEAL_REASON_SL)
         bySL = true;
      else if(reason == DEAL_REASON_TP)
         byTP = true;

      return;
   }
}

//+------------------------------------------------------------------+
//| UPDATE CYCLE STAGE ON POSITION CLOSE                             |
//+------------------------------------------------------------------+
void UpdateCycleOnClose(bool isSuccess, bool isFailure)
{
   switch(g_cycleStage)
   {
      case STAGE_NORMAL_EMA:
         if(isFailure)
         {
            if(InpEnableRecovery && InpRecoveryOrder != RECOVERY_OFF)
            {
               //--- Move to recovery
               g_cycleStage = STAGE_RECOVERY;
               g_recoveryBuyDone = false;
               g_recoverySellDone = false;
               g_recoveryBuySuccess = false;
               g_recoverySellSuccess = false;
               PrintFormat("CYCLE: Normal EMA failed -> RECOVERY");
            }
            else
            {
               PrintFormat("CYCLE: Normal EMA failed (Recovery OFF -> staying in NORMAL EMA)");
            }
         }
         //--- If success or neutral (CTC), stay in normal EMA
         break;

      case STAGE_RECOVERY:
         if(g_entryType == ENTRY_RECOVERY)
         {
            //--- Determine which recovery attempt this was using position ID
            long posType = -1;
            bool selected = false;
            if(g_currentPosId > 0)
               selected = HistorySelectByPosition(g_currentPosId);

            if(!selected)
            {
               datetime from2 = TimeCurrent() - 86400;
               datetime to2   = TimeCurrent() + 60;
               HistorySelect(from2, to2);
            }

            for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
            {
               ulong dt = HistoryDealGetTicket(i);
               if(dt == 0) continue;
               if(HistoryDealGetInteger(dt, DEAL_MAGIC) != InpMagicNumber) continue;
               if(HistoryDealGetString(dt, DEAL_SYMBOL) != _Symbol) continue;
               if(HistoryDealGetInteger(dt, DEAL_ENTRY) == DEAL_ENTRY_IN)
               {
                  posType = HistoryDealGetInteger(dt, DEAL_TYPE);
                  break;
               }
            }

            if(posType == DEAL_TYPE_BUY)
            {
               g_recoveryBuyDone = true;
               g_recoveryBuySuccess = isSuccess;
            }
            else if(posType == DEAL_TYPE_SELL)
            {
               g_recoverySellDone = true;
               g_recoverySellSuccess = isSuccess;
            }

            //--- If a recovery succeeds, reset to normal
            if(isSuccess)
            {
               ResetCycleToNormal();
               PrintFormat("CYCLE: Recovery succeeded -> NORMAL EMA");
            }
            else if(g_recoveryBuyDone && g_recoverySellDone)
            {
               //--- Both recovery attempts failed
               if(InpEnableSR)
               {
                  g_cycleStage = STAGE_SR_TRADING;
                  PrintFormat("CYCLE: Both recoveries failed -> S/R TRADING");
               }
               else
               {
                  PrintFormat("CYCLE: Both recoveries failed (S/R OFF -> resetting to NORMAL EMA)");
                  ResetCycleToNormal();
               }
            }
         }
         break;

      case STAGE_SR_TRADING:
         if(isSuccess)
         {
            g_cycleStage = STAGE_SR_SUCCESS;
            g_srTradeEntry = g_entryPrice;
            PrintFormat("CYCLE: S/R trade succeeded -> WAIT FOR EMA RETURN");
         }
         else if(isFailure)
         {
            g_cycleStage = STAGE_SR_FAIL;
            PrintFormat("CYCLE: S/R trade failed -> WAIT FOR DIRECTIONAL MOVE");
         }
         break;

      case STAGE_SR_SUCCESS:
      case STAGE_SR_FAIL:
         //--- These stages don't trade, shouldn't have closures
         break;
   }
}

//+------------------------------------------------------------------+
//| RESET CYCLE TO NORMAL                                            |
//+------------------------------------------------------------------+
void ResetCycleToNormal()
{
   g_cycleStage = STAGE_NORMAL_EMA;
   g_recoveryBuyDone = false;
   g_recoverySellDone = false;
   g_recoveryBuySuccess = false;
   g_recoverySellSuccess = false;
   g_condC_state = 0;
   g_condC_direction = 0;
   PrintFormat("CYCLE: Reset to NORMAL EMA trading");
   SaveState();
}

//+------------------------------------------------------------------+
//| PROCESS EMA SIGNALS (Stages 1 & 2)                              |
//+------------------------------------------------------------------+
void ProcessEMASignals(const MqlRates &rates[], const double &emaValues[], int barCount)
{
   //--- Block new entries outside trading windows
   if(!IsWithinTradingWindow()) return;

   //--- Dedup: don't re-signal on the same bar
   if(rates[1].time == g_lastSignalBar) return;

   //--- Update Condition C state machine first (if enabled)
   if(InpEnableCondC)
   {
      UpdateConditionC(rates, emaValues);

      //--- Check Condition C first (has its own independent sequence)
      if(g_condC_state == 3)
      {
         ENUM_SIGNAL_DIR condC_dir = (g_condC_direction == 1) ? SIGNAL_BUY : SIGNAL_SELL;
         ENUM_ENTRY_TYPE condC_type = ENTRY_COND_C;

         //--- In recovery mode, check if this direction is allowed
         if(g_cycleStage == STAGE_RECOVERY)
         {
            if(!IsRecoveryDirectionAllowed(condC_dir)) 
            {
               g_condC_state = 0;
               return;
            }
            condC_type = ENTRY_RECOVERY;
         }

         ExecuteSignal(condC_dir, rates, emaValues, condC_type);
         g_condC_state = 0;
         return;
      }
   }
   else
   {
      g_condC_state = 0;
   }

   //--- Check normal EMA crossover (if enabled)
   if(!InpEnableNormalEMA) return;

   ENUM_SIGNAL_DIR crossDir = SIGNAL_NONE;
   ENUM_ENTRY_TYPE entryType = ENTRY_NONE;

   if(DetectBullishCrossover(rates, emaValues, entryType))
      crossDir = SIGNAL_BUY;
   else if(DetectBearishCrossover(rates, emaValues, entryType))
      crossDir = SIGNAL_SELL;

   if(crossDir == SIGNAL_NONE) return;

   //--- In recovery, check direction allowance
   if(g_cycleStage == STAGE_RECOVERY)
   {
      if(!IsRecoveryDirectionAllowed(crossDir)) return;
      entryType = ENTRY_RECOVERY;
   }

   ExecuteSignal(crossDir, rates, emaValues, entryType);
}

//+------------------------------------------------------------------+
//| DETECT BULLISH CROSSOVER (Conditions A & B)                      |
//+------------------------------------------------------------------+
bool DetectBullishCrossover(const MqlRates &rates[], const double &emaValues[],
                            ENUM_ENTRY_TYPE &entryType)
{
   //--- rates[1] = last completed bar (crossover candidate)
   //--- rates[2] = bar before crossover
   if(ArraySize(rates) < 4 || ArraySize(emaValues) < 4) return false;

   double ema1 = emaValues[1];
   double ema2 = emaValues[2];
   double tol  = g_point * 0.5;

   //--- Crossover check: previous close at/below EMA, current close above EMA
   if(!(rates[2].close <= ema2 && rates[1].close > ema1))
      return false;

   //--- Body must touch or cross the EMA (not wick-only)
   if(InpEnableBodyCrossRule)
   {
      double bodyBottom = MathMin(rates[1].open, rates[1].close);
      if(bodyBottom > ema1 + tol)
         return false;  // Entire body above EMA => only wick crossed below, invalid
   }

   //--- Condition A: Previous candle is Green
   if(InpEnableCondA && rates[2].close > rates[2].open)
   {
      entryType = ENTRY_EMA_COND_A;
      return true;
   }

   //--- Condition B: Midpoint of crossover candle >= EMA
   if(InpEnableCondB)
   {
      double midpoint = (rates[1].high + rates[1].low) / 2.0;
      if(midpoint >= ema1)
      {
         entryType = ENTRY_EMA_COND_B;
         return true;
      }
   }

   return false;  // Neither A nor B satisfied (C handled separately)
}

//+------------------------------------------------------------------+
//| DETECT BEARISH CROSSOVER (Conditions A & B)                      |
//+------------------------------------------------------------------+
bool DetectBearishCrossover(const MqlRates &rates[], const double &emaValues[],
                            ENUM_ENTRY_TYPE &entryType)
{
   if(ArraySize(rates) < 4 || ArraySize(emaValues) < 4) return false;

   double ema1 = emaValues[1];
   double ema2 = emaValues[2];
   double tol  = g_point * 0.5;

   //--- Crossover check: previous close at/above EMA, current close below EMA
   if(!(rates[2].close >= ema2 && rates[1].close < ema1))
      return false;

   //--- Body must touch or cross the EMA (not wick-only)
   if(InpEnableBodyCrossRule)
   {
      double bodyTop = MathMax(rates[1].open, rates[1].close);
      if(bodyTop < ema1 - tol)
         return false;  // Entire body below EMA => only wick crossed above, invalid
   }

   //--- Condition A: Previous candle is Red
   if(InpEnableCondA && rates[2].close < rates[2].open)
   {
      entryType = ENTRY_EMA_COND_A;
      return true;
   }

   //--- Condition B: Midpoint of crossover candle <= EMA
   if(InpEnableCondB)
   {
      double midpoint = (rates[1].high + rates[1].low) / 2.0;
      if(midpoint <= ema1)
      {
         entryType = ENTRY_EMA_COND_B;
         return true;
      }
   }

   return false;
}

//+------------------------------------------------------------------+
//| CANDLESTICK PATTERN RECOGNITION                                  |
//+------------------------------------------------------------------+
bool IsHammer(const MqlRates &bar)
{
   double range = bar.high - bar.low;
   if(range <= 0) return false;

   double body = MathAbs(bar.close - bar.open);
   if(body <= 0) return false;

   //--- Body must be small relative to range
   if((body / range) * 100.0 > InpMaxBodyPctRange) return false;

   double bodyTop    = MathMax(bar.open, bar.close);
   double bodyBottom = MathMin(bar.open, bar.close);

   double upperWick = bar.high - bodyTop;
   double lowerWick = bodyBottom - bar.low;

   //--- Hammer: long lower wick, small upper wick
   if(lowerWick < body * InpMinWickBodyRatio) return false;
   if((upperWick / range) * 100.0 > InpMaxSmallWickPct) return false;

   return true;
}

bool IsInvertedHammer(const MqlRates &bar)
{
   double range = bar.high - bar.low;
   if(range <= 0) return false;

   double body = MathAbs(bar.close - bar.open);
   if(body <= 0) return false;

   if((body / range) * 100.0 > InpMaxBodyPctRange) return false;

   double bodyTop    = MathMax(bar.open, bar.close);
   double bodyBottom = MathMin(bar.open, bar.close);

   double upperWick = bar.high - bodyTop;
   double lowerWick = bodyBottom - bar.low;

   //--- Inverted Hammer: long upper wick, small lower wick
   if(upperWick < body * InpMinWickBodyRatio) return false;
   if((lowerWick / range) * 100.0 > InpMaxSmallWickPct) return false;

   return true;
}

bool IsShootingStar(const MqlRates &bar)
{
   //--- Shooting star has the same shape as inverted hammer
   //--- (small body near low, long upper shadow)
   //--- Context determines interpretation; for pattern detection, same logic
   return IsInvertedHammer(bar);
}

bool IsSpecialPattern(const MqlRates &bar)
{
   return IsHammer(bar) || IsInvertedHammer(bar);
}

//+------------------------------------------------------------------+
//| UPDATE CONDITION C STATE MACHINE                                 |
//+------------------------------------------------------------------+
void UpdateConditionC(const MqlRates &rates[], const double &emaValues[])
{
   //--- State machine for Condition C sequence
   //--- State 0: Looking for special pattern
   //--- State 1: Pattern found, waiting for cross candle
   //--- State 2: Cross candle found, waiting for confirmation candle
   //--- State 3: Ready to execute

   if(ArraySize(rates) < 5 || ArraySize(emaValues) < 5) return;

   switch(g_condC_state)
   {
      case 0: // Looking for special pattern
      {
         //--- Check bar[1] for pattern
         if(IsSpecialPattern(rates[1]))
         {
            g_condC_state = 1;
            g_condC_patternTime = rates[1].time;
            g_condC_direction = 0; // Direction determined by next candle
            PrintFormat("CondC: Pattern detected at %s", TimeToString(rates[1].time));
         }
         break;
      }

      case 1: // Pattern found, waiting for cross candle
      {
         //--- bar[1] should be the candle after the pattern
         //--- Verify timing: bar[2] should be the pattern candle
         if(rates[2].time != g_condC_patternTime)
         {
            g_condC_state = 0;
            if(IsSpecialPattern(rates[1]))
            {
               g_condC_state = 1;
               g_condC_patternTime = rates[1].time;
               g_condC_direction = 0;
               PrintFormat("CondC: Pattern detected at %s", TimeToString(rates[1].time));
            }
            break;
         }

         double ema1 = emaValues[1];
         double ema2 = emaValues[2];

         //--- Bullish cross: Green candle crossing from at/below EMA to close above EMA
         bool bullishCross = (rates[1].close > rates[1].open) &&
                             (rates[1].close > ema1) &&
                             (rates[2].close <= ema2 || rates[1].open <= ema1);

         //--- Bearish cross: Red candle crossing from at/above EMA to close below EMA
         bool bearishCross = (rates[1].close < rates[1].open) &&
                             (rates[1].close < ema1) &&
                             (rates[2].close >= ema2 || rates[1].open >= ema1);

         if(bullishCross)
         {
            g_condC_state = 2;
            g_condC_direction = 1; // BUY
            g_condC_crossTime = rates[1].time;
            PrintFormat("CondC: Bullish cross candle at %s", TimeToString(rates[1].time));
         }
         else if(bearishCross)
         {
            g_condC_state = 2;
            g_condC_direction = -1; // SELL
            g_condC_crossTime = rates[1].time;
            PrintFormat("CondC: Bearish cross candle at %s", TimeToString(rates[1].time));
         }
         else
         {
            //--- Cross didn't happen this bar; reset and check if bar[1] starts a new pattern
            g_condC_state = 0;
            if(IsSpecialPattern(rates[1]))
            {
               g_condC_state = 1;
               g_condC_patternTime = rates[1].time;
               g_condC_direction = 0;
               PrintFormat("CondC: Pattern detected at %s", TimeToString(rates[1].time));
            }
         }
         break;
      }

      case 2: // Cross candle found, waiting for confirmation
      {
         //--- bar[1] should be the confirmation candle
         //--- bar[2] should be the cross candle
         if(rates[2].time != g_condC_crossTime)
         {
            g_condC_state = 0;
            if(IsSpecialPattern(rates[1]))
            {
               g_condC_state = 1;
               g_condC_patternTime = rates[1].time;
               g_condC_direction = 0;
               PrintFormat("CondC: Pattern detected at %s", TimeToString(rates[1].time));
            }
            break;
         }

         if(g_condC_direction == 1)
         {
            //--- Confirmation must be Green
            if(rates[1].close > rates[1].open)
            {
               g_condC_state = 3; // Ready to execute BUY
               PrintFormat("CondC: BUY confirmation at %s", TimeToString(rates[1].time));
            }
            else
            {
               g_condC_state = 0; // Failed confirmation
               if(IsSpecialPattern(rates[1]))
               {
                  g_condC_state = 1;
                  g_condC_patternTime = rates[1].time;
                  g_condC_direction = 0;
               }
            }
         }
         else if(g_condC_direction == -1)
         {
            //--- Confirmation must be Red
            if(rates[1].close < rates[1].open)
            {
               g_condC_state = 3; // Ready to execute SELL
               PrintFormat("CondC: SELL confirmation at %s", TimeToString(rates[1].time));
            }
            else
            {
               g_condC_state = 0;
               if(IsSpecialPattern(rates[1]))
               {
                  g_condC_state = 1;
                  g_condC_patternTime = rates[1].time;
                  g_condC_direction = 0;
               }
            }
         }
         break;
      }

      case 3: // Ready - will be consumed by ProcessEMASignals
         //--- Do nothing here, signal will be consumed
         break;
   }
}

//+------------------------------------------------------------------+
//| RECOVERY DIRECTION CHECK                                         |
//+------------------------------------------------------------------+
bool IsRecoveryDirectionAllowed(ENUM_SIGNAL_DIR dir)
{
   if(g_cycleStage != STAGE_RECOVERY) return true;
   if(!InpEnableRecovery || InpRecoveryOrder == RECOVERY_OFF) return true;

   //--- Determine which direction to attempt next
   bool needBuy  = !g_recoveryBuyDone;
   bool needSell = !g_recoverySellDone;

   if(!needBuy && !needSell)
      return false; // Both done, shouldn't be in recovery

   //--- If both still needed, check configured order
   if(needBuy && needSell)
   {
      if(InpRecoveryOrder == RECOVERY_ANY_ORDER)
         return true; // Whichever valid signal comes first
      else if(InpRecoveryOrder == RECOVERY_BUY_FIRST)
         return (dir == SIGNAL_BUY);
      else
         return (dir == SIGNAL_SELL);
   }

   //--- One done, one remaining
   if(needBuy && dir == SIGNAL_BUY) return true;
   if(needSell && dir == SIGNAL_SELL) return true;

   return false;
}

//+------------------------------------------------------------------+
//| EXECUTE TRADE SIGNAL                                             |
//+------------------------------------------------------------------+
void ExecuteSignal(ENUM_SIGNAL_DIR dir, const MqlRates &rates[],
                   const double &emaValues[], ENUM_ENTRY_TYPE type)
{
   if(dir == SIGNAL_NONE) return;
   if(g_currentTicket > 0) return; // Already have a position

   //--- Calculate Stop Loss
   double sl = 0;
   double slCandle_High = rates[1].high;
   double slCandle_Low  = rates[1].low;
   double slCandle_Range = slCandle_High - slCandle_Low;

   if(slCandle_Range <= 0)
   {
      Print("WARNING: Zero-range SL candle, skipping trade");
      return;
   }

   //--- Dynamic buffer (if enabled)
   double bufferPct = 0.0;
   double buffer    = 0.0;
   if(InpEnableSLBuffer)
   {
      bufferPct = GetBufferPercentage(slCandle_Range);
      buffer = slCandle_Range * (bufferPct / 100.0);
   }

   if(dir == SIGNAL_BUY)
   {
      sl = slCandle_Low - buffer;
   }
   else
   {
      sl = slCandle_High + buffer;
   }

   sl = NormalizeDouble(sl, g_digits);

   //--- Get current Bid/Ask prices
   g_symInfo.RefreshRates();
   double ask = g_symInfo.Ask();
   double bid = g_symInfo.Bid();
   if(ask <= 0 || bid <= 0)
   {
      Print("ERROR: Invalid Bid/Ask price");
      return;
   }

   double entryPrice  = (dir == SIGNAL_BUY) ? ask : bid;
   double minStopDist = MathMax((double)g_symInfo.StopsLevel() * g_point, g_point * 2.0);

   //--- Validate SL against current market price, spread, and broker StopsLevel
   if(dir == SIGNAL_BUY)
   {
      if(sl >= ask)
      {
         PrintFormat("WARNING: BUY SL (%.5f) >= Ask (%.5f), skipping trade", sl, ask);
         return;
      }
      if(sl > bid - minStopDist)
         sl = NormalizeDouble(bid - minStopDist, g_digits);
   }
   else
   {
      if(sl <= bid)
      {
         PrintFormat("WARNING: SELL SL (%.5f) <= Bid (%.5f), skipping trade", sl, bid);
         return;
      }
      if(sl < ask + minStopDist)
         sl = NormalizeDouble(ask + minStopDist, g_digits);
   }

   //--- Calculate exact SL distance from entry
   double slDist = (dir == SIGNAL_BUY) ? (entryPrice - sl) : (sl - entryPrice);
   if(slDist < g_point)
   {
      Print("WARNING: SL distance too small, skipping");
      return;
   }

   //--- Calculate TP based on trade type and RR (if enabled)
   double tp = 0;
   if(InpEnableTP)
   {
      double rrTarget = InpNormalRR;
      if(type == ENTRY_SR_BREAKOUT)
         rrTarget = InpSR_RR;

      double tpDist = slDist * rrTarget;

      if(dir == SIGNAL_BUY)
      {
         tp = NormalizeDouble(entryPrice + tpDist, g_digits);
         if(tp < ask + minStopDist)
            tp = NormalizeDouble(ask + minStopDist, g_digits);
      }
      else
      {
         tp = NormalizeDouble(entryPrice - tpDist, g_digits);
         if(tp > bid - minStopDist)
            tp = NormalizeDouble(bid - minStopDist, g_digits);
      }
   }

   //--- Calculate lot size using final SL distance
   double lots = CalculateLotSize(slDist);
   if(lots <= 0)
   {
      PrintFormat("WARNING: Cannot meet risk constraints. SL dist=%.5f, skipping trade", slDist);
      return;
   }

   //--- Execute trade
   string comment = StringFormat("EMA200_%s_%s", EnumToString(type), 
                                 (dir == SIGNAL_BUY) ? "BUY" : "SELL");
   bool result = false;

   if(dir == SIGNAL_BUY)
      result = g_trade.Buy(lots, _Symbol, 0, sl, tp, comment);
   else
      result = g_trade.Sell(lots, _Symbol, 0, sl, tp, comment);

   if(result && g_trade.ResultRetcode() == TRADE_RETCODE_DONE)
   {
      //--- Resolve actual Position Ticket (ResultDeal() returns Deal ID, not Position Ticket)
      g_currentTicket = FindOurPosition();
      if(g_currentTicket == 0)
         g_currentTicket = g_trade.ResultOrder();

      g_currentPosId = 0;
      if(g_currentTicket > 0 && PositionSelectByTicket(g_currentTicket))
         g_currentPosId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);

      g_entryPrice = g_trade.ResultPrice();
      if(g_entryPrice <= 0) g_entryPrice = entryPrice;

      g_currentSL  = sl;
      g_currentTP  = tp;
      g_ctcApplied = false;
      g_slDistance  = MathAbs(g_entryPrice - sl);
      g_entryType  = type;
      g_lastSignalBar = rates[1].time;
      g_lastCtcCheckBar = 0;

      PrintFormat("TRADE OPENED: %s %s Lots=%.4f Entry=%.5f SL=%.5f TP=%.5f Dist=%.1f Buffer=%.1f%% Type=%s Ticket=%I64u",
                  (dir == SIGNAL_BUY) ? "BUY" : "SELL", _Symbol, lots,
                  g_entryPrice, sl, tp, slDist / g_point, bufferPct,
                  EnumToString(type), g_currentTicket);

      if(InpShowSignalLabels && !MQLInfoInteger(MQL_OPTIMIZATION))
      {
         double labelBase = (dir == SIGNAL_BUY) ? MathMin(rates[0].low, g_entryPrice) : MathMax(rates[0].high, g_entryPrice);
         DrawSignalLabel(dir, rates[0].time, labelBase, slCandle_Range, g_currentTicket);
      }

      SaveState();
   }
   else
   {
      PrintFormat("ERROR: Trade execution failed. Retcode=%d Description=%s",
                  g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription());
   }
}

//+------------------------------------------------------------------+
//| DRAW CLEAN BUY / SELL BADGE WITH SOLID BACKGROUND ON CHART       |
//+------------------------------------------------------------------+
void DrawSignalLabel(ENUM_SIGNAL_DIR dir, datetime barTime, double basePrice,
                     double candleRange, ulong ticket)
{
   string bgName  = StringFormat("EMA200_SIG_%d_BG_%I64u", InpMagicNumber, ticket);
   string txtName = StringFormat("EMA200_SIG_%d_TX_%I64u", InpMagicNumber, ticket);

   double chartSpan = ChartGetDouble(0, CHART_PRICE_MAX) - ChartGetDouble(0, CHART_PRICE_MIN);
   double gap       = (chartSpan > 0) ? (chartSpan * 0.018) : MathMax(candleRange * 0.15, g_point * 10.0);
   double boxHeight = (chartSpan > 0) ? (chartSpan * 0.040) : MathMax(candleRange * 0.40, g_point * 25.0);

   double pTop = 0, pBot = 0;
   if(dir == SIGNAL_BUY)
   {
      pTop = basePrice - gap;
      pBot = pTop - boxHeight;
   }
   else
   {
      pBot = basePrice + gap;
      pTop = pBot + boxHeight;
   }
   double pCenter = (pTop + pBot) / 2.0;

   int      barSec = PeriodSeconds(_Period);
   if(barSec <= 0) barSec = 60;
   datetime t1     = barTime - (datetime)(barSec * 1.5);
   datetime t2     = barTime + (datetime)(barSec * 1.5);

   string text  = (dir == SIGNAL_BUY) ? "BUY" : "SELL";
   color  bgClr = (dir == SIGNAL_BUY) ? C'22,163,74' : C'220,38,38';

   if(ObjectFind(0, bgName) >= 0)  ObjectDelete(0, bgName);
   if(ObjectFind(0, txtName) >= 0) ObjectDelete(0, txtName);

   if(ObjectCreate(0, bgName, OBJ_RECTANGLE, 0, t1, pTop, t2, pBot))
   {
      ObjectSetInteger(0, bgName, OBJPROP_COLOR, bgClr);
      ObjectSetInteger(0, bgName, OBJPROP_STYLE, STYLE_SOLID);
      ObjectSetInteger(0, bgName, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, bgName, OBJPROP_FILL, true);
      ObjectSetInteger(0, bgName, OBJPROP_BACK, true);
      ObjectSetInteger(0, bgName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, bgName, OBJPROP_HIDDEN, true);
   }

   if(ObjectCreate(0, txtName, OBJ_TEXT, 0, barTime, pCenter))
   {
      ObjectSetString(0, txtName, OBJPROP_TEXT, text);
      ObjectSetString(0, txtName, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, txtName, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, txtName, OBJPROP_COLOR, clrWhite);
      ObjectSetInteger(0, txtName, OBJPROP_ANCHOR, ANCHOR_CENTER);
      ObjectSetInteger(0, txtName, OBJPROP_BACK, false);
      ObjectSetInteger(0, txtName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, txtName, OBJPROP_HIDDEN, true);
   }

   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| FIND OUR POSITION (fallback when ResultDeal returns 0)           |
//+------------------------------------------------------------------+
ulong FindOurPosition()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(g_posInfo.SelectByIndex(i))
      {
         if(g_posInfo.Magic()  == InpMagicNumber &&
            g_posInfo.Symbol() == _Symbol)
         {
            return g_posInfo.Ticket();
         }
      }
   }
   return 0;
}

//+------------------------------------------------------------------+
//| GET DYNAMIC BUFFER PERCENTAGE                                    |
//+------------------------------------------------------------------+
double GetBufferPercentage(double candleRange)
{
   double rangePts = candleRange / g_point;

   if(rangePts <= InpSmallCandlePts)
      return InpBufferPctSmall;   // Very small candle
   else if(rangePts >= InpLargeCandlePts)
      return InpBufferPctLarge;   // Very large candle
   else
      return InpBufferPctMedium;  // Medium candle
}

//+------------------------------------------------------------------+
//| CALCULATE LOT SIZE FROM FIXED MONETARY RISK                      |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistancePrice)
{
   int lotDigits = 0;
   double step = g_lotStep;
   while(step < 1.0 && lotDigits < 8)
   {
      step *= 10.0;
      lotDigits++;
   }

   //--- If Fixed Monetary Risk is OFF, use Fixed Lot Size
   if(!InpEnableFixedRisk)
   {
      double fixedLots = MathFloor(InpFixedLotSize / g_lotStep) * g_lotStep;
      if(fixedLots < g_lotMin) fixedLots = g_lotMin;
      if(fixedLots > g_lotMax) fixedLots = g_lotMax;
      return NormalizeDouble(fixedLots, lotDigits);
   }

   if(slDistancePrice <= 0 || InpRiskAmount <= 0) return 0;

   //--- Refresh tick value (can change with currency rates)
   g_symInfo.Refresh();
   double currentTickValue = g_symInfo.TickValue();
   double currentTickSize  = g_symInfo.TickSize();

   if(currentTickValue <= 0 || currentTickSize <= 0) return 0;

   //--- Calculate ticks in SL distance
   double slTicks = slDistancePrice / currentTickSize;
   if(slTicks <= 0) return 0;

   //--- Monetary value of SL per lot = slTicks * tickValue
   double riskPerLot = slTicks * currentTickValue;
   if(riskPerLot <= 0) return 0;

   //--- Lot size for desired risk
   double lots = InpRiskAmount / riskPerLot;

   //--- Normalize to lot step
   lots = MathFloor(lots / g_lotStep) * g_lotStep;

   //--- Clamp to broker limits
   if(lots < g_lotMin)
   {
      //--- Min lot exceeds intended risk -> skip trade if enabled
      double minLotRisk = g_lotMin * riskPerLot;
      if(InpSkipExceedingMinLot && minLotRisk > InpRiskAmount)
      {
         PrintFormat("WARNING: Min lot (%.4f) risk $%.2f exceeds target $%.2f. Skipping trade.",
                     g_lotMin, minLotRisk, InpRiskAmount);
         return 0;
      }
      lots = g_lotMin;
   }

   if(lots > g_lotMax)
      lots = g_lotMax;

   //--- Final check
   if(lots < g_lotMin)
      return 0;

   return NormalizeDouble(lots, lotDigits);
}

//+------------------------------------------------------------------+
//| AUTO-DETECT SYMBOL FILLING MODE                                  |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING GetSupportedFillingMode()
{
   uint filling = (uint)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((filling & SYMBOL_FILLING_FOK) != 0)
      return ORDER_FILLING_FOK;
   if((filling & SYMBOL_FILLING_IOC) != 0)
      return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}


//+------------------------------------------------------------------+
//| SUPPORT & RESISTANCE DETECTION                                   |
//+------------------------------------------------------------------+

//--- S/R Level structure
struct SRLevel
{
   double price;
   int    touches;
   bool   isResistance;
};

//+------------------------------------------------------------------+
//| UPDATE S/R LEVELS                                                |
//+------------------------------------------------------------------+
void UpdateSRLevels(const MqlRates &rates[], const double &emaValues[], int barCount)
{
   int lookback = MathMin(InpSR_Lookback, barCount - InpSwingStrength - 1);
   if(lookback < InpSwingStrength * 3) return;

   double currentEMA = emaValues[1];

   //--- Find swing highs and swing lows
   double swingHighs[];
   double swingLows[];
   ArrayResize(swingHighs, 0);
   ArrayResize(swingLows, 0);

   for(int i = InpSwingStrength; i < lookback - InpSwingStrength; i++)
   {
      //--- Swing High check
      bool isSwingHigh = true;
      for(int j = 1; j <= InpSwingStrength; j++)
      {
         if(rates[i].high <= rates[i - j].high || rates[i].high <= rates[i + j].high)
         {
            isSwingHigh = false;
            break;
         }
      }
      if(isSwingHigh)
      {
         int sz = ArraySize(swingHighs);
         ArrayResize(swingHighs, sz + 1);
         swingHighs[sz] = rates[i].high;
      }

      //--- Swing Low check
      bool isSwingLow = true;
      for(int j = 1; j <= InpSwingStrength; j++)
      {
         if(rates[i].low >= rates[i - j].low || rates[i].low >= rates[i + j].low)
         {
            isSwingLow = false;
            break;
         }
      }
      if(isSwingLow)
      {
         int sz = ArraySize(swingLows);
         ArrayResize(swingLows, sz + 1);
         swingLows[sz] = rates[i].low;
      }
   }

   //--- Cluster swing highs into resistance levels (above EMA only)
   g_resistanceLevel = 0;
   g_supportLevel = 0;
   g_srLevelsValid = false;

   double bestResistance = 0;
   int    bestResTouches = 0;
   double bestSupport    = 0;
   int    bestSupTouches = 0;

   //--- Find resistance clusters above EMA
   double clusterDist = InpSR_ClusterPts * g_point;

   for(int i = 0; i < ArraySize(swingHighs); i++)
   {
      if(swingHighs[i] <= currentEMA) continue; // Must be above EMA

      int touches = 1;
      double clusterSum = swingHighs[i];

      for(int j = i + 1; j < ArraySize(swingHighs); j++)
      {
         if(MathAbs(swingHighs[i] - swingHighs[j]) <= clusterDist)
         {
            touches++;
            clusterSum += swingHighs[j];
         }
      }

      if(touches >= InpMinTouches)
      {
         double avgLevel = clusterSum / touches;
         //--- Prefer the nearest resistance above previous bar close (for genuine fresh breakout)
         if(avgLevel >= rates[2].close && (bestResTouches == 0 || avgLevel < bestResistance))
         {
            bestResistance = avgLevel;
            bestResTouches = touches;
         }
      }
   }

   //--- Find support clusters below EMA
   for(int i = 0; i < ArraySize(swingLows); i++)
   {
      if(swingLows[i] >= currentEMA) continue; // Must be below EMA

      int touches = 1;
      double clusterSum = swingLows[i];

      for(int j = i + 1; j < ArraySize(swingLows); j++)
      {
         if(MathAbs(swingLows[i] - swingLows[j]) <= clusterDist)
         {
            touches++;
            clusterSum += swingLows[j];
         }
      }

      if(touches >= InpMinTouches)
      {
         double avgLevel = clusterSum / touches;
         //--- Prefer nearest support below previous bar close (for genuine fresh breakout)
         if(avgLevel <= rates[2].close && (bestSupTouches == 0 || avgLevel > bestSupport))
         {
            bestSupport = avgLevel;
            bestSupTouches = touches;
         }
      }
   }

   if(bestResTouches >= InpMinTouches)
   {
      g_resistanceLevel = NormalizeDouble(bestResistance, g_digits);
      g_srLevelsValid = true;
   }

   if(bestSupTouches >= InpMinTouches)
   {
      g_supportLevel = NormalizeDouble(bestSupport, g_digits);
      g_srLevelsValid = true;
   }
}

//+------------------------------------------------------------------+
//| PROCESS S/R BREAKOUT (Stage 3)                                   |
//+------------------------------------------------------------------+
void ProcessSRBreakout(const MqlRates &rates[], const double &emaValues[], int barCount)
{
   if(!IsWithinTradingWindow()) return;
   if(!g_srLevelsValid) return;
   if(rates[1].time == g_lastSignalBar) return;

   //--- Get tick volume data for confirmation
   long volumes[];
   ArraySetAsSeries(volumes, true);
   CopyTickVolume(_Symbol, PERIOD_M1, 0, InpVolAvgPeriod + 5, volumes);

   double avgVolume = 0;
   if(ArraySize(volumes) >= InpVolAvgPeriod + 1)
   {
      for(int i = 1; i <= InpVolAvgPeriod; i++)
         avgVolume += (double)volumes[i];
      avgVolume /= InpVolAvgPeriod;
   }

   //--- Bullish breakout: close above resistance
   if(g_resistanceLevel > 0 && rates[1].close > g_resistanceLevel)
   {
      if(IsBreakoutConfirmed(rates[1], avgVolume, volumes))
      {
         PrintFormat("S/R BREAKOUT BUY: Price %.5f broke resistance %.5f",
                     rates[1].close, g_resistanceLevel);
         ExecuteSignal(SIGNAL_BUY, rates, emaValues, ENTRY_SR_BREAKOUT);
         return;
      }
   }

   //--- Bearish breakout: close below support
   if(g_supportLevel > 0 && rates[1].close < g_supportLevel)
   {
      if(IsBreakoutConfirmed(rates[1], avgVolume, volumes))
      {
         PrintFormat("S/R BREAKOUT SELL: Price %.5f broke support %.5f",
                     rates[1].close, g_supportLevel);
         ExecuteSignal(SIGNAL_SELL, rates, emaValues, ENTRY_SR_BREAKOUT);
         return;
      }
   }
}

//+------------------------------------------------------------------+
//| BREAKOUT CONFIRMATION (body size + volume)                       |
//+------------------------------------------------------------------+
bool IsBreakoutConfirmed(const MqlRates &bar, double avgVolume, const long &volumes[])
{
   double range = bar.high - bar.low;
   if(range <= 0) return false;

   double body = MathAbs(bar.close - bar.open);

   //--- Body percentage check
   double bodyPct = (body / range) * 100.0;
   if(bodyPct < InpBreakoutBodyPct)
      return false;

   //--- Volume check (use bar[1] = completed bar volume, if enabled)
   if(InpEnableSRVolFilter && avgVolume > 0 && ArraySize(volumes) > 1)
   {
      if((double)volumes[1] < avgVolume * InpVolMultiplier)
         return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| CHECK PRICE RETURN TO EMA (Stage 4)                              |
//+------------------------------------------------------------------+
void CheckPriceReturnToEMA(const MqlRates &rates[], const double &emaValues[])
{
   if(ArraySize(rates) < 2 || ArraySize(emaValues) < 2) return;

   double ema1 = emaValues[1];

   //--- Check if bar[1]'s range includes the EMA
   bool touchesEMA = (rates[1].low <= ema1 && rates[1].high >= ema1);

   //--- Also check if close is very close to EMA
   double closeDistPct = 0;
   if(ema1 > 0)
      closeDistPct = MathAbs(rates[1].close - ema1) / ema1 * 100.0;

   bool closeNearEMA = (closeDistPct < 0.05); // Within 0.05%

   if(touchesEMA || closeNearEMA)
   {
      PrintFormat("CYCLE: Price returned to EMA (%.5f). Resetting to Normal.", ema1);
      ResetCycleToNormal();
   }
}

//+------------------------------------------------------------------+
//| CHECK DIRECTIONAL MOVE (Stage 5)                                 |
//+------------------------------------------------------------------+
void CheckDirectionalMove(const MqlRates &rates[], const double &emaValues[], int barCount)
{
   if(!InpEnableDirDetection)
   {
      PrintFormat("CYCLE: Directional Detection OFF -> Resetting to Normal.");
      ResetCycleToNormal();
      return;
   }

   int scanBars = MathMin(InpDirScanBars, barCount - InpDirSwingLookback - 1);
   if(scanBars < InpDirSwingLookback * 3) return;

   //--- Find recent swing highs and swing lows
   double swHigh[];
   double swLow[];
   ArrayResize(swHigh, 0);
   ArrayResize(swLow, 0);

   for(int i = InpDirSwingLookback; i < scanBars - InpDirSwingLookback; i++)
   {
      bool isSH = true;
      bool isSL = true;

      for(int j = 1; j <= InpDirSwingLookback; j++)
      {
         if(rates[i].high <= rates[i - j].high || rates[i].high <= rates[i + j].high)
            isSH = false;
         if(rates[i].low >= rates[i - j].low || rates[i].low >= rates[i + j].low)
            isSL = false;
      }

      if(isSH)
      {
         int sz = ArraySize(swHigh);
         ArrayResize(swHigh, sz + 1);
         swHigh[sz] = rates[i].high;
      }
      if(isSL)
      {
         int sz = ArraySize(swLow);
         ArrayResize(swLow, sz + 1);
         swLow[sz] = rates[i].low;
      }
   }

   //--- Check for directional structure
   //--- Swing arrays are newest-first (rates is as-series)
   //--- Uptrend: consecutive higher lows
   //--- Downtrend: consecutive lower highs

   bool uptrendDetected = false;
   bool downtrendDetected = false;

   //--- Check higher lows (uptrend)
   if(ArraySize(swLow) >= InpDirMinSwings)
   {
      int consecutive = 1;
      for(int i = 0; i < ArraySize(swLow) - 1 && i < InpDirMinSwings; i++)
      {
         //--- swLow[0] is newest, should be higher than swLow[1]
         if(swLow[i] > swLow[i + 1])
            consecutive++;
         else
            break;
      }
      if(consecutive >= InpDirMinSwings)
         uptrendDetected = true;
   }

   //--- Check lower highs (downtrend)
   if(ArraySize(swHigh) >= InpDirMinSwings)
   {
      int consecutive = 1;
      for(int i = 0; i < ArraySize(swHigh) - 1 && i < InpDirMinSwings; i++)
      {
         if(swHigh[i] < swHigh[i + 1])
            consecutive++;
         else
            break;
      }
      if(consecutive >= InpDirMinSwings)
         downtrendDetected = true;
   }

   //--- Avoid choppy/sideways: at least one trend must be clear
   if(uptrendDetected || downtrendDetected)
   {
      //--- Additional check: price should not be in a tight range
      double rangeHigh = rates[1].high;
      double rangeLow  = rates[1].low;
      for(int i = 1; i <= 10 && i < barCount; i++)
      {
         if(rates[i].high > rangeHigh) rangeHigh = rates[i].high;
         if(rates[i].low < rangeLow) rangeLow = rates[i].low;
      }

      double totalRange = rangeHigh - rangeLow;
      double avgCandleSize = 0;
      for(int i = 1; i <= 10 && i < barCount; i++)
         avgCandleSize += (rates[i].high - rates[i].low);
      avgCandleSize /= 10.0;

      //--- If total range is at least 3x avg candle, consider it directional
      if(totalRange >= avgCandleSize * 3.0)
      {
         PrintFormat("CYCLE: Directional move detected (%s). Resetting to Normal.",
                     uptrendDetected ? "UPTREND" : "DOWNTREND");
         ResetCycleToNormal();
      }
   }
}

//+------------------------------------------------------------------+
//| STATE PERSISTENCE - SAVE                                         |
//+------------------------------------------------------------------+
void SaveState()
{
   if(MQLInfoInteger(MQL_TESTER)) return;

   int handle = FileOpen(g_stateFile, FILE_WRITE | FILE_TXT | FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      PrintFormat("ERROR: Cannot save state file %s. Error=%d", g_stateFile, GetLastError());
      return;
   }

   FileWriteString(handle, StringFormat("CYCLE_STAGE=%d\n",           (int)g_cycleStage));
   FileWriteString(handle, StringFormat("RECOVERY_BUY_DONE=%d\n",     g_recoveryBuyDone ? 1 : 0));
   FileWriteString(handle, StringFormat("RECOVERY_SELL_DONE=%d\n",    g_recoverySellDone ? 1 : 0));
   FileWriteString(handle, StringFormat("RECOVERY_BUY_SUCCESS=%d\n",  g_recoveryBuySuccess ? 1 : 0));
   FileWriteString(handle, StringFormat("RECOVERY_SELL_SUCCESS=%d\n", g_recoverySellSuccess ? 1 : 0));
   FileWriteString(handle, StringFormat("CONDC_STATE=%d\n",           g_condC_state));
   FileWriteString(handle, StringFormat("CONDC_DIRECTION=%d\n",       g_condC_direction));
   FileWriteString(handle, StringFormat("CONDC_PATTERN_TIME=%I64d\n", (long)g_condC_patternTime));
   FileWriteString(handle, StringFormat("CONDC_CROSS_TIME=%I64d\n",   (long)g_condC_crossTime));
   FileWriteString(handle, StringFormat("CURRENT_TICKET=%I64u\n",     g_currentTicket));
   FileWriteString(handle, StringFormat("CURRENT_POS_ID=%I64u\n",     g_currentPosId));
   FileWriteString(handle, StringFormat("ENTRY_PRICE=%.8f\n",         g_entryPrice));
   FileWriteString(handle, StringFormat("CURRENT_SL=%.8f\n",          g_currentSL));
   FileWriteString(handle, StringFormat("CURRENT_TP=%.8f\n",          g_currentTP));
   FileWriteString(handle, StringFormat("CTC_APPLIED=%d\n",           g_ctcApplied ? 1 : 0));
   FileWriteString(handle, StringFormat("SL_DISTANCE=%.8f\n",         g_slDistance));
   FileWriteString(handle, StringFormat("ENTRY_TYPE=%d\n",            (int)g_entryType));
   FileWriteString(handle, StringFormat("LAST_SIGNAL_BAR=%I64d\n",    (long)g_lastSignalBar));
   FileWriteString(handle, StringFormat("SR_TRADE_ENTRY=%.8f\n",      g_srTradeEntry));
   FileWriteString(handle, StringFormat("LAST_BAR_TIME=%I64d\n",      (long)g_lastBarTime));

   FileClose(handle);
}

//+------------------------------------------------------------------+
//| STATE PERSISTENCE - LOAD                                         |
//+------------------------------------------------------------------+
void LoadState()
{
   if(!FileIsExist(g_stateFile, FILE_COMMON))
   {
      Print("No state file found. Starting fresh.");
      return;
   }

   int handle = FileOpen(g_stateFile, FILE_READ | FILE_TXT | FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      PrintFormat("WARNING: Cannot open state file. Error=%d", GetLastError());
      return;
   }

   while(!FileIsEnding(handle))
   {
      string line = FileReadString(handle);
      if(StringLen(line) == 0) continue;

      string key = "", value = "";
      int eqPos = StringFind(line, "=");
      if(eqPos <= 0) continue;

      key   = StringSubstr(line, 0, eqPos);
      value = StringSubstr(line, eqPos + 1);

      StringTrimRight(value);
      StringTrimLeft(value);

      if(key == "CYCLE_STAGE")           g_cycleStage = (ENUM_CYCLE_STAGE)StringToInteger(value);
      else if(key == "RECOVERY_BUY_DONE")     g_recoveryBuyDone = (StringToInteger(value) != 0);
      else if(key == "RECOVERY_SELL_DONE")    g_recoverySellDone = (StringToInteger(value) != 0);
      else if(key == "RECOVERY_BUY_SUCCESS")  g_recoveryBuySuccess = (StringToInteger(value) != 0);
      else if(key == "RECOVERY_SELL_SUCCESS") g_recoverySellSuccess = (StringToInteger(value) != 0);
      else if(key == "CONDC_STATE")           g_condC_state = (int)StringToInteger(value);
      else if(key == "CONDC_DIRECTION")       g_condC_direction = (int)StringToInteger(value);
      else if(key == "CONDC_PATTERN_TIME")    g_condC_patternTime = (datetime)StringToInteger(value);
      else if(key == "CONDC_CROSS_TIME")      g_condC_crossTime = (datetime)StringToInteger(value);
      else if(key == "CURRENT_TICKET")        g_currentTicket = (ulong)StringToInteger(value);
      else if(key == "CURRENT_POS_ID")        g_currentPosId = (ulong)StringToInteger(value);
      else if(key == "ENTRY_PRICE")           g_entryPrice = StringToDouble(value);
      else if(key == "CURRENT_SL")            g_currentSL = StringToDouble(value);
      else if(key == "CURRENT_TP")            g_currentTP = StringToDouble(value);
      else if(key == "CTC_APPLIED")           g_ctcApplied = (StringToInteger(value) != 0);
      else if(key == "SL_DISTANCE")           g_slDistance = StringToDouble(value);
      else if(key == "ENTRY_TYPE")            g_entryType = (ENUM_ENTRY_TYPE)StringToInteger(value);
      else if(key == "LAST_SIGNAL_BAR")       g_lastSignalBar = (datetime)StringToInteger(value);
      else if(key == "SR_TRADE_ENTRY")        g_srTradeEntry = StringToDouble(value);
      else if(key == "LAST_BAR_TIME")         g_lastBarTime = (datetime)StringToInteger(value);
   }

   FileClose(handle);

   PrintFormat("State loaded. Stage=%d Ticket=%d EntryType=%d CondC=%d",
               (int)g_cycleStage, g_currentTicket, (int)g_entryType, g_condC_state);
}

//+------------------------------------------------------------------+
//| CHART COMMENT (optional visual status)                           |
//+------------------------------------------------------------------+
void UpdateChartComment()
{
   string stageStr = "";
   switch(g_cycleStage)
   {
      case STAGE_NORMAL_EMA: stageStr = "Normal EMA (1:" + DoubleToString(InpNormalRR, 0) + ")"; break;
      case STAGE_RECOVERY:   stageStr = "Recovery"; break;
      case STAGE_SR_TRADING: stageStr = "S/R Breakout (1:" + DoubleToString(InpSR_RR, 0) + ")"; break;
      case STAGE_SR_SUCCESS: stageStr = "S/R Success - Waiting EMA return"; break;
      case STAGE_SR_FAIL:    stageStr = "S/R Failed - Waiting directional move"; break;
   }

   string recStr = "";
   if(g_cycleStage == STAGE_RECOVERY)
   {
      recStr = StringFormat("\nRecovery: BUY %s | SELL %s",
               g_recoveryBuyDone ? (g_recoveryBuySuccess ? "WON" : "LOST") : "PENDING",
               g_recoverySellDone ? (g_recoverySellSuccess ? "WON" : "LOST") : "PENDING");
   }

   string posStr = "";
   if(g_currentTicket > 0)
   {
      posStr = StringFormat("\nPosition: #%d Entry=%.5f SL=%.5f TP=%.5f CTC=%s",
               g_currentTicket, g_entryPrice, g_currentSL, g_currentTP,
               g_ctcApplied ? "YES" : "NO");
   }

   string srStr = "";
   if(g_srLevelsValid)
   {
      srStr = StringFormat("\nS/R: Resistance=%.5f Support=%.5f",
              g_resistanceLevel, g_supportLevel);
   }

   string condCStr = "";
   if(g_condC_state > 0)
   {
      condCStr = StringFormat("\nCondC: State=%d Dir=%s",
                 g_condC_state, g_condC_direction == 1 ? "BUY" : "SELL");
   }

   Comment(StringFormat("EMA200 Strategy EA | Magic: %d\n"
                         "Stage: %s | Recovery: %s%s%s%s%s\n"
                         "Window: %s",
                         InpMagicNumber,
                         stageStr, (InpEnableRecovery && InpRecoveryOrder != RECOVERY_OFF) ? "ON" : "OFF",
                         recStr, posStr, srStr, condCStr,
                         IsWithinTradingWindow() ? "ACTIVE" : "INACTIVE"));
}

//+------------------------------------------------------------------+
//| OnTick Enhancement: Add chart comment update                     |
//+------------------------------------------------------------------+
// NOTE: The chart comment is called from OnTick after all processing.
// Add UpdateChartComment() at the end of OnTick() for visual feedback.
// It's kept separate to maintain clean main logic flow.

//+------------------------------------------------------------------+
//| TIMER EVENT (periodic state save and S/R update)                 |
//+------------------------------------------------------------------+
void OnTimer()
{
   //--- Periodic state save as safety net
   if(g_currentTicket > 0)
      SaveState();
}

//+------------------------------------------------------------------+
//| END OF EA                                                        |
//+------------------------------------------------------------------+

# 1-Minute 200 EMA Strategy — MetaTrader 5 Expert Advisor

Automated MQL5 Expert Advisor implementing a 1-minute (M1) 200 EMA crossover and pattern-recognition strategy with dynamic Stop Loss buffering, fixed monetary risk position sizing, candle-close breakeven management, automatic Support & Resistance breakout detection, and a persistent 5-stage trading cycle.

---

## Core Features

- **M1 200 EMA Execution Engine**: Evaluates signals strictly on completed 1-minute (`PERIOD_M1`) candles regardless of the attached chart timeframe, and automatically plots the 200 EMA on the chart (`InpShowEMAOnChart`).
- **Three Independent Entry Conditions**:
  - **Condition A**: EMA crossover where the preceding candle matches the breakout direction (Green before bullish cross, Red before bearish cross).
  - **Condition B**: EMA crossover where the signal candle's 50% High-Low midpoint is at or beyond the 200 EMA.
  - **Normal Crossover Filter**: Rejects wick-only crosses for Conditions A and B; the candle body must touch or cross the EMA.
  - **Condition C**: Independent 3-bar sequence triggered by Hammer, Inverted Hammer, or Shooting Star patterns, followed by an EMA cross candle and a same-color confirmation candle.
- **Dynamic Stop Loss Buffer**: Sets base Stop Loss at the entry confirmation candle's Low (BUY) or High (SELL), adding a dynamic buffer percentage based on candle range (`20%` for very small, `10%` for medium, `5%` for very large candles).
- **Fixed Monetary Risk Sizing**: Automatically computes lot size from the exact Stop Loss distance and symbol tick value to risk a fixed dollar amount (`InpRiskAmount`) per trade. Respects broker `LotsMin`, `LotsMax`, `LotsStep`, and skips entries if minimum lot risk exceeds the configured risk budget.
- **Cost-to-Cost (CTC) Breakeven**: Moves Stop Loss to entry price only after a completed M1 candle closes at or beyond the configured Risk-Reward trigger (`InpCTC_RR`). Never moves Stop Loss backwards.
- **Automatic Support & Resistance Detection**: Clusters swing highs and swing lows, enforcing Resistance strictly above the 200 EMA and Support strictly below the 200 EMA, with body-ratio and tick-volume breakout confirmation.
- **5-Stage Market-Progression Cycle**:
  1. **Normal EMA Trading** (`1:10` default RR target)
  2. **Recovery Phase** (1 BUY and 1 SELL attempt; defaults to whichever valid signal triggers first)
  3. **S/R Breakout Mode** (`1:5` default RR target)
  4. **Post-S/R Win Reset** (waits for price to return to the 200 EMA before resuming Stage 1)
  5. **Post-S/R Loss Reset** (waits for clean directional swing structure before resuming Stage 1)
- **Trading Time Windows**: Three independent ON/OFF trading windows supporting midnight crossing and broker server/local time selection. Open positions remain actively managed when windows turn OFF.
- **Multi-Chart & Restart Safety**: Isolated by `MagicNumber` and symbol; persists cycle state, recovery progress, Condition C state, and active position metadata across terminal restarts.

---

## Repository Contents

| File | Description |
|---|---|
| `EMA200_Strategy_EA.mq5` | Full native MQL5 Expert Advisor source code |
| `EMA200_Strategy_EA.ex5` | Compiled MetaTrader 5 Expert Advisor binary |

---

## Installation

1. Copy `EMA200_Strategy_EA.ex5` (or `EMA200_Strategy_EA.mq5`) into your MetaTrader 5 data folder under `MQL5/Experts/`.
2. If copying only the `.mq5` source file, open it in **MetaEditor** (`F4`) and press `F7` to compile.
3. In MetaTrader 5, refresh the **Expert Advisors** list in the Navigator panel.
4. Enable **Algo Trading** in the MT5 toolbar and attach the EA to an **M1** chart.
5. Assign a unique `MagicNumber` for each chart/symbol instance.

---

## Input Parameters

### General & EMA
| Parameter | Default | Description |
|---|---:|---|
| `InpMagicNumber` | `200100` | Unique identifier isolating trades and state per chart instance |
| `InpEnableTrading` | `true` | Master ON/OFF switch for new entries (open trades remain managed when `false`) |
| `InpShowSignalLabels` | `true` | Draws clean `BUY SIGNAL` / `SELL SIGNAL` text labels on the chart when trades open |
| `InpEnableNormalEMA` | `true` | Enables (`true`) or disables (`false`) normal EMA crossover entries (Conditions A & B) |
| `InpEnableCondA` | `true` | Enables (`true`) or disables (`false`) Condition A (prior candle color rule) |
| `InpEnableCondB` | `true` | Enables (`true`) or disables (`false`) Condition B (50% midpoint rule) |
| `InpEnableBodyCrossRule` | `true` | Enables (`true`) or disables (`false`) wick-only crossover rejection filter |
| `InpEMAPeriod` | `200` | Exponential Moving Average period calculated on M1 |
| `InpShowEMAOnChart` | `true` | Automatically attaches (`true`) or hides (`false`) the EMA line on the main chart |

### Risk & Stop Loss
| Parameter | Default | Description |
|---|---:|---|
| `InpEnableFixedRisk` | `true` | Enables (`true`) fixed dollar risk lot sizing; uses `InpFixedLotSize` when `false` |
| `InpRiskAmount` | `10.0` | Fixed monetary risk per trade in account currency |
| `InpFixedLotSize` | `0.01` | Fixed lot size used when `InpEnableFixedRisk` is `false` |
| `InpMaxLotSize` | `10.0` | Maximum allowed lot size cap |
| `InpSkipExceedingMinLot` | `true` | Skips trade (`true`) when minimum lot risk exceeds `InpRiskAmount` |
| `InpEnableSLBuffer` | `true` | Enables (`true`) or disables (`false`) dynamic SL buffer percentages |
| `InpSmallCandlePts` | `50.0` | Candle range threshold (points) for very small candles |
| `InpLargeCandlePts` | `200.0` | Candle range threshold (points) for very large candles |
| `InpBufferPctSmall` | `20.0` | SL buffer percentage for very small candles |
| `InpBufferPctMedium` | `10.0` | SL buffer percentage for medium candles |
| `InpBufferPctLarge` | `5.0` | SL buffer percentage for very large candles |

### Take Profit & CTC Breakeven
| Parameter | Default | Description |
|---|---:|---|
| `InpEnableCTC` | `true` | Enable or disable Cost-to-Cost breakeven management |
| `InpCTC_RR` | `1.0` | Risk-Reward ratio required on candle close to trigger breakeven |
| `InpEnableTP` | `true` | Enables (`true`) or disables (`false`) Take Profit placement |
| `InpNormalRR` | `10.0` | Take Profit Risk-Reward ratio for EMA and recovery trades |
| `InpSR_RR` | `5.0` | Take Profit Risk-Reward ratio for S/R breakout trades |

### Candlestick Patterns (Condition C)
| Parameter | Default | Description |
|---|---:|---|
| `InpEnableCondC` | `true` | Enables (`true`) or disables (`false`) Condition C candlestick pattern entries |
| `InpMinWickBodyRatio` | `2.0` | Minimum dominant wick-to-body ratio for Hammer / Inverted Hammer |
| `InpMaxSmallWickPct` | `30.0` | Maximum opposite wick size as a percentage of candle range |
| `InpMaxBodyPctRange` | `40.0` | Maximum body size as a percentage of candle range |

### Support & Resistance Detection
| Parameter | Default | Description |
|---|---:|---|
| `InpEnableSR` | `true` | Enables (`true`) or disables (`false`) Stage 3 S/R detection and breakout mode |
| `InpEnableSRVolFilter` | `true` | Enables (`true`) or disables (`false`) tick volume confirmation on S/R breakouts |
| `InpSwingStrength` | `5` | Bars on each side required to confirm a swing high or swing low |
| `InpSR_Lookback` | `200` | Historical M1 bars scanned for swing detection |
| `InpSR_ClusterPts` | `50.0` | Maximum point distance to cluster nearby swings into one level |
| `InpMinTouches` | `2` | Minimum swing touches required to validate an S/R level |
| `InpBreakoutBodyPct` | `60.0` | Minimum body-to-range percentage for breakout candle confirmation |
| `InpVolMultiplier` | `1.5` | Minimum tick volume multiplier above the volume moving average |
| `InpVolAvgPeriod` | `20` | Period used to compute average tick volume |

### Cycle, Recovery & Schedule
| Parameter | Default | Description |
|---|---:|---|
| `InpEnableRecovery` | `false` | Enables (`true`) or disables (`false`) Stage 2 Recovery Mode |
| `InpRecoveryOrder` | `RECOVERY_ANY_ORDER` | Recovery execution order (`Any Order`, `BUY First`, `SELL First`, or `OFF`) |
| `InpEnableTimeWindows` | `false` | Master ON/OFF switch for trading time window restrictions (`false` = 24/7) |
| `InpWin1Enable` / Times | `false` (`06:00`–`10:00`) | Trading Window 1 (24-hour format) |
| `InpWin2Enable` / Times | `false` (`13:00`–`15:00`) | Trading Window 2 (24-hour format) |
| `InpWin3Enable` / Times | `false` (`20:00`–`22:00`) | Trading Window 3 (supports midnight crossing) |
| `InpEnableDirDetection` | `true` | Enables (`true`) or disables (`false`) Stage 5 directional swing filter |
| `InpDirSwingLookback` | `3` | Swing lookback bars for Stage 5 directional detection |
| `InpDirMinSwings` | `3` | Consecutive higher lows or lower highs needed to reset Stage 5 |
| `InpDirScanBars` | `50` | Number of bars scanned for directional trend confirmation |
| `InpUseServerTime` | `true` | Uses broker server time when `true`, or local machine time when `false` |

---

## License

Licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.

## Disclaimer

This software is provided for educational and algorithmic research purposes. Always test thoroughly on a demo account before deploying on live capital, and calibrate point-based thresholds (`InpSmallCandlePts`, `InpLargeCandlePts`, `InpSR_ClusterPts`) to match your broker's symbol digit conventions and instrument volatility.

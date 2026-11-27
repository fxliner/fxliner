# Currency Strength Free — MT4 & MT5

A standalone, MIT-licensed currency-strength scanner from FXLINER / [ForexReview.top](https://forexreview.top/). It compares EUR, USD, GBP, JPY, CHF, AUD, CAD and NZD using available major-currency FX pairs. Use the dashboard to build a research watchlist, not as an automatic buy or sell signal.

## Source downloads

| Platform | Source | Official publication |
| --- | --- | --- |
| MetaTrader 4 — v1.00 | [Currency_Strength_Free_MT4.mq4](MT4/Currency_Strength_Free_MT4.mq4) | [MQL5 CodeBase #80095](https://www.mql5.com/en/code/80095) |
| MetaTrader 5 — v1.11 | [Currency_Strength_Free.mq5](MT5/Currency_Strength_Free.mq5) | [MQL5 CodeBase #80073](https://www.mql5.com/en/code/80073) |

The files are unmodified copies of the public CodeBase downloads retrieved on 28 November 2026. The repository does not include compiled binaries or private commercial modules. The source copyright notices remain intact; see [LICENSE](LICENSE).

## Features and methodology

- Eight relative currency readings on a 0–100 scale and a ranking of up to 28 supported pairs.
- Configurable analysis timeframe and closed-candle lookback, H1 and 12 bars by default.
- Symbol-prefix and suffix discovery, configurable preferred suffix, and explicit data coverage and quote-age warnings.
- The model scales recent logarithmic price movement by the variability of closed-bar returns, assigns opposite contributions to base and quote currencies, then combines available contributions into a relative score.
- Eight buffers expose the current snapshot; they are not a historical indicator series.

Scores describe relative momentum rather than a probability of a profitable trade. Differences in broker data, symbols and history can change the rankings.

## Installation

1. Download the source for your platform using the links above.
2. In MetaTrader select **File → Open Data Folder**. Copy the MQ4 source to `MQL4/Indicators/` or the MQ5 source to `MQL5/Indicators/`.
3. Open the source in the appropriate MetaEditor and compile it. Refresh Navigator, then attach the indicator to a chart.
4. Allow the terminal to synchronize the major FX pairs. Check the available and aligned-pair counts before relying on the dashboard.
5. Adjust the timeframe, lookback and broker suffix where necessary.

No new compilation or broker compatibility test was performed as part of this GitHub mirror.

## Related research and advanced edition

For multi-timeframe context, historical return correlation, estimated cost/ATR and exposure analysis, see the [Currency Matrix Pro documentation](../../products/currency-matrix-pro/) and the official Market pages: [MT4](https://www.mql5.com/en/market/product/211667) · [MT5](https://www.mql5.com/en/market/product/211542).

- [Currency Matrix Pro MT5 — English user guide](https://forexreview.top/2026/11/25/currency-matrix-pro-mt5-user-guide-strength-correlation-costs-exposure/)
- [Panduan Currency Matrix Pro MT5 dalam bahasa Indonesia](https://dasarforex.top/currency-matrix-pro-mt5-panduan-memilih-pair-forex-dengan-strength-korelasi-dan-biaya-trading/)
- [ForexReview.top](https://forexreview.top/) · [ForexSignal24.com](https://forexsignal24.com/) · [DasarForex.top](https://dasarforex.top/)

The free and Pro editions are separate distributions. Neither places orders or guarantees trading results.

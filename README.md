# AI Buildout Indicator Dashboard

**Databricks · Delta Lake · SQL · PySpark · MLflow · Power BI**

A small lakehouse project that turns a qualitative systems model into tracked, testable indicators, then monitors both the **data feeding it** and the **accuracy of its forecasts**.

![Model state page](docs/img/page-1.png)

## The problem

Between July and September 2026 I directed an AI-assisted model of the AI infrastructure buildout as a *coupled adaptive system* (capital, chips, memory, power, permits, policy and their feedback loops). The model claims that "the dashboard is the model": 14 observable state variables, each with a regime-change threshold, plus dated forecasts. A claim like that is only useful if it can be checked. This project makes it checkable.

## What it does

1. **Stores** 14 indicators, 14 data series, 24 threshold rules, an event log and 17 dated forecasts (two model versions) as Delta tables in Unity Catalog.
2. **Loads** public FRED data (fed funds, 30-year Treasury, IG corporate spreads) next to hand-entered readings from news sources, replacing approximate model figures wherever a public series exists.
3. **Flags** every threshold as CROSSED, NOT CROSSED or NO DATA in SQL, and applies the model's own rule that two crossings in a calendar month signals a regime change.
4. **Checks data health**: freshness of each series against its expected update cadence, coverage of each indicator, and ten integrity tests (duplicates, future dates, orphan keys, probabilities outside 0 to 1, overdue forecasts).
5. **Scores and monitors forecasts**: Brier score, hit rate and calibration per model version, logged to MLflow and appended to a history table so performance is tracked over time.
6. **Reports** it all in a three-page Power BI report connected to a Databricks SQL warehouse.

| Model state | Data health | Forecast performance |
|---|---|---|
| ![](docs/img/page-1.png) | ![](docs/img/page-2.png) | ![](docs/img/page-3.png) |

## Results so far

- **v0.1 model (frozen 26 Aug 2026):** 2 of 12 thresholds crossed by 22 Sep under a strict reading of each rule, against the model's own claim of 4. One gap was in the model's self-scoring: v0.2 marked "financing stress" as crossed using a different measure from the one v0.1 named.
- **v0.2 model (frozen 22 Sep 2026):** 4 of 5 forecasts resolved. Brier score 0.25, the same as a coin flip. Rebuilt week by week, the score started at 0.06 (one confident call right), worsened to 0.28 as two contrarian calls missed, and settled at 0.25. It got the event calls right (the summit outcome, the IPO) and missed the contrarian ones.
- **Data health caught real problems:** the Data health page flags failing integrity checks from manual data entry (future-dated, duplicate and unmatched readings). That is the point of the page: the business view is only as trustworthy as the checks under it.

Five scored forecasts demonstrate the method, not statistical skill. Nothing here is investment advice.

## Repository layout

```
data/          seed CSVs: indicators, series, readings, thresholds, event_log, forecasts
               forecast_score_history_asof.csv  weekly as-of score history (see below)
sql/           01 setup · 02 status views · 03 practice queries · 04 data health and monitoring
               05 v0.2 outcomes with sources · 06 as-of score history rebuild
notebooks/     01_load_tables (CSV and FRED to Delta) · 02_score_forecasts (pandas, MLflow)
dashboard/     ai_buildout_dashboard.pbix and a PDF export
docs/          WALKTHROUGH.md (build steps) · POWERBI_GUIDE.md (report pages, DAX) · img/
WRITEUP.md     one-page summary
```

## Data model

```
indicators (14) ──< thresholds (24) >── series (14) ──< readings
                         │
                         └──< event_log        forecasts ──> forecast_scores ──> forecast_scores_history
```

Numeric thresholds only count readings from the model's state date onward, so older history can't trigger them. Event thresholds are recorded by hand with evidence and a source link.

## Notes on method

- **As-of score history.** `sql/06_score_history_backfill.sql` recomputes the forecast scores as they would have stood each week, using the resolution date recorded for every forecast. No values are invented. These rows are labelled `asof-backfill`, separate from live MLflow scoring runs.
- **Interpretations are flagged.** Where the model stated confidence in words ("LOW", "expect"), the probabilities used are translations, flagged `prob_is_guess`. Vague thresholds ("sustained", "convergence") got concrete rules, flagged `is_guess`. Both were fixed before outcomes were scored.
- **Sources.** FRED series DFEDTARU, DGS30 and BAMLC0A0CM are public. Other readings are hand-entered from news reports. Rows flagged `is_model_figure` are approximate figures from the model deck.

## How it was built

The model deck and the starter SQL, notebooks and guides were AI-drafted under my direction. I built and ran the pipeline in Databricks Free Edition myself, researched and entered readings, resolved the v0.1 thresholds, and designed and built the Power BI report. The full step-by-step build is in [docs/WALKTHROUGH.md](docs/WALKTHROUGH.md).

To run it: create a Databricks Free Edition workspace, then follow the walkthrough (about 7 hours end to end).

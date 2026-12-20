# Scoring a systems model with data: an AI buildout indicator dashboard

*Paul Carr · December 2026 · one-page summary*

## The question

Between July and September 2026 I directed an AI-assisted model of the AI infrastructure buildout. It treats the buildout as a coupled adaptive system: capital, chips, memory, power, permits and policy, linked by reinforcing and balancing feedback loops. The model makes a strong claim: "the dashboard is the model". Its 14 observable state variables, each with a regime-change threshold, should tell you when the system has changed, before the narrative does. A claim like that is only useful if it can be checked. This project makes it checkable.

## What I built

- **Data model in Databricks:** 14 indicators, 14 data series, 24 threshold rules (8 numeric, 16 event-based), an event log, and 17 dated forecasts from two model versions, stored as Delta tables in Unity Catalog.
- **Pipeline:** a notebook loads the seed data and three public FRED series, converts units, and replaces approximate figures with public data where it exists.
- **Threshold logic in SQL:** views flag each rule as CROSSED, NOT CROSSED or NO DATA from the model's state date onward, and apply the model's own rule that two crossings in a calendar month is a regime change.
- **Data health:** freshness checks against each series' expected cadence, indicator coverage, and ten integrity tests.
- **Forecast monitoring:** Brier score, hit rate and calibration per model version, logged to MLflow and kept as a history, so performance is tracked over time rather than measured once.
- **Dashboard:** a three-page Power BI report (Model state, Data health, Forecast performance) on a Databricks SQL warehouse.

## What I found

- **v0.1 (frozen 26 Aug 2026):** of 12 thresholds, 2 crossed by 22 Sep under a strict reading of each rule, against the model's own claim of 4 of 12. One gap was in the model's self-scoring: v0.2 marked financing stress as crossed using a different measure (the AI investment-grade spread) than the one v0.1 named (neocloud spreads through 450bp). I scored it on v0.1's own rule.
- **v0.2 (frozen 22 Sep 2026):** 4 of 5 forecasts resolved. Brier score 0.25, the same as a coin flip. Week by week it started at 0.06, worsened to 0.28 and settled at 0.25. The model got the event calls right (a short rare-earth extension, the Anthropic listing) and missed its two contrarian calls (the November deadlines splitting apart, and a hyperscaler naming power as its binding constraint).
- **Data health:** the checks caught real data-entry problems in my manual readings (future-dated, duplicate and unmatched rows). That is the case for building the observability layer first: the threshold page is only as reliable as the checks under it.
- **The most useful lesson:** two-thirds of the thresholds are events, not numbers, so the model is harder to falsify than it looks. The confident, contrarian calls are where its edge was supposed to be, and so far they are where it lost.

## Decisions and limits

- Where the model gave confidence in words ("LOW", "expect"), I translated it into probabilities and fixed them before scoring. They are flagged in the data.
- Where a threshold was vague ("sustained", "convergence"), I wrote a concrete rule and flagged it as an interpretation.
- The weekly score history is rebuilt from recorded resolution dates (labelled as such), not from scoring runs made at the time.
- Five scored forecasts demonstrate the method. They are not evidence of skill.
- The model deck, the starter SQL and the notebooks were AI-drafted under my direction. I built and ran the pipeline in Databricks, researched and entered the readings, resolved the thresholds, and built the Power BI report myself.

## Tools

Databricks Free Edition (Delta Lake, Unity Catalog, SQL warehouse, MLflow), PySpark, pandas, SQL, Power BI, DAX, FRED.

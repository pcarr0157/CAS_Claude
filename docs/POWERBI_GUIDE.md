# Power BI build guide: three report pages

This guide picks up after the walkthrough's step 11, once Power BI Desktop is connected to your Databricks SQL warehouse. You'll build a three-page report:

| Page | The question it answers | What it shows a hiring manager |
|---|---|---|
| 1. Model state | What is the model saying right now? | A business-facing dashboard |
| 2. Data health | Can we trust what page 1 says? | Data observability |
| 3. Forecast performance | Has the model been right, and is it getting better or worse? | Monitoring a model's performance over time |

Pages 2 and 3 matter most for the PwC data scientist roles, which ask about data observability, deployed model performance and dashboards. Most portfolio dashboards stop at page 1.

Allow about 3 hours in total: steps A to D take about an hour, and steps E to G about two. Menu names in Power BI change between releases. If one doesn't match, look for the nearest equivalent, and tell Claude what you see.

---

## Before you start

In Databricks:
1. Run `sql/02_views.sql`, then `sql/04_observability.sql`, in the SQL editor.
2. Run notebook `02_score_forecasts` **at least twice**, a few minutes apart, so the history table has more than one point. (After you fill in more outcomes, each run adds another point. That's the trend line on page 3.)

## Step A. Load the data

1. **Home** > **Get data** > **Azure Databricks**. Use the same hostname, HTTP path and token as in step 11, with **Import** mode.
2. In the Navigator, open `workspace` > `ai_buildout` and tick these 10 objects:
   - `v_threshold_status`, `v_regime_check`, `readings`, `series`
   - `v_data_freshness`, `v_indicator_coverage`, `v_data_quality_summary`
   - `v_forecast_performance`, `v_forecast_calibration`, `forecasts`
3. Click **Transform data** (not Load). The **Power Query** editor opens.

**Power Query, briefly:** it's the cleaning step between the source and the model, a bit like an SSIS data flow. Every click becomes a recorded step on the right, and the steps re-run on each refresh. Two things to do here:
- Click `readings` and check that `reading_date` shows a calendar icon (Date type). If it shows ABC, right-click the column header > **Change type** > **Date**. Do the same for `last_reading_date` in `v_data_freshness` and `scored_at` (Date/Time) in `v_forecast_performance`.
- **Close & Apply**.

## Step B. Build the model

Open **Model view** (the third icon on the left side bar). Create two relationships by dragging one column onto the other:

| From (many side) | To (one side) | Why |
|---|---|---|
| `readings[series_id]` | `series[series_id]` | A slicer on series description filters the readings |
| `v_threshold_status[indicator_id]` | `v_indicator_coverage[indicator_id]` | Clicking an indicator's coverage filters its rules |

Check that each relationship line shows **1** at the `series` and `v_indicator_coverage` ends, and **\*** (many) at the other end. Leave the other tables unconnected. They each feed their own visuals.

**Concept: star schema.** `readings` is a *fact* table (many rows of measurements), and `series` is a *dimension* (one row per thing being measured). Power BI works best when filters flow from dimensions to facts, one way. This is the most common Power BI interview topic after DAX.

## Step C. Create the measures (DAX)

A **measure** is a formula that's calculated for whatever filters are active, like a SQL aggregate that re-runs for every cell of a visual. Make a home for them: **Home** > **Enter data**, name the table `_Measures`, and click **Load**. Then for each formula below, select `_Measures` in the Data pane, click **New measure**, paste the formula and press Enter.

```DAX
Thresholds Crossed =
CALCULATE ( COUNTROWS ( v_threshold_status ), v_threshold_status[status] = "CROSSED" )

Rules Without Data =
CALCULATE ( COUNTROWS ( v_threshold_status ), v_threshold_status[status] = "NO DATA" )

Regime Change =
IF (
    CALCULATE ( COUNTROWS ( v_regime_check ), v_regime_check[regime_change] = TRUE () ) > 0,
    "Regime change signalled",
    "No regime change"
)

Status Color =
SWITCH (
    SELECTEDVALUE ( v_threshold_status[status] ),
    "CROSSED", "#D64545",
    "NOT CROSSED", "#9AA0A6",
    "NO DATA", "#E8B339"
)
```

Data health:

```DAX
Fresh Series % =
DIVIDE (
    CALCULATE ( COUNTROWS ( v_data_freshness ), v_data_freshness[freshness_status] = "FRESH" ),
    COUNTROWS ( v_data_freshness )
)

Stale or Missing Series =
CALCULATE ( COUNTROWS ( v_data_freshness ), v_data_freshness[freshness_status] <> "FRESH" )

Failing Checks =
CALCULATE ( COUNTROWS ( v_data_quality_summary ), v_data_quality_summary[result] = "FAIL" )

Failing Errors =
CALCULATE (
    COUNTROWS ( v_data_quality_summary ),
    v_data_quality_summary[result] = "FAIL",
    v_data_quality_summary[severity] = "ERROR"
)

Public Data Share =
1 - AVERAGE ( v_data_freshness[share_model_figures] )

Freshness Color =
SWITCH (
    SELECTEDVALUE ( v_data_freshness[freshness_status] ),
    "FRESH", "#3B8E5A",
    "STALE", "#E8B339",
    "NO DATA", "#D64545"
)
```

Forecast performance:

```DAX
Latest Brier =
VAR LastRun = MAX ( v_forecast_performance[scored_at] )
RETURN
    CALCULATE ( MAX ( v_forecast_performance[brier] ), v_forecast_performance[scored_at] = LastRun )

Coin-flip Brier = 0.25

Latest Share Resolved =
VAR LastRun = MAX ( v_forecast_performance[scored_at] )
RETURN
    CALCULATE ( MAX ( v_forecast_performance[share_resolved] ), v_forecast_performance[scored_at] = LastRun )

Overdue Forecasts =
CALCULATE (
    COUNTROWS ( forecasts ),
    ISBLANK ( forecasts[outcome] ),
    forecasts[resolve_by] < TODAY ()
)
```

After creating them, select each percentage measure (`Fresh Series %`, `Public Data Share`, `Latest Share Resolved`) and set **Format** to *Percentage* on the Measure tools ribbon.

**Concept: `CALCULATE`.** It's the one DAX function to really understand. It evaluates an expression after changing the filters. `Latest Brier` first finds the latest run *within the current filters* (for example, a slicer set to v0.2), then keeps the filters on the model version but replaces the filter on `scored_at` with that one timestamp. If you can explain that sentence, you can handle most DAX interview questions.

## Step D. Page 1: Model state

Rename the page tab at the bottom to **Model state**.

1. **Three cards across the top:** `Thresholds Crossed`, `Rules Without Data`, `Regime Change`.
2. **Table**, left half: `v_threshold_status` with `state_variable`, `rule_text`, `status`, `first_crossed_on`, `latest_value`.
   - Select the table > **Format visual** > **Cell elements** > choose the `status` series > turn **Font color** on (easier to read than a colored background) > **fx** > *Format style:* **Field value** > *What field:* **Status Color**.
   - If **Status Color** isn't listed (the *All data* section can show up empty), add the measure to the table first, pick it under *Data in this visual*, click OK, then remove it from the table. The coloring stays.
   - This is cleaner than writing rules, because the colors live in one measure.
3. **Slicer**, right side: `series[description]`, as a dropdown, with single select on.
4. **Line chart** under the slicer: `readings[reading_date]` on the X-axis and `readings[value]` on the Y-axis. In the **Analytics** pane (the magnifying-glass icon), add a **Constant line**. Set it to 150 while the AI spread series is selected, to show threshold T09a.
5. **Text box** in the footer: "Figures flagged as model figures are approximate. Not investment advice."

## Step E. Page 2: Data health

New page, named **Data health**.

1. **Four cards:** `Fresh Series %`, `Stale or Missing Series`, `Failing Errors`, `Public Data Share`.
2. **Table:** `v_data_freshness` with `description`, `freshness_status`, `last_reading_date`, `days_since_last`, `expected_max_age_days`, `is_public_series`. Color the text of `freshness_status` with the **Freshness Color** measure, the same way as on page 1 (including the add-then-remove workaround if needed).
3. **Table:** `v_data_quality_summary` with `check_name`, `severity`, `failed_rows`, `result`. Add a rule-based background on `result`: FAIL is red, PASS is green.
4. **Stacked bar chart:** `v_indicator_coverage[state_variable]` on the Y-axis, with `n_rules_crossed`, `n_rules_no_data` and `n_rules_interpreted` as values. Check each one says **Sum of**, not **Count of**: if it says Count, click its dropdown arrow and choose **Sum** (if Sum isn't offered, set the column's type to *Whole number* under **Column tools**). Add `coverage_status` to the tooltips: it shows when you hover over a bar.

**What you should see at first:** most series STALE, `I01 Memory` BLIND, and the "past resolve-by date but unresolved" check failing. That isn't a bug. It's the honest state of a model whose readings stop at 22 Sep, and it's the best talking point on this page. When you add readings (walkthrough step 8) and refresh, it turns green. Take a screenshot before and after: the pair tells the story of the project.

## Step F. Page 3: Forecast performance

New page, named **Forecast performance**.

1. **Slicer:** `v_forecast_performance[model_version]`.
2. **Cards:** `Latest Brier`, `Latest Share Resolved`, `Overdue Forecasts`.
3. **Line chart:** `scored_at` on the X-axis, `brier` on the Y-axis. In Analytics, add a **Constant line** at 0.25 labelled "coin flip". Below the line, the model is beating chance.
   - If the X-axis collapses into Year/Quarter/Month, click the down-arrow next to `scored_at` in the field well and choose `scored_at` instead of *Date Hierarchy*.
4. **Scatter chart** (calibration): `v_forecast_calibration[mean_prob]` on the X-axis and `observed_rate` on the Y-axis, sized by `n_resolved`. Set both axes to run from 0 to 1. Power BI has no built-in diagonal line, so add a text box: "Perfect calibration lies on the diagonal."
5. **Table:** `forecasts` with `forecast_id`, `model_version`, `statement`, `prob_assigned`, `outcome`, `resolve_by`, `evidence`.

**Concept: why keep a history.** A single Brier score is an evaluation. Scores kept run after run are *monitoring*. That's how deployed models are watched in production: is accuracy drifting, and are outcomes arriving to score against? `share_resolved` is the second question. A model can look fine only because nothing has resolved yet.

## Step G. Finish and share

1. **View** > **Themes**: pick one plain theme and use it on all three pages.
2. Save as `ai_buildout_dashboard.pbix`.
3. **File** > **Export** > **Export to PDF**, for the GitHub README and for interviews.
4. Take one screenshot per page and save them in a `docs/` folder.

**On publishing online:** the Power BI Service (app.powerbi.com) generally needs a work or school email account to sign up, so a personal email may not work. For a portfolio, the PDF, screenshots and `.pbix` file are enough. The `.pbix` doesn't store your Databricks token, but it does contain the imported data, which is fine here because all of it is public or from your own deck.

## Refreshing after an update

1. Add readings or outcomes in Databricks (walkthrough step 8 or 9).
2. Re-run notebook `02_score_forecasts` if you changed any outcomes.
3. In Power BI, click **Home** > **Refresh**.

## Talking points for an interview

- "I separated *what the model says* from *whether to trust it*. Page 2 runs integrity tests and freshness checks on every refresh, and page 1 is only as good as page 2."
- "I score the model's forecasts on every run, and keep the history with the MLflow run ID, so performance is tracked over time, not measured once."
- "Calibration and the share of forecasts resolved matter as much as accuracy. A model with nothing resolved looks perfect."
- Be ready to say what you would add for a production system: scheduled jobs instead of manual runs, alerts when an ERROR check fails, and DirectQuery or a scheduled refresh in the Power BI Service.

# Databricks walkthrough: the AI buildout indicator dashboard

You will build this yourself, one step at a time. Each step says **what to click**, **what you should see**, and **what the concept is**, compared with SQL Server where that helps.

**Lean path (about 7 hours, in five sittings of 60 to 90 minutes).** Each sitting ends with something working, so you can stop anywhere and pick up later.

| Sitting | Steps | Time | You will have |
|---|---|---|---|
| 1 | 1, 3, 4, 5 | ~45 min | A Databricks account, a schema, and all nine files uploaded |
| 2 | 6, 7 | ~60 min | Delta tables, and the status and data-health views |
| 3 | 8 (short version), 9 | ~75 min | Current readings, and forecast scores logged in MLflow |
| 4 | 11, then Power BI guide steps A to D | ~90 min | Power BI connected, with page 1 (Model state) built |
| 5 | Power BI guide steps E to G, then 12 | ~90 min | Pages 2 and 3, a PDF export, and the files ready for GitHub |

Skip on the lean path: step 2 (tour) and step 10 (built-in dashboard). Come back to them if you have time.

Time per step: 1 Account (10 min) · 2 Tour (10, optional) · 3 Schema (5) · 4 Upload (10) · 5 FRED (15) · 6 Load notebook (25) · 7 Views (35) · 8 Readings (45 short version, 90 full) · 9 Scoring (30) · 10 Databricks dashboard (20, optional) · 11 Power BI connect (30) · 12 GitHub prep (30).

Menu names in Databricks change from time to time. If a label below doesn't match what you see, look for the closest match, and tell Claude what the screen shows.

---

## The map: SQL Server words vs Databricks words

| You know (SQL Server) | Databricks | Note |
|---|---|---|
| Server / instance | Workspace | Your web-based environment |
| Database | **Catalog** + **schema** | Three-level names: `workspace.ai_buildout.readings` |
| Table | **Delta table** | Parquet files plus a transaction log. Supports `UPDATE`, `MERGE`, and history |
| A folder of CSVs on a file share | **Volume** | Files, governed like tables, at `/Volumes/catalog/schema/volume/` |
| SSMS query window | **SQL editor** | Runs on a **SQL warehouse** (the compute) |
| Jupyter notebook | **Notebook** | Python and SQL cells mixed, `%sql` switches a cell |
| (nothing built in) | **MLflow** | Records runs of analysis or models: parameters, metrics, files |
| SSRS / Power BI | **AI/BI dashboards**, or Power BI connected to a warehouse | |

The big idea is a **lakehouse**: data sits once, in open-format files, and both SQL and Python read the same tables. In SQL Server, Python lives outside the database. Here they share one copy.

---

## Step 1. Create your Free Edition account

1. Go to **databricks.com/learn/free-edition** and sign up. Use a personal email, since this is your portfolio.
2. Pick the region closest to you if asked.
3. When it finishes, you land on the workspace home page.

**What Free Edition gives you:** serverless compute only (you never start or size a cluster), Python and SQL, one small SQL warehouse, Unity Catalog, MLflow, and dashboards. It doesn't expire. It has daily usage limits and limited outbound internet, which is why you will download the FRED files yourself instead of fetching them from code.

> Claude did not create this account for you, and won't. Tell Claude if signup asks for something unexpected, such as a credit card.

## Step 2. Take the tour (10 minutes)

Click through the left sidebar and find each of these:

- **Workspace**: your files and notebooks, like a home folder.
- **Catalog**: the data browser. Open `workspace`, then `default`. This is where schemas, tables and volumes live.
- **SQL Editor**: the SSMS-style query window.
- **SQL Warehouses** (sometimes under *Compute*): you should see one called *Serverless Starter Warehouse*.
- **Experiments**: MLflow. It's empty for now.
- **Dashboards**: built-in dashboards.

## Step 3. Create the schema and volume

1. Open **SQL Editor**. At the top, check that the *Serverless Starter Warehouse* is selected.
2. Open `sql/01_setup.sql` from this project on your computer, copy it, and paste it into the editor.
3. Click **Run all** (or Ctrl+Shift+Enter).
4. In **Catalog**, refresh, and open `workspace` > `ai_buildout`. You should see a **Volumes** entry with `raw` inside.

**Concept:** `CREATE SCHEMA` is `CREATE DATABASE` in SQL Server terms. A **volume** holds files that are not tables yet. Keeping raw files separate from tables is a standard pattern called *bronze* (raw) then *silver* (cleaned).

## Step 4. Upload the seed data

1. In **Catalog**, click the `raw` volume, then **Upload to this volume**.
2. Upload all six files from the project's `data/` folder: `indicators.csv`, `series.csv`, `readings.csv`, `thresholds.csv`, `event_log.csv`, `forecasts.csv`.
3. You should see the six files listed in the volume.

Before you go on, open `data/thresholds.csv` in Excel and read it. Each of the model's 14 indicators has one or more rules. A rule is either **numeric** (a series crosses a number) or an **event** (something happens, which you record by hand). Rows marked `is_guess = true` are where the model wasn't specific and Claude had to choose a wording. Change those if you disagree.

## Step 5. Download the FRED series and upload them

These three are real public data, and they replace the approximate figures from the model.

1. Go to each page, click **Download**, and choose **CSV (data)**. Set the start date to 2023-01-01 if asked. Don't rename the files.
   - fred.stlouisfed.org/series/**DFEDTARU** (fed funds upper limit)
   - fred.stlouisfed.org/series/**DGS30** (30-year Treasury)
   - fred.stlouisfed.org/series/**BAMLC0A0CM** (ICE BofA US Corporate Index spread)
2. Upload the three files into the same `raw` volume.

## Step 6. Load the tables with a notebook

1. In **Workspace**, open your home folder and choose **Import** from the menu (or right-click). Import `notebooks/01_load_tables.py` and `notebooks/02_score_forecasts.py`.
2. Open `01_load_tables`. At the top right, connect to **Serverless** compute.
3. Run the cells one by one with **Shift+Enter**. Read each markdown cell first.

**What you should see:**
- The first cell lists nine files in the volume.
- The load cell prints six tables with row counts (14 indicators, 14 series, 15 readings, 24 thresholds, 16 event rows, 17 forecasts).
- The FRED cell prints three "loaded as" lines.
- The final `%sql` cell shows the readings per series, now with hundreds of daily rows for the three FRED series.
- `DESCRIBE HISTORY` shows two versions of `readings`: the seed load, and the FRED merge.

**Concept: why explicit schemas.** The notebook tells Spark each column's type rather than letting it guess. That is the same discipline as writing `CREATE TABLE` before a `BULK INSERT`.

**Concept: Delta history.** Every write creates a version. `SELECT * FROM readings VERSION AS OF 0` reads the table as it was before the FRED merge. SQL Server needs temporal tables set up in advance to do this. Delta does it by default.

**Try it:** in a new cell, run `spark.table("workspace.ai_buildout.readings").toPandas().head()`. That is your familiar pandas DataFrame, read from a Delta table.

## Step 7. Create the views and explore

1. Back in **SQL Editor**, paste and run `sql/02_views.sql`. It creates four views:
   - `v_latest_readings`: the newest value of each series.
   - `v_threshold_status`: every rule with CROSSED, NOT CROSSED or NO DATA, and the date it first crossed.
   - `v_regime_check`: the model's operating rule 3, "two thresholds crossed in one month is a regime change".
   - `v_ai_ig_premium`: the AI spread minus the broad IG index, on dates where both exist.
2. Paste and run `sql/04_observability.sql`. It adds the **data health** layer: `v_data_freshness` (is each series as recent as it should be), `v_indicator_coverage`, `v_data_quality_checks` (ten integrity tests, such as duplicate readings or probabilities outside 0 to 1), and the forecast-performance views. Run `SELECT * FROM v_data_quality_summary` and `SELECT * FROM v_data_freshness`. Most series show STALE: the model's figures stop at 22 Sep, and step 8 fixes that.
3. Open `sql/03_explore_queries.sql` and run the queries **one at a time** (highlight one and press Ctrl+Enter). Read each result before going on.

**What to look for:**
- In `forecasts`, v0.1 has all 12 thresholds from its 26 Aug dashboard. Three are blank because v0.2 never says what happened to them (F1-02 memory supply, F1-05 margin capture, F1-10 leverage). Resolving those is part of step 8.
- In Q2, `T12a` (second Fed hike) should now show a real status from FRED data, not the model's figure.
- In Q3, the NO DATA rows are your to-do list. You should see one row, `T01` (HBM4 per-bit price), which has no reading. `T12b` (30-year Treasury above 5.50%) has a status, because the DGS30 file from step 5 supplies its data. It would only show NO DATA if that file were missing.
- Read `v_threshold_status` in `02_views.sql` slowly. It uses CTEs, `ROW_NUMBER()`, `UNION ALL` and a `CASE` inside a join condition, all of which are standard SQL you already know from SQL Server. The one new idea is `active_from`: a rule only counts readings after the model's state date of 22 Sep 2026, so the 2023 Fed rate of 5.50% doesn't count as a "second hike".

## Step 8. Update the readings (the model's rule 1)

**Short version (45 min):** do only the AI IG spread, the Muse token cap, the Anthropic IPO, the 10 Nov outcome, and F1-09. That's enough for the dashboard to show real crossings and fresh data. Do the rest later.

The model's first operating rule is "update readings, not narratives". The model's own figures stop at 22 Sep 2026, and Claude's knowledge doesn't cover what happened after that, so this step is yours. For each item, find the current figure in the news and add a row with an `INSERT` (examples are at the bottom of `03_explore_queries.sql`).

Numeric readings to look up:
- [ ] AI-issuer IG spread (`AI_IG_SPREAD`)
- [ ] Muse free-tier token cap (`AGENT_TOKEN_CAP`)
- [ ] Sites blocking agents (`AGENT_BLOCKERS`)
- [ ] Local moratorium count (`MORATORIUM_COUNT`)
- [ ] HBM4 and HBM3E prices (`HBM4_USD_STACK`, `HBM3E_USD_STACK`)
- [ ] The latest PJM auction result, and check the 2025-26 figure of $269.92, which Claude recalled from memory and which is not in the model

v0.1 thresholds to resolve in `forecasts` (set `outcome` to 1 or 0, with evidence):
- [ ] F1-02: was greenfield DDR5 capacity announced between 26 Aug and 22 Sep?
- [ ] F1-05: did Lumentum or another component leader report a sequential drop in operating margin?
- [ ] F1-10: did SEC subpoena outcomes force disclosed haircuts?
- [ ] F1-09: decide whether to accept the deck's CROSSED verdict (see its evidence note)

Events to record in `event_log`, with what happened and a link:
- [ ] 24 Sep summit: was the rare-earth extension longer than six months? (`T14a`)
- [ ] 28 Oct FOMC: a second hike? (This one comes from FRED automatically.)
- [ ] 3 Nov midterms (`T08a`): first write down what result would count, then record it.
- [ ] 10 Nov: did the tariff truce and the rare-earth suspension resolve differently? (`T14b`)
- [ ] Anthropic IPO: did it list, and when? (`T13`)

After each insert, re-run Q2 and Q4. Watch the statuses change.

**Concept:** `INSERT`, `UPDATE` and `DELETE` work on Delta tables like on SQL Server tables. Each one is a new version in `DESCRIBE HISTORY`, so you can always see what changed and when. That makes it an honest audit trail of the model.

## Step 9. Score the forecasts, and meet MLflow

1. Fill in the v0.2 outcomes first. For each of `F2-1` to `F2-5` that has resolved, run an `UPDATE` like the one in the notebook's markdown cell, setting `outcome` (1 or 0), `resolved_on` and `evidence`.
2. Open `02_score_forecasts` and run it top to bottom.
3. Click **Experiments** in the sidebar, then `ai_buildout_forecast_scoring`, then the run. You'll see the parameters, the metrics such as `v0_2_brier`, and the input file saved as an artifact.

**Concept: the Brier score.** For each forecast, take (probability minus outcome) squared, then average. 0 is perfect. Always saying 50% scores 0.25, so `brier_skill_vs_coinflip` above 0 means the model beat a coin flip. With five forecasts this is a demonstration of the method, not proof of skill. Say exactly that in interviews.

**Be careful about one thing:** the deck states confidence in words ("LOW", "expect"). The numbers in `prob_assigned` are Claude's translations, marked `prob_is_guess`. If you want to change them, do it before you fill in outcomes, and say so in the write-up. Changing them after seeing outcomes would be grading your own homework.

**Concept: MLflow.** An experiment is a folder of runs. Each run records what went in and what came out. Here it tracks forecast scores over time. In a job, the same tool tracks model training runs. Schneider names MLflow, and this is the honest version of "I have used MLflow".

## Step 10. Build a built-in Databricks dashboard (a warm-up for Power BI)

1. **Dashboards** > **Create dashboard**.
2. On the **Data** tab, add datasets by choosing tables or views: `v_threshold_status`, `v_regime_check`, `readings`, `forecast_scores`.
3. On the canvas, add:
   - A **counter** of rows in `v_threshold_status` where `status = 'CROSSED'`.
   - A **table** of `v_threshold_status` showing `state_variable`, `rule_text`, `status`, `first_crossed_on`, `latest_value`.
   - A **line chart** of `readings` with `reading_date` on x, `value` on y, and a filter on `series_id`.
4. **Publish** it.

This takes about 20 minutes and gives you a working version before Power BI.

## Step 11. Connect Power BI

**You need Power BI Desktop, which runs only on Windows.** It's free from the Microsoft Store. If you don't have a Windows PC, tell Claude: the Databricks dashboard from Step 10 can be the portfolio dashboard instead, or you can use a Windows virtual machine.

**Get the connection details from Databricks:**
1. **SQL Warehouses** > *Serverless Starter Warehouse* > **Connection details**. Copy the **Server hostname** and **HTTP path**.
2. Click your profile picture (top right) > **Settings** > **Developer** > **Access tokens** > **Generate new token**. Name it `powerbi` and set it to expire in 90 days. Copy it now, because it is shown only once. Treat it like a password, and never put it in a file you push to GitHub.

> Claude expects personal access tokens to work in Free Edition, but hasn't been able to check. If the Access tokens page is missing, stop here and tell Claude.

**Connect:**
1. In Power BI Desktop: **Get data** > search **Databricks** > choose **Azure Databricks** (it works for any Databricks workspace, not just Azure ones).
2. Paste the hostname and HTTP path. For **Data connectivity mode**, choose **Import**. Import copies the data into Power BI once, so the warehouse doesn't have to wake up every time you click a visual.
3. For authentication, choose **Personal Access Token** and paste the token.
4. In the Navigator, open `workspace` > `ai_buildout`, tick the 10 tables and views listed in POWERBI_GUIDE.md step A.

**Build the report:** follow [POWERBI_GUIDE.md](POWERBI_GUIDE.md). It covers three pages (Model state, Data health, Forecast performance), with the DAX measures written out.

**Concept: Import vs DirectQuery.** Import copies the data in and is fast, but needs a refresh. DirectQuery queries Databricks live every time. On the small free warehouse, Import is the sensible choice. Interviewers ask about this.

## Step 12. Get it ready for GitHub (ask Claude before pushing)

Your GitHub is empty, so this becomes your first public repository. Before anything is pushed, Claude will ask you to confirm. Checklist:
- [ ] Export your notebooks (**File** > **Export** > *Source file*) so your edits replace the starter versions.
- [ ] Export the dashboard as a screenshot or PDF for the README.
- [ ] Never commit the access token, or a `.pbix` that has saved credentials in it.
- [ ] Update `README.md` and `WRITEUP.md` with your own results and what you changed.

Databricks also has **Git folders**, which connect the workspace to a GitHub repository directly. It's worth learning as a next step, after the first push.

---

## Glossary

- **Delta table:** the default Databricks table format. Parquet data files plus a JSON transaction log. Gives ACID writes, history and time travel.
- **Unity Catalog:** the permission and naming layer. `catalog.schema.table`.
- **Volume:** a governed folder of files inside a schema.
- **Serverless:** Databricks manages the compute. You don't size clusters.
- **SQL warehouse:** the compute behind the SQL editor, dashboards and Power BI.
- **Spark DataFrame:** like a pandas DataFrame, but split across machines and evaluated lazily, only when you ask for a result.
- **MLflow:** tracks runs: parameters, metrics and artifacts.
- **Brier score:** the mean squared error of probability forecasts against 0/1 outcomes.

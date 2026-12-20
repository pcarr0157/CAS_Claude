-- 04_observability.sql
-- Data observability and model-performance monitoring.
-- Run after 02_views.sql. Re-run whenever you change these definitions (not after each data update:
-- views always read the current tables).
--
-- Four questions a data team asks of any pipeline, answered as views:
--   1. Freshness:    is each series as recent as it should be?        -> v_data_freshness
--   2. Coverage:     which indicators can we actually evaluate?        -> v_indicator_coverage
--   3. Validity:     do the tables pass basic integrity tests?         -> v_data_quality_checks
--   4. Performance:  how good are the model's forecasts, over time?    -> v_forecast_performance, v_forecast_calibration

USE workspace.ai_buildout;

-- 1. Freshness -------------------------------------------------------------------
-- expected_max_age_days comes from series.csv: 7 for daily FRED data, 30 to 90 for
-- hand-entered news figures, 400 for the annual PJM auction.
CREATE OR REPLACE VIEW v_data_freshness AS
WITH stats AS (
  SELECT series_id,
         COUNT(*)                                             AS n_readings,
         MAX(reading_date)                                    AS last_reading_date,
         AVG(CASE WHEN is_model_figure THEN 1.0 ELSE 0.0 END) AS share_model_figures
  FROM readings
  WHERE value IS NOT NULL
  GROUP BY series_id
)
SELECT s.series_id,
       s.indicator_id,
       s.description,
       s.is_public_series,
       s.expected_max_age_days,
       COALESCE(st.n_readings, 0)                       AS n_readings,
       st.last_reading_date,
       DATEDIFF(CURRENT_DATE(), st.last_reading_date)   AS days_since_last,
       st.share_model_figures,
       CASE WHEN st.last_reading_date IS NULL THEN 'NO DATA'
            WHEN DATEDIFF(CURRENT_DATE(), st.last_reading_date) > s.expected_max_age_days THEN 'STALE'
            ELSE 'FRESH' END                            AS freshness_status
FROM series s
LEFT JOIN stats st ON st.series_id = s.series_id;

-- 2. Coverage per indicator --------------------------------------------------------
-- An indicator is only as trustworthy as its weakest rule. BLIND = no rule has data,
-- PARTIAL = some rules have none, STALE = nothing checked in the last 30 days.
CREATE OR REPLACE VIEW v_indicator_coverage AS
SELECT i.indicator_id,
       i.state_variable,
       COUNT(*)                                                       AS n_rules,
       SUM(CASE WHEN ts.operator = 'event' THEN 1 ELSE 0 END)         AS n_event_rules,
       SUM(CASE WHEN ts.status = 'NO DATA' THEN 1 ELSE 0 END)         AS n_rules_no_data,
       SUM(CASE WHEN ts.is_guess THEN 1 ELSE 0 END)                   AS n_rules_interpreted,
       SUM(CASE WHEN ts.status = 'CROSSED' THEN 1 ELSE 0 END)         AS n_rules_crossed,
       MAX(ts.latest_date)                                            AS last_evidence_date,
       CASE WHEN SUM(CASE WHEN ts.status = 'NO DATA' THEN 1 ELSE 0 END) = COUNT(*) THEN 'BLIND'
            WHEN SUM(CASE WHEN ts.status = 'NO DATA' THEN 1 ELSE 0 END) > 0         THEN 'PARTIAL'
            WHEN DATEDIFF(CURRENT_DATE(), MAX(ts.latest_date)) > 30           THEN 'STALE'
            ELSE 'COVERED' END                                        AS coverage_status
FROM indicators i
JOIN v_threshold_status ts ON ts.indicator_id = i.indicator_id
GROUP BY i.indicator_id, i.state_variable;

-- 3. Data quality checks -------------------------------------------------------------
-- Each row is one test. failed_rows = 0 means PASS. Severity says whether a failure
-- breaks the dashboard (ERROR) or just needs attention (WARN).
CREATE OR REPLACE VIEW v_data_quality_checks AS
SELECT 'readings: duplicate series and date' AS check_name, 'ERROR' AS severity,
       COUNT(*) AS failed_rows
FROM (SELECT series_id, reading_date FROM readings
      GROUP BY series_id, reading_date HAVING COUNT(*) > 1) d
UNION ALL
SELECT 'readings: dated in the future', 'ERROR', COUNT(*)
FROM readings WHERE reading_date > CURRENT_DATE()
UNION ALL
SELECT 'readings: series not in series table', 'ERROR', COUNT(*)
FROM readings r LEFT JOIN series s ON s.series_id = r.series_id
WHERE s.series_id IS NULL
UNION ALL
SELECT 'readings: missing value', 'WARN', COUNT(*)
FROM readings WHERE value IS NULL
UNION ALL
SELECT 'thresholds: numeric rule points at unknown series', 'ERROR', COUNT(*)
FROM thresholds t LEFT JOIN series s ON s.series_id = t.series_id
WHERE t.operator <> 'event' AND s.series_id IS NULL
UNION ALL
SELECT 'thresholds: event rule with no event_log row', 'WARN', COUNT(*)
FROM thresholds t LEFT JOIN (SELECT DISTINCT threshold_id FROM event_log) e
  ON e.threshold_id = t.threshold_id
WHERE t.operator = 'event' AND e.threshold_id IS NULL
UNION ALL
SELECT 'forecasts: probability outside 0 to 1', 'ERROR', COUNT(*)
FROM forecasts WHERE prob_assigned < 0 OR prob_assigned > 1
UNION ALL
SELECT 'forecasts: outcome not 0 or 1', 'ERROR', COUNT(*)
FROM forecasts WHERE outcome IS NOT NULL AND outcome NOT IN (0, 1)
UNION ALL
SELECT 'forecasts: resolved without evidence', 'WARN', COUNT(*)
FROM forecasts WHERE outcome IS NOT NULL AND (evidence IS NULL OR evidence = '')
UNION ALL
SELECT 'forecasts: past resolve-by date but unresolved', 'WARN', COUNT(*)
FROM forecasts WHERE outcome IS NULL AND resolve_by < CURRENT_DATE();

-- Same checks with a PASS/FAIL label, for the dashboard.
CREATE OR REPLACE VIEW v_data_quality_summary AS
SELECT check_name, severity, failed_rows,
       CASE WHEN failed_rows = 0 THEN 'PASS' ELSE 'FAIL' END AS result
FROM v_data_quality_checks;

-- 4a. Forecast performance over time ---------------------------------------------------
-- forecast_scores_history gets one row per model version each time notebook 02 runs.
-- This is the same pattern as monitoring a deployed model: score on a schedule, keep
-- every score, and watch the trend rather than one number.
CREATE TABLE IF NOT EXISTS forecast_scores_history (
  model_version STRING, n_forecasts INT, n_resolved INT, thresholds_crossed INT,
  brier DOUBLE, brier_skill_vs_coinflip DOUBLE, hit_rate DOUBLE,
  scored_at TIMESTAMP, mlflow_run_id STRING
);

CREATE OR REPLACE VIEW v_forecast_performance AS
SELECT model_version,
       scored_at,
       mlflow_run_id,
       n_forecasts,
       n_resolved,
       ROUND(n_resolved / n_forecasts, 3)                              AS share_resolved,
       thresholds_crossed,
       brier,
       brier_skill_vs_coinflip,
       hit_rate,
       brier - LAG(brier) OVER (PARTITION BY model_version ORDER BY scored_at) AS brier_change
FROM forecast_scores_history;

-- 4b. Calibration ------------------------------------------------------------------------
-- Of the forecasts given ~60%, did about 60% happen? With five forecasts this shows the
-- method, not a verdict.
CREATE OR REPLACE VIEW v_forecast_calibration AS
SELECT model_version,
       FLOOR(prob_assigned * 10) / 10           AS prob_bin_low,
       COUNT(*)                                  AS n_resolved,
       ROUND(AVG(prob_assigned), 3)              AS mean_prob,
       ROUND(AVG(CAST(outcome AS DOUBLE)), 3)    AS observed_rate
FROM forecasts
WHERE forecast_type = 'probabilistic' AND outcome IS NOT NULL
GROUP BY model_version, FLOOR(prob_assigned * 10) / 10;

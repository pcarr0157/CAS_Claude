-- 06_score_history_backfill.sql
-- Rebuilds the forecast-score history "as of" each week since the v0.2 state date,
-- using the resolved_on date already recorded for every forecast.
--
-- Nothing here is invented: each weekly row is the score the model WOULD have shown if
-- notebook 02 had been run on that date, given the outcomes known by then. Rows are
-- labelled mlflow_run_id = 'asof-backfill' so they can always be told apart from real
-- scoring runs (which carry a real MLflow run id). Safe to re-run.

USE workspace.ai_buildout;

DELETE FROM forecast_scores_history WHERE mlflow_run_id = 'asof-backfill';

INSERT INTO forecast_scores_history
WITH days AS (
  SELECT explode(sequence(DATE'2026-09-22', current_date(), INTERVAL 7 DAYS)) AS as_of
),
known AS (
  SELECT d.as_of, f.model_version, f.forecast_type, f.prob_assigned,
         CASE WHEN f.outcome IS NOT NULL AND f.resolved_on <= d.as_of THEN f.outcome END AS outcome_known
  FROM forecasts f CROSS JOIN days d
),
agg AS (
  SELECT model_version, as_of,
         CAST(COUNT(*) AS INT)                                              AS n_forecasts,
         CAST(COUNT(outcome_known) AS INT)                                  AS n_resolved,
         CAST(SUM(CASE WHEN forecast_type = 'threshold_watch' THEN outcome_known END) AS INT) AS thresholds_crossed,
         AVG(CASE WHEN forecast_type = 'probabilistic' AND outcome_known IS NOT NULL
                  THEN POWER(prob_assigned - outcome_known, 2) END)         AS brier,
         AVG(CASE WHEN forecast_type = 'probabilistic' AND outcome_known IS NOT NULL
                  THEN CASE WHEN (prob_assigned >= 0.5) = (outcome_known = 1) THEN 1.0 ELSE 0.0 END END) AS hit_rate
  FROM known
  GROUP BY model_version, as_of
)
SELECT model_version, n_forecasts, n_resolved, thresholds_crossed,
       brier, 1 - brier / 0.25 AS brier_skill_vs_coinflip, hit_rate,
       CAST(as_of AS TIMESTAMP) AS scored_at,
       'asof-backfill' AS mlflow_run_id
FROM agg;

-- Check: one row per model version per week
SELECT model_version, scored_at, n_resolved, brier
FROM forecast_scores_history
ORDER BY model_version, scored_at;

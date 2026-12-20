-- 02_views.sql
-- Run after notebooks/01_load_tables has created the Delta tables.
-- These views are what the dashboards read.

USE workspace.ai_buildout;

-- 1. Latest reading for each series --------------------------------------------
-- ROW_NUMBER() numbers each series' readings newest-first, and we keep row 1.
CREATE OR REPLACE VIEW v_latest_readings AS
SELECT series_id, reading_date, value, source_note, is_model_figure
FROM (
  SELECT r.*,
         ROW_NUMBER() OVER (PARTITION BY series_id ORDER BY reading_date DESC) AS rn
  FROM readings r
  WHERE value IS NOT NULL
) ranked
WHERE rn = 1;

-- 2. Status of every threshold -------------------------------------------------
-- Numeric thresholds: compare each reading on or after active_from to the rule.
-- Event thresholds: look at the most recent row in event_log.
CREATE OR REPLACE VIEW v_threshold_status AS
WITH numeric_hits AS (
  SELECT t.threshold_id,
         MIN(r.reading_date) AS first_crossed_on
  FROM thresholds t
  JOIN readings r
    ON r.series_id = t.series_id
   AND r.reading_date >= t.active_from
  WHERE t.operator <> 'event'
    AND CASE t.operator
          WHEN '>'  THEN r.value >  t.threshold_value
          WHEN '>=' THEN r.value >= t.threshold_value
          WHEN '<'  THEN r.value <  t.threshold_value
          WHEN '<=' THEN r.value <= t.threshold_value
        END
  GROUP BY t.threshold_id
),
numeric_status AS (
  SELECT t.threshold_id,
         CASE WHEN h.first_crossed_on IS NOT NULL THEN 'CROSSED'
              WHEN l.value IS NULL THEN 'NO DATA'
              ELSE 'NOT CROSSED' END              AS status,
         h.first_crossed_on,
         l.value                                  AS latest_value,
         l.reading_date                           AS latest_date
  FROM thresholds t
  LEFT JOIN numeric_hits h      ON h.threshold_id = t.threshold_id
  LEFT JOIN v_latest_readings l ON l.series_id = t.series_id
  WHERE t.operator <> 'event'
),
event_latest AS (
  SELECT threshold_id, status_date, occurred, evidence,
         ROW_NUMBER() OVER (PARTITION BY threshold_id ORDER BY status_date DESC) AS rn
  FROM event_log
),
event_first AS (
  SELECT threshold_id, MIN(status_date) AS first_crossed_on
  FROM event_log
  WHERE occurred
  GROUP BY threshold_id
),
event_status AS (
  SELECT t.threshold_id,
         CASE WHEN e.occurred THEN 'CROSSED'
              WHEN e.threshold_id IS NULL THEN 'NO DATA'
              ELSE 'NOT CROSSED' END              AS status,
         CASE WHEN e.occurred THEN f.first_crossed_on END AS first_crossed_on,
         CAST(NULL AS DOUBLE)                      AS latest_value,
         e.status_date                             AS latest_date
  FROM thresholds t
  LEFT JOIN event_latest e ON e.threshold_id = t.threshold_id AND e.rn = 1
  LEFT JOIN event_first  f ON f.threshold_id = t.threshold_id
  WHERE t.operator = 'event'
)
SELECT i.indicator_id,
       i.state_variable,
       i.layer,
       t.threshold_id,
       t.rule_text,
       t.meaning,
       t.operator,
       t.threshold_value,
       t.series_id,
       s.status,
       s.first_crossed_on,
       s.latest_value,
       s.latest_date,
       t.is_guess
FROM thresholds t
JOIN indicators i ON i.indicator_id = t.indicator_id
JOIN (SELECT * FROM numeric_status UNION ALL SELECT * FROM event_status) s
  ON s.threshold_id = t.threshold_id;

-- 3. Regime check (model operating rule 3) -------------------------------------
-- "Any two thresholds crossed in one month is a regime change, not noise."
-- Counted by calendar month of first crossing.
CREATE OR REPLACE VIEW v_regime_check AS
SELECT DATE_TRUNC('MONTH', first_crossed_on)  AS crossing_month,
       COUNT(*)                               AS thresholds_crossed,
       COUNT(*) >= 2                          AS regime_change
FROM v_threshold_status
WHERE status = 'CROSSED'
GROUP BY DATE_TRUNC('MONTH', first_crossed_on);

-- 4. AI risk premium (derived series) ------------------------------------------
-- AI IG spread minus the broad IG index on the same day. Only days with both readings.
CREATE OR REPLACE VIEW v_ai_ig_premium AS
SELECT a.reading_date,
       a.value              AS ai_ig_spread_bp,
       b.value              AS ig_index_oas_bp,
       a.value - b.value    AS ai_premium_bp
FROM readings a
JOIN readings b
  ON b.reading_date = a.reading_date
 AND b.series_id = 'IG_INDEX_OAS'
WHERE a.series_id = 'AI_IG_SPREAD';

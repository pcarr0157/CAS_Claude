-- 03_explore_queries.sql
-- Practice queries. Run them one at a time in the SQL editor and read the results.

USE workspace.ai_buildout;

-- Q1. How many readings does each series have, and over what dates?
SELECT series_id, COUNT(*) AS n, MIN(reading_date) AS first, MAX(reading_date) AS last
FROM readings
GROUP BY series_id
ORDER BY n DESC;

-- Q2. The dashboard table: every threshold and its status, crossed ones first.
SELECT state_variable, threshold_id, rule_text, status, first_crossed_on, latest_value
FROM v_threshold_status
ORDER BY CASE status WHEN 'CROSSED' THEN 0 WHEN 'NOT CROSSED' THEN 1 ELSE 2 END,
         indicator_id;

-- Q3. Which indicators have no usable data yet? (Your to-do list.)
SELECT indicator_id, state_variable, threshold_id, rule_text
FROM v_threshold_status
WHERE status = 'NO DATA';

-- Q4. Has the model's regime-change rule fired?
SELECT * FROM v_regime_check ORDER BY crossing_month;

-- Q5. Fed funds path since the v0.1 anchor (needs the FRED download loaded).
SELECT reading_date, value
FROM readings
WHERE series_id = 'FED_FUNDS_UPPER' AND reading_date >= '2026-07-01'
ORDER BY reading_date;

-- Q6. Delta time travel: what did the readings table look like before your last update?
DESCRIBE HISTORY readings;
-- SELECT * FROM readings VERSION AS OF 0;

-- Q7. Add a new manual reading (this is how you "update readings, not narratives").
-- Replace the date and value with what you find, then re-run Q2.
-- INSERT INTO readings VALUES ('AI_IG_SPREAD', DATE'2026-12-01', 120, 'Source: <article>', false);

-- Q8. Record that an event threshold has happened.
-- INSERT INTO event_log VALUES ('T13', DATE'2026-11-20', true, 'Anthropic listed on <exchange>', '<url>');

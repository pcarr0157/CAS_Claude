-- 05_v02_outcomes.sql
-- v0.2 forecast outcomes, researched 2026-12-06. Paste into the SQL editor and Run all.
USE workspace.ai_buildout;

-- F2-1: short rare-earth extension, no chip resolution -> HAPPENED
UPDATE forecasts
SET outcome = 1, resolved_on = DATE'2026-09-23',
    evidence = 'Bessent announced 23 Sep, as Xi arrived, that the rare-earth suspension and tariff truce were extended two months, from 10 Nov to 10 Jan 2027. Chip export controls stayed in place. https://startupfortune.com/us-and-china-extend-their-rare-earth-truce-by-just-two-months-to-january/'
WHERE forecast_id = 'F2-1';

-- F2-2: 10 Nov truce and rare-earth expiries decouple -> DID NOT HAPPEN
UPDATE forecasts
SET outcome = 0, resolved_on = DATE'2026-11-09',
    evidence = 'Both moved together to 10 Jan 2027 (MOFCOM/GAC Announcement No. 58 of 2026, issued 9 Nov). Only the separate US-only gallium/germanium/antimony ban got a different date (27 Jan 2027). https://www.materialsdispatch.com/en/blog/china-november-2026-export-control-cliff'
WHERE forecast_id = 'F2-2';

-- F2-3: Anthropic lists by 30 Nov 2026 -> HAPPENED
UPDATE forecasts
SET outcome = 1, resolved_on = DATE'2026-11-19',
    evidence = 'Priced 18 Nov at $83.00 per share (980M shares, about $81bn), began trading 19 Nov on Nasdaq as ANT. https://www.anthropic.com/news/anthropic-prices-initial-public-offering'
WHERE forecast_id = 'F2-3';

-- F2-5: a big-four company names power or permitting as the binding 2027 constraint on its Q3 call -> DID NOT HAPPEN (strict reading)
UPDATE forecasts
SET outcome = 0, resolved_on = DATE'2026-10-30',
    evidence = 'On the late-Oct Q3 calls, Microsoft cited demand exceeding supply and late third-party data centres, Amazon cited chips, Alphabet and Meta cited capacity and compute. Jassy did say there is only so much data center and power, but on an a16z podcast on 23 Oct, not the call. https://www.thedeepfeed.ai/posts/2026-10-29-hyperscaler-capex-hits-supply/ and https://www.useluminix.com/reports/industry-analysis/hyperscaler-capex-q3-2026'
WHERE forecast_id = 'F2-5';

-- F2-4 is left unresolved: it resolves 31 Dec, and no public source reports the same AI IG spread measure the model used.

-- Event thresholds from the same research (walkthrough step 8)
INSERT INTO event_log VALUES
  ('T14a', DATE'2026-09-23', false, 'Extension was two months (to 10 Jan 2027), not beyond six months', 'https://startupfortune.com/us-and-china-extend-their-rare-earth-truce-by-just-two-months-to-january/'),
  ('T14b', DATE'2026-11-09', false, 'Truce and rare-earth suspension did not decouple: both extended to 10 Jan 2027', 'https://www.materialsdispatch.com/en/blog/china-november-2026-export-control-cliff'),
  ('T13',  DATE'2026-11-19', true,  'Anthropic listed on Nasdaq (ANT) at $83.00', 'https://www.anthropic.com/news/anthropic-prices-initial-public-offering');

-- Check
SELECT forecast_id, prob_assigned, outcome, resolved_on FROM forecasts WHERE model_version = 'v0.2' ORDER BY forecast_id;

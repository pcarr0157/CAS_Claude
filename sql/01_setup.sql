-- 01_setup.sql
-- Run once in the Databricks SQL editor (or a notebook SQL cell).
-- Creates a schema to hold the project's tables, and a volume to hold raw CSV uploads.
--
-- Unity Catalog uses a three-level name: catalog.schema.object
--   workspace     = the catalog Free Edition gives you
--   ai_buildout   = the schema (like a database in SQL Server)
--   raw           = a volume (a governed folder for files, not a table)

CREATE SCHEMA IF NOT EXISTS workspace.ai_buildout
  COMMENT 'AI buildout CAS model: indicators, readings, thresholds and forecasts';

CREATE VOLUME IF NOT EXISTS workspace.ai_buildout.raw
  COMMENT 'Raw CSV uploads (seed data and FRED downloads)';

-- After this, upload the CSVs to: Catalog > workspace > ai_buildout > Volumes > raw
-- Their paths will look like /Volumes/workspace/ai_buildout/raw/readings.csv

# Databricks notebook source
# MAGIC %md
# MAGIC # 01 Load tables
# MAGIC Reads the CSV files from the `raw` volume and saves them as **Delta tables** in `workspace.ai_buildout`.
# MAGIC
# MAGIC **What is happening here, in SQL Server terms:**
# MAGIC * A *volume* is a folder of files. A CSV sitting there is not queryable as a table yet.
# MAGIC * `spark.read.csv(...)` is like `BULK INSERT` into a staging table, except the result lives in memory as a DataFrame.
# MAGIC * `.saveAsTable(...)` writes the DataFrame as a Delta table. Delta = Parquet files plus a transaction log, which gives you ACID updates, `DESCRIBE HISTORY` and time travel.
# MAGIC
# MAGIC Run each cell with **Shift+Enter** and read the output before moving on.

# COMMAND ----------

CATALOG_SCHEMA = "workspace.ai_buildout"
RAW = "/Volumes/workspace/ai_buildout/raw"

# List what you uploaded. dbutils is Databricks' utility library.
display(dbutils.fs.ls(RAW))

# COMMAND ----------

# MAGIC %md
# MAGIC ## Explicit schemas
# MAGIC We tell Spark the column types instead of letting it guess (`inferSchema`). Guessing is slower and can get dates or booleans wrong. This is the same habit as writing `CREATE TABLE` with types before loading data in SQL Server.

# COMMAND ----------

SCHEMAS = {
    "indicators": """indicator_id STRING, layer STRING, state_variable STRING, observable STRING,
                     direction_at_v02 STRING, reading_at_v02 STRING, regime_change_threshold STRING,
                     model_page INT""",
    "series":     """series_id STRING, indicator_id STRING, description STRING, unit STRING,
                     source STRING, source_url STRING, how_to_update STRING, is_public_series BOOLEAN,
                     expected_max_age_days INT""",
    "readings":   """series_id STRING, reading_date DATE, value DOUBLE, source_note STRING,
                     is_model_figure BOOLEAN""",
    "thresholds": """threshold_id STRING, indicator_id STRING, series_id STRING, operator STRING,
                     threshold_value DOUBLE, active_from DATE, meaning STRING, rule_text STRING,
                     is_guess BOOLEAN, note STRING""",
    "event_log":  """threshold_id STRING, status_date DATE, occurred BOOLEAN, evidence STRING,
                     source_url STRING""",
    "forecasts":  """forecast_id STRING, model_version STRING, forecast_type STRING, made_on DATE,
                     resolve_by DATE, statement STRING, stated_confidence STRING, prob_assigned DOUBLE,
                     prob_is_guess BOOLEAN, outcome INT, resolved_on DATE, evidence STRING""",
}

for table, schema in SCHEMAS.items():
    df = (spark.read
            .option("header", True)
            .schema(schema)
            .csv(f"{RAW}/{table}.csv"))
    df.write.mode("overwrite").option("overwriteSchema", True).saveAsTable(f"{CATALOG_SCHEMA}.{table}")
    print(f"{table:12s} {df.count():4d} rows")

# COMMAND ----------

# MAGIC %md
# MAGIC ## Add the FRED downloads
# MAGIC Download these three CSVs from FRED (button **Download > CSV** on each page) and upload them to the `raw` volume **without renaming them**:
# MAGIC * `DFEDTARU.csv` (fed funds upper limit)
# MAGIC * `DGS30.csv` (30-year Treasury)
# MAGIC * `BAMLC0A0CM.csv` (ICE BofA US Corporate Index OAS)
# MAGIC
# MAGIC FRED files have two columns: a date and the value. Missing days appear as blank or `.`; `try_cast` turns those into NULL and we drop them.

# COMMAND ----------

from pyspark.sql import functions as F

FRED = {
    # FRED file name : (our series_id, multiplier to get our unit)
    "DFEDTARU":   ("FED_FUNDS_UPPER", 1.0),
    "DGS30":      ("UST_30Y",         1.0),
    "BAMLC0A0CM": ("IG_INDEX_OAS",  100.0),   # FRED gives percent; we store basis points
}

frames = []
for fred_id, (series_id, mult) in FRED.items():
    path = f"{RAW}/{fred_id}.csv"
    try:
        raw = (spark.read.option("header", True)
                 .schema("observation_date DATE, raw_value STRING")
                 .csv(path))
    except Exception as e:
        print(f"Skipping {fred_id}: file not found in the volume yet")
        continue
    frames.append(
        raw.select(
            F.lit(series_id).alias("series_id"),
            F.col("observation_date").alias("reading_date"),
            (F.expr("try_cast(raw_value AS DOUBLE)") * mult).alias("value"),
            F.lit(f"FRED {fred_id}").alias("source_note"),
            F.lit(False).alias("is_model_figure"),
        ).where("value IS NOT NULL AND reading_date IS NOT NULL")
    )
    print(f"{fred_id} loaded as {series_id}")

# COMMAND ----------

# MAGIC %md
# MAGIC Now combine. Where FRED has a value for a series, it **replaces** the approximate model figure for that series, because the public series is the better source.

# COMMAND ----------

if frames:
    fred_df = frames[0]
    for f in frames[1:]:
        fred_df = fred_df.unionByName(f)

    fred_series = [r.series_id for r in fred_df.select("series_id").distinct().collect()]
    seed = spark.table(f"{CATALOG_SCHEMA}.readings").where(~F.col("series_id").isin(fred_series))
    combined = seed.unionByName(fred_df)
    combined.write.mode("overwrite").saveAsTable(f"{CATALOG_SCHEMA}.readings")
    print("readings now has", spark.table(f"{CATALOG_SCHEMA}.readings").count(), "rows")
else:
    print("No FRED files found; readings has only the seed rows.")

# COMMAND ----------

# MAGIC %md
# MAGIC ## Check your work
# MAGIC `%sql` switches this one cell to SQL. Same tables, different language: that is the point of a lakehouse.

# COMMAND ----------

# MAGIC %sql
# MAGIC SELECT series_id, COUNT(*) AS n, MIN(reading_date) AS first, MAX(reading_date) AS last
# MAGIC FROM workspace.ai_buildout.readings
# MAGIC GROUP BY series_id
# MAGIC ORDER BY series_id

# COMMAND ----------

# MAGIC %sql
# MAGIC -- Every overwrite above created a new table version. Look:
# MAGIC DESCRIBE HISTORY workspace.ai_buildout.readings

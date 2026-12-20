# Databricks notebook source
# MAGIC %md
# MAGIC # 02 Score the model's forecasts
# MAGIC Each model version made dated claims. This notebook scores the ones that have resolved and logs the scores to **MLflow**, so every scoring run is recorded with its inputs and results.
# MAGIC
# MAGIC Two kinds of rows in `forecasts`:
# MAGIC * **threshold_watch** (v0.1): "watch for X". Score = did X happen (crossed) or not.
# MAGIC * **probabilistic** (v0.2): a statement plus a probability. Score with the **Brier score**: the mean of (probability minus outcome) squared. 0 is perfect; always saying 50% scores 0.25.
# MAGIC
# MAGIC Note: the v0.2 deck states confidence in words ("LOW", "expect"). The numbers in `prob_assigned` are translations of those words, marked `prob_is_guess = true`. Change them if you read the words differently, but do it **before** looking at outcomes.

# COMMAND ----------

import pandas as pd

forecasts = spark.table("workspace.ai_buildout.forecasts").toPandas()
forecasts

# COMMAND ----------

def score(df: pd.DataFrame) -> pd.DataFrame:
    """One row per model version with counts, hit rate and Brier score."""
    out = []
    for version, g in df.groupby("model_version"):
        resolved = g[g["outcome"].notna()]
        row = {"model_version": version,
               "n_forecasts": len(g),
               "n_resolved": len(resolved)}
        watch = resolved[resolved["forecast_type"] == "threshold_watch"]
        if len(watch):
            row["thresholds_crossed"] = int(watch["outcome"].sum())
        prob = resolved[(resolved["forecast_type"] == "probabilistic") & resolved["prob_assigned"].notna()]
        if len(prob):
            p, o = prob["prob_assigned"].astype(float), prob["outcome"].astype(float)
            row["brier"] = float(((p - o) ** 2).mean())
            row["brier_skill_vs_coinflip"] = 1 - row["brier"] / 0.25
            row["hit_rate"] = float(((p >= 0.5) == (o == 1)).mean())
        out.append(row)
    return pd.DataFrame(out)

scores = score(forecasts)
scores

# COMMAND ----------

# MAGIC %md
# MAGIC If v0.2 shows `n_resolved = 0`, nothing has been scored yet. Fill in `outcome` (1 = happened, 0 = did not), `resolved_on` and `evidence` for the v0.2 rows, for example:
# MAGIC ```sql
# MAGIC UPDATE workspace.ai_buildout.forecasts
# MAGIC SET outcome = 1, resolved_on = DATE'2026-09-25', evidence = '<what happened, with link>'
# MAGIC WHERE forecast_id = 'F2-1';
# MAGIC ```
# MAGIC Then re-run this notebook from the top.

# COMMAND ----------

# MAGIC %md
# MAGIC ## Log to MLflow
# MAGIC An MLflow *experiment* is a folder of *runs*. Each run stores parameters (inputs), metrics (numbers) and artifacts (files). Here one run = one scoring pass, so you can compare scores as more forecasts resolve.

# COMMAND ----------

import mlflow

user = spark.sql("SELECT current_user()").first()[0]
mlflow.set_experiment(f"/Users/{user}/ai_buildout_forecast_scoring")

with mlflow.start_run(run_name="score_forecasts") as run:
    mlflow.log_param("n_forecasts_total", len(forecasts))
    mlflow.log_param("prob_mapping", "words->numbers, see prob_is_guess")
    for _, r in scores.iterrows():
        v = r["model_version"].replace(".", "_")
        for metric in ["n_resolved", "thresholds_crossed", "brier", "brier_skill_vs_coinflip", "hit_rate"]:
            if metric in r and pd.notna(r[metric]):
                mlflow.log_metric(f"{v}_{metric}", float(r[metric]))
    forecasts.to_csv("/tmp/forecasts_scored_input.csv", index=False)
    mlflow.log_artifact("/tmp/forecasts_scored_input.csv")

run_id = run.info.run_id
print("Logged MLflow run", run_id, "- open the Experiments page (left sidebar) to see it.")

# COMMAND ----------

# MAGIC %md
# MAGIC ## Save the scores as a table, for the dashboard

# COMMAND ----------

COLS = ["model_version", "n_forecasts", "n_resolved", "thresholds_crossed",
        "brier", "brier_skill_vs_coinflip", "hit_rate"]
SCHEMA = """model_version STRING, n_forecasts INT, n_resolved INT, thresholds_crossed INT,
            brier DOUBLE, brier_skill_vs_coinflip DOUBLE, hit_rate DOUBLE"""

def clean(v, col):
    """pandas NaN -> SQL NULL, numpy numbers -> plain Python numbers."""
    if pd.isna(v):
        return None
    if col in ("n_forecasts", "n_resolved", "thresholds_crossed"):
        return int(v)
    return v if col == "model_version" else float(v)

rows = [tuple(clean(r[c], c) for c in COLS) for _, r in scores.reindex(columns=COLS).iterrows()]
(spark.createDataFrame(rows, SCHEMA)
      .write.mode("overwrite").option("overwriteSchema", True)
      .saveAsTable("workspace.ai_buildout.forecast_scores"))
display(spark.table("workspace.ai_buildout.forecast_scores"))

# COMMAND ----------

# MAGIC %md
# MAGIC ## Keep every score: the monitoring table
# MAGIC `forecast_scores` above is overwritten each run, so it only shows *now*. `forecast_scores_history` is **appended** to, one row per model version per run, stamped with the time and the MLflow run id. That history is what turns a one-off evaluation into monitoring: the Power BI "Forecast performance" page plots it over time.
# MAGIC
# MAGIC (`sql/04_observability.sql` creates this table. If you get "table not found", run that file first.)

# COMMAND ----------

from pyspark.sql import functions as F

(spark.table("workspace.ai_buildout.forecast_scores")
      .withColumn("scored_at", F.current_timestamp())
      .withColumn("mlflow_run_id", F.lit(run_id))
      .write.mode("append")
      .saveAsTable("workspace.ai_buildout.forecast_scores_history"))

display(spark.sql("""
    SELECT model_version, scored_at, n_resolved, brier
    FROM workspace.ai_buildout.forecast_scores_history
    ORDER BY scored_at DESC"""))

"""
Spark job: aggregate application metrics from object storage.
Reads Prometheus remote_write data from S3/MinIO (Parquet),
computes hourly RED metrics and JVM summary, writes results back.

Usage:
  spark-submit \
    --master k8s://https://<k8s-api>:6443 \
    --deploy-mode client \
    --conf spark.kubernetes.container.image=apache/spark:3.5.1-python3 \
    --conf spark.hadoop.fs.s3a.endpoint=http://minio.storage.svc.cluster.local:9000 \
    --conf spark.hadoop.fs.s3a.access.key=<key> \
    --conf spark.hadoop.fs.s3a.secret.key=<secret> \
    --conf spark.hadoop.fs.s3a.path.style.access=true \
    --conf spark.hadoop.fs.s3a.impl=org.apache.hadoop.fs.s3a.S3AFileSystem \
    spark/metrics_aggregator.py
"""

import sys
from datetime import datetime, timedelta, timezone
from pyspark.sql import SparkSession
from pyspark.sql import functions as F
from pyspark.sql.types import StructType, StructField, StringType, DoubleType, LongType


METRICS_INPUT_PATH = "s3a://metrics/raw/"
AGGREGATED_OUTPUT_PATH = "s3a://metrics/aggregated/"
LOOKBACK_HOURS = 1


def create_spark_session() -> SparkSession:
    return (
        SparkSession.builder
        .appName("demo-devops-metrics-aggregator")
        .config("spark.sql.adaptive.enabled", "true")
        .config("spark.sql.adaptive.coalescePartitions.enabled", "true")
        .config("spark.serializer", "org.apache.spark.serializer.KryoSerializer")
        .getOrCreate()
    )


def read_raw_metrics(spark: SparkSession, since: datetime):
    """Read Prometheus remote_write JSON records from object storage."""
    schema = StructType([
        StructField("timestamp_ms", LongType(), nullable=False),
        StructField("metric_name", StringType(), nullable=False),
        StructField("value", DoubleType(), nullable=False),
        StructField("labels", StringType(), nullable=True),   # JSON string
        StructField("environment", StringType(), nullable=True),
        StructField("service", StringType(), nullable=True),
    ])

    since_ts = int(since.timestamp() * 1000)
    path = f"{METRICS_INPUT_PATH}dt={since.strftime('%Y-%m-%d')}/"

    return (
        spark.read
        .schema(schema)
        .parquet(path)
        .filter(F.col("timestamp_ms") >= since_ts)
    )


def compute_red_metrics(df):
    """
    Compute RED (Rate, Errors, Duration) metrics per service per hour.
    Expects http_requests_total and http_request_duration_seconds metrics.
    """
    window = F.window(
        F.to_timestamp(F.col("timestamp_ms") / 1000),
        "1 hour"
    )

    requests = (
        df.filter(F.col("metric_name") == "http_server_requests_seconds_count")
        .groupBy(window, "environment", "service")
        .agg(
            (F.max("value") - F.min("value")).alias("request_rate"),
        )
    )

    errors = (
        df.filter(
            (F.col("metric_name") == "http_server_requests_seconds_count") &
            F.col("labels").contains('"status":"5')
        )
        .groupBy(window, "environment", "service")
        .agg(
            (F.max("value") - F.min("value")).alias("error_count"),
        )
    )

    duration_p95 = (
        df.filter(F.col("metric_name") == "http_server_requests_seconds_max")
        .groupBy(window, "environment", "service")
        .agg(F.percentile_approx("value", 0.95).alias("duration_p95_seconds"))
    )

    return (
        requests
        .join(errors, ["window", "environment", "service"], "left")
        .join(duration_p95, ["window", "environment", "service"], "left")
        .withColumn("error_rate_pct",
            F.when(F.col("request_rate") > 0,
                   (F.coalesce(F.col("error_count"), F.lit(0.0)) / F.col("request_rate")) * 100
            ).otherwise(0.0)
        )
        .select(
            F.col("window.start").alias("window_start"),
            F.col("window.end").alias("window_end"),
            "environment",
            "service",
            F.round("request_rate", 2).alias("request_rate_per_hour"),
            F.round("error_rate_pct", 4).alias("error_rate_pct"),
            F.round("duration_p95_seconds", 6).alias("duration_p95_seconds"),
        )
    )


def compute_jvm_summary(df):
    """Summarise JVM heap usage per pod per hour."""
    window = F.window(
        F.to_timestamp(F.col("timestamp_ms") / 1000),
        "1 hour"
    )

    return (
        df.filter(F.col("metric_name").isin(
            "jvm_memory_used_bytes",
            "jvm_memory_max_bytes"
        ))
        .groupBy(window, "environment", "service", "metric_name")
        .agg(F.avg("value").alias("avg_value"))
        .groupBy("window", "environment", "service")
        .pivot("metric_name")
        .agg(F.first("avg_value"))
        .withColumn("heap_utilization_pct",
            F.when(F.col("jvm_memory_max_bytes") > 0,
                   (F.col("jvm_memory_used_bytes") / F.col("jvm_memory_max_bytes")) * 100
            ).otherwise(F.lit(None))
        )
        .select(
            F.col("window.start").alias("window_start"),
            "environment",
            "service",
            F.round("jvm_memory_used_bytes", 0).alias("heap_used_bytes"),
            F.round("jvm_memory_max_bytes", 0).alias("heap_max_bytes"),
            F.round("heap_utilization_pct", 2).alias("heap_utilization_pct"),
        )
    )


def write_results(df, output_path: str, partition_col: str = "environment"):
    (
        df.write
        .mode("overwrite")
        .partitionBy(partition_col)
        .parquet(output_path)
    )


def main():
    spark = create_spark_session()
    spark.sparkContext.setLogLevel("WARN")

    since = datetime.now(tz=timezone.utc) - timedelta(hours=LOOKBACK_HOURS)

    try:
        raw = read_raw_metrics(spark, since)
        raw.cache()
        count = raw.count()
    except Exception as e:
        print(f"No input data found (path may not exist yet): {e}")
        spark.stop()
        return

    if count == 0:
        print(f"No records since {since.isoformat()}, skipping aggregation.")
        spark.stop()
        return

    write_results(compute_red_metrics(raw), f"{AGGREGATED_OUTPUT_PATH}red/")
    write_results(compute_jvm_summary(raw), f"{AGGREGATED_OUTPUT_PATH}jvm/")

    print(f"Processed {count} metric records since {since.isoformat()}")
    print(f"RED output: {AGGREGATED_OUTPUT_PATH}red/")
    print(f"JVM output: {AGGREGATED_OUTPUT_PATH}jvm/")

    spark.stop()


if __name__ == "__main__":
    main()

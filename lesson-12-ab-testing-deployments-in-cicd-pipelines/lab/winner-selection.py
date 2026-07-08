#!/usr/bin/env python3
"""Pick a winning A/B variant from collected metrics using guardrail thresholds.

Usage:
    python winner-selection.py --config variant-config.yml --metrics sample-metrics.json

Reads per-variant sample size, conversion rate, error rate, and p95 latency,
then applies three checks in order:

  1. Minimum sample size — not enough data yet, hold.
  2. Guardrail metrics (absolute error rate, error rate delta vs. control,
     latency delta vs. control) — if the treatment regresses beyond the
     configured threshold, hold regardless of the primary metric.
  3. Primary metric comparison — if guardrails pass, the variant with the
     higher primary metric wins.

This is a threshold rule, not a statistical significance test. Treat
`min_sample_size_per_variant` as a floor, not a guarantee of significance —
pair it with your own judgment (or a proper significance test) before making
a permanent rollout decision, especially on low-traffic features.
"""
import argparse
import json
import sys

import yaml

REQUIRED_METRIC_FIELDS = {"sample_size", "error_rate_pct", "p95_latency_ms"}


def load_config(path):
    with open(path) as f:
        return yaml.safe_load(f)


def load_metrics(path):
    with open(path) as f:
        return json.load(f)


def evaluate(config, metrics):
    guardrails = config["guardrails"]
    primary_metric = config["primary_metric"]
    variant_names = [v["name"] for v in config["variants"]]

    missing = [n for n in variant_names if n not in metrics]
    if missing:
        return f"ERROR: metrics file is missing variant(s): {missing}"

    control_name = variant_names[0]
    control = metrics[control_name]

    # Check 1: minimum sample size, every variant.
    for name in variant_names:
        size = metrics[name]["sample_size"]
        floor = guardrails["min_sample_size_per_variant"]
        if size < floor:
            return f"HOLD: {name} has {size} samples, needs {floor}"

    # Check 2: guardrails, every non-control variant against control.
    for name in variant_names:
        if name == control_name:
            continue
        m = metrics[name]

        if m["error_rate_pct"] > guardrails["max_error_rate_pct"]:
            return (
                f"HOLD: {name} error rate {m['error_rate_pct']}% exceeds "
                f"absolute ceiling {guardrails['max_error_rate_pct']}%"
            )

        error_delta = m["error_rate_pct"] - control["error_rate_pct"]
        if error_delta > guardrails["max_error_rate_delta_pct"]:
            return (
                f"HOLD: {name} error rate is {error_delta:.2f}pp worse "
                f"than {control_name}"
            )

        latency_delta = m["p95_latency_ms"] - control["p95_latency_ms"]
        if latency_delta > guardrails["max_p95_latency_delta_ms"]:
            return (
                f"HOLD: {name} p95 latency is {latency_delta:.0f}ms worse "
                f"than {control_name}"
            )

    # Check 3: guardrails passed — compare the primary metric.
    winner = max(variant_names, key=lambda n: metrics[n][primary_metric])
    return f"WINNER: {winner} ({primary_metric}={metrics[winner][primary_metric]})"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", default="variant-config.yml")
    parser.add_argument("--metrics", default="sample-metrics.json")
    args = parser.parse_args()

    config = load_config(args.config)
    metrics = load_metrics(args.metrics)
    print(evaluate(config, metrics))


if __name__ == "__main__":
    main()

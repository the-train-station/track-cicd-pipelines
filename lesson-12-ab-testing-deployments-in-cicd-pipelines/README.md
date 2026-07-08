---
title: "A/B Testing Deployments in CI/CD Pipelines"
type: lab
difficulty: intermediate
tier: free
tags: ["ab-testing", "deployment", "cicd", "feature-flags"]
---

# A/B Testing Deployments in CI/CD Pipelines

## Overview

A/B testing a feature means shipping both versions at once and letting real traffic decide which one wins, instead of guessing or shipping on opinion. Both versions of the code are already deployed — an A/B test doesn't deploy "version B" as a separate release event, it flips a percentage of traffic from a config value. This lab uses a feature-flag percentage split: a config file declares two variants and a weight for each, a small validated pipeline publishes that config, and the application reads it at request time to bucket a user into `control` or `treatment` deterministically (the same user always lands in the same bucket, so their experience stays consistent across requests). This is the same underlying idea as a weighted load-balancer split across two target groups — traffic gets divided by percentage — but it lives in application config instead of infrastructure, so it doesn't require a load balancer or extra compute to try.

The part teams skip, and shouldn't, is guardrail metrics. If you only watch the metric you want to win (say, conversion rate) you can ship a treatment that converts better while quietly doubling your error rate or tripling p95 latency — a win on paper and a regression in production. A real A/B evaluation checks guardrails first: minimum sample size (don't call a winner on 40 requests), then error rate and latency deltas against control, and only then compares the primary metric. If a guardrail breaks, the answer is "hold and investigate," full stop, regardless of how good the primary metric looks. This lab's winner-selection script encodes exactly that order of checks so a bad decision requires overriding the tool, not just glancing at one dashboard.

## Prerequisites

- Familiarity with YAML and basic Python (the winner-selection script is plain Python 3, no framework)
- A GitHub repository to host the config validation/publish workflow (or willingness to adapt it to another CI tool)
- Conceptual familiarity with feature flags — this lab doesn't require a flag SaaS, but the pattern maps directly onto LaunchDarkly, Unleash, or a homegrown config service
- Access to whatever config store your application actually reads (S3, SSM Parameter Store, etc.) if you want to complete the publish step for real, rather than as a dry run

## Key Takeaways

1. **Both variants deploy simultaneously — the split is a config value, not a deploy event.** Rolling out or rolling back an A/B test means changing a percentage in config, not redeploying code.
2. **Deterministic bucketing keeps the experience consistent.** Hashing a stable user identifier with a salt (not a random number per request) means a user stays in the same variant across sessions.
3. **Guardrails come before the primary metric, not after.** Check minimum sample size, then error rate and latency deltas against control, and only declare a winner if nothing has broken.
4. **A failed guardrail means hold, not "let's see next week."** A regression in error rate or latency is a signal to pause the rollout and investigate, independent of how the primary metric is trending.
5. **Config changes deserve the same CI discipline as code.** Validating `variant-config.yml` in a pipeline (weights sum to 100, guardrails present) catches a misconfigured rollout before it reaches production traffic.

## How to Use

### Step 1: Define the Two Variants

Open [lab/variant-config.yml](lab/variant-config.yml). It declares a `control` and `treatment` variant with a 50/50 weight split, a `bucket_salt` for deterministic hashing, and a guardrails block. Adjust the feature name and weights to your scenario — a cautious rollout might start at 90/10 rather than 50/50.

### Step 2: Wire the Config Validation Workflow

Copy [lab/ab-router.yml](lab/ab-router.yml) into `.github/workflows/`. The `validate-config` job runs on any pull request touching `variant-config.yml` and fails the check if variant weights don't sum to 100, a required guardrail is missing, or `primary_metric` isn't declared — catching a bad rollout config before it merges.

### Step 3: Publish the Config on Merge

The `deploy-config` job runs after validation passes and merge to `main`, publishing the validated config to wherever your application reads it at request time. The example pushes to S3; swap that step for SSM Parameter Store, a feature-flag SaaS API call, or your own config service. The pipeline's job ends at "the config is published" — the actual traffic split happens in your application or edge layer when it reads that config on each request.

### Step 4: Collect Metrics Per Variant

However you already collect metrics (CloudWatch, a product analytics tool, application logs), tag each event with the variant the user was bucketed into. [lab/sample-metrics.json](lab/sample-metrics.json) shows the minimal shape the winner-selection script expects: sample size, conversion rate, error rate, and p95 latency per variant.

### Step 5: Run the Winner-Selection Script

```bash
pip install pyyaml
python lab/winner-selection.py --config lab/variant-config.yml --metrics lab/sample-metrics.json
```

The script checks sample size first, then guardrails (error rate ceiling, error rate delta vs. control, latency delta vs. control), and only compares the primary metric if nothing failed. Read the printed reasoning — it tells you exactly which check passed or failed, not just a final verdict.

### Step 6: Document the Decision

Whatever the script outputs — a winner, or a hold — write down why: the run URL or metrics snapshot, which check drove the decision, and what you're doing next (ramp treatment to 100%, roll back to control, or extend the collection window because sample size was short).

## Deliverable

An **A/B rollout decision bundle**:

- A validated [lab/variant-config.yml](lab/variant-config.yml) for a feature of your choosing, with weights and guardrails filled in
- A working [lab/ab-router.yml](lab/ab-router.yml) installed in a sandbox repository, with one PR run showing the validation check passing (or catching a deliberately broken config — try setting weights to 60/60 and watch it fail)
- A metrics snapshot (real or, for practice, adapted from [lab/sample-metrics.json](lab/sample-metrics.json)) and the winner-selection script's output against it
- A short decision note: what the script recommended, what you decided, and the follow-up action

## Validation

```bash
python lab/winner-selection.py --config lab/variant-config.yml --metrics lab/sample-metrics.json
```

Expected result against the shipped sample data: `WINNER: treatment (conversion_rate=0.048)` — sample size clears the 1,000-per-variant floor, the error rate delta (0.1pp) is under the 0.5pp guardrail, and the latency delta (40ms) is under the 150ms guardrail, so the script compares the primary metric and treatment wins. Edit `sample-metrics.json` to push `treatment.error_rate_pct` above 1.3 and re-run — the output should switch to a `HOLD` on the guardrail, not a winner declaration.

## Self-Assessment

Scenario question for Train Station app integration: the primary metric shows treatment converting 15% better than control, but treatment's p95 latency is 220ms worse than the guardrail allows. A stakeholder asks you to ship treatment to 100% anyway because "the conversion win is too good to pass up." What do you tell them, and what would you actually check before agreeing to override the guardrail?

## Practice Notes

- Run hands-on work in a sandbox and keep a short lab log with commands, screenshots or outputs, resources created, cleanup steps, and the one pattern you would reuse in production.
- Tie the lesson back to a real delivery path: source change, validation, artifact creation, deployment, rollback, and audit evidence. Note which step would become a required check in a production repository.
- Completion checkpoint: you can explain the core idea without notes and reproduce the smallest useful example from the resource.
- Portfolio artifact: create a short note titled "A/B Testing Deployments in CI/CD Pipelines - applied takeaway" with the scenario you used, the decision you made, and one follow-up task you would assign to yourself or a team.

## Related Resources

- AWS: Application Load Balancer target groups, including weighted routing (infrastructure-level alternative to config-based splitting): https://docs.aws.amazon.com/elasticloadbalancing/latest/application/application-load-balancer-target-groups.html
- LaunchDarkly: Percentage rollouts documentation: https://docs.launchdarkly.com/home/flags/rollouts
- Unleash: Gradual rollout strategy (open-source feature-flag alternative): https://docs.getunleash.io/reference/activation-strategies
- Optimizely: Guardrail metrics explainer: https://www.optimizely.com/optimization-glossary/guardrail-metrics/
- GitHub Actions: `paths` filter for triggering on specific file changes: https://docs.github.com/actions/using-workflows/workflow-syntax-for-github-actions#onpushpull_requestpull_request_targetpathspaths-ignore

## Estimated Time

- Defining variants and guardrails in `variant-config.yml`: 15-20 minutes
- Wiring and testing the config validation workflow: 30-40 minutes
- Wiring the publish step for your actual config store: 20-30 minutes
- Running and interpreting the winner-selection script against sample and edited metrics: 20-30 minutes
- Writing the decision note: 10-15 minutes
- Total for this lesson: ~1.5-2.5 hours

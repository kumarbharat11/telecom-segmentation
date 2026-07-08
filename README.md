# Telecom Audience Segmentation (dbt + DuckDB)

Audience segmentation pipeline built for a telecom CRM case. Takes raw customer data, product events, campaign interactions and consent records, then produces segment assignments that can be pushed to marketing tools.

Built with dbt and DuckDB so the whole thing runs locally with no infra setup.

## How to run

You need Python 3.9+ and pip.

```bash
pip install dbt-duckdb

# load the CSVs, build everything, run tests
dbt seed --profiles-dir .
dbt run --profiles-dir .
dbt test --profiles-dir .
```

The pipeline uses `2025-07-03` as the reference date since that's when the synthetic data ends. You can override it:

```bash
dbt run --profiles-dir . --vars '{"reference_date": "2025-07-03"}'
```

In a real setup you'd just use `current_date`.

## What's in here

```
models/
  staging/          -- clean up raw data, fix types, normalize IDs
  intermediate/     -- per-customer metrics (logins, open rates, active days, etc.)
  marts/            -- segment assignment logic
seeds/              -- the 5 source CSV files
tests/              -- 3 custom tests for business rules
```

Staging and intermediate models are views, marts are tables.

## Segments

Five segments, each with its own targeting logic:

| Segment | Who gets in | What it's for |
|---------|------------|---------------|
| `high_value_engaged` | Premium plan, 5+ active days recently, decent email open rate (>30%) | Loyalty programs, VIP treatment |
| `at_risk_dormant` | Active subscription but no logins in 30 days, was active 30-60 days ago | Re-engagement campaigns |
| `upgrade_candidate` | Basic/standard plan, 10+ logins, no support tickets | Upsell offers |
| `winback_target` | Churned within last 90 days, opened >20% of emails before leaving | Win-back campaigns |
| `engagement_declining` | Activity dropped by half compared to the prior 2-week period | Early warning outreach |

A customer can end up in multiple segments. There are two output formats:
- **Long format** (`mart_audience_segments`) -- one row per customer per segment, good for exporting to platforms
- **Wide format** (`mart_customer_segment_summary`) -- one row per customer with boolean flags, easier for dashboards

## Some design choices worth noting

**Why DuckDB?** No server to manage, single file database, runs anywhere. Good enough for this scale and easy to swap out for Snowflake/BigQuery later.

**Consent is an INNER JOIN, not a WHERE filter.** Only customers with marketing consent (any of PP_011 through PP_017) appear in the marts at all. This way you can't accidentally include someone without consent -- it's baked into the join.

**Open rate is capped at 1.0.** Found 4 rows in the data where opens > deliveries (probably duplicate tracking events). Instead of letting the rate go above 100%, `least()` caps it. There's also a test that catches this.

**Reference date is a dbt variable.** Everything is calculated relative to this date. Makes it reproducible with the synthetic data, and in production you'd just set it to `current_date` or pass it in from your scheduler.

**ID fix in consent_registry.** The consent table uses plain numbers (like `003708`) while everything else uses `CUST_003708`. The staging model pads and prefixes them so joins work correctly.

## Tests

44 tests total:
- `assert_valid_open_rate` -- open rate should be between 0 and 1
- `assert_segment_status_consistency` -- active-only segments shouldn't contain churned customers and vice versa
- `assert_segments_have_consent` -- nobody in a segment without marketing consent (GDPR check)
- Plus 41 generic tests (unique, not_null, accepted_values) across all layers

## Things to know

The `upgrade_candidate` segment is empty with this dataset. Two customers technically qualify (CUST_002165, CUST_000303) but neither has marketing consent, so they get filtered out by the consent join. Thresholds might need tuning with real data.

Segment counts with the current data: at_risk_dormant (633), engagement_declining (516), high_value_engaged (17), winback_target (3).

## What I'd do differently in production

- Switch to incremental models instead of full table rebuilds
- Add source freshness checks
- Route segments through a reverse ETL tool (Census, Hightouch)
- Match consent purpose codes to specific channels (email consent for email campaigns, etc.)
- Add anomaly detection on segment sizes so you know if something weird happens day to day

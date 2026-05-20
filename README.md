# interview_luxury_presence_dbt

This repository is a [dbt](https://docs.getdbt.com/) project that transforms raw product event data in Snowflake into analytics-ready models for session analysis and signup funnel reporting.

The pipeline ingests `candidate_db.raw.raw_product_events`, flattens event payloads in staging, builds intermediate session and identity models, and produces mart tables—including `event_funnel`—with step-to-step conversion, drop-off, and time-to-convert metrics for product teams.

# Getting started #
## Project layout

```
interview_luxury_presence_dbt/
├── README.md
├── requirements.txt          # Python dependencies (dbt, pre-commit)
├── .pre-commit-config.yaml   # Git hooks (line endings, branch protection)
├── dbt_project.yml           # Project config, vars, model settings
├── packages.yml              # dbt package dependencies (dbt_utils)
├── models/
│   ├── staging/              # src_events (incremental)
│   ├── intermediate/         # int_sessions, int_identity
│   └── mart/                 # signup_session_progress, event_funnel
├── seeds/
├── macros/
└── analyses/
```

Generated at runtime (gitignored): `target/`, `logs/`, `dbt_packages/`

## Prerequisites

- Python 3.10+ (3.10.13 recommended)
- Access to the Snowflake account and `candidate_db` database
- A dbt profile named `snowflake_analytics` in `~/.dbt/profiles.yml`

Example profile structure (fill in your credentials):

```yaml
snowflake_analytics:
  target: dev
  outputs:
    dev:
      type: snowflake
      account: <account>
      user: <user>
      password: <password>   # or use keypair / SSO
      role: <role>
      database: CANDIDATE_DB
      warehouse: <warehouse>
      schema: <default_schema>
      threads: 4
```

## Installation

1. Clone the repository and change into the project root:

   ```bash
   cd interview_luxury_presence_dbt
   ```

2. Create and activate a virtual environment:

   ```bash
   python -m venv .venv
   source .venv/bin/activate
   ```

3. Install Python dependencies:

   ```bash
   pip install -r requirements.txt
   ```

4. Install dbt package dependencies:

   ```bash
   dbt deps
   ```

5. Install pre-commit hooks:

   ```bash
   pre-commit install
   ```

## Getting started with dbt

All dbt commands are run from the project root (`interview_luxury_presence_dbt`).

1. Verify your connection:

   ```bash
   dbt debug
   ```

2. Build models:

   ```bash
   dbt run
   ```

3. Run tests:

   ```bash
   dbt test
   ```

### Common commands

| Command | Description |
|---------|-------------|
| `dbt run -s src_events` | Run staging incremental model only |
| `dbt run -s +event_funnel` | Run `event_funnel` and upstream dependencies |
| `dbt test -s signup_session_progress` | Test a specific model |
| `dbt run --full-refresh -s src_events` | Full reload of incremental staging table |

## Pre-commit

Hooks run automatically on `git commit`:

- **mixed-line-ending** — normalizes line endings to LF
- **no-commit-to-branch** — blocks direct commits on `main` / `master`

Run hooks manually on all files:

```bash
pre-commit run --all-files
```

## Configuration

- **Funnel steps** are defined in `dbt_project.yml` under `vars.funnel_steps`.
- **Model materialization, schemas, and clustering** are configured in `dbt_project.yml` (not in individual model files).<br><br><br>



# Data Qualify Observations & Recommendations 

## Upstream Data Quality Issues

During the analysis, several recurring data quality and instrumentation inconsistencies were identified that could negatively impact analytics accuracy, attribution, funnel reporting, and downstream decision-making.

### A. Inconsistent Event Naming Conventions
Some events represented the same business action but were tracked using different event names.

#### Examples
* `signup_complete`
* `signup_completed`

#### Impact
* **Funnel fragmentation:** Users tracking the same path are split across different metrics.
* **Incorrect KPI aggregation:** Total signup metrics are inaccurate without manual merging.
* **Increased transformation complexity:** Data engineers must write extra cleanup logic in the data warehouse.
* **Inconsistent dashboard metrics across teams:** Different teams may pull different event names, leading to conflicting data.

#### Example Session
* `session_id = 'sess_000050'`

---

### B. Events Occurring in Illogical Timestamp Order
Certain sessions contained event timestamps that violated expected business process sequencing.

#### Example
* `signup_completed` occurred before `signup_started`

#### Impact
* **Invalid funnel progression analysis:** Steps appear to happen in reverse, breaking standard funnel logic.
* **Incorrect conversion attribution:** Marketing or product features get credit for conversions out of order.
* **Reduced trust in behavioral analytics:** Stakeholders lose faith in the underlying data quality.
* **Potential client/server clock synchronization issues:** Indicates underlying engineering bugs or missing clock offset handling.

#### Example Session
* `session_id = 'sess_000167'`

### C. Duplicate Events with Different Payloads

Some sessions contained duplicated events for the same logical action, occasionally with differing payload values.

#### Example
* Multiple signup_completed events recorded within the same session

#### Impact
* Inflated conversion metrics
* Double-counting in downstream models
* Difficulty determining source-of-truth records
* Increased deduplication complexity in ETL pipelines

#### Example Session
* `session_id = 'sess_000165'`


## Scalability: Recommendations

To prevent these issues from recurring, I recommend implementing a formal event governance and Data Contract framework across product, engineering, analytics, and marketing teams.

### A. Centralized Event Schema Registry
Establish a centralized tracking specification that serves as the authoritative source for all instrumentation. This registry defines:

* **Approved event names**
* **Required/optional fields**
* **Data types**
* **Accepted enum values**
* **Versioning rules**
* **Ownership metadata**

#### Example yaml Schema
```yaml
event_name: signup_completed
required_fields:
  - user_id
  - session_id
  - event_timestamp
field_types:
  user_id: string
  session_id: string
  event_timestamp: timestamp
```

### B. Enforce Naming Standards
Adopt strict, predictable naming conventions to prevent semantic duplication across teams:

* **Format:** `snake_case` only
* **Tense:** Past-tense for completion events
* **Structure:** Standardized prefixes/categories

#### Examples
* `signup_started`
* `signup_completed`
* `payment_submitted`

### C. CI/CD Validation for Tracking Changes
All tracking updates within the application codebase must pass automated validation against the approved schema registry before reaching production.

#### Recommended Validations
* **Schema validation:** Ensures incoming payloads match the registry definition.
* **Required field checks:** Blocks events missing mission-critical metadata.
* **Enum validation:** Restricts property values to allowed lists.

### D. Data Quality SLAs & Ownership
To improve accountability and operational response time, ach event domain should have:

* **A business owner**
* **An engineering owner**
* **Defined SLAs** for freshness and quality
* **Alerting thresholds** for anomalies

## Infrastructure: Recommendations - 12-Month Strategic Direction
### A. Move Toward Server-Side Tracking
Client-side tracking alone is inherently unreliable due to:

* Ad blockers
* Browser interruptions
* Clock drift
* Duplicate firing
* SDK inconsistencies

Moving to a server-side tracking infrastructure helps centralize validation, standardization, deduplication, and governance before events are written to downstream analytics systems, resulting in more reliable and trustworthy data.

### Recommended Architecture
`Client events → Tracking API → Validation Layer → Event Bus -> Warehouse`

### Benefits
* **Centralized validation**
* **Better deduplication**
* **Stronger governance**
* **Reduced client variability**
* **Improved attribution reliability**


### B. Implement Observability & Monitoring

Introduce proactive monitoring for event quality. Recommended capabilities:

* Freshness monitoring
* Volume anomaly detection
* Schema drift alerts
* Duplicate rate tracking
* Funnel health monitoring

Potential tooling:

* Monte Carlo
* coalesce.io
* dbt tests

## Conclusion
By implementing formal Data Contracts, centralized validation, server-side tracking, and observability practices, the organization can establish a scalable and reliable analytics foundation that supports long-term growth and cross-functional trust in data.

## Additional Resources

- [dbt documentation](https://docs.getdbt.com/docs/introduction)
- [dbt Snowflake setup](https://docs.getdbt.com/docs/core/connect-data-platform/snowflake-setup)
- [pre-commit documentation](https://pre-commit.com/)
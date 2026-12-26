# From a completed site run to HADES

Use the adapter after the site SQL has populated `<study>.sq_candidates` in PostgreSQL. The site SQL interprets questionnaire data. HADES receives cohort dates and subjects. Keep administration IDs, original answers, score provenance and availability dates in the site tables for audit and longitudinal analyses.

## Environment

Follow the [OHDSI R and Java setup](https://ohdsi.github.io/Hades/rSetup.html). The reference environment is the [HADES 2026Q3 release](https://ohdsi.github.io/Hades/installingHades.html) with R 4.6.1, DatabaseConnector 8.0.0, SqlRender 1.19.7, CohortGenerator 1.1.1, CohortDiagnostics 3.4.2 and FeatureExtraction 3.14.0. These versions identify the target APIs. Validate the adapter on your site before running a study.

In a new R project library, restore the OHDSI package snapshot. Set `DATABASECONNECTOR_JAR_FOLDER` to an existing private JDBC driver directory. Install the [PostgreSQL driver](https://ohdsi.github.io/DatabaseConnector/reference/downloadJdbcDrivers.html) once if absent.

```r
install.packages("renv")
lock <- tempfile(fileext = ".lock")
download.file("https://raw.githubusercontent.com/OHDSI/Hades/refs/heads/main/hadesWideReleases/2026Q3/renv.lock", lock)
renv::restore(lockfile = lock)
DatabaseConnector::downloadJdbcDrivers("postgresql")
```

## Run at the site

Use the Survey2Evidence Python entry point. Set SQ_INPUT_SCHEMA to the original site input schema as well. Keep `SQ_CDM_SCHEMA`, `SQ_STUDY_SCHEMA` and `SQ_PROFILES` unchanged between the site and HADES steps. Use comma-separated lowercase profiles, for example `asthma,t1dx,phq9`. Use a new study output schema per run. The database role needs read access to the source tables and permission to create a schema in this database.

After a successful `python -m survey2evidence site`, run `python -m survey2evidence hades` once. The optional Rscript process must see the configured R package library through its environment. Set SQ_RSCRIPT to the full executable path if necessary. To work interactively or enable diagnostics, start in survey2evidence/study and use the R example below **in place of** the HADES command.

Use the site's secret manager to provide credentials to the process. This [connection example](https://ohdsi.github.io/DatabaseConnector/reference/createConnectionDetails.html) assumes a PostgreSQL server with TLS and a trusted certificate. Use site-approved JDBC settings. Do not put passwords in study files, URLs or logs.

```r
source("R/Hades.R")
siteHades <- function(cdm, study, profiles, diagnosticsFolder = NULL, databaseId = NULL) {
  registry <- read.csv("config/cohorts.csv", stringsAsFactors = FALSE)
  stopifnot(length(profiles) > 0, all(profiles %in% registry$profile))
  keep <- registry$profile %in% profiles
  if (Sys.getenv("SQ_CLINICAL", "no") != "yes") keep <- keep & !(registry$cohortId %in% 103:108)
  definitions <- registry[keep, c("cohortId", "cohortName")]
  keys <- c("PGHOST", "PGDATABASE", "PGUSER", "PGPASSWORD", "DATABASECONNECTOR_JAR_FOLDER")
  stopifnot(all(nzchar(Sys.getenv(keys))))
  details <- DatabaseConnector::createConnectionDetails(
    dbms = "postgresql", server = paste(Sys.getenv("PGHOST"), Sys.getenv("PGDATABASE"), sep = "/"),
    port = Sys.getenv("PGPORT", "5432"), user = Sys.getenv("PGUSER"),
    password = Sys.getenv("PGPASSWORD"), extraSettings = "sslmode=verify-full"
  )
  con <- DatabaseConnector::connect(details)
  on.exit(DatabaseConnector::disconnect(con), add = TRUE)
  runHades(con, cdm, study, definitions, diagnosticsFolder, databaseId, minCellCount = 10L)
}

h <- siteHades(
  cdm = Sys.getenv("SQ_CDM_SCHEMA"), study = Sys.getenv("SQ_STUDY_SCHEMA"),
  profiles = trimws(strsplit(Sys.getenv("SQ_PROFILES"), ",", fixed = TRUE)[[1L]])
)
h$counts       # Exact local counts, including empty cohort definitions
h$differences  # Both missingCount and extraCount must be zero
```

The adapter creates `<study>_hades.sq_hades` and its supporting tables. It refuses to reuse an existing schema. If interrupted after schema creation, keep the incomplete run isolated for inspection. Start the next run with a fresh study schema. The adapter leaves the source schemas unchanged.

## What the checks establish

1. The input has registered IDs, valid dates, nonoverlapping intervals and observation coverage. Each interval must fit within a single observation period.
2. [CohortGenerator SQL templates](https://ohdsi.github.io/CohortGenerator/articles/UsingTemplateCohorts.html) finish for every registered ID. The package may warn that the CDM or vocabulary parameter is unused because the template reads the prepared study table.
3. PostgreSQL compares all four cohort columns in both directions with `EXCEPT ALL`. This catches duplicates as well as missing or extra rows. Entry counts and distinct person counts must also match.
4. [Cohort validation](https://ohdsi.github.io/CohortGenerator/reference/getCohortValidationCounts.html) must succeed for populated cohorts. Empty cohorts receive `EMPTY` and require review. These checks establish fidelity of the transfer. Clinical validity requires separate evidence.

## Optional analyses

For a full CDM, pass a **new private folder** and a pseudonymous site code as `diagnosticsFolder` and `databaseId` in the original call. [CohortDiagnostics](https://ohdsi.github.io/CohortDiagnostics/reference/executeDiagnostics.html) then evaluates cohort relationships and temporal characterization. It skips an entirely empty set. Circe-specific inclusion, concept-set and index-event diagnostics are disabled because the SQL templates lack that metadata. Incidence is disabled because the survey denominator is study-specific. Review the site’s participation and missingness tables separately.

Use [FeatureExtraction](https://ohdsi.github.io/FeatureExtraction/reference/createCohortBasedCovariateSettings.html) to describe **prior** evidence for a separate, later index cohort. For example, `surveyCovariates(h, c(101L, 102L), startDay = -365L, endDay = -1L)` returns binary settings for previously recorded positive and explicit negative reports. Pass these settings to [getDbCovariateData](https://ohdsi.github.io/FeatureExtraction/reference/getDbCovariateData.html) on the same database. For repeated index dates, use a unique entry key in `rowIdField`. Two absent indicators imply no qualifying record. An explicit negative requires its own evidence. Ensure responses were available before the later index, especially for retrospectively entered scores. The four-column cohort table cannot verify availability.

Keep exact counts, SQL, metadata, logs and diagnostics local. The example cell threshold of 10 is configurable. Apply the site's disclosure controls, including checks for reconstruction by subtraction, before sharing any aggregate results.

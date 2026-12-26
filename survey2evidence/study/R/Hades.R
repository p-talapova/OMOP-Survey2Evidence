# Adapter for a completed PostgreSQL site run. Only the caller manages the connection.
.sqSchema <- function(x, maxBytes = 63L) {
  if (!is.character(x) || length(x) != 1L || is.na(x) ||
      !grepl("^[a-z_][a-z0-9_]*$", x, useBytes = TRUE) ||
      nchar(x, type = "bytes") > maxBytes || startsWith(x, "pg_")) {
    stop("Expected a bare lowercase PostgreSQL schema name, max ", maxBytes, " bytes.")
  }
  x
}

.sqIds <- function(ids) {
  if (!is.numeric(ids) || !length(ids) || !is.null(dim(ids)) ||
      any(!is.finite(ids) | ids < 1 | ids > .Machine$integer.max | ids != trunc(ids)) ||
      anyDuplicated(ids)) {
    stop("Use unique positive 32-bit integer cohort IDs.")
  }
  as.integer(ids)
}

# Pure template builder. CohortGenerator binds its own schema and table variables.
cohortSql <- function(study, id) {
  study <- .sqSchema(study, 57L)
  if (length(id) != 1L) stop("Expected one cohort ID.")
  id <- .sqIds(id)
  sprintf(paste(
    "INSERT INTO @cohort_database_schema.@cohort_table",
    "(cohort_definition_id, subject_id, cohort_start_date, cohort_end_date)",
    "SELECT cohort_definition_id, subject_id, cohort_start_date, cohort_end_date",
    "FROM %s.sq_candidates WHERE cohort_definition_id = %d;",
    sep = "\n"
  ), study, id)
}

runHades <- function(connection, cdm, study, definitions, diagnosticsFolder = NULL,
                     databaseId = NULL, minCellCount = 10L) {
  cdm <- .sqSchema(cdm)
  study <- .sqSchema(study, 57L)
  target <- paste0(study, "_hades")
  if (cdm %in% c(study, target)) stop("The CDM, study and HADES schemas must be distinct.")
  if (!is.data.frame(definitions) ||
      !all(c("cohortId", "cohortName") %in% names(definitions)) ||
      !is.character(definitions$cohortName) || anyNA(definitions$cohortName) ||
      any(!nzchar(trimws(definitions$cohortName)))) {
    stop("Provide a data frame with cohortId and nonblank character cohortName.")
  }
  ids <- .sqIds(definitions$cohortId)
  diagnostics <- !is.null(diagnosticsFolder)
  if (diagnostics) {
    if (!is.character(diagnosticsFolder) || length(diagnosticsFolder) != 1L ||
        is.na(diagnosticsFolder) || !nzchar(trimws(diagnosticsFolder)) ||
        file.exists(diagnosticsFolder)) stop("Use a new, private diagnostics folder.")
    if (!is.character(databaseId) || length(databaseId) != 1L ||
        is.na(databaseId) || !grepl("^[A-Za-z0-9_]+$", databaseId)) {
      stop("Provide a site code (letters, digits or underscores) for diagnostics.")
    }
    if (length(minCellCount) != 1L) stop("Expected one minimum cell count.")
    minCellCount <- .sqIds(minCellCount)
    if (!requireNamespace("CohortDiagnostics", quietly = TRUE)) stop("Install CohortDiagnostics.")
  }
  if (!identical(DatabaseConnector::dbms(connection), "postgresql")) {
    stop("This adapter requires a PostgreSQL DatabaseConnector connection.")
  }
  defs <- CohortGenerator::createEmptyCohortDefinitionSet()
  for (i in seq_along(ids)) {
    defs <- CohortGenerator::addSqlCohortDefinition(
      defs, sql = cohortSql(study, ids[i]), cohortId = ids[i],
      cohortName = definitions$cohortName[i]
    )
  }
  tn <- CohortGenerator::getCohortTableNames(cohortTable = "sq_hades")
  query <- function(sql) DatabaseConnector::querySql(connection, sql, snakeCaseToCamelCase = TRUE)
  sourceTable <- paste0(study, ".sq_candidates")
  targetTable <- paste0(target, ".", tn$cohortTable)
  # Check inclusive overlaps, including equal starts or equal ends, before creating anything.
  expected <- query(sprintf(paste(
    "WITH ranked AS (SELECT c.*, MAX(cohort_end_date) OVER (",
    "PARTITION BY cohort_definition_id, subject_id ORDER BY cohort_start_date, cohort_end_date",
    "ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS previous_end FROM %s c)",
    "SELECT cohort_definition_id AS cohort_id, COUNT(*) AS entries,",
    "COUNT(DISTINCT subject_id) AS subjects, COUNT(*) FILTER (WHERE",
    "subject_id IS NULL OR cohort_start_date IS NULL OR cohort_end_date IS NULL",
    "OR cohort_start_date > cohort_end_date OR cohort_start_date <= previous_end",
    "OR NOT EXISTS (SELECT 1 FROM %s.observation_period op WHERE op.person_id = ranked.subject_id",
    "AND op.observation_period_start_date <= ranked.cohort_start_date",
    "AND op.observation_period_end_date >= ranked.cohort_end_date)) AS errors",
    "FROM ranked GROUP BY cohort_definition_id"
  ), sourceTable, cdm))
  if (any(!expected$cohortId %in% ids) || any(expected$errors != 0)) {
    stop("Unregistered IDs, invalid dates, overlapping entries or gaps in observation coverage.")
  }
  # CREATE without IF NOT EXISTS prevents CohortGenerator from replacing prior runs.
  DatabaseConnector::executeSql(connection, paste("CREATE SCHEMA", target), progressBar = FALSE)
  CohortGenerator::createCohortTables(connection = connection, cohortDatabaseSchema = target,
                                     cohortTableNames = tn)
  status <- CohortGenerator::generateCohortSet(
    connection = connection, cdmDatabaseSchema = cdm, cohortDatabaseSchema = target,
    cohortTableNames = tn, cohortDefinitionSet = defs, stopOnError = TRUE, incremental = FALSE
  )
  if (!setequal(status$cohortId, ids) || nrow(status) != length(ids) ||
      !all(status$generationStatus == "COMPLETE")) stop("Incomplete HADES generation.")

  # PostgreSQL EXCEPT ALL in both directions compares exact row multiplicities on the server.
  rows <- function(table) paste("SELECT cohort_definition_id, subject_id, cohort_start_date,",
                                "cohort_end_date FROM", table)
  a <- rows(sourceTable)
  b <- rows(targetTable)
  delta <- query(sprintf(paste(
    "SELECT (SELECT COUNT(*) FROM (%s EXCEPT ALL %s) missing_rows) AS missing_count,",
    "(SELECT COUNT(*) FROM (%s EXCEPT ALL %s) extra_rows) AS extra_count"
  ), a, b, b, a))
  if (delta$missingCount != 0 || delta$extraCount != 0) stop("HADES cohort rows differ from candidates.")
  counts <- CohortGenerator::getCohortCounts(
    connection = connection, cohortDatabaseSchema = target, cohortTable = tn$cohortTable,
    cohortDefinitionSet = defs
  )
  k <- match(counts$cohortId, expected$cohortId)
  if (!setequal(counts$cohortId, ids) || nrow(counts) != length(ids) ||
      any(counts$cohortEntries != ifelse(is.na(k), 0, expected$entries[k])) ||
      any(counts$cohortSubjects != ifelse(is.na(k), 0, expected$subjects[k]))) {
    stop("HADES counts differ from candidate entries or distinct subjects.")
  }
  validation <- CohortGenerator::getCohortValidationCounts(
    connection = connection, cdmDatabaseSchema = cdm, cohortDatabaseSchema = target,
    cohortTableNames = tn
  )
  if (!setequal(validation$cohortDefinitionId, expected$cohortId) ||
      !all(validation$valid) || any(validation$outsideObservationStartCount != 0) ||
      any(validation$outsideObservationEndCount != 0)) stop("Cohort validation failed.")
  counts <- counts[, c("cohortId", "cohortName", "cohortEntries", "cohortSubjects")]
  counts$validationStatus <- ifelse(counts$cohortEntries == 0, "EMPTY", "PASS")

  if (diagnostics && nrow(expected) > 0L) {
    if (!dir.create(diagnosticsFolder, recursive = TRUE)) stop("Could not create diagnostics folder.")
    CohortDiagnostics::executeDiagnostics(
      cohortDefinitionSet = defs, exportFolder = diagnosticsFolder, databaseId = databaseId,
      connection = connection, cdmDatabaseSchema = cdm, cohortDatabaseSchema = target,
      cohortTable = tn$cohortTable, cohortTableNames = tn, minCellCount = minCellCount,
      runInclusionStatistics = FALSE, runIncludedSourceConcepts = FALSE,
      runOrphanConcepts = FALSE, runBreakdownIndexEvents = FALSE, runVisitContext = FALSE,
      runIncidenceRate = FALSE, runCohortRelationship = TRUE,
      runTemporalCohortCharacterization = TRUE, incremental = FALSE
    )
  } else if (diagnostics) {
    message("All cohorts are empty. Skipping diagnostics.")
    diagnosticsFolder <- NULL
  }
  invisible(list(cohortDatabaseSchema = target, cohortTableNames = tn, cohortDefinitionSet = defs,
                 generation = status, counts = counts, validation = validation,
                 differences = delta, diagnosticsFolder = diagnosticsFolder))
}

# Binary evidence in a strictly pre-index window. A zero means no qualifying record.
surveyCovariates <- function(hades, cohortIds, startDay = -365L, endDay = -1L, analysisId = 901L) {
  ids <- .sqIds(cohortIds)
  defs <- hades$counts
  if (!all(ids %in% defs$cohortId)) stop("Unknown covariate cohort ID.")
  if (length(startDay) != 1L || length(endDay) != 1L || !is.numeric(startDay) ||
      !is.numeric(endDay) || !is.finite(startDay) || !is.finite(endDay) ||
      startDay > endDay || endDay >= 0) stop("Choose an ordered pre-index window.")
  FeatureExtraction::createCohortBasedCovariateSettings(
    analysisId = analysisId, covariateCohortDatabaseSchema = hades$cohortDatabaseSchema,
    covariateCohortTable = hades$cohortTableNames$cohortTable,
    covariateCohorts = defs[match(ids, defs$cohortId), c("cohortId", "cohortName")],
    valueType = "binary", startDay = startDay, endDay = endDay
  )
}

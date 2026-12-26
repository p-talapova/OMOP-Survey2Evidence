# Local synthetic demonstration only. No use of an existing database or service.
pgTool <- function(name) {
  win <- .Platform$OS.type == "windows"
  exe <- if (win) paste0(name, ".exe") else name
  path <- Sys.getenv("SQ_PG_BIN")
  if (nzchar(path)) {
    tool <- file.path(path, exe)
    if (!file.exists(tool)) stop("Missing PostgreSQL executable in SQ_PG_BIN: ", exe)
    return(normalizePath(tool, winslash = "/"))
  }
  tool <- unname(Sys.which(name))
  if (nzchar(tool)) return(tool)
  roots <- if (win) {
    file.path(Sys.getenv("ProgramFiles", "C:/Program Files"), "PostgreSQL")
  } else {
    c("/usr/lib/postgresql", "/Library/PostgreSQL")
  }
  bins <- Sys.glob(file.path(roots, "*", "bin", exe))
  if (length(bins)) {
    versions <- suppressWarnings(as.numeric(basename(dirname(dirname(bins)))))
    return(bins[order(versions, decreasing = TRUE, na.last = TRUE)[1L]])
  }
  stop("PostgreSQL program missing: ", name, ". Set SQ_PG_BIN to its bin directory.")
}

withDemoDatabase <- function(fun) {
  stopifnot(is.function(fun))
  init <- pgTool("initdb")
  ctl <- pgTool("pg_ctl")
  pgTool("psql")

  # Avoid inheriting site credentials, connection overrides or a service file.
  keys <- function() grep("^PG[A-Z]", names(Sys.getenv()), value = TRUE)
  originalKeys <- keys()
  old <- if (length(originalKeys)) Sys.getenv(originalKeys, names = TRUE) else character()
  Sys.unsetenv(originalKeys)
  on.exit({
    Sys.unsetenv(keys())
    if (length(old)) do.call(Sys.setenv, as.list(old))
  }, add = TRUE)
  if (.Platform$OS.type == "windows" && !l10n_info()[["UTF-8"]]) {
    locale <- Sys.getlocale("LC_CTYPE")
    Sys.setlocale("LC_CTYPE", ".UTF-8")
    on.exit(Sys.setlocale("LC_CTYPE", locale), add = TRUE)
  }

  parent <- normalizePath(tempdir(), winslash = "/")
  root <- tempfile("sqdemo-", tmpdir = parent)
  if (!dir.create(root, mode = "0700")) stop("Unable to create a private demo directory.")
  root <- normalizePath(root, winslash = "/")
  if (!identical(dirname(root), parent) || !startsWith(basename(root), "sqdemo-"))
    stop("Cannot verify the disposable demo directory.")
  path <- if (.Platform$OS.type == "windows") utils::shortPathName(root) else root
  data <- file.path(path, "db")
  log <- file.path(path, "server.log")
  key <- file.path(path, "pw")
  pid <- file.path(data, "postmaster.pid")
  run <- function(program, args) {
    out <- suppressWarnings(system2(program, args, stdout = TRUE, stderr = TRUE))
    if (!is.null(attr(out, "status"))) {
      tailLog <- if (file.exists(log)) tail(readLines(log, warn = FALSE), 6L)
      stop(paste(c(out, tailLog), collapse = "\n"), call. = FALSE)
    }
  }
  on.exit({
    if (file.exists(pid))
      try(run(ctl, c("stop", "-D", shQuote(data), "-w", "-m", "fast", "-t", "20")))
    if (!file.exists(pid)) {
      unlink(root, recursive = TRUE)
    } else warning("Check the temporary demo cluster at ", root)
  }, add = TRUE, after = FALSE)

  secret <- paste(sample(c(letters, LETTERS, 0:9), 48L, replace = TRUE), collapse = "")
  writeLines(secret, key)
  run(init, c("-D", shQuote(data), "-U", "sqdemo", "--locale=C", "-E", "UTF8",
              "--auth=scram-sha-256", shQuote(paste0("--pwfile=", key)), "--no-sync"))
  unlink(key)
  port <- sample(49152:64000, 1L)
  opts <- paste("-h 127.0.0.1 -p", port, "-c shared_buffers=16MB")
  if (.Platform$OS.type != "windows") opts <- paste(opts, "-c unix_socket_directories=")
  run(ctl, c("start", "-D", shQuote(data), "-l", shQuote(log), "-w", "-t", "30",
             "-o", shQuote(opts)))
  Sys.setenv(PGHOST = "127.0.0.1", PGPORT = port, PGDATABASE = "postgres",
             PGUSER = "sqdemo", PGPASSWORD = secret, PGCONNECT_TIMEOUT = "5",
             PGCLIENTENCODING = "UTF8")
  fun()
}

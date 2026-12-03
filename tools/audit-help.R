# Check help coverage from the repository root without making network requests.
audit_help <- function(root = ".") {
  code <- new.env(parent = globalenv())
  for (f in list.files(file.path(root, "R"), pattern = "[.]R$", full.names = TRUE)) sys.source(f, code)
  exports <- readLines(file.path(root, "NAMESPACE"), warn = FALSE)
  exports <- sub("^export\\(([^)]+)\\)$", "\\1", grep("^export\\(", exports, value = TRUE))
  files <- list.files(file.path(root, "man"), pattern = "[.]Rd$", full.names = TRUE)
  parsed <- lapply(files, tools::parse_Rd)
  tag <- function(x, name) Filter(function(y) identical(attr(y, "Rd_tag"), name), x)
  flatten <- function(x) paste(unlist(x), collapse = "")
  result <- lapply(exports, function(fn) {
    hits <- which(vapply(parsed, function(rd) fn %in% vapply(tag(rd, "\\alias"), flatten, character(1)), logical(1)))
    if (length(hits) != 1L) stop("Expected one help topic for ", fn)
    rd <- parsed[[hits]]
    args <- unlist(lapply(tag(rd, "\\arguments"), function(section)
      vapply(tag(section, "\\item"), function(item) flatten(item[[1]]), character(1))))
    documented <- trimws(unlist(strsplit(args, ",", fixed = TRUE)))
    missing <- setdiff(names(formals(get(fn, code))), documented)
    required <- c("\\title", "\\description", "\\usage", "\\value", "\\examples", "\\author")
    absent <- required[!vapply(required, function(nm) length(tag(rd, nm)) > 0L, logical(1))]
    if (length(missing) || length(absent)) stop(fn, ": missing arguments ", paste(missing, collapse = ","),
      "; missing help sections ", paste(absent, collapse = ","))
    data.frame(function_name = fn, help_file = basename(files[hits]), arguments = length(documented), complete = TRUE)
  })
  do.call(rbind, result)
}
help_audit <- audit_help()
print(help_audit, row.names = FALSE)

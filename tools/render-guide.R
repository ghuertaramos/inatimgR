# Run from the repository root after editing the vignette source.
# Code examples have eval=FALSE, so rendering does not query the API.
if (!requireNamespace("rmarkdown", quietly = TRUE)) stop("Install rmarkdown first.")
rmarkdown::render(
  "vignettes/getting-started.Rmd",
  output_format = "github_document",
  output_options = list(html_preview = FALSE),
  output_file = "getting-started.md",
  quiet = TRUE
)

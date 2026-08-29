#!/usr/bin/env Rscript
#
# Convert papers/3po.bib (exported from the 3PO Zotero group library via
# Better BibTeX) into one small .qmd stub per paper under papers/<citekey>.qmd.
#
# Each stub's front matter carries `categories:` -- both the project name(s)
# (from "3PO/<Project>" keywords) and the matched 3PO co-author name(s) -- so
# that Quarto `listing` blocks (on papers/index.qmd, on each project page's
# "Related Publications" section, and eventually per-person pages) can filter
# on the same underlying collection with a plain `include: {categories: ...}`.
#
# Re-run any time after re-exporting papers/3po.bib from Zotero -- it
# regenerates every file from scratch, so it's safe to re-run repeatedly.
#
# Requires: RefManageR (install.packages("RefManageR")), stringr, purrr.
#
# Usage:
#   Rscript scripts/bib_to_papers.R

library(RefManageR)
library(stringr)
library(purrr)

BIB_PATH <- "papers/3po.bib"
OUT_DIR  <- "papers"

# RefManageR/bibtex converts LaTeX accent macros to Unicode automatically
# for parsed *author names*, but leaves free-text fields (title, abstract)
# with raw LaTeX artifacts -- brace-protection, spacing macros, inline math
# comparison operators. This covers everything actually present in
# papers/3po.bib as of the last export; extend the accent list if a future
# re-export introduces a name/term this doesn't already handle.
clean_latex <- function(s) {
  if (is.null(s) || length(s) == 0 || is.na(s) || !nzchar(s)) return(s)
  s <- gsub("\\{\\$\\\\geq\\$\\}", "≥", s)
  s <- gsub("\\{\\$\\\\leq\\$\\}", "≤", s)
  s <- gsub("\\{\\$<\\$\\}", "<", s)
  s <- gsub("\\{\\$>\\$\\}", ">", s)
  s <- gsub("\\{?\\\\'e\\}?", "é", s)
  s <- gsub("\\{?\\\\'E\\}?", "É", s)
  s <- gsub('\\{?\\\\"e\\}?', "ë", s)
  s <- gsub('\\{?\\\\"o\\}?', "ö", s)
  s <- gsub("\\{?\\\\`e\\}?", "è", s)
  s <- gsub("\\{?\\\\\\^a\\}?", "â", s)
  s <- gsub("\\{?\\\\~n\\}?", "ñ", s)
  s <- gsub("\\\\hphantom\\{,\\}", " ", s)
  s <- gsub("\\\\,", " ", s)
  s <- gsub("~", " ", s)
  s <- gsub("\\\\%", "%", s)
  s <- gsub("\\\\&", "&", s)
  s <- gsub("\\\\\\$", "$", s)
  s <- gsub("[{}]", "", s)
  s <- gsub("\\s+", " ", s)
  str_trim(s)
}

format_authors <- function(person_list) {
  if (is.null(person_list) || length(person_list) == 0) return("")
  map_chr(person_list, function(p) {
    given <- paste(p$given, collapse = " ")
    family <- paste(p$family, collapse = " ")
    str_trim(paste(given, family))
  }) |> paste(collapse = ", ")
}

yaml_str <- function(s) {
  paste0('"', gsub('"', '\\\\"', s), '"')
}

main <- function() {
  bib <- ReadBib(BIB_PATH, check = FALSE)
  message("Parsed ", length(bib), " entries from ", BIB_PATH)

  # Remove previously-generated stubs so renamed/removed citekeys don't
  # leave stale files behind.
  old_files <- list.files(OUT_DIR, pattern = "\\.qmd$", full.names = TRUE)
  old_files <- old_files[basename(old_files) != "index.qmd"]
  file.remove(old_files)

  written <- 0
  for (citekey in names(bib)) {
    e <- bib[[citekey]]

    title    <- clean_latex(as.character(e$title %||% ""))
    title    <- str_remove(title, "\\.$")
    year     <- as.character(e$year %||% "")
    doi      <- as.character(e$doi %||% "")
    journal  <- clean_latex(as.character(e$journal %||% ""))
    abstract <- clean_latex(as.character(e$abstract %||% ""))
    authors  <- format_authors(e$author)

    keywords <- str_split(as.character(e$keywords %||% ""), ",")[[1]]
    keywords <- str_trim(keywords)
    keywords <- keywords[nzchar(keywords)]
    categories <- ifelse(str_starts(keywords, "3PO/"),
                          str_remove(keywords, "^3PO/"), keywords)

    journal_year <- if (nzchar(journal) && nzchar(year)) {
      paste0(journal, " (", year, ")")
    } else if (nzchar(journal)) journal else year

    lines <- c("---", paste0("title: ", yaml_str(title)))
    if (nzchar(authors)) {
      lines <- c(lines, paste0("author: ", yaml_str(authors)),
                 paste0("subtitle: ", yaml_str(authors)))
    }
    if (nzchar(journal_year)) lines <- c(lines, paste0("description: ", yaml_str(journal_year)))
    if (nzchar(year)) lines <- c(lines, paste0('date: "', year, '-01-01"'), 'date-format: "YYYY"')
    if (nzchar(doi)) lines <- c(lines, paste0('doi: "', doi, '"'))
    if (length(categories) > 0) {
      lines <- c(lines, "categories:", paste0("  - ", yaml_str(categories)))
    }
    lines <- c(lines, paste0('citekey: "', citekey, '"'), "---", "")

    if (nzchar(abstract)) lines <- c(lines, abstract, "")
    if (nzchar(doi)) lines <- c(lines, paste0("[View the paper (DOI: ", doi, ")](https://doi.org/", doi, ")"))

    writeLines(lines, file.path(OUT_DIR, paste0(citekey, ".qmd")))
    written <- written + 1
  }

  message("Wrote ", written, " paper pages to ", OUT_DIR, "/")
}

`%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a

main()

#!/usr/bin/env Rscript
#
# Classify papers from scripts/pubmed/data/unique_papers.json as relevant to
# 3PO: either tied to a specific named project, or using a quasi-experimental
# design (DD/RD/ITS/IV/SC -- Sam's stated criterion for "specifically about
# policy" work that isn't tied to one of the 14 named projects).
#
# Requires: jsonlite, dplyr, purrr, stringr.
#
# Output:
#   scripts/pubmed/data/included.json / excluded.json
#   scripts/pubmed/data/candidate_review.md -- human-readable, grouped by
#     project, for a quick skim before deciding what makes the final cut.
#
# Usage:
#   Rscript scripts/pubmed/classify.R

library(jsonlite)
library(dplyr)
library(purrr)
library(stringr)

DATA_DIR <- "scripts/pubmed/data"

QE_PATTERNS <- c(
  "difference[s]?-in-difference[s]?",
  "difference[s]? in difference[s]?",
  "regression discontinuity",
  "interrupted time series",
  "instrumental variable",
  "synthetic control",
  "natural experiment",
  "quasi-experiment",
  "quasi experiment",
  "stepped-wedge",
  "stepped wedge",
  "policy evaluation",
  "causal effect of.*polic"
)
QE_REGEX <- paste(QE_PATTERNS, collapse = "|")

# Each project: a list of "clauses". A paper matches the project if ANY
# clause matches, and a clause matches if ALL of its terms are satisfied
# (see term_matches() below for what "satisfied" means per term).
PROJECT_PATTERNS <- list(
  "Evaluating Quebec Childcare Policy" = list(
    c("\\bquebec\\b", "(daycare|day care|child ?care)"),
    c("centre.{0,3}de.{0,3}la.{0,3}petite.{0,3}enfance"),
    c("\\bCPE\\b", "(daycare|day care|child ?care|quebec)")
  ),
  "Paid Family and Medical Leave" = list(
    c("paid (parental|family|medical|adult|maternity|paternity) leave"),
    c("\\bparental leave\\b"),
    c("\\bmaternity leave\\b"),
    c("\\bpaternity leave\\b")
  ),
  "PROSPERED Project" = list(c("\\bPROSPERED\\b")),
  "Seat Belt Laws and Inequality" = list(c("seat.?belt")),
  "Patient Enrolment with General Practitioners" = list(
    c("patient enrol"),
    c("family physician", "(enrol|regist|roster)"),
    c("\\brostering\\b")
  ),
  "Reproductive Health Restrictions" = list(c("\\babortion\\b")),
  "Ontario's HPV Vaccination Program" = list(c("HPV vaccin"), c("human papillomavirus vaccin")),
  "TB Control in Peru" = list(
    c("tuberculosis", "\\bperu\\b"),
    c("\\bTB\\b", "\\bperu\\b"),
    c("household contacts", "tuberculosis")
  ),
  "TAMANI: Tanzania Maternal Health" = list(
    c("\\bTAMANI\\b"), c("\\bTabora\\b"), c("tanzania", "maternal")
  ),
  "Team-Based Primary Care" = list(
    c("team-based primary care"),
    c("interdisciplinary primary care"),
    c("primary care team"),
    c("family medicine group")
  ),
  "Uttam Unnati Study" = list(
    c("\\bRajasthan\\b"),
    c("Uttam Unnati"),
    c("affordable daycare", "india"),
    c("daycare", "rajasthan")
  ),
  "EPICER" = list(c("\\bEPICER\\b"), c("early childhood education", "reform")),
  "Obstetric Intervention in Childbirth" = list(
    c("\\bcesarean\\b"), c("\\bcaesarean\\b"),
    c("labor induction"), c("labour induction"),
    c("obstetric intervention")
  ),
  "Cancer Screening Guidelines" = list(c("cancer screening"), c("screening guideline"))
)

# Generic terms that show up as incidental outcome-list items or covariates
# (e.g. "abortion" in a burden-of-disease outcomes list, "cesarean" as a
# covariate) rather than the paper's actual subject -- these need a title
# mention or 2+ abstract mentions to count. Everything else counts on a
# single mention anywhere, since a specific multi-word phrase is unlikely
# to appear incidentally.
STRICT_TERMS <- c("\\babortion\\b", "\\bcesarean\\b", "\\bcaesarean\\b")

# Title patterns for known series/study designs that structurally repeat
# many unrelated outcome names -- e.g. IHME's "Burden of Proof" risk-outcome
# meta-analyses, which list abortion/miscarriage as just one of dozens of
# catalogued outcomes.
TITLE_EXCLUDE_REGEX <- "burden of proof study"

term_matches <- function(term, title, abstract) {
  if (str_detect(title, regex(term, ignore_case = TRUE))) return(TRUE)
  hits <- str_count(abstract, regex(term, ignore_case = TRUE))
  if (term %in% STRICT_TERMS) hits >= 2 else hits >= 1
}

classify_one <- function(title, abstract) {
  title <- title %||% ""
  abstract <- abstract %||% ""
  if (str_detect(title, regex(TITLE_EXCLUDE_REGEX, ignore_case = TRUE))) {
    return(list(projects = character(0), is_qe = FALSE))
  }
  projects <- keep(names(PROJECT_PATTERNS), function(project) {
    clauses <- PROJECT_PATTERNS[[project]]
    any(map_lgl(clauses, function(terms) all(map_lgl(terms, term_matches, title, abstract))))
  })
  is_qe <- str_detect(paste(title, abstract), regex(QE_REGEX, ignore_case = TRUE))
  list(projects = projects, is_qe = is_qe)
}

`%||%` <- function(a, b) if (is.null(a) || is.na(a)) b else a

main <- function() {
  papers <- fromJSON(file.path(DATA_DIR, "unique_papers.json"))

  results <- pmap(papers, function(...) {
    row <- list(...)
    classify_one(row$title, row$abstract)
  })
  papers$matched_projects <- map(results, "projects")
  papers$is_quasi_experimental <- map_lgl(results, "is_qe")

  is_included <- map_lgl(seq_len(nrow(papers)), function(i) {
    length(papers$matched_projects[[i]]) > 0 || papers$is_quasi_experimental[i]
  })
  included <- papers[is_included, ]
  excluded <- papers[!is_included, ]

  message("Included: ", nrow(included), " / ", nrow(papers))
  message("Excluded: ", nrow(excluded))

  by_project <- table(unlist(included$matched_projects))
  message("\nBy project:")
  for (proj in names(sort(by_project, decreasing = TRUE))) {
    message(sprintf("  %s: %d", proj, by_project[[proj]]))
  }
  qe_only <- sum(map_lgl(included$matched_projects, ~ length(.x) == 0))
  message(sprintf("  (quasi-experimental method only, no project match): %d", qe_only))

  write_json(included, file.path(DATA_DIR, "included.json"), auto_unbox = TRUE, pretty = TRUE, na = "null")
  write_json(excluded, file.path(DATA_DIR, "excluded.json"), auto_unbox = TRUE, pretty = TRUE, na = "null")

  # Human-readable review file, grouped by project (or QE-only), newest first.
  order <- c(names(PROJECT_PATTERNS), "_qe_only")
  lines <- c("# PubMed candidate papers for 3PO Zotero library", "",
             sprintf("Total candidates: %d (of %d unique papers found)", nrow(included), nrow(papers)))
  for (key in order) {
    if (key == "_qe_only") {
      idx <- which(map_lgl(included$matched_projects, ~ length(.x) == 0))
      label <- "Quasi-experimental method, no specific project match"
    } else {
      idx <- which(map_lgl(included$matched_projects, ~ key %in% .x))
      label <- key
    }
    if (length(idx) == 0) next
    sub <- included[idx, ]
    sub <- sub[order(sub$year, decreasing = TRUE, na.last = TRUE), ]
    lines <- c(lines, "", sprintf("## %s (%d)", label, nrow(sub)), "")
    for (i in seq_len(nrow(sub))) {
      authors <- sub$authors[[i]]
      author_str <- if (length(authors) > 3) {
        paste0(paste(authors[1:3], collapse = ", "), " et al.")
      } else paste(authors, collapse = ", ")
      doi_part <- if (!is.na(sub$doi[i])) paste0(" doi:", sub$doi[i]) else ""
      lines <- c(lines, sprintf("- **%s** — %s. *%s* %s. PMID:%s%s",
                                 sub$title[i], author_str, sub$journal[i], sub$year[i],
                                 sub$pmid[i], doi_part))
    }
  }
  writeLines(lines, file.path(DATA_DIR, "candidate_review.md"))
  message("\nWrote review file to ", file.path(DATA_DIR, "candidate_review.md"))
}

main()

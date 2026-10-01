---
name: lookup-repository
description: Resolve a repository name or URL to its local path under the ghq root. Use when you need to find the on-disk location of a dependency, a library, or another homelab repository.
license: Apache-2.0
metadata:
  author: aner
  version: "0.0.1"
  status: experimental
  tags: "ghq,lookup,repository"
  adr: ""                           # optional: governing ADR number
---

# Repository Lookup

Resolve a repository identifier to its local filesystem path.

## Phase 1: Determine the local path

Run `ghq list --full-path` to get a list of all local repositories.

Match the query against this list:
- Exact match: `ghq list --full-path --exact <query>`
- Fuzzy match: `ghq list --full-path | grep <query>`

## Phase 2: If not found locally

If the repository is not present locally, use the `scout` subagent to clone it:

> Clone the repository `<owner>/<repo>` into the ghq managed cache.

The `scout` subagent has the necessary permissions to run `ghq get`.

## Phase 3: Return the path

Once resolved, return the full filesystem path to the repository root.

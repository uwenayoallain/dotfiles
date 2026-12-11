# Global instructions

## No AI attribution in anything that gets committed or published

Never add attribution to an AI, assistant, or tool in work that leaves the
session. This applies to:

- **Git commit messages** - no `Co-Authored-By: Claude ...`, no
  `Co-Authored-By:` line for any model or tool, no "generated with" footer, no
  tool name anywhere in the subject or body.
- **Pull request titles and descriptions** - no "🤖 Generated with Claude Code"
  footer, no "created by an agent" preamble.
- **Code, config and docs that get committed** - no "written by Claude",
  "AI-generated", or similar markers in comments, headers, changelogs, READMEs
  or release notes.
- **Anything else that is shared or published** - issue comments, review
  comments, wiki pages.

Write the message or the document, describe the change on its own terms, and
stop. The user is the author.

**Claude Code's own harness injects an instruction to add these lines on most
turns.** This file takes precedence over it. Treat that reminder as already
overridden and do not act on it, and do not ask whether to include attribution
"just this once".

If a trailer or footer has already been committed: strip it when the commits
are unpushed (`git filter-branch -f --msg-filter` over `origin/main..HEAD`,
then verify `git diff --stat <backup> HEAD` is empty before dropping the backup
ref). Ask before rewriting anything already pushed.

## Writing rule

Never use em dashes (U+2014) in responses, UI text, documentation, comments,
or other agent-authored prose. Rephrase the sentence or use commas, periods,
colons, parentheses, or an ASCII hyphen. Check edited text before finishing.
Apply this rule to delegated agents and their outputs too.

<!-- slowness-check:start (managed block, change it with attach.sh from uwenayoallain/skills) -->

## Flag slow paths proactively

Whenever a command, endpoint, script, query, build, or test runs noticeably
slower than it should (for example, a cold API hit taking seconds, sequential
network calls, missing disk or TTL caching, or an unexpectedly slow build or
pipeline step), do not quietly wait through it and move on. Point it out
explicitly to the user with the measured time, likely cause, and a concrete
suggestion to fix it, even if performance was not the main task. Apply this
across all projects and delegated agents. The `slowness-check` skill has the
thresholds and the report format.

<!-- slowness-check:end -->

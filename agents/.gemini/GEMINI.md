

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

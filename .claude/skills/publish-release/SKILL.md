---
name: publish-release
description: Use when a maintainer asks to publish, release or tag a version of the thedotside/aspire-identityserver packages, or when a publication of that repository failed or stopped halfway.
disable-model-invocation: true
metadata:
  internal: "true"
---

# Publish a release

The procedure is « Publier depuis main » in `docs/publication.md`. Read that page, then follow its steps in order. This skill adds the two decisions that stay with the maintainer, and the checks between the steps.

nuget.org never replaces a published version: after the tag, a mistake costs a new version.

## Two questions, two answers

| Before you… | Show the maintainer |
| --- | --- |
| push the tag | the version, the commit it goes on, the result of the CI on that commit, the dated changelog entry, the `git tag` and `git push` commands |
| create the GitHub release | its title and its full text |

Ask the question, then wait for an answer that names the step. Until you have it, do the work that does not depend on it, and stop there.

When the maintainer is in a hurry or about to leave, ask early: in the message that announces the pull request of step 2, show the entry, the tag commands and the text of the release, and ask both questions there. A yes then covers the merge commit of that pull request, once its CI succeeds. Say too that the pull request of step 5 will wait for them.

| Thought | Answer |
| --- | --- |
| “They said: publish 11.6.1. The tag is approved.” | That message starts the work. They have not seen the commit or the entry yet. |
| “They merged the pull request, so they agree.” | They agreed to the text of the changelog. |
| “They are leaving, a question would block everything.” | Ask now: the answer takes ten seconds. An untagged version can wait, a wrong one stays on nuget.org. |
| “The release page can be edited afterwards.” | Everyone who watches the releases receives its first text by e-mail. |

## Checks between the steps

1. **Before the pull request.** `git fetch origin --tags`, then:
   - the CI of the last commit of `main` succeeded: `gh run list --branch main --workflow ci.yml --limit 1`;
   - the version is not on nuget.org yet, and `git ls-remote --tags origin <version>` is empty;
   - each change of `git log --oneline <last tag>..origin/main` that a user of the packages can see is in the `Unreleased` entry;
   - the number fits the entry, by the rule of the page: new API in a patch version is a question for the maintainer.
2. **The tag goes on the merge commit of that pull request**, not on the head of `main`: Renovate merges its own pull requests, and one may have landed in between. `gh pr view <number> --json mergeCommit --jq .mergeCommit.oid` gives the commit. Its CI must have succeeded before you push the tag.
3. **After the push**, follow the run until the job `publish` ends: it is the one that restores the packages from nuget.org and gets a token with them.
4. **Then the pull request of the next version, at once**: until it is merged, the CI of every other pull request fails.

## When it goes wrong

| What you see | What to do |
| --- | --- |
| `Cannot create ref due to creations being restricted` during the push of the tag | `git ls-remote --tags origin <version>`. For a maintainer the tag exists in spite of the message. If it does not, a maintainer has to push it. |
| `verify` fails | Nothing was published. Report the failing step. Deleting or moving the tag is the decision of the maintainer. |
| `NuGet indexing is still pending for: …` | The packages are uploaded. Wait a few minutes, then `gh run rerun <run id> --failed`: it sends the same archives and skips those already there. No new tag, no new version. |
| `publish` fails after the indexing | Read the log and report it. The version is public: a defect needs a new version. |

Finish with a report: commit and tag, run, versions visible on nuget.org for the five packages, release, and what is still open.

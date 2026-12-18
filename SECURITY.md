# Security policy

This policy applies to every `foulsystem` repository without a `SECURITY.md`
of its own.

## Reporting a vulnerability

Report it privately through GitHub's private vulnerability reporting: open the
affected repository's **Security** tab, then **Report a vulnerability**. If the
repository has no such button, open the same form on
[`foulsystem/.github`](https://github.com/foulsystem/.github/security/advisories/new)
and name the affected repository.

Include the affected repository and version, the steps to reproduce, and the
impact you see. Expect an acknowledgement within a week.

Keep the report private until a fix is released: a public issue, pull request
or discussion discloses the vulnerability to everyone.

## Disclosure

We follow a 90-day coordinated disclosure timeline, from the
[OpenSSF guide](https://github.com/ossf/oss-vulnerability-guide):

1. A confirmed vulnerability gets a draft security advisory on the affected
   repository, to which the reporter is invited.
2. The fix is developed in the advisory's private fork, and a CVE is
   requested through the advisory.
3. The advisory is published with the fixed release, at the latest 90 days
   after the report. A different date can be agreed with the reporter, e.g.
   sooner if the vulnerability is exploited.

The advisory credits the reporter, unless they ask not to be.

## Supported versions

Only the default branch of each repository receives security fixes.

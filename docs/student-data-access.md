# Student data access in Tabulr

This review covers the local source, synthetic browser fixtures and Firebase emulators. It does not establish what is currently deployed, which bucket settings are active, whether every imported row is suitable for publication, or whether anyone previously copied data.

## Access by feature

| Surface | What the student receives | What stays separate |
| --- | --- | --- |
| Guest editor, generator and public course pages | Published title and credit catalog, current offerings with sections and exams, prerequisites, branches, duplicate mappings, public config and update markers. Campus switching remains available. | Raw course master rows, unpublished catalog views, unrelated campus documents and nested collections. |
| Signed-in academic tools | Published curriculum bundles, course history, academic calendar, exam room ranges, minors and professor directory. Personal Google accounts retain existing signed-in access. | Unlisted curricula, administrative rosters, staging data, source uploads and review queues. |
| Personal records | The owner's plans, settings, grades, reports and links under the existing ownership checks. A recipient with an active share can see its shared fields under that feature's access rules. | Other accounts' private records and lists of other people's links. Calendar URLs are bearer links. Treat anyone who has one as a recipient. |
| Announcements | BITS accounts can read their campus feed. Each query is limited to 200 posts. The client filters for courses in the student's plan. | Other campuses and other students' private reactions. The course filter is a UI preference. It does not prove enrollment. |
| Acad Drives | Signed-in course index, published course files and search data, individual bookmarks, and time-limited links. The MCP file reader can return parts of published text. | The general bucket, raw text downloads, removed and unlisted objects, internal snapshots, submission lists and crawler administration. |
| Backups and Registration | New `.tt` files include the chosen sections and metadata for their courses. Shared section observations are advisory. Private Firebase collections hold the latest per-course results, refresh windows and publisher audit. [Access and expiry](section-availability.md). | Unselected course metadata and ERP results are excluded from backups. Tabulr does not need an ERP password or session cookie. |

## Remaining exposure

Anything delivered to a browser can be copied. In particular, the editor and public course pages use whole published datasets. Signed-in tools still receive campus-wide directories and seating ranges. The editor can read timetable rows when a bundle is stale. Page limits and download quotas reduce the volume of a single request. They cannot prevent someone saving successive permitted results.

[Firestore reads whole documents](https://firebase.google.com/docs/firestore/security/rules-fields). Keep private fields out of every readable document, including embedded JSON, public markers, file records and search indexes. Put additional internal fields in separate private documents. [Any matching allow rule can grant access](https://firebase.google.com/docs/firestore/security/rules-structure), so test both single reads and collection queries whenever a path is added.

For stricter protection of campus-wide datasets, move the relevant lookup or calculation to a server, return only the fields needed for the current screen, and enforce per-account quotas there. An exam-room lookup could return only the student's assigned room. This would change the current offline and range-browsing behavior.

## Release checks

1. Verify the three campus course catalogs exist and contain the intended student fields. A missing publication leaves course codes available in the editor. Static page generation requires the published catalog.
2. Keep the storage bucket private, including any public development URL and alternate domains. Review the crawler's index dry run, then publish with the updated crawler before releasing either worker. From `scripts/acad-drives`, use `node acad-drive-master.js build-index` for the review and `node acad-drive-master.js build-index --apply` for publication. This job also cleans stale indexes and removed text.
3. Confirm the private `published.json` and `published-text.json` manifests and the existing removal list were generated. Release the Acad Drives and MCP workers with their shared publication module. Each caches its publication list for up to ten minutes. Verify a published file, search, a bookmark and an unlisted fixture in staging. After a takedown, rebuild the index and affected search data. Allow for old cached responses.
4. Release the Firestore rules, calendar and public credits functions, and web build. Check campus switching, guest planning, signed-in academic tools, export and restore, link revocation and sign-out with separate test accounts. Confirm the final hosting artifact excludes backup files and source maps. The ignore patterns are a safeguard. Review any new JSON assets individually.
5. Calendar responses now request private, non-stored handling. Previously cached feeds, downloaded files, old backups and calendar clients' retained events cannot be recalled. Signed file links remain usable until expiration subject to publication and removal checks.

[Browser origin isolation](https://developer.mozilla.org/en-US/docs/Web/Security/Same-origin_policy) prevents an ordinary Tabulr page from reading a separate ERP tab. Automatic checks without an extension would need an authorized BITS integration with student consent and revocable access.

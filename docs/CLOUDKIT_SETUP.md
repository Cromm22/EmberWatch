# CloudKit Setup (Feedback)

The full friends / container / signing guide lives in [`../CLOUDKIT_SETUP.md`](../CLOUDKIT_SETUP.md).

This page calls out the **shared feedback** schema that must exist before release.

## Public database

Container: `iCloud.com.ember.watch` (same as `FriendsManager`).

Development auto-creates record types on first save. It does **not** create query/sort indexes, and schema is **not** live in Production until you deploy it.

## FeedbackItem

Fields:

- `text` (String)
- `normalizedText` (String, lowercased)
- `upvotes` (Int64)
- `createdAt` (Date)
- `authorID` (String — existing profile / friend code)

### Required indexes

| Field | Queryable | Sortable |
| --- | --- | --- |
| `upvotes` | ✅ | ✅ |
| `createdAt` |  | ✅ |
| `recordName` | ✅ |  |

Without the `upvotes` sortable index, the top-feedback query fails (the client then falls back to an unsorted fetch + local sort, or an empty list).

## FeedbackVote

- `feedbackRef` (Reference → FeedbackItem)
- `voterID` (String)
- `recordName` = `vote-<feedbackRecordName>-<voterID>` (one vote per user; a duplicate save is treated as already voted)

Votes are fetched by constructed record name, so extra query indexes are not required for the current client.

## Permissions

Other users must be able to increment `upvotes` on items they did not create:

- **FeedbackItem:** World Read; Authenticated Read + Write
- **FeedbackVote:** World Read; Authenticated Create; Creator Write

## Deploy to Production before release

CloudKit Dashboard → `iCloud.com.ember.watch` → Development → confirm types, indexes, and roles → **Deploy Schema Changes…** to Production.

Webhook submit (`EMBER_FEEDBACK_WEBHOOK_URL`) still works if CloudKit schema is missing; the shared top list will not.
